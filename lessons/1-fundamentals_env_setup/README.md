# ClickHouse 01 - Nền tảng và setup môi trường

Sau phần này bạn có một ClickHouse chạy trên máy cá nhân bằng Docker và gõ được những câu SQL đầu tiên. Bạn cần máy có ít nhất 8 GB RAM và 20 GB ổ đĩa trống.

## ClickHouse là gì

ClickHouse là cơ sở dữ liệu phân tích (OLAP). Nó trả lời câu hỏi như “doanh thu theo ngày của 500 triệu đơn hàng” rất nhanh, nhưng không dành cho việc sửa từng đơn hàng.

|                      | PostgreSQL, MySQL (OLTP) | ClickHouse (OLAP)            |
| -------------------- | ------------------------ | ---------------------------- |
| Việc chính         | Lưu giao dịch          | Phân tích                  |
| Một truy vấn đọc | Vài dòng, mọi cột    | Rất nhiều dòng, vài cột |
| Ghi                  | Từng dòng              | Theo lô (batch)             |
| Khoá chính         | Không trùng            | Có thể trùng              |

Hệ thống thực tế thường dùng cả hai: PostgreSQL phục vụ ứng dụng, dữ liệu được chép sang ClickHouse để phân tích.

## Linux cần biết

| Lệnh                                                                                            | Tác dụng                                             |
| ------------------------------------------------------------------------------------------------ | ------------------------------------------------------ |
| `pwd`, `ls -la`, `cd thu_muc`                                                              | Xem vị trí, liệt kê, di chuyển file và thư mục |
| `mkdir -p a/b`, `cp`, `mv`                                                                 | Tạo thư mục (con), chép, đổi tên                |
| `cat file`, `less file`, `tail -f file`                                                    | Xem file, theo dõi log                                |
| `nano file`                                                                                    | Sửa file                                              |
| `chmod`, `chown`                                                                             | Đổi quyền, đổi chủ sở hữu                      |
| `df -h`, `free -h`,  `top`                                                                 | Ổ đĩa, RAM, tiến trình                            |
| `ss -tulpn`(`sudo lsof -iTCP -iUDP -sTCP:LISTEN -n -P`, `netstat -anv -p tcp grep LISTEN`) | Cổng nào đang mở                                   |
| `systemctl status name_srv`                                                                    | Trạng thái dịch vụ                                 |
| `curl URL`                                                                                     | Gọi HTTP                                              |
| `cmd1 \| cmd2, > file`                                                                          | Nối lệnh, ghi ra file                                |

## Docker cần biết

• Image là bản đóng gói phần mềm. Container là image đang chạy.

• Volume giữ dữ liệu khi container bị xóa.

• Port mapping 127.0.0.1:8123:8123 mở cổng của container ra máy bạn, và chỉ máy bạn.

• Compose mô tả toàn bộ môi trường trong một file compose.yaml.

## SQL cần biết

| Mệnh đề                  | Ý nghĩa                                              |
| --------------------------- | ------------------------------------------------------ |
| `SELECT cot FROM bang`    | Lấy cột nào, từ đâu                              |
| `WHERE`                   | Lọc dòng trước khi gom nhóm                      |
| `GROUP BY`                | Gom nhóm để tính `count()`, `sum()`, `avg()` |
| `HAVING`                  | Lọc sau khi gom nhóm                                 |
| `ORDER BY ... DESC \| ASC` | Sắp xếp giảm dần, tăng dần (mặc định)         |
| `LIMIT 10`                | Lấy 10 dòng đầu                                    |
| `JOIN ... ON`             | Ghép 2 bảng theo cột chung                          |

## Setup môi trường

### Bước 1: cài Docker

• Windows: mở PowerShell bằng quyền Administrator, chạy wsl --install, khởi động lại, rồi cài Docker Desktop.

• macOS: cài Docker Desktop.

• Ubuntu: chạy các lệnh dưới, sau đó đăng xuất và đăng nhập lại.

```Shell
curl -fsSL https://get.docker.com -o get-docker.sh

sudo sh get-docker.sh

sudo usermod -aG docker $USER
```

#### User trong nhóm docker có quyền gần như root, vì vậy chỉ thêm tài khoản của chính bạn.

```Shell
docker --version
docker compose version
```

### Bước 2. Dùng cấu hình có trong repo

Mở terminal tại thư mục chứa [docker-compose.yaml](../../docker-compose.yaml). File [config/lab.xml](../../config/lab.xml) đã cấu hình ổ backup và metrics. Compose hiện công bố cổng trên các giao diện mạng của máy. Để chỉ cho phép kết nối từ máy cá nhân, thêm `127.0.0.1:` trước từng ánh xạ cổng trong bản cấu hình cục bộ.

### Bước 3. Khai báo biến môi trường

Tạo hoặc bổ sung hai dòng trong `.env`, thay phần trong ngoặc bằng mật khẩu riêng và giữ nguyên các biến Cloud nếu đã có.

```dotenv
CLICKHOUSE_PASSWORD=<mat_khau_lab>
CLICKHOUSE_DEFAULT_ACCESS_MANAGEMENT=1
```

### Bước 4. Kiểm tra và khởi động

```bash
docker compose config --quiet
docker compose up -d
docker compose ps
```

### Bước 5. Kết nối sau khi trạng thái là healthy

```bash
docker compose exec clickhouse clickhouse-client --ask-password
```

Nhập mật khẩu vừa đặt cho user `default`. Từ máy chủ Docker, dùng `http://localhost:8123/play` hoặc native client qua cổng `19000`. Trong container, cổng native là `9000`. Prometheus dùng cổng `9363`.

## LAB 01: Những câu lệnh đầu tiên

__Mục tiêu__: tạo bảng, chèn, truy vấn, và kiểm tra dữ liệu còn sau khi khởi động lại.

Dùng bảng mới cho ví dụ bên dưới. [Script riêng](1-fundamentals_env_setup.sql) dùng dữ liệu khác và chạy `TRUNCATE TABLE hoc.diem`, xóa toàn bộ điểm hiện có. Chỉ chạy script trên bảng thực hành có thể xóa.

#### 1. Kiểm tra phiên bản:

```SQL
SELECT version();
```

#### 2. Tạo database và bảng:

```SQL
CREATE DATABASE IF NOT EXISTS hoc;

CREATE TABLE hoc.diem
(
    ten String,
    mon String,
    diem Float32,
    ngay Date
)
ENGINE = MergeTree
ORDER BY (mon, ten);
```

#### 3.  Chèn dữ liệu:

```SQL
INSERT INTO hoc.diem VALUES
('An', 'Toan', 8.5, '2026-01-10'),
('An', 'Ly', 7, '2026-01-11'),
('Binh', 'Toan', 9, '2026-01-10'),
('Chi', 'Ly', 6.5, '2026-01-11');
```

#### 4. Tính điểm trung bình của từng môn:

```SQL
SELECT mon, count() AS so_bai, avg(diem) AS trung_binh
FROM hoc.diem
GROUP BY mon
ORDER BY trung_binh DESC;
```

#### 5. Gõ `exit`, khởi động lại container và đếm lại:

```Shell
docker compose restart
docker compose exec clickhouse clickhouse-client --ask-password -q "SELECT count() FROM hoc.diem"
```

#### 6. Cảm nhận tốc độ bằng cách cộng 1 tỷ số:

```SQL
SELECT sum(number) FROM numbers(1_000_000_000);
```

### Lỗi thường gặp:

| Hiện tượng                         | Nguyên nhân                                         | Cách xử lý                                              |
| ------------------------------------- | ----------------------------------------------------- | ---------------------------------------------------------- |
| `port is already allocated`         | Cổng đang bị chiếm                                | Đổi số bên trái, ví dụ: `127.0.0.1:18123:8123`    |
| `Authentication failed`             | Sai mật khẩu, hoặc volume tạo với mật khẩu cũ | Kiểm tra `CLICKHOUSE_PASSWORD` rồi tạo lại container |
| Container tự thoát                  | Thiếu RAM hoặc XML sai                              | Xem log `docker compose logs clickhouse`                 |
| `permission denied` khi gọi Docker | Chưa vào nhóm `docker`                           | Đăng xuất rồi đăng nhập lại                        |
| `Unknown table`                     | Quên tên database                                   | Ghi đủ `hoc.diem`                                      |

### Dọn dẹp:

- `docker compose down` dừng lab và giữ dữ liệu
- `docker compose down -v` xoá luôn volume và mọi dữ liệu, chỉ dùng khi muốn làm lại từ đầu
