
# ClickHouse 00 - Roadmap tổng quan

Dec 29, 2026 · **@Hiep Hoang**

Người mới bắt đầu cần khoảng 16 tuần, mỗi ngày 1 giờ, để đi từ con số 0 đến vận hành được ClickHouse. Phần thi chứng chỉ đặt ở tuần 10–11 vì kỳ thi chỉ cần kiến thức của phần 01 đến 05.

## Lộ trình

![Roadmap ClickHouse · 16 tuần, 4 giai đoạn](../../images/0-roadmap.png)

Hình thoi là điều kiện để sang giai đoạn sau. Nếu mục tiêu chỉ là vận hành, bạn có thể bỏ giai đoạn 3.

## Bộ tài liệu

| Phần                                                                                   | Nội dung                                             | Làm được sau khi học                                |
| --------------------------------------------------------------------------------------- | ----------------------------------------------------- | -------------------------------------------------------- |
| [01 - Nền tảng và setup](https://claude.ai/artifact/DfuzrG3Sr41gcpbE1WhT34)           | Linux, Docker, SQL, dựng lab                         | Chạy ClickHouse trên máy cá nhân                    |
| [02 - Kiến trúc và mô hình hóa](https://claude.ai/artifact/6J3JVh7vDMHN2fGf8qp4o9) | MergeTree, khóa, kiểu dữ liệu, engine, dictionary | Thiết kế bảng đúng và chứng minh bằng`EXPLAIN` |
| [03 - Nạp dữ liệu và truy vấn](https://claude.ai/artifact/3FuSnfeLvrY1uHGVLp5rmj)   | CSV, Parquet, S3, Kafka, JOIN, window, funnel         | Nạp một file lạ và phân tích nó                   |
| [04 - Tối ưu hiệu năng](https://claude.ai/artifact/P8J24WLHi1RE3HFEFpHDcR)           | Materialized view, projection, index                  | Tìm và sửa truy vấn chậm                            |
| [05 - Cập nhật và vòng đời](https://claude.ai/artifact/MkVypNZZAG9GAjwHxYJYbx)     | Upsert, xóa, mutation, TTL                           | Chọn đúng cách sửa dữ liệu                        |
| [06 - Cluster](https://claude.ai/artifact/F99XydKWjY2uRqjKbLDRpt)                        | Shard, replica, Keeper                                | Dựng cụm 4 node và thử sự cố                       |
| [07 - Vận hành và bảo mật](https://claude.ai/artifact/SZ1qGCCFiZn3YrFZwLvr2t)       | Giám sát, backup, RBAC, CI/CD                       | Đưa hệ thống lên production                         |
| [08 - Luyện thi](https://claude.ai/artifact/MPyEgPiUFA5cJgzoMZu5Hj)                     | Quy định thi, đề thử, đáp án                  | Sẵn sàng thi Certified Developer                       |

Mỗi phần có lý thuyết, lệnh mẫu và bài lab kèm kết quả để đối chiếu. Hãy học theo thứ tự, vì lab phần sau dùng lại bảng của phần trước.

### Phần bổ sung: ClickHouse Cloud trên AWS

Ba tài liệu này dùng tài khoản ClickHouse Cloud, không cần tài khoản AWS. Học được song song từ tuần 3.

* [09 - Khái niệm và console](https://claude.ai/artifact/CVrvbWZ9burW3CqQYCGoQm)
* [10 - Mười bài lab trên Cloud](https://claude.ai/artifact/3PjDzcf22nyMFCpcdyz8BE)
* [11 - Chi phí, bảo mật, vận hành](https://claude.ai/artifact/XcPZtX3HZonLCzsdWBHqHv)

## Lịch học 16 tuần

* ☐ Tuần 1: lệnh Linux cơ bản, cài Docker
* ☐ Tuần 2: SQL cơ bản, dựng ClickHouse (lab 01)
* ☐ Tuần 3: part, granule, primary index
* ☐ Tuần 4: kiểu dữ liệu, engine, dictionary (lab 02)
* ☐ Tuần 5: nạp file, HTTP, S3
* ☐ Tuần 6: hàm tổng hợp, JOIN, window function (lab 03)
* ☐ Tuần 7: `EXPLAIN`, `query_log`, projection, skipping index
* ☐ Tuần 8: materialized view (lab 04)
* ☐ Tuần 9: Replacing, Collapsing, mutation, TTL (lab 05)
* ☐ Tuần 10: đề thi thử lần 1, ôn lại phần sai
* ☐ Tuần 11: đề thi thử lần 2, thi thật
* ☐ Tuần 12: lý thuyết replication và sharding
* ☐ Tuần 13: dựng cụm, thử sự cố (lab 06)
* ☐ Tuần 14: giám sát và cảnh báo
* ☐ Tuần 15: backup, khôi phục, nâng cấp
* ☐ Tuần 16: RBAC, TLS, CI/CD, checklist production (lab 07)

## Công cụ

| Nhóm          | Công cụ                                    | Dùng để                                 | Khi nào học |
| -------------- | -------------------------------------------- | ------------------------------------------ | ------------- |
| Dòng lệnh    | `clickhouse-client`                        | Gõ SQL với server, dùng trong bài thi  | Tuần 2       |
| Dòng lệnh    | `clickhouse-local`                         | Truy vấn file mà không cần server      | Tuần 5       |
| Giao diện web | `/play`tại cổng 8123                     | Gõ SQL trên trình duyệt                | Tuần 2       |
| Giao diện     | DBeaver                                      | Duyệt bảng bằng chuột                  | Tuần 2       |
| Môi trường  | Docker, Docker Compose                       | Dựng lab                                  | Tuần 1       |
| Nạp dữ liệu | Kafka, Vector                                | Luồng dữ liệu, log                      | Tuần 5       |
| Biến đổi    | dbt                                          | Quản lý model SQL bằng Git              | Sau tuần 8   |
| Đo tải       | `clickhouse-benchmark`                     | Đo QPS và độ trễ                      | Tuần 7       |
| Giám sát     | Prometheus, Grafana                          | Metrics, dashboard, cảnh báo             | Tuần 14      |
| Sao lưu       | `BACKUP`/`RESTORE`,`clickhouse-backup` | Khôi phục khi sự cố                    | Tuần 15      |
| Điều phối   | ClickHouse Keeper                            | Đồng bộ replica                         | Tuần 12      |
| Hạ tầng      | Terraform, Ansible                           | Tạo và cấu hình máy chủ              | Tuần 16      |
| Kubernetes     | ClickHouse operator                          | Chạy cụm trên K8s                       | Sau tuần 16  |
| DevSecOps      | Trivy, Gitleaks, Vault                       | Quét image, quét lộ secret, giữ secret | Tuần 16      |

## Từ điển khái niệm

| Thuật ngữ       | Nghĩa ngắn gọn                                               | Phần |
| ----------------- | --------------------------------------------------------------- | ----- |
| OLAP              | Phân tích, tổng hợp trên rất nhiều dòng                 | 01    |
| OLTP              | Giao dịch, đọc và sửa vài dòng                           | 01    |
| Columnar          | Mỗi cột lưu riêng, chỉ đọc cột cần dùng               | 02    |
| Part              | Một khối dữ liệu bất biến trên đĩa                     | 02    |
| Granule           | Đơn vị đọc nhỏ nhất, mặc định 8192 dòng              | 02    |
| Merge             | Gộp nhiều part nhỏ thành part lớn ở chế độ nền        | 02    |
| Sparse index      | Index chỉ ghi một mốc cho mỗi granule                       | 02    |
| Partition         | Nhóm part theo thời gian, để quản lý vòng đời          | 02    |
| Cardinality       | Số giá trị khác nhau của một cột                         | 02    |
| Dictionary        | Bảng tra cứu nằm trong RAM                                   | 02    |
| Async insert      | Server tự gom các lần ghi nhỏ thành lô                    | 03    |
| Materialized view | Kết quả tính sẵn khi dữ liệu được chèn                | 04    |
| Projection        | Bản sao dữ liệu sắp xếp theo cách khác, nằm trong bảng | 04    |
| Skipping index    | Index phụ giúp bỏ qua granule không khớp                   | 04    |
| Mutation          | Viết lại part để sửa hoặc xóa                            | 05    |
| TTL               | Tự xóa hoặc chuyển dữ liệu khi hết hạn                  | 05    |
| Shard             | Một phần dữ liệu trên một nhóm máy                      | 06    |
| Replica           | Bản sao của một shard                                        | 06    |
| Keeper            | Dịch vụ đồng thuận điều phối replica                    | 06    |
| RBAC              | Phân quyền theo vai trò                                      | 07    |
| RPO               | Lượng dữ liệu tối đa được phép mất                   | 07    |
| RTO               | Thời gian tối đa để khôi phục                            | 07    |

## Nguồn tham khảo

* [Trang chứng chỉ ClickHouse](https://clickhouse.com/learn/certification): quy định thi và mục tiêu
* [Bài công bố chứng chỉ](https://clickhouse.com/blog/first-official-clickhouse-certification): dạng bài và cách ôn
* [Tài liệu lệnh UPDATE](https://clickhouse.com/docs/sql-reference/statements/update): lightweight update
* [ClickHouse 26.8 LTS](https://clickhouse.com/blog/clickhouse-release-26-08): phiên bản dùng trong bộ tài liệu này

Lệnh SQL và cấu hình trong các bài lab đã chạy thử trên ClickHouse 26.8.45 LTS. Đoạn nào chưa chạy đều có ghi chú ngay bên cạnh. Khuyến nghị về dung lượng, ngưỡng cảnh báo và thời lượng học là kinh nghiệm chung, nên điều chỉnh theo hệ thống của bạn.
