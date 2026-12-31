# 10 bài thực hành trên ClickHouse Cloud

Mục tiêu là tự viết SQL bằng [clickhouse-client](https://clickhouse.com/docs/interfaces/cli). Đọc yêu cầu từng dòng, thử trước rồi mở file SQL để so sánh. Bắt đầu với 01. Bài 08 dùng bảng của 07. Các bài còn lại chỉ cần 01. Mỗi file chạy **một lần** trong database lab mới.

## Kết nối và giới hạn chi phí

1. Dùng dịch vụ thử riêng trong [Cloud Console](https://console.clickhouse.cloud/). Chọn vùng phù hợp, cấu hình IP được phép và bật tự tạm ngưng nếu có. Kiểm tra chi phí trước khi chạy. Dùng **Connect** để lấy host, cổng TLS và tài khoản SQL. Không dùng API key quản trị làm mật khẩu SQL.
2. Cần quyền tạo database, bảng, view và dictionary, đọc ghi, ALTER và DELETE trong lab. Bài 03 cần quyền S3 và mạng ra ngoài. Chạy từ thư mục gốc trên máy có client, nhập mật khẩu khi được hỏi.

```bash
export CH_HOST='your-service.clickhouse.cloud' CH_USER='your_lab_user'
function run_cloud_lab() {
    clickhouse-client --secure --host "$CH_HOST" --port 9440 --user "$CH_USER" --ask-password "$@"
}
run_cloud_lab --query "SELECT version(), currentUser(), timezone()"
run_cloud_lab --queries-file docs/cloud/01-orders.sql
run_cloud_lab --queries-file docs/cloud/02-files.sql
```

3. Đổi tên file trong lệnh cuối để làm tiếp. SQL Console chạy được các câu phía server. `FROM INFILE` và `INTO OUTFILE` cần client ở máy chứa file. Cloud có thể hiển thị [SharedMergeTree](https://clickhouse.com/docs/products/cloud/features/infrastructure/shared-merge-tree) khi xem `SHOW CREATE TABLE ccd_lab.orders`.
4. Với 04, chuẩn bị user nguồn riêng `ccd_reader` có quyền `SELECT ON ccd_lab.geo`. Nhờ quản trị viên cấp quyền sau khi tạo bảng nếu cần. Trong bản sao riêng ngoài Git, thay `<reader_password>` bằng mật khẩu SQL của user này. Chạy phần tạo bảng và nạp trước, sau đó phần dictionary nếu chia bước. Không lưu mật khẩu trong bài nộp. Xem [quy định Cloud 26.6](https://clickhouse.com/docs/resources/changelogs/cloud/release-notes/26_6).

## Nhiệm vụ và kết quả đối chiếu

| Bài | Tự thực hiện | Kiểm tra |
| --- | --- | --- |
| [01](01-orders.sql) | Mô hình hóa CSV, lọc theo thành phố rồi khoảng thời gian. Giữ giờ Việt Nam, tiền VND nguyên. | 2.000 ID khác nhau, 6.044 sản phẩm, 220.140.000 VND |
| [02](02-files.sql) | Xuất 10 ID đầu ra TSV có header, đọc lại, chuẩn hóa chữ thường và chuyển qua Parquet. | Join theo ID trả 10 dòng, tổng ID 55, sai khác 0 |
| [03](03-s3.sql) | Xem schema [taxi S3](https://clickhouse.com/docs/integrations/connectors/data-ingestion/AWS/integrating-s3-with-clickhouse), ép kiểu và nạp 1.000 chuyến. | Đếm 1.000. Không cố định ID vì không sắp xếp. LIMIT không giới hạn số byte tải về. |
| [04](04-dictionary.sql) | Tra vùng theo khóa chuỗi, xử lý thành phố thiếu. | South 74.690.000, North 72.855.000, Central 72.595.000. Hue trả 0 và Unknown. |
| [05](05-analysis.sql) | Nhóm 6 giờ ngày 01/01, tính p90 chính xác, tìm chuỗi không phân biệt hoa thường. | Ba nhóm có 8, 12, 12 đơn. Ca phe có 534 đơn, 56.280.000 VND. |
| [06](06-views.sql) | Tạo hai MV trước khi nạp hai đợt. Tách đơn từ 5 món và cộng doanh thu ngày theo thành phố. | 429 đơn lớn, 78.525.000 VND. Tổng ngày khớp 01. |
| [07](07-index.sql) | So sánh EXPLAIN trước và sau khi thêm set index và dựng lại trên part cũ. | 8.192 dòng khớp. Ghi số granule được chọn. Thử thay segment bằng client vốn phân tán hơn. |
| [08](08-projection.sql) | Tạo thứ tự phụ theo client và materialize. | Client 42 có 27 dòng, tổng ID 3.511.134. Đọc tên projection và số granule trong plan. |
| [09](09-upsert.sql) | Nạp phiên bản đến muộn, đọc trạng thái mới rồi xóa ID thử bằng DELETE. | Sau xóa chỉ còn 1, paid, 3 khi đọc FINAL. |
| [10](10-collapse.sql) | Hủy số dư cũ trước khi ghi mới. Xóa SKU 2 bằng dòng âm. | SKU 1 còn 7, tổng sign 1. Truy vấn kiểm tra không trả dòng. |

## Khi kết quả khác dự kiến

- Nếu tổng gấp đôi, kiểm tra `count()` và `uniqExact(order_id)`. Đừng chạy lại INSERT khi chưa xác định đợt đã nạp. MV tăng dần chỉ xử lý block mới. Sửa bảng nguồn không tự sửa bảng đích.
- Khi dictionary lỗi, kiểm tra `last_exception` trong `system.dictionaries`. Nếu ALTER chưa hoàn tất, xem `is_done, latest_fail_reason` trong `system.mutations`. Kế hoạch phụ thuộc phiên bản, part và thống kê. So sánh cùng câu truy vấn, không kết luận từ một lần đo thời gian.
- Làm tiếp [projects](../projects/README.md) trước khi dọn. Kiểm tra `SHOW TABLES FROM ccd_lab`. Chỉ khi toàn bộ là dữ liệu thực hành có thể bỏ mới chạy `DROP DATABASE ccd_lab SYNC`. Xóa hai file ccd_products vừa xuất nếu không cần, thu hồi quyền riêng của lab và tạm ngưng dịch vụ khi xong.
