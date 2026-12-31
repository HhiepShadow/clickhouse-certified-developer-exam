# CLICKHOUSE 02 - KIẾN TRÚC VÀ MÔ HÌNH HOÁ DỮ LIỆU

Cột trong `ORDER BY` quyết định phần lớn tốc độ của một bảng ClickHouse.

Trong lab bên dưới, dùng EXPLAIN để so sánh hai bộ lọc trên cùng 2 triệu dòng. Số granule thực tế phụ thuộc cách chia part và cấu hình.

- `granule` là khối dòng nhỏ nhất mà ClickHouse đọc mỗi lần, mặc định tối đa 8192 dòng
  - Dù ta chỉ cần 1 dòng, ClickHouse vẫn đọc cả granule chứa dòng đó
  - Hình dung bảng là 1 cuốn từ điển:
    - Dòng là 1 từ
    - Granule là một trang
    - Primary index là danh sách ghi từ đầu tiên của mỗi trang
  - Muốn tìm từ "granule", ta nhìn danh sách để biết nó nằm ở trang nào, mở đúng trang đó, rồi dò trong trang, ta không phải đọc cả cuốn
  - Ví dụ: Bảng có 2 triệu dòng, `ORDER BY (country, event_type, event_time)`:
  - ```LaTeX
    ceil(2_000_000 / 8192) = 245 granule (một part, granule cố định)
    # Index chỉ cần khoảng 245 mốc thay vì 2 triệu, nên rất nhỏ và nằm gọn trong RAM. Vì chỉ ghi một mốc trong mỗi granule, nó được gọi là sparse index (index thưa)
    ```

## Kiến trúc MergeTree:

- __MergeTree__ là kiến trúc lưu trữ của bảng trong ClickHouse, quy định dữ liệu của một bảng được ghi, sắp xếp và đọc trên ổ đĩa như thế nào

![1798605391662](image/README/1798605391662.png)

- __Part__: một lần ghi đồng bộ có dữ liệu có thể tạo nhiều part. Các lệnh ghi bất đồng bộ có thể được gom chung, dữ liệu bên trong đã sắp xếp theo `ORDER BY`
- __Merge__: ClickHouse gộp part ở chế độ nền (background). Ta không điều khiển được thời điểm
- __Granule__: Đơn vị nhỏ nhất. Muốn lấy mỗi dòng vẫn phải đọc cả granule
- __Sparse primary index__: Ghi giá trị khoá đầu mỗi granule, nên rất nhỏ và nằm được trong RAM

__Vì sao nhanh?__: Chỉ đọc cột cần dùng, dữ liệu nén tốt, xử lý theo khối, chạy song song trên nhiều nhân CPU, và bỏ qua granule không khớp

## Chọn khoá

1. Liệt kê các cột hay xuất hiện trong `WHERE`
2. Nếu phù hợp với bộ lọc thường dùng, thử xếp cột ít giá trị khác nhau trước, ví dụ `country` rồi mới đến `event_type`
3. Đặt cột thời gian ở sau
4. So sánh với khóa ngắn hơn bằng EXPLAIN

Với `ORDER BY (country, event_type, event_time)`:

| Điều kiện lọc                         | Dùng khoá tốt                  |
| ----------------------------------------- | --------------------------------- |
| `country = 'VN'`                        | Có                               |
| `country = 'VN' AND event_type = 'buy'` | Có, tốt nhất                   |
| `event_type = 'buy'`                    | Một phần, vì thiếu cột đầu |
| `user_id = 123`                         | Không, phải đọc toàn bảng   |

Nếu không khai báo `PRIMARY KEY`, nó bằng `ORDER BY`. Nếu khai báo, nó phải là phần đầu của `ORDER BY`. Khoá không chặn dòng trùng

- `ORDER BY`: dữ liệu được sắp xếp trên đĩa theo cột nào
- `PRIMARY KEY`: cột nào được ghi vào index để tìm granule

### 1. Không khai báo `PRIMARY KEY` thì nó bằng `ORDER BY`:

2 bảng dưới đây là giống hệt nhau:

```SQL
CREATE TABLE table_a (country String, city String, ngay Date)
ENGINE = MergeTree
ORDER BY (country, city);

CREATE TABLE table_b (country String, city String, ngay Date)
ENGINE = MergeTree
PRIMARY KEY (country, city)
ORDER BY (country, city);
```

&rarr; ClickHouse tự lấy `ORDER BY` làm primary key (khoá chính)

Vì vậy, ta thường chỉ cần viết `ORDER BY`

### 2. Có khai báo, và viết đúng, `country` là cột đầu tiên của `ORDER BY`

```SQL
CREATE TABLE table_c (country String, city String, ngay Date)
ENGINE = MergeTree
PRIMARY KEY country
ORDER BY (country, city);
```

Với `ORDER BY (country, city, ngay)`:

| PRIMARY KEY         | Hợp lệ? | Lý do              |
| ------------------- | --------- | ------------------- |
| `(country)`       | Có       | Là 1 cột đầu    |
| `(country, city)` | Có       | Là 2 cột đầu    |
| `(city)`          | Không    | Bỏ qua `country` |
| `(city, country)` | Không    | Sai thứ tự        |

__Lý do__: Index chỉ dùng được khi dữ liệu đã sắp xếp đúng theo nó. Danh bạ xếp theo __họ rồi đến tên__ thì tra theo họ rất nhanh, nhưng không thể mục lục theo tên, vì các tên giống nhau nằm rải rác khắp nơi

__Khi nào nên khai báo riêng?__: Khi `ORDER BY` cần nhiều cột nhưng ta chỉ lọc theo vài cột đầu

## Lab 02 · Đo khả năng loại granule

Chạy [script](2-architecture_data_models.sql) trong database mới bằng client từ thư mục gốc.

```bash
docker compose exec -T clickhouse sh -c 'clickhouse-client --password "$CLICKHOUSE_PASSWORD" --multiquery' < lessons/2-architecture_data_models/2-architecture_data_models.sql
```

So sánh dòng `Granules` trong hai kế hoạch. Bộ lọc theo hai cột đầu của khóa khớp 50.000 dòng. Bộ lọc user_id chỉ khớp 1 dòng nhưng có thể phải đọc cả 2 triệu dòng do thiếu chỉ mục thích hợp. Trên lần đo 26.8, kế hoạch đầu chọn 8/245 granule, kế hoạch sau chọn 136/245 do thống kê loại được một part. Thử thêm projection theo user_id như [lab 08](../../docs/cloud/08-projection.sql). Sau khi kiểm tra database chỉ chứa bảng thực hành, có thể dọn bằng `DROP DATABASE ccd_keys SYNC`.
