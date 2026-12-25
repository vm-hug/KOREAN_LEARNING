# Học Hàn

Ứng dụng học tiếng Hàn cho người Việt. Dự án dùng Flutter cho học viên và quản trị, Spring Boot và PostgreSQL cho backend. Giai đoạn 2 bổ sung kho từ, bộ thẻ, ôn lặp ngắt quãng, lịch nhắc và thống kê.

| Thư mục | Nội dung |
| --- | --- |
| `apps/learner-app` | Tài khoản, kho từ, bộ thẻ, ôn tập, tiến độ và lịch nhắc |
| `apps/admin-web` | Tài khoản, nhật ký và quản lý xuất bản từ vựng, bộ thẻ |
| `packages/platform_client` | Firebase Auth, Dio và giao diện dùng chung |
| `backend` | REST API, Spring Security, PostgreSQL, Flyway và Cloudinary |
| `docs` | Kiến trúc, ERD, API, roadmap và kết quả kiểm tra |

## Chạy local

Cần Docker đang chạy, Java 21, Flutter 3.44.3, Chrome, Node.js LTS nếu chạy Firebase Emulator và Python 3 nếu chạy smoke test. Chạy tại thư mục gốc.

```bash
test -f .env || cp .env.example .env
docker compose up -d --wait postgres
```

Mở các terminal riêng và chạy từng lệnh bên dưới tại thư mục gốc.

| Tiến trình | Lệnh | Địa chỉ mặc định |
| --- | --- | --- |
| Firebase Auth Emulator | `npx --yes firebase-tools@15.35.0 emulators:start --only auth --project demo-korean-learning` | http://localhost:4000/auth |
| Backend | `./scripts/run-backend.sh` | http://localhost:8080/actuator/health |
| App học viên | `./scripts/run-flutter.sh learner chrome` | http://localhost:5173 |
| Admin Web | `./scripts/run-flutter.sh admin chrome` | http://localhost:5174 |

Đăng ký một tài khoản học viên, mở liên kết xác minh trong log Firebase Emulator rồi bấm **Kiểm tra xác minh** trong hồ sơ. Các liên kết đặt lại mật khẩu cũng xuất hiện trong log emulator. Ảnh local nằm trong `.local/media`. PostgreSQL dùng volume của Docker Compose. `docker compose stop postgres` dừng DB và giữ dữ liệu.

Android emulator dùng `10.0.2.2` mặc định cho API và Firebase Emulator. Dùng `flutter devices` để lấy ID thiết bị rồi chạy `./scripts/run-flutter.sh learner <device-id>`. Khi dùng điện thoại Android thật, cấu hình API qua `ANDROID_API_BASE_URL` và đặt `SERVER_ADDRESS` theo địa chỉ LAN của máy chạy backend. Dùng Firebase thật cho thiết bị kết nối qua LAN. iOS dùng bundle ID `com.koreanlearning.learner` và target tối thiểu iOS 15. Android dùng cùng application ID và min SDK 24.

## Thử luồng học Giai đoạn 2

1. Đăng nhập tại [ứng dụng học viên](http://localhost:5173/). Mở **Bộ thẻ → Catalog → Tiếng Hàn mỗi ngày** rồi bấm **Học bộ này**. Bộ mẫu gồm thẻ chữ ở hai chiều Hàn–Việt và Việt–Hàn.
2. Lật một thẻ rồi chọn **Quên**. Mở **Tạm dừng → Tiếp tục phiên ôn** để kiểm tra phiên được lưu. Kết thúc phiên rồi mở **Tiến độ** và **Sổ tay lỗi sai**.
3. Để thử dữ liệu cá nhân, dùng **Kho từ → Thêm từ** và **Bộ thẻ → Tạo bộ thẻ**. Trong bộ, dùng **Thêm thẻ** để chọn nghĩa từ kho từ hoặc tự nhập hai mặt. Bấm vào một thẻ để mở nút đổi thứ tự.
4. Mở **Lịch nhắc học**, bật **Nhắc học theo lịch**, rồi thêm giờ và ngày. Khi đến giờ, bấm **Làm mới** để xem hộp thư. Scheduler chạy mỗi 30 giây. Múi giờ lấy từ **Hồ sơ và mục tiêu**.
5. Đăng nhập tài khoản staff ở [Admin Web](http://localhost:5174/). Tạo từ hoặc bộ thẻ nháp và thêm thẻ. CONTENT_MANAGER có thể gửi duyệt. ADMIN có thể xuất bản, sau đó học viên thấy nội dung trong kho từ hoặc Catalog. Bộ trả phí chỉ mở các thẻ đánh dấu **Cho xem thử**, tối đa 3 thẻ. Có thể thử **Sao chép bộ** trên bộ mẫu miễn phí. Admin có thể xuất bản qua liên kết và sao chép địa chỉ dành cho học viên. Nếu triển khai Web ngoài localhost, đặt `LEARNER_WEB_ORIGIN` theo địa chỉ Web học viên.

Chạy kiểm thử backend từ `backend/` với `./mvnw -B -ntp verify`. Docker cần hoạt động để Testcontainers tạo PostgreSQL riêng. Trong mỗi app Flutter chạy `flutter analyze --no-pub` và `flutter test --no-pub` sau `flutter pub get`. Xem [trạng thái kiểm thử](docs/STATUS.md) và [API](docs/api.md).

## Thử Giai đoạn 3 trên máy

Giai đoạn này thêm quét ảnh và dịch chữ Hàn, bôi đen và lưu từ theo ngữ cảnh, gia sư, cùng đề trắc nghiệm nháp.

1. Đăng nhập [app học viên](http://localhost:5173/) và mở **Trợ lý → Quét và dịch**. Bấm **Dùng ảnh mẫu → Nhận diện ảnh → Dịch và phân tích**. Bạn cũng có thể dán câu `학교에 갔어요.` hoặc `물 주세요.` trong chế độ demo.
2. Chọn **학교** và **갔어요**, bấm **Lưu 2 từ đã chọn** rồi tạo bộ thẻ mới. Mở bộ để lật thẻ hoặc bắt đầu phiên ôn SRS. Thử sửa văn bản, phân tích lại và bôi đen cụm **학교에** để phân tích từ theo ngữ cảnh.
3. Chọn **Trợ lý → Gia sư AI → Hội thoại mới**. Dùng tình huống nhà hàng, hỏi cách xin nước, rồi xác nhận lưu một từ được gợi ý. Vào **Trợ lý → Tạo đề nháp** để chọn bộ vừa tạo và sinh hai câu trắc nghiệm có lời giải.
4. Trên điện thoại, nút **Nhận diện trên thiết bị** dùng ML Kit cho Android và Vision cho iOS. Có thể chụp hoặc chọn ảnh, cắt, xoay và sửa văn bản trước khi dịch. Chọn **Nhận diện qua máy chủ** khi cần dùng OCR trên backend.

Giao diện hiển thị nhãn **Chế độ demo** khi `AI_PROVIDER=demo`. Bản demo Web nhận ảnh mẫu và hai câu mẫu ở trên. Lịch sử quét được bật theo từng bản. Xóa bản quét hoặc hội thoại sẽ xóa dữ liệu tương ứng. Từ và bộ thẻ đã xác nhận lưu nằm trong thư viện học viên. [API Giai đoạn 3](docs/api.md)

### Bật Gemini thật

1. Đăng nhập Google AI Studio, mở **API Keys → Create API key**, đặt tên khóa rồi chọn dự án. Sao chép khóa vào dòng `GEMINI_API_KEY` trong `.env` cục bộ. [Trang API Keys](https://aistudio.google.com/api-keys) · [Hướng dẫn khóa Gemini API](https://aistudio.google.com/docs/api-key)
2. Đặt `AI_PROVIDER=gemini` và chọn `GEMINI_MODEL` được dự án hỗ trợ. Cấu hình local đã được thử với `GEMINI_MODEL=gemini-3.5-flash-lite` trên Free tier và `AI_TIMEOUT_SECONDS=45`. Dừng tiến trình backend hiện tại rồi chạy `./scripts/run-backend.sh` tại thư mục gốc dự án. [Giá và gói của Gemini 3.5 Flash-Lite](https://aistudio.google.com/docs/pricing#gemini-3.5-flash-lite)
3. Tải lại Web học viên và mở **Trợ lý → Quét và dịch → Chọn ảnh**. Chọn [ảnh mẫu PNG](backend/src/main/resources/phase3/ocr-sample.png), bấm **Nhận diện ảnh → Đồng ý và gửi**. Sau khi nhận diện được `학교에 갔어요.`, chọn **Dịch và phân tích → Đồng ý và gửi** để kiểm tra bản dịch tiếng Việt.
4. Mở **Trợ lý → Gia sư AI → Hội thoại mới**, chọn **Nhà hàng** và gửi câu hỏi `물 주세요. Câu này nghĩa là gì?`. Bấm **Đồng ý và gửi** để kiểm tra phần giải thích.

## Thử Giai đoạn 4 trên máy

Tại [Web học viên](http://localhost:5173/), đăng nhập và mở **Trang học → Luyện kỹ năng**. Backend áp dụng Flyway V10–V12 khi khởi động với `./scripts/run-backend.sh`.

1. **Luyện viết Hangul**. Chọn mẫu `학교` hoặc chọn một bộ thẻ. Tô từng chữ, thử **Hoàn tác nét** và **Xóa nét**, sau đó bấm **Lưu luyện viết**. Chọn cỡ ô và số ô tự viết, bấm **Xuất PDF** rồi mở file để kiểm tra chữ Hàn và các ô luyện.
2. **Sắp xếp câu**. Mở câu “Tôi ăn táo.”, chạm từng thẻ để ghép. Nhấn giữ rồi kéo một thẻ đã chọn để đổi chỗ. Thử nộp sai, sau đó thử thứ tự `저는 사과를 먹어요` hoặc `사과를 저는 먹어요`. Cả hai thứ tự đã khai báo đều được chấp nhận.
3. **Ngữ pháp**. Lọc **Sơ cấp**, mở bài **Trợ từ chỉ đích đến 에**. Mở một từ liên quan trong kho từ. Làm bài tập với `학교에 가요` rồi **Đánh dấu hoàn thành**. Mở lại bài để kiểm tra tiến độ.
4. **Kiểm tra tuần**. Ôn từ hai từ khác nhau trong tuần hiện tại. Từ 2 đến 9 từ, ứng dụng tạo bài ngắn. Từ 10 từ, đề có tối đa 20 câu, ưu tiên từ hay quên. Mỗi học viên có một đề theo tuần và múi giờ hồ sơ. Nộp bài, xem điểm và mở **Sổ tay lỗi sai → Lỗi luyện kỹ năng và kiểm tra tuần**.
5. **Nghe và chép chính tả**. Mở bài lời chào hoặc lời cảm ơn, thử nghe lại ở tốc độ 0,75×, nhập câu rồi nộp. Hai bản thu của HappyMidnight được chuyển từ Ogg Vorbis sang WAV. [Nguồn và giấy phép audio](backend/src/main/resources/phase4/README.md)
6. **Thêm bài nghe**. Trong [Admin Web](http://localhost:5174/), mở **Kỹ năng → Bài tập**, tạo bài **Nghe chép** hoặc đưa bài mẫu về bản nháp. Tải bản ghi WAV PCM 16 bit có quyền sử dụng, rồi gửi duyệt và xuất bản bằng tài khoản ADMIN. Trong app học viên, thử nghe lại ở tốc độ 0,75×, nhập câu, nộp và đối chiếu phần khác biệt. Khi audio không khả dụng app báo lỗi và chặn nộp qua giao diện.
7. **Luồng duyệt nội dung**. Nhân viên tạo bài ngữ pháp nháp và bài tập liên kết. Xuất bản bài tập rồi xuất bản bài học bằng tài khoản ADMIN. Bản nháp chỉ xuất hiện với người soạn hoặc Admin. Sau khi xuất bản, học viên thấy bài theo đúng trình độ. Kiểm tra chuyển trạng thái trong **Nhật ký**.

Có thể bật `SKILLS_GOOGLE_TTS_ENABLED=true` trên backend đã cấu hình Cloud Text-to-Speech và Application Default Credentials. Nhân viên dùng nút **Tạo giọng Hàn** trên bài nghe nháp để tạo WAV từ đáp án mẫu. Công tắc mặc định tắt. [Cloud Text-to-Speech](https://cloud.google.com/text-to-speech/docs/reference/rest/v1/text/synthesize)

## Giai đoạn 5 trên localhost

Giai đoạn 5 bán từng bộ thẻ theo VND. Mua một lần mở toàn bộ thẻ và các luồng học của bộ đó. Flyway V13–V14 tạo dữ liệu mua hàng và ba sản phẩm mẫu **TOPIK I Cốt lõi** (49.000 ₫), **Tiếng Hàn Giao tiếp Công sở** (79.000 ₫) và **Từ vựng Du lịch Hàn Quốc** (59.000 ₫). Admin có thể cập nhật giá và mở hoặc đóng bán.

### Thanh toán mô phỏng

1. Đặt `PAYMENT_PROVIDER=FAKE_DEMO` hoặc dùng mặc định của profile local. Khởi động lại backend bằng `./scripts/run-backend.sh`.
2. Tại [Web học viên](http://localhost:5173/), mở **Bộ thẻ → Catalog**, chọn một bộ Premium. Trước khi mua, chỉ thẻ xem thử có thể mở. Bấm **Mua bộ thẻ → Tạo đơn mua**. Đơn chờ thanh toán vẫn giữ quyền xem thử.
3. Bấm **Mô phỏng thanh toán**. Khi đơn báo **Đã thanh toán**, mở bộ và kiểm tra đủ thẻ cùng nút **Học bộ này**. Thử luyện viết hoặc tạo đề nháp từ bộ đã mua. Dùng tài khoản khác để đối chiếu quyền xem thử.
4. Trong **Trang học → Lịch sử mua**, kiểm tra đơn và tab **Quyền học**. Bấm **Khôi phục giao dịch** và kiểm tra quyền vẫn xuất hiện một lần.
5. Tại [Admin Web](http://localhost:5174/), vào **Thương mại → Đơn hàng**, mở đơn và chọn **Hoàn tiền mô phỏng**. Tải lại bộ trên Web học viên để kiểm tra quyền đã thu hồi. Mục **Doanh thu** nhóm theo cổng và tiền tệ, có tổng đã thu, khoản hoàn, doanh thu ròng và số đơn chờ.
6. Tại **Thương mại → Sản phẩm**, chọn **Sửa sản phẩm** để đổi giá của một bộ mẫu. Giá của đơn đã tạo giữ nguyên theo snapshot khi đặt đơn.

### VNPay Sandbox

Điền vào `.env` cục bộ. Lấy TmnCode và Hash Secret từ tài khoản VNPay Sandbox. Khởi động lại backend sau khi thay đổi cấu hình. [Tài liệu thanh toán VNPay](https://sandbox.vnpayment.vn/apis/docs/thanh-toan-pay/pay.html)

```dotenv
PAYMENT_PROVIDER=VNPAY_SANDBOX
VNPAY_TMN_CODE=
VNPAY_HASH_SECRET=
VNPAY_PAY_URL=https://sandbox.vnpayment.vn/paymentv2/vpcpay.html
VNPAY_QUERY_URL=https://sandbox.vnpayment.vn/merchant_webapi/api/transaction
VNPAY_RETURN_URL=http://localhost:8080/api/v1/payments/vnpay/return
VNPAY_IPN_URL=
VNPAY_SERVER_IP=127.0.0.1
LEARNER_WEB_ORIGIN=http://localhost:5173
```

- **TmnCode và Hash Secret** lấy từ cấu hình Sandbox do VNPay cấp. Hash Secret chỉ dùng ở backend.
- **Pay URL và Query URL** dùng các URL HTTPS Sandbox trên. Backend ký URL và kiểm tra chữ ký của phản hồi QueryDr.
- **Return URL** trỏ đến endpoint backend. Với checkout trên cùng máy, dùng URL localhost nếu cấu hình Sandbox chấp nhận. Trình duyệt quay về endpoint này, backend kiểm tra chữ ký, mã đơn, số tiền và mã giao dịch, sau đó đối chiếu QueryDr trước khi mở quyền. Nếu QueryDr chưa có kết quả, đơn tiếp tục chờ và app cho cập nhật trạng thái. [Tài liệu QueryDr](https://sandbox.vnpayment.vn/apis/docs/truy-van-hoan-tien/querydr%26refund.html)
- **IPN URL** để trống khi test local. Khi backend có địa chỉ HTTPS công khai, dùng `https://<backend>/api/v1/webhooks/payments/vnpay` trong cấu hình và đăng ký địa chỉ đó với VNPay Sandbox. IPN được cấu hình ở phía VNPay. [Tài liệu IPN](https://sandbox.vnpayment.vn/apis/docs/thanh-toan-pay/pay.html)
- **Địa chỉ Web học viên** dùng `LEARNER_WEB_ORIGIN` để đưa người dùng từ endpoint Return về trang đơn hàng. **Server IP** là địa chỉ khai báo cho QueryDr.
- **Webhook mô phỏng** dùng `PAYMENT_WEBHOOK_SECRET` từ 32 byte trở lên nếu muốn ký sự kiện test riêng. Khi để trống, backend dùng khóa ngẫu nhiên trong phiên. Biến này phục vụ Fake Sandbox, tách với `VNPAY_HASH_SECRET`.

Trên Web học viên, tạo đơn rồi bấm **Mở VNPay Sandbox**. Dùng thông tin kiểm thử được VNPay Sandbox cung cấp. Sau khi quay lại, kiểm tra trạng thái trên trang đơn. Trong Admin Web, **Đối soát VNPay Sandbox** cập nhật trạng thái từ QueryDr. Thu hồi quyền khi đối soát trả về giao dịch hoàn toàn phần đã xác nhận.

## Thử Giai đoạn 6 trên máy

Giai đoạn 6 bắt đầu với M7.1. Sau khi backend chạy Flyway V15–V16, dùng hai web ở cổng local hiện tại.

1. Trong [web học viên](http://localhost:5173/), mở **Trang học → Luyện kỹ năng → Truyện tiếng Hàn**. Chọn **Một ngày mưa ở thư viện**, chạm từng câu để hiện bản dịch và chạm từ gợi ý để tra hoặc lưu vào bộ thẻ cá nhân. Đánh dấu đã đọc, rời trang rồi mở lại để kiểm tra tiến độ.
2. Bấm **Làm câu đọc hiểu**, chọn đáp án rồi nộp để xem điểm và giải thích. Nếu truyện đã được gắn WAV, dùng **Nghe truyện**.
3. Mở **Luyện TOPIK**, chọn đề TOPIK I hoặc II. Mỗi lựa chọn được lưu khi bấm. Quay lại đề còn giờ để tiếp tục, hoặc để hết giờ để máy chủ chấm các câu đã lưu. Xem kết quả theo kỹ năng, danh sách lượt làm và mục từ vựng theo cấp đề.
4. Trong [web quản trị](http://localhost:5174/), mở **Truyện và TOPIK**. Tạo bản nháp, điền nguồn nội dung và câu hỏi. Có thể tải WAV PCM 16 bit tối đa 8 MB cho bản nháp truyện. Gửi duyệt rồi dùng tài khoản admin để xuất bản. Kiểm tra học viên thấy nội dung sau xuất bản và mất truy cập khi lưu trữ.

Các đề ngắn là nội dung luyện tập tự biên soạn. Điểm báo cáo được dùng để chọn phần ôn tiếp theo.

## Thử Giai đoạn 7 trên máy

1. Trên web học viên, mở một bộ cá nhân, bộ miễn phí có quyền sao chép, hoặc bộ Premium đã mua. Bấm **Tải để ôn offline → Tải gói** khi có mạng. Mỗi gói có tối đa 30 thẻ đến hạn hoặc thẻ mới. Gói cá nhân và miễn phí có hạn 7 ngày. Gói Premium có hạn tối đa 24 giờ và được kiểm tra lại khi kết nối.
2. Ngắt mạng, mở **Ôn offline**, chọn gói, lật thẻ và đánh giá. Lượt ôn được lưu trong SQLite. Khi có mạng trở lại, bấm **Đồng bộ ngay** hoặc để màn hình kiểm tra định kỳ. Nếu tiến độ đã đổi ở thiết bị khác, mục chờ gửi hiển thị lý do để bạn quyết định bỏ lượt xung đột.
3. Mở **Trang học → Nhập từ CSV hoặc Excel**, chọn tệp CSV UTF-8 hoặc XLSX có cột tiếng Hàn và nghĩa Việt. Chọn trang tính, ghép cột, bấm **Kiểm tra dữ liệu** rồi nhập các dòng hợp lệ vào kho từ, bộ cá nhân hiện có hoặc bộ mới.
4. Mở bộ cá nhân hoặc bộ miễn phí cho phép sao chép và chọn **Xuất PDF từ vựng**. PDF có hai mặt thẻ tiếng Hàn và tiếng Việt theo chiều học. Tệp xuất hỗ trợ 1 đến 200 thẻ.

Mỗi tệp nhập hỗ trợ tối đa 1,5 MB, 200 dòng và 24 cột. Công thức Excel cần được chuyển thành giá trị trước khi dùng cho cột từ hoặc nghĩa. Đăng xuất sẽ xóa gói và lượt ôn cục bộ của thiết bị.

## Điền cấu hình thật vào .env

`.env.example` chứa danh sách biến để chia sẻ qua Git. `.env` là bản cục bộ. Mỗi giá trị nằm trên một dòng dạng `KEY=value`, không bọc dấu nháy. Các script chỉ truyền cấu hình Firebase **client** và URL API sang Flutter.

### Firebase

1. Tạo Firebase project dev và bật Authentication → Sign-in method → **Email/Password**. Kiểm tra **Authorized domains** và thêm `localhost` nếu luồng Web cần dùng liên kết trên máy. [Firebase Flutter Auth](https://firebase.google.com/docs/auth/flutter/start)
2. Trong **Project settings → General → Your apps**, đăng ký hai Web apps dành cho learner và admin. Nếu chạy Android hoặc iOS, đăng ký thêm từng app với ID `com.koreanlearning.learner`. Điền `FIREBASE_PROJECT_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_AUTH_DOMAIN` và cặp `*_API_KEY` / `*_APP_ID` của từng app cần chạy. [Cấu hình Firebase cho Flutter](https://firebase.google.com/docs/flutter/setup)
3. Cấu hình Firebase Admin SDK bằng Application Default Credentials. Nếu dùng service account JSON cho máy dev, lưu file riêng ngoài repo và điền đường dẫn vào `GOOGLE_APPLICATION_CREDENTIALS`. Để trống `FIREBASE_AUTH_EMULATOR_HOST` và `ANDROID_FIREBASE_AUTH_EMULATOR_HOST` khi kết nối Firebase thật. [Cấu hình Firebase Admin SDK](https://firebase.google.com/docs/admin/setup)
4. Bật **Google** trong **Authentication → Sign-in method** và kiểm tra `localhost` trong **Authentication → Settings → Authorized domains**. Nút **Đăng nhập bằng Google** dùng Firebase popup trên Web học viên và Admin Web. [Đăng nhập liên kết với Firebase](https://firebase.google.com/docs/auth/flutter/federated-auth)

### Thông báo đẩy

Hộp thư nhắc học hoạt động với Auth Emulator và Firebase thật. Để bật thông báo đẩy trên Web, bật Firebase Cloud Messaging API, mở **Project settings → Cloud Messaging → Web Push certificates** và dùng khóa công khai trong `FIREBASE_WEB_PUSH_VAPID_KEY` của `.env`. Khởi động lại app học viên bằng script, mở **Lịch nhắc học → Thông báo trên thiết bị → Bật** rồi đồng ý cấp quyền. Khi đang mở app học viên, thông báo đến hạn hiện ngay trên giao diện. Script sinh cấu hình công khai cho service worker ngay trong thư mục Web của học viên. Git bỏ qua tệp phát sinh này. Khi triển khai, cung cấp cùng cấu hình công khai cho worker. [FCM Web](https://firebase.google.com/docs/cloud-messaging/web/get-started)

Trên Android cần app Firebase và thiết bị có Google Play services. Trên iOS bật **Push Notifications** cho Runner trong Xcode và tải khóa APNs vào Firebase Console. Sau khi ký app, kiểm tra thông báo trên thiết bị thật. Mỗi lượt nhắc ghi một lần vào hộp thư. Máy chủ gửi qua Firebase Admin SDK khi thiết bị đã đăng ký và người dùng bật lịch. [FCM Flutter](https://firebase.google.com/docs/cloud-messaging/flutter/get-started)

### Cloudinary

Trong Cloudinary Console, lấy **Cloud name**, **API Key** và **API Secret** của môi trường dev. Điền `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET`, đặt `MEDIA_PROVIDER=cloudinary` rồi khởi động lại backend. Ảnh được tải lên với quyền `authenticated`. Backend kiểm tra chủ sở hữu trước khi đọc hoặc xóa ảnh. [Cloudinary Java SDK](https://cloudinary.com/documentation/java_image_and_video_upload)

Dùng các giá trị PostgreSQL mặc định nếu chạy Docker Compose local. Script chọn schema `public` cho Auth Emulator và `firebase_dev` cho Firebase thật, để tách tài khoản và quyền giữa hai môi trường. Giữ `APP_DATABASE_SCHEMA` trống để dùng cách tách mặc định. Nếu đổi DB, đồng bộ `POSTGRES_*` với `SPRING_DATASOURCE_*`. Khi đổi cổng Web, cập nhật `APP_CORS_ALLOWED_ORIGINS`.

### Cấp ADMIN đầu tiên

1. Đăng ký bằng app học viên, hoàn tất xác minh email và đăng nhập để đồng bộ hồ sơ.
2. Lấy **UID** của chính tài khoản đó từ Firebase Console → Authentication → Users hoặc giao diện Auth Emulator.
3. Điền `ADMIN_BOOTSTRAP_UID` và khởi động lại backend một lần. Backend xác minh UID trực tiếp với Firebase, kiểm tra email và hồ sơ, rồi cấp quyền nếu hệ thống chưa có ADMIN hoạt động. Xóa giá trị `ADMIN_BOOTSTRAP_UID` sau khi thành công.
4. Vào Admin Web bằng tài khoản trên. Từ **Tài khoản** có thể chỉnh role/trạng thái của người dùng khác. Mục **Nhật ký** hiển thị lịch sử cập nhật.

### Kiểm tra kết nối

```bash
# PostgreSQL + Firebase Auth Emulator + lưu trữ ảnh local
./scripts/check-phase1.py

# Sau khi điền key thật và chạy lại backend
./scripts/check-phase1.py --live

# Dùng tài khoản đã cấp ADMIN để kiểm tra thêm quyền quản trị
./scripts/check-phase1.py --live --admin
```

Lệnh local tạo hai tài khoản demo để kiểm tra cách ly quyền. Lệnh live hỏi email và mật khẩu của tài khoản thử đã tạo trong Firebase, kiểm tra đăng nhập và đồng bộ PostgreSQL, rồi tải lên, đọc lại và xóa một ảnh PNG thử trong Cloudinary. Mật khẩu nhập tại terminal. Dùng tài khoản thử của project dev.

Để thử Google, mở trang học viên, bấm **Đăng nhập bằng Google**, chọn tài khoản và kiểm tra màn hình thiết lập hoặc hồ sơ học viên. Chọn một ảnh PNG/JPEG trong hồ sơ, tải lại trang để kiểm tra đọc ảnh rồi chọn **Gỡ và xóa ảnh**. Admin Web dùng cùng phương thức Google và kiểm tra vai trò quản trị viên ở backend.

Swagger local có tại http://localhost:8080/swagger-ui/index.html. Xem [API](docs/api.md), [kiến trúc](docs/architecture.md) và [trạng thái nghiệm thu](docs/STATUS.md).
# KOREAN_LEARNING
