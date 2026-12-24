# 0004 — Nhận diện chữ Hàn và gọi gia sư

Flutter chuẩn bị ảnh để người học cắt và xoay. Android dùng mô hình Korean Text Recognition của ML Kit trên thiết bị. iOS dùng Vision theo khả năng ngôn ngữ có sẵn của hệ điều hành, để tích hợp qua Swift Package Manager hiện tại. Web gửi ảnh PNG/JPEG đã xác nhận tới backend. Có luồng dán văn bản và lựa chọn gửi qua backend từ điện thoại. [ML Kit Text Recognition](https://developers.google.com/ml-kit/vision/text-recognition/v2/android) · [Apple Vision](https://developer.apple.com/documentation/vision/vnrecognizetextrequest)

Backend dùng Gemini Interactions API với schema JSON, `store=false`, model cấu hình và ứng dụng tự lưu hội thoại theo owner. Chỉ dùng thao tác cố định cho nhận diện, phân tích, vùng chọn, gia sư và đề nháp. Khi chọn chế độ demo ở local/test, backend dùng ảnh và câu mẫu đã biết. Ảnh khác nhận thông báo rõ ràng. Provider thật yêu cầu khóa server và xác nhận gửi dữ liệu. [Gemini Interactions](https://aistudio.google.com/docs/interactions-overview) · [Structured outputs](https://aistudio.google.com/docs/structured-output)

Bản quét lưu văn bản NFC. Vùng chọn dùng chỉ số UTF-16 từ Java và Flutter. Kết quả gắn với revision. Khi sửa văn bản, lựa chọn và kết quả cũ mất hiệu lực. Job nhận diện hoặc phân tích dùng hàng đợi giới hạn và trả HTTP 202. Kết quả chỉ cập nhật khi mã công việc vẫn khớp. Nếu backend khởi động lại giữa công việc, lịch dọn dẹp sẽ đánh dấu lần chạy cũ bị gián đoạn.

Ảnh dùng trong lần nhận diện, được bỏ metadata khi gửi Gemini và không đưa vào kho Cloudinary. Bản quét không giữ lịch sử tự hết hạn sau một ngày. Lịch sử đã bật và hội thoại dùng mặc định 30 ngày, có thể chỉnh từ 1 đến 90 ngày trên server. Người dùng có thể xóa sớm. Nội dung đã lưu thành từ hoặc flashcard là dữ liệu học viên độc lập.

Hạn mức mặc định là 10 lượt nhận diện backend và 30 lượt AI mỗi ngày UTC. PostgreSQL thực hiện giữ chỗ nguyên tử. Usage ghi mã yêu cầu, model, status, token và thời gian. Đơn giá cấu hình nếu cần ước tính chi phí. Mỗi gửi hội thoại dùng mã yêu cầu do client tạo. Gửi lại mã với cùng nội dung giữ một dòng tin nhắn. Lần xử lý thử lại vẫn có thể tiêu thụ hạn mức. Lưu từ và thẻ trong một giao dịch, với biên nhận để gửi lại an toàn.

Đề nháp lấy thẻ từ bộ có quyền học, kiểm tra số câu, số lựa chọn và chỉ số đáp án. Học viên xem và kiểm tra đáp án của bản nháp. Phiên làm bài và ghi điểm dùng hợp đồng M5.
