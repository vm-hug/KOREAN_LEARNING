# 0003 — Thuật toán và giao dịch ôn lặp

Giai đoạn 2 dùng chiến lược `srs-1` lấy cảm hứng từ SM-2. Máy chủ tính `dueAt` bằng `Clock` và lưu thời điểm UTC. Hàng đợi chọn các thẻ đến hạn trước rồi bù bằng thẻ mới trong hạn mức của ngày theo múi giờ hồ sơ. Phiên giữ thứ tự đã chọn và có thể mở lại từ thiết bị khác.

| Trạng thái trước | Quên | Khó | Nhớ | Dễ |
| --- | --- | --- | --- | --- |
| NEW hoặc LEARNING | LEARNING sau 1 phút | LEARNING sau 10 phút | REVIEW sau 1 ngày | REVIEW sau 4 ngày |
| REVIEW | RELEARNING sau 1 phút, cộng một lần quên, giảm ease 0,20 | Chu kỳ × 1,2, giảm ease 0,15 | Chu kỳ × ease | Chu kỳ × ease × 1,3, tăng ease 0,15 |
| RELEARNING | RELEARNING sau 1 phút | RELEARNING sau 10 phút | REVIEW sau nửa chu kỳ cũ | REVIEW sau nửa chu kỳ cũ |

Ease ban đầu là 2,5, sàn là 1,3. Chiều dài chu kỳ ngày làm tròn đến số nguyên gần nhất, tối thiểu 1 ngày và tối đa 3.650 ngày theo cấu hình `app.review.maximum-interval-days`. Thẻ dùng chung được nhận diện theo từ, nghĩa và chiều học. Tiến độ được lưu theo người dùng và thẻ.

Theo mỗi người dùng, máy chủ khóa dòng cài đặt trong giao dịch ghi đánh giá. `eventId` duy nhất giúp gửi lại yêu cầu sau timeout. Cùng mã và cùng phiên/thẻ/đánh giá/phiên bản sẽ nhận lại kết quả đã lưu. Mã đã dùng cho dữ liệu khác hoặc `baseVersion` cũ trả HTTP 409. Client nạp lại phiên để đồng bộ. Kết quả, tiến độ và lịch sử được ghi trong một giao dịch.

Hạn mức dùng số thẻ NEW đã đánh giá trong ngày địa phương. Thời gian tính theo từng lượt và được chặn bằng thời gian máy chủ đo giữa các lượt trong phiên. Streak tính các ngày liên tiếp có lượt đánh giá và vẫn hiển thị chuỗi đến hôm qua trước khi học hôm nay.

Sổ lỗi lưu lịch sử của các lượt Quên. Sau hai lần Nhớ hoặc Dễ kể từ lần Quên gần nhất, thẻ được đánh dấu đã cải thiện. Người dùng có thể chủ động ôn lại thẻ lỗi trước giờ đến hạn.
