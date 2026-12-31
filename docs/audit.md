# Rà soát tài liệu ClickHouse · 31/12/2026

Phạm vi gồm lộ trình, các chương liên quan trực tiếp đến chứng chỉ, ví dụ SQL, lab và tài liệu tiếng Việt. Kiểm tra tập trung vào các lỗi có thể làm người học luyện sai dạng đề, chạy sai lệnh hoặc nhận sai kết quả. Các liên kết bên dưới dẫn tới nguồn dùng để đối chiếu.

## Những điểm đã sửa

| Phát hiện | Cách sửa và nguồn |
| --- | --- |
| Repo chia 8 nhóm, gắn trọng số và mô phỏng bằng 60 câu trong 75 phút | Tách ôn lý thuyết khỏi [thi thử](exam/mocks/README.md). Ánh xạ 5 nhóm, 21 mục tiêu theo [Certification và FAQ](https://clickhouse.com/learn/certification). |
| Ví dụ kết nối dùng tên container khác, cổng host 9000, giả định có sẵn môi trường Python | Đồng bộ [bài 01](../lessons/1-fundamentals_env_setup/README.md) với [Compose](../docker-compose.yaml), bổ sung bước tạo venv và phân biệt native TLS Cloud 9440 với local 19000. |
| Một số ví dụ gửi file trên laptop tới hàm file() của server | Dùng bảng nguồn chung sau [lab 01](cloud/01-orders.sql). Luyện [FROM INFILE](https://clickhouse.com/docs/reference/statements/insert-into) và [S3](https://clickhouse.com/docs/integrations/connectors/data-ingestion/AWS/integrating-s3-with-clickhouse) riêng. |
| Mô tả Cloud như cụm ReplicatedMergeTree tự quản, granule luôn đúng 8192 dòng | Phân biệt [SharedMergeTree](https://clickhouse.com/docs/products/cloud/features/infrastructure/shared-merge-tree) và cách chia granule thích ứng của [MergeTree](https://clickhouse.com/docs/reference/engines/table-engines/mergetree-family/mergetree). |
| Khóa String dùng HASHED, thiếu user nguồn, mô tả tra cứu khóa vắng sẽ luôn ném lỗi | Sửa [lab dictionary](labs/06-dictionaries/README.md) theo [kiểu khóa](https://clickhouse.com/docs/reference/statements/create/dictionary/attributes), [hàm tra cứu](https://clickhouse.com/docs/reference/functions/regular-functions/ext-dict-functions) và [thay đổi Cloud 26.6](https://clickhouse.com/docs/resources/changelogs/cloud/release-notes/26_6). |
| Dùng type = 'Query' để lọc lệnh thành công | Dùng QueryFinish, phân biệt QueryStart và hai sự kiện lỗi theo [system.query_log](https://clickhouse.com/docs/reference/system-tables/query_log). |
| Nhầm thứ tự hủy và cho rằng hai phiên bản khác nhau triệt tiêu | Sửa chuỗi +1 cũ, -1 cũ, +1 mới theo [CollapsingMergeTree](https://clickhouse.com/docs/reference/engines/table-engines/mergetree-family/collapsingmergetree). Với [VersionedCollapsingMergeTree](https://clickhouse.com/docs/reference/engines/table-engines/mergetree-family/versionedcollapsingmergetree), cặp phải cùng phiên bản. [ReplacingMergeTree](https://clickhouse.com/docs/reference/engines/table-engines/mergetree-family/replacingmergetree) dùng toàn bộ sorting key. |
| Gọi DELETE nhẹ là thao tác ngoài mutation, viết sai cú pháp TRUNCATE | Sửa chương [quản lý dữ liệu](07-data-management/01-mutations-and-deletes.md) theo [DELETE](https://clickhouse.com/docs/reference/statements/delete) và [các cách cập nhật](https://clickhouse.com/docs/concepts/features/operations/update/overview). |
| Lab nạp lại CSV có thể nhân đôi dữ liệu, MV có thể bỏ sót lịch sử | Tái sử dụng 2.000 đơn, tách bảng ghi thử và backfill khi dừng ghi. Xem [CREATE VIEW](https://clickhouse.com/docs/reference/statements/create/view). |

Các chương mở rộng cũng đã sửa mô tả [Memory](https://clickhouse.com/docs/reference/engines/table-engines/special/memory), giới hạn của [OPTIMIZE FINAL](https://clickhouse.com/resources/engineering/clickhouse-optimize-table-final) và cú pháp nạp qua input(). Đã chạy thêm bài 02 tiếng Việt trên 2 triệu dòng và lab 05 cũ. Ba cách tính doanh thu trong lab 05 cùng trả 220.210.000 VND sau khi thêm đơn thử.

## Phần bổ sung và kiểm chứng

- [Bản đồ kỹ năng](exam/01-blueprint-and-domains.md) nối từng nhóm với lab và đề. Bổ sung thao tác TSV, Parquet, tìm chuỗi, gom khoảng thời gian, quantile, MV lọc, [skip index](https://clickhouse.com/docs/concepts/features/performance/skip-indexes/skipping-indexes) và [projection](https://clickhouse.com/docs/reference/statements/alter/projection) trên dữ liệu đã có.
- Chạy SQL của [10 lab](cloud/README.md), [hai project và đồ án](projects/README.md), [hai đề](exam/mocks/README.md) trên Docker ClickHouse 26.8.79.8 bằng native client, database tạm và user đọc dictionary tạm. Đã đọc trips_0.gz từ S3 công khai. Đối chiếu CSV bằng Python độc lập.
- Lab 07 và 08 trên máy kiểm tra đều giảm từ 32 xuống 1 granule. Đề A chỉ có một granule nên optimizer giữ bảng gốc. Đây là ví dụ vì sao nên đọc kế hoạch thay vì mặc định rằng projection luôn giúp.
- Đồ án sau hai lần đối soát vẫn có 2.002 bút toán, 1.999 đơn, 220.045.000 VND. Không có chênh lệch theo ngày và thành phố.
- Chưa chạy trên dịch vụ Cloud trả phí hoặc môi trường HackerRank. Cần kiểm tra quyền, mạng và phiên bản trên dịch vụ thực tế. Chưa chạy từng đoạn minh họa trong toàn bộ tài liệu cũ, đặc biệt các ví dụ Kafka, Keeper, RBAC và cụm nhiều node. Các đề do repo biên soạn, chưa được ClickHouse thẩm định.
