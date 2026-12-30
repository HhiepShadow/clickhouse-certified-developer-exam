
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
| `cat file`, `less file`, `tail -f file`                                                    | Xem file, theo lõi log                                |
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
| `WHERE`                   | Lọc dòng trước khi góm nhóm                      |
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

### Bước 2: tạo thư mục lab

```Shell
mkdir -p ~/ch-lab/config
cd ~/ch-lab
```

### Bước 3: Tạo file `docker-compose.yaml`

```YAML
services:
  clickhouse:
    image: clickhouse/clickhouse-server:26.8
      container: clickhouser
      environment:
        CLICKHOUSE_PASSWORD: "${CLICKHOUSE_PASSWORD}"
        CLICKHOUSE_DEFAULT_ACCESS_MANAGEMENT: "1"
      ports:
        - "127.0.0.1:8123:8123"
        - "127.0.0.1:9000:9000" # "127.0.0.1:19000:9000"
        - "127.0.0.1:9363:9363"
      env-file:
        - .env
      volumes:
        - clickhouser_data:/var/lib/clickhouse
        - ./config/lab.xml:/etc/clickhouse-server/config.d/lab.xml:ro
      ulimits:
        nofile: 262144
      healthcheck:
      	test: ["CMD", "wget", "-q", "--spider", "http://127.0.0.1:8123/ping"]
        interval: 10s
        retries: 6
      restart: unless-stopped

volumes:
  - clickhouser_data:
```



| Cổng    | Dùng cho                                         |
| -------- | ------------------------------------------------- |
| `8123` | HTTP: `curl`, trình duyệt, đa số thư viện |
| `9000` | Giao thức native: `clickhouse-client`          |
| `9363` | Metrics cho Prometheus                            |

### Bước 4: tạo file config/lab.xml

- File này bật nơi lưu backup và metrics, dùng ở phần 07.
  ```XML
  <clickhouse>
    <storage_configuration>
      <disks>
        <backups>
          <type>local</type>
          <path>/var/lib/clickhouse/backups/</path>
        </backups>
      </disks>
    </storage_configuration>
    <backups>
      <allowed_disk>backups</allowed_disk>
    </backups>
    <prometheus>
      <endpoint>/metrics</endpoint>
      <port>9363</port>
      <metrics>true</metrics>
      <events>true</events>
      <asynchronous_metrics>true</asynchronous_metrics>
    </prometheus>
  </clickhouse>
  ```

### Bước 5: chạy và kết nối

```Shell
docker compose up -d
docker compose ps
docker exec -it ch clickhouse-client --password lab123
```

- Bạn cũng có thể mở `http://localhost:8123/play` trên trình duyệt, nhập user default và mật khẩu `lab123`.
- Mật khẩu trong file chỉ dành cho lab. Phần 07 trình bày cách giữ secret cho production.
- Cú pháp file Compose và nội dung cấu hình đã được kiểm tra. Riêng việc kéo image từ Docker Hub thì chưa chạy thử trong lúc soạn.

## LAB 01: Những câu lệnh đầu tiên

__Mục tiêu__: tạo bảng, chèn, truy vấn, và kiểm tra dữ liệu còn sau khi khởi động lại.

1. Kiểm tra phiên bản:
   SELECT version();
2. Tạo database và bảng:
   CREATE DATABASE hoc;

CREATE TABLE hoc.diem
(
    ten  String,
    mon  String,
    diem Float32,
    ngay Date
)
ENGINE = MergeTree
ORDER BY (mon, ten);
3.  Chèn dữ liệu:
INSERT INTO hoc.diem VALUES
('An', 'Toan', 8.5, '2026-01-10'),
('An', 'Ly', 7, '2026-01-11'),
('Binh', 'Toan', 9, '2026-01-10'),
('Chi', 'Ly', 6.5, '2026-01-11');
4.  Tính điểm trung bình từng môn:
SELECT mon, count() AS so_bai, avg(diem) AS trung_binh
FROM hoc.diem
GROUP BY mon
ORDER BY trung_binh DESC;
Kết quả đúng: Toan có 2 bài, trung bình 8.75. Ly có 2 bài, trung bình 6.75.
5.  Gõ exit, khởi động lại container rồi đếm lại:
docker compose restart
docker exec -it ch clickhouse-client --password lab123 -q "SELECT count() FROM hoc.diem"
Vẫn ra 4 dòng, vì dữ liệu nằm trong volume ch_data.
6.  Cảm nhận tốc độ bằng cách cộng 1 tỷ số:
SELECT sum(number) FROM numbers(1000000000);
Tự làm: tìm điểm cao nhất của từng học sinh. Gợi ý: max(diem) và GROUP BY ten.
Lỗi thường gặp
Hiện tượng	Nguyên nhân	Cách xử lý
port is already allocated	Cổng đang bị chiếm	Đổi số bên trái, ví dụ 127.0.0.1:18123:8123
Authentication failed	Sai mật khẩu, hoặc volume tạo với mật khẩu cũ	Kiểm tra CLICKHOUSE_PASSWORD rồi tạo lại container
Container tự thoát	Thiếu RAM hoặc XML sai	Xem docker compose logs clickhouse
permission denied khi gọi Docker	Chưa vào nhóm docker	Đăng xuất rồi đăng nhập lại
Unknown table	Quên tên database	Ghi đủ hoc.diem
Dọn dẹp
docker compose down dừng lab và giữ dữ liệu. docker compose down -v xóa luôn volume và mọi dữ liệu, chỉ dùng khi muốn làm lại từ đầu.
