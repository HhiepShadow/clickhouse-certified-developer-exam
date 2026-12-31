# ClickHouse Certified Developer — Bản đồ mục tiêu thi

Đối chiếu ngày 31/12/2026 theo [Exam objectives và FAQ của ClickHouse](https://clickhouse.com/learn/certification). Kiểm tra lại trước khi mua lượt thi. Các số bài bên dưới thuộc [bộ lab Cloud](../cloud/README.md) của repo.

| Nhóm chính thức | Kỹ năng cần tự làm | Lab | Thi thử |
| --- | --- | --- | --- |
| Modeling data | Tạo database, bảng theo file hoặc yêu cầu, chọn kiểu và primary key theo bộ lọc, định nghĩa và truy vấn dictionary | 01, 04 | A1, A3, B1–2 |
| Inserting data | Nạp từ máy cá nhân và cloud storage, CSV, TSV, Parquet, chuyển đổi cột và chép giữa bảng | 01–03, 06 | A2, A6, B1–3 |
| Analyzing data | Tìm chuỗi, làm tròn mốc thời gian, nhóm theo khoảng, min, max, tổng, trung bình, cardinality và phân vị | 05 | A4–5, B4–5 |
| Optimizing query performance | MV lọc hoặc biến đổi, MV tổng hợp bằng SummingMergeTree hoặc AggregatingMergeTree, projection, skip index set hoặc minmax | 06–08, [project 2](../projects/README.md) | A6–8, B6–7 |
| Deduplication and mutations | DELETE nhẹ, upsert bằng ReplacingMergeTree, cập nhật thường xuyên bằng CollapsingMergeTree | 09–10 | A9–10, B8–10 |

ClickHouse không công bố tỷ trọng từng nhóm trên trang này. Nhãn ưu tiên đọc trong các chương là gợi ý của repo. Kafka, quản trị cụm, phân quyền, TTL và monitoring hữu ích khi vận hành nhưng không có nhóm chấm điểm riêng trong danh sách trên.

## Thể thức và quy định

- Thi thực hành bằng tiếng Anh trên HackerRank với `clickhouse-client`. Có 120 phút cho 10–12 tác vụ, điểm đạt 70%, trọng số từng tác vụ khác nhau. Dự trù thêm 5–10 phút cho khâu chuẩn bị.
- Dùng webcam, phòng đủ sáng và một màn hình, không gắn màn hình ngoài. Có giám sát và ghi màn hình. Chỉ tra nội dung trên clickhouse.com và dùng trang dịch khi cần. Không dùng AI, lời giải, ghi chú repo hoặc diễn đàn trong lúc thi.
- Không bắt buộc học khóa trước. ClickHouse khuyến nghị *Real-time Analytics with ClickHouse*. Giá công bố 200 USD/lượt, không hoàn tiền, dùng trong 365 ngày. Dùng cùng email khi mua và đăng ký HackerRank. Kết quả qua email trong tối đa 5 ngày làm việc. Chứng chỉ không hết hạn theo FAQ hiện tại.

## Tự kiểm trước khi thi

Từ database trống, tự nạp một file, tạo MV, thêm một lô rồi đối chiếu với truy vấn trực tiếp. Kiểm tra khóa bằng `SHOW CREATE TABLE`, dữ liệu bằng aggregate và kế hoạch bằng `EXPLAIN indexes = 1`. Khi đọc bảng chưa merge, thử `FINAL` cho upsert, cộng lại trên SummingMergeTree và gộp trạng thái bằng hàm Merge trên AggregatingMergeTree.

[Lịch học](02-study-plan.md) · [Đề thực hành](mocks/README.md) · [Đối chiếu nguồn kỹ thuật](../audit.md)
