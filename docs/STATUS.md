# Giai đoạn 3 — M4 triển khai và kiểm thử local

| Hạng mục | Kết quả |
| --- | --- |
| M4.1–M4.3 · OCR-01 | Camera/chọn ảnh hoặc nhập văn bản, cắt và xoay, sửa kết quả, dịch, gợi ý theo ngữ cảnh, chọn vùng UTF-16 và xác nhận lưu từ/bộ thẻ |
| M4.4 · AI-01 | Hội thoại theo trình độ và tình huống, đổi tên/xóa, gửi lại tin nhắn theo mã yêu cầu và lưu từ sau xác nhận. Có preview đề trắc nghiệm nháp theo bộ thẻ |
| M4.5 · Quyền và độ bền | Kiểm tra owner, hạn mức nguyên tử, đầu ra Gemini theo schema, timeout, chọn lại khi revision đổi. Lịch sử tùy chọn và có hạn lưu, ảnh gốc dùng cho lượt xử lý |

Flyway đã nâng schema `firebase_dev` lên V9. Các bộ thẻ từ OCR hoặc gia sư dùng kho từ, deck và SRS hiện có. Xem [API](api.md), [ERD](erd.md) và [ADR nhận diện và AI](adr/0004-ocr-and-ai.md).

| Kiểm tra | Kết quả |
| --- | --- |
| `./mvnw -B -ntp verify` | 19/19 bài đạt. Gồm OCR mẫu, Unicode NFC và UTF-16 có emoji, sửa revision, owner isolation, lưu lặp an toàn, quyền dùng bộ thẻ, hạn mức đồng thời, gửi lại hội thoại và mock Gemini với HTTP 429 và 503 |
| `flutter analyze --no-pub` và `flutter test --no-pub` | Cả app học viên và quản trị qua phân tích, cả 3 bài Flutter đạt |
| Chrome với Firebase Auth Emulator và schema `phase3_smoke` | Ảnh mẫu → nhận diện → dịch → lưu hai từ vào bộ mới → mở phiên SRS. Chat gia sư demo → lưu một từ. Sinh hai câu hỏi nháp từ bộ OCR |
| `flutter build web --no-pub` | Bản học viên build và chạy trên Web |
| `flutter build apk --debug --no-pub` | Android build thành công với ML Kit chữ Hàn |
| `flutter build ios --simulator --debug --no-pub` | iOS build thành công với Vision |
| Firebase Auth và Gemini thật qua API localhost | `OCR`, `ANALYZE_TEXT` và `TUTOR_CHAT` có trạng thái `OK` với `gemini-3.5-flash-lite`. Ảnh mẫu nhận đúng `학교에 갔어요.`, bản dịch “Đã đi đến trường.” kèm hai gợi ý từ. Gia sư giải thích `물 주세요` trong tình huống nhà hàng. Tài khoản và dữ liệu thử đã được dọn |

`.env` cục bộ dùng khóa riêng từ Google AI Studio Free tier với `AI_PROVIDER=gemini`, `GEMINI_MODEL=gemini-3.5-flash-lite` và `AI_TIMEOUT_SECONDS=45`. Backend đã nạp cấu hình bằng `./scripts/run-backend.sh`. Helium từng trả HTTP 503 và Flash-Lite 3.1 có lượt vượt thời gian chờ. Adapter ghi mã HTTP Gemini để chẩn đoán và báo bận khi nhận HTTP 429 hoặc 503. Kiểm thử Gemini thật dùng API backend. Phần mobile đã được kiểm tra ở bước build.

# Giai đoạn 2 — Kết quả triển khai

| Nghiệm thu | Phạm vi đã kiểm tra |
| --- | --- |
| M2.1–M2.2 · VOC-01 | Tìm Hàn/Việt, NFC, từ đồng âm, từ riêng, nhiều nghĩa, chủ đề, yêu thích và phân trang |
| M2.2–M2.3 · DECK-01 | Thư viện, catalog, bộ riêng, ảnh bìa, thẻ từ kho hoặc tự nhập, thứ tự và hai chiều học. Bộ trả phí chỉ trả thẻ xem thử. Bộ miễn phí có quyền sao chép tạo bản cá nhân |
| M2.4 · ADM-01 | Nhân viên soạn nội dung, gửi duyệt. ADMIN xuất bản và lưu trữ. Kiểm tra phân quyền và nhật ký chuyển trạng thái |
| M3.1–M3.2 · REV-01 | Phiên lưu trên server, tiếp tục và tổng kết, SRS bốn mức, hạn mức ngày, chống trùng đánh giá, thống kê và sổ lỗi |
| M3.3–M3.4 · PLAN-01 | Lịch theo múi giờ và thứ, giờ yên lặng, tắt nhắc, hộp thư, ghi một lần mỗi lượt nhắc. Adapter Firebase Cloud Messaging nhận FID |

Flyway đã áp dụng V4–V8 trên schema PostgreSQL `firebase_dev`. V4 tạo kho từ và bộ thẻ, V5 thêm 12 từ mẫu và bộ **Tiếng Hàn mỗi ngày**, V6 thêm phiên và tiến độ ôn, V7 thêm nhắc học, V8 bổ sung tùy chọn sao chép. Hợp đồng nằm ở [API](api.md) và [ADR ôn tập](adr/0003-srs-strategy.md).

## Xác minh

| Kiểm tra | Kết quả |
| --- | --- |
| `./mvnw -B -ntp verify` | 12/12 bài qua, gồm 7 bài kiểm thử API tích hợp trên PostgreSQL Testcontainers, 3 bài SRS và 2 bài lịch/múi giờ |
| `flutter analyze --no-pub` · `flutter test --no-pub` | Cả hai app qua phân tích và 3 bài kiểm thử Flutter |
| `flutter build web --no-pub` | Cả hai bản Web build thành công |
| Chrome học viên · Auth Emulator | Đăng ký, tạo từ và bộ, thêm thẻ theo nghĩa, lật, đánh giá Quên, tạm dừng, mở lại, kết thúc và đối chiếu thống kê/sổ lỗi. Lưu lịch nhắc. Sao chép bộ mẫu thành bộ chỉnh sửa được |
| Chrome quản trị · Auth Emulator | Tạo từ nháp, gửi duyệt, xuất bản, kiểm tra học viên thấy từ, lưu trữ và đọc sự kiện trong nhật ký. Dùng schema riêng `phase2_smoke` |
| `flutter build apk --debug` | APK build thành công. Sau khi đổi Firebase Auth, chạy `./gradlew :firebase_auth:clean` một lần để làm sạch đầu ra Kotlin cũ |
| `flutter build ios --simulator --debug` | Runner.app build thành công với các plugin dùng chung Firebase iOS SDK 13.3.0 |
| Localhost với cấu hình hiện tại | Backend `UP`. Chrome mở màn đăng nhập trên cổng 5173 và 5174, đều hiện kết nối backend và PostgreSQL |
| Web Push thật · Chrome | Firebase project `learn-korea-2e608` có chứng chỉ Web Push. Khóa VAPID công khai nằm trong `.env`. Ba lượt nhắc dùng tài khoản thử được backend ghi `SENT`. Thông báo “Đến giờ học tiếng Hàn” xuất hiện trong tab app đang mở, cả sau khi tải lại mà không bật lại. Đã dọn tài khoản và lịch thử |

Web Push được kiểm thử khi tab học viên đang mở. Bản Android và iOS đã được kiểm tra ở bước build. Flashcard mẫu dùng văn bản. Hai app và backend đang phục vụ các cổng mặc định để chủ dự án nghiệm thu.

# Giai đoạn 1 — Trạng thái nghiệm thu

| Công việc | Phạm vi đã triển khai |
| --- | --- |
| M0.1–M0.2 | Git cục bộ, Maven Wrapper, Spring Boot Modular Monolith và hai app Flutter |
| M0.3 | Docker Compose PostgreSQL, ba migration Flyway, health, Swagger local, Auth Emulator, luồng lưu ảnh local, cấu hình staging/prod và GitHub Actions |
| M0.4 | README, cấu hình mẫu, kiến trúc, ERD, API, roadmap và ADR |
| M1.1 | Xác minh Firebase ID token, đồng bộ hồ sơ, vai trò, trạng thái, cài đặt và schema thiết bị |
| M1.2 | Đăng ký, đăng nhập, đặt lại mật khẩu, xác minh email, onboarding, trang hồ sơ và ảnh đại diện. Hai giao diện Web hỗ trợ đăng nhập Google |
| M1.3 | Upload, đọc và xóa ảnh với hai adapter local/Cloudinary. Kiểm tra kích thước, loại file, quyền sở hữu và ảnh còn tham chiếu |
| M1.4 | Phiên admin, quản trị role/trạng thái, cấp ADMIN đầu tiên bằng UID đã xác minh và ghi audit |

## Kết quả local

| Kiểm tra | Kết quả |
| --- | --- |
| `docker compose up -d --wait postgres` | PostgreSQL 16 healthy. Flyway chạy V1–V3 với schema demo và schema riêng cho Firebase dev |
| `./mvnw -B -ntp verify` | 3/3 bài tích hợp PostgreSQL Testcontainers qua. Kiểm tra health, token sai, quyền sở hữu, upload/xóa, role và audit |
| `./scripts/check-phase1.py` | Qua kiểm tra Firebase Auth Emulator, sync hồ sơ lặp, cách ly tài khoản, từ chối quyền admin và ghi/đọc/xóa ảnh local |
| Flutter `analyze` và `test` | Hai app qua phân tích và 3 bài kiểm thử Flutter, gồm hồi quy hiển thị lỗi bị từ chối quyền. Package dùng chung qua phân tích |
| `flutter build web` | Cả hai app build thành công |
| Chrome learner | Qua đăng ký, thiết lập hồ sơ, tải/gỡ avatar, đăng xuất và đăng nhập lại |
| Chrome Admin | Qua từ chối tài khoản học viên, đăng nhập ADMIN đã xác minh, mở danh sách, thay đổi vai trò và đọc bản ghi audit |
| `flutter build apk --debug` | Build APK debug thành công. Pixel 9a Emulator mở app và báo backend/DB đã kết nối |
| `flutter build ios --simulator --debug` | Build Runner.app thành công. Kiểm tra kết nối lúc chạy còn vướng iOS Simulator |
| OpenAPI | Sinh tài liệu 11 đường dẫn nghiệp vụ. Test health trả `UP` |
| Git ignore | `.env` bị bỏ qua và `.env.example` đủ điều kiện đưa lên Git |
| Bootstrap | Tài khoản demo được xác minh qua email action của Auth Emulator, đồng bộ và cấp ADMIN bằng UID qua backend |

## Kết nối Firebase và Cloudinary thật

- `.env` cục bộ đã dùng Firebase project `learn-korea-2e608` và Cloudinary. Firebase Admin dùng tệp khóa riêng ngoài repo.
- Kiểm tra qua API bằng tài khoản tạm đã qua đăng nhập Firebase, xác minh ID token, đọc hồ sơ PostgreSQL và từ chối truy cập Admin API với tài khoản thường.
- Cloudinary đã tải lên, đọc lại và xóa ảnh thật qua backend. Adapter chuyển stream thành mảng byte có giới hạn để tương thích với Cloudinary HTTP 5 SDK.
- Chrome hiển thị nút Google trên hai trang Web. Trang học viên đã mở đúng màn hình chọn tài khoản Google. Người dùng có thể chọn tài khoản để hoàn tất kiểm tra phiên đăng nhập cá nhân.
- `flutter analyze --no-pub`, `flutter test --no-pub` và `./mvnw -B -ntp verify` đều qua sau các thay đổi. Có thể chạy lại `./scripts/check-phase1.py --live` bằng tài khoản thử Email/Password.

## Phạm vi thiết bị và CI

- Trên iOS 26.5, thiết bị đầu tiên quá thời gian khi khởi chạy app. Thiết bị thử lại chờ migration hệ thống CoreLocation nên chưa kiểm được kết nối từ iOS.
- CI đã cấu hình cho GitHub. Các lệnh tương ứng đã chạy local với JDK 25, backend đích biên dịch Java 21. Kết quả runner GitHub sẽ có khi repo được đẩy lên GitHub.
