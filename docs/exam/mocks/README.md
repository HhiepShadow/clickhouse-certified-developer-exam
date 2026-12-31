# Thi thử ClickHouse Certified Developer

Hai đề tự soạn theo [mục tiêu công khai](https://clickhouse.com/learn/certification). Đề bằng tiếng Anh, giải thích tiếng Việt. Mỗi đề 120 phút, 10 tác vụ, 100 điểm. Trọng số từng bài do repo quy định để tự chấm. Mốc 70 điểm dùng để luyện tập, không dự đoán kết quả thi thật.

## Chuẩn bị ngoài giờ tính điểm

- Làm [hướng dẫn kết nối](../../cloud/README.md), kiểm tra client và quyền trên database riêng của đề. Không cần chạy lab trước. Dùng một phiên client từ thư mục gốc. Chuẩn bị tài khoản đọc dictionary cho A và quyền S3 cho B. Không mở đáp án.
- A dùng [don_hang.csv](../../../don_hang.csv) nguyên bản. B chạy `run_cloud_lab --queries-file docs/exam/mocks/prepare-b.sql` một lần để tạo file Parquet cục bộ. Chọn thư mục sạch nếu file đã tồn tại.
- [Đề A · Retail](a.md) và [Đề B · Telemetry](b.md) độc lập. Dành 5 phút đọc đề, 100 phút thực hiện, 15 phút kiểm tra. Chỉ tra clickhouse.com hoặc dịch đề, không dùng AI. Lưu SQL, kết quả và EXPLAIN, loại mật khẩu trước khi chia sẻ.
- Sau khi hết giờ, đối chiếu [lời giải A](a.sql) hoặc [lời giải B](b.sql) trong database mới nếu muốn chạy lại. Đổi toàn bộ tên database tương ứng và cấp quyền nguồn phù hợp. Chấm từng nhiệm vụ theo điểm ghi trên đề nếu đúng cả yêu cầu và kết quả. Không tính điểm cho kết quả viết cứng. Chấp nhận SQL tương đương. Ghi lại lỗi, làm lại nhiệm vụ đó không xem mẫu.
- Dọn database riêng sau khi kiểm tra danh sách bảng. Chỉ dùng `DROP DATABASE ccd_a SYNC` hoặc `DROP DATABASE ccd_b SYNC` nếu không còn dữ liệu cần giữ. Dọn file Parquet đã tạo và thu hồi quyền lab.
