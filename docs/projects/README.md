# Project thực hành trên Cloud

Chạy [lab 01](../cloud/README.md) trước. Làm trên database riêng `ccd_lab`. Hai project nhỏ và đồ án cuối độc lập. Dùng `run_cloud_lab --queries-file docs/projects/01-sales.sql` để chạy mẫu sau khi tự làm. Mỗi lần chạy cần các bảng đích mới. Nộp SQL, kết quả kiểm tra, giả định và một truy vấn phản ví dụ cho mỗi project.

## 1. Phân tích giỏ hàng · 45 phút

Quản lý cần biết mặt hàng dẫn đầu từng thành phố theo doanh thu. Viết view thường trả một dòng cho mỗi cặp thành phố và sản phẩm, kèm tổng tiền, số món và thứ hạng. Phá hòa theo tên tăng dần. Lọc hạng 1 ở truy vấn ngoài. Kiểm tra bảng chi tiết có 12 dòng và bảng dẫn đầu đúng 3 dòng. Tra sua dẫn đầu cả ba thành phố. Tổng chi tiết phải bằng 6.044 món và 220.140.000 VND.

Thử xếp theo số món thay vì tiền và giải thích sự thay đổi. [SQL đối chiếu](01-sales.sql).

## 2. Giám sát độ trễ · 60 phút

Hai tenant nhận request luân phiên theo ID chẵn lẻ. Lô đầu có 10.000 request, độ trễ bằng ID modulo 100 ms. Lô sau có 200 request mới, mỗi request mất 1.000 ms. Thiết kế MV ghi trạng thái p95 chính xác theo tenant. So sánh kết quả gộp trạng thái với tính trực tiếp trên cả hai lô. Giải thích vì sao trung bình hai p95 sai khi kích thước lô khác nhau. Ghi chi phí bộ nhớ khi lưu phân vị chính xác và đề xuất hàm xấp xỉ nếu chấp nhận sai số.

Hai cách phải cùng trả 96 ms cho tenant 0 và 97 ms cho tenant 1. [SQL đối chiếu](02-latency.sql).

## Final project · Sổ doanh thu có sửa và hủy đơn · 3–4 giờ

Bộ phận tài chính muốn xem doanh thu ròng theo ngày và thành phố ngay sau khi đối soát. Dashboard phải giữ số đúng nếu bản sửa cũ đến trễ hoặc người vận hành chạy lại bước đối soát.

### Hợp đồng dữ liệu

- Mỗi ID có một đơn gốc phiên bản 1. Ngày và thành phố cố định. Phiên bản lớn nhất thắng. Mỗi phiên bản của một ID chỉ có một nội dung hợp lệ.
- Đơn 1 đổi từ 100.000 thành 75.000 ở phiên bản 3, sau đó nhận phiên bản 2 trị giá 90.000. Đơn 2 bị hủy ở phiên bản 2. Đơn hủy đóng góp 0 tiền và 0 đơn.
- Nguồn đã nạp đủ ID. Chỉ một tiến trình đối soát, không có ghi đồng thời. Xử lý đơn mới ngoài tập ban đầu là bài mở rộng.

### Các mốc bàn giao

| Điểm | Sản phẩm | Kiểm tra |
| --- | --- | --- |
| 20 | DDL, lựa chọn khóa, nạp CSV và lịch sử phiên bản | Đọc trạng thái ngay cả khi chưa merge. Giải thích vì sao không đưa phiên bản vào ORDER BY. |
| 25 | Sổ điều chỉnh có dấu và MV tăng dần | Ghi chênh lệch -25.000 và -70.000. Chỉ đơn 2 làm số đơn giảm 1. |
| 20 | Báo cáo theo ngày và thành phố | 1.999 đơn, 220.045.000 VND. Ha Noi 72.830.000, Da Nang 72.525.000, TP HCM 74.690.000. |
| 20 | Kiểm thử khôi phục | Đối chiếu từng nhóm với trạng thái mới nhất. Chạy lại riêng bước 3 rồi 4, sổ vẫn 2.002 dòng và không có nhóm lệch. |
| 15 | Vận hành | Nộp EXPLAIN cho bộ lọc thành phố và ngày, mô tả phân quyền chỉ đọc cho dashboard, cách dựng lại đích và dọn lab. |

[SQL mẫu](final.sql) tính chênh lệch từ trạng thái mới nhất và số đã ghi. Nếu cộng mọi phiên bản trực tiếp trong MV, merge nền của ReplacingMergeTree không phát bút toán đảo. Nếu mất dữ liệu đích, dừng ghi, tổng hợp lại toàn bộ ledger vào bảng đích mới, đối chiếu theo nhóm rồi chuyển luồng đọc và ghi. Mẫu chưa xử lý hai tiến trình đối soát đồng thời hoặc lần ghi chỉ thành công một phần. Đừng coi đây là đảm bảo exactly-once trong production.
