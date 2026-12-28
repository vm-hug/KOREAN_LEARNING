# Phạm vi nghiệm thu

## Chuyển về app iOS/Android sau thanh toán VNPay và hoàn thiện VNPay Sandbox trên nhánh `develop`

Backend đã bổ sung Flyway V22 (`vnpay_mobile_return`) lưu `return_channel` (`WEB` hoặc `MOBILE`) cho mỗi đơn VNPay Sandbox. Đơn từ Web (`WEB`) tiếp tục trả `HTTP 303` về `LEARNER_WEB_ORIGIN/#/purchases/{id}`; đơn từ mobile (`MOBILE`) trả trang HTML không phụ thuộc ngoài, hiển thị trạng thái thanh toán và tự động chuyển về deep link `hochan://app/purchases/{id}` (kèm `intent://app/purchases/{id}#Intent;scheme=hochan;package=com.koreanlearning.learner;end` cho Chrome Android và nút **Quay lại ứng dụng Học Hàn**). App học viên đã bật deep linking và đăng ký scheme `hochan` trên iOS (`Info.plist`) và Android (`AndroidManifest.xml`), truyền `returnChannel` khi tạo đơn, kiểm tra `GET /api/v1/orders/{id}` trước khi gọi QueryDr khi quay lại ứng dụng, giữ nguyên đích `/purchases/:id` qua `/session`, và thêm nút **Thử mua lại** cho đơn hủy/lỗi/hết hạn. Backend đồng thời hỗ trợ cả hai host Sandbox (`sandbox.vnpayment.vn`, `sandbox.vnpaytest.vn`), chuẩn hóa IPv6 loopback về `127.0.0.1`, cập nhật `CANCELED`/`FAILED` từ return URL có chữ ký, tự động hết hạn (`EXPIRED`) đơn `PENDING` quá 16 phút, và fallback xác nhận đơn bằng callback `vnpayReturn` có chữ ký HMAC-SHA512 khi QueryDr Sandbox trả lỗi tạm thời (`99`).

`./mvnw -B -ntp verify` đạt 39/39 bài (gồm Flyway V22 và `VnPaySandboxApiTest` 3/3 có ca `returnChannel=MOBILE`). `flutter analyze --no-pub` và `flutter test --no-pub --reporter expanded` đạt ở Learner (19 bài) và Admin (12 bài). `flutter build ios --simulator --debug --no-pub` và `flutter build apk --debug --no-pub` đều build thành công. Backend local đã áp dụng Flyway V22 trên `firebase_dev` và chạy với `PAYMENT_PROVIDER=VNPAY_SANDBOX` (`/actuator/health` trả `UP`). Trên iOS Simulator đã cài bản mới với cấu hình `.env` và kiểm tra mở deep link `hochan://app/purchases/...`. Lưu ý khi test Android Emulator với backend `localhost:8080`, chạy `adb reverse tcp:8080 tcp:8080` để Chrome trong Emulator gọi được `VNPAY_RETURN_URL` và chuyển ngược về app.

## Khoảng cách form Truyện, TOPIK, Sản phẩm và Nhật ký quản trị

Ba form có khoảng cách dọc giữa các trường. Phần soạn truyện và TOPIK dùng đường phân cách giữa đoạn đọc và câu hỏi, và các nút thêm hoặc bỏ tự xuống dòng khi thiếu chiều ngang. Mục Nhật ký quản trị được ghim ở cuối thanh bên. Màn hình hẹp mở cùng menu từ nút trên thanh đầu trang. Các sự kiện thương mại thiếu trạng thái đã đọc được, có nhãn hành động và loại đối tượng tương ứng.

`flutter analyze --no-pub` và `flutter test --no-pub --reporter expanded` đạt ở Admin (12 bài). Kiểm thử xác nhận lối vào Nhật ký khi thanh bên thấp và khi mở menu màn hình hẹp, hiển thị được bản ghi thiếu trạng thái và có khoảng cách giữa các trường của ba form. API local trả bản ghi tạo sản phẩm và từ chối truy cập từ tài khoản học viên. Web Admin tại cổng 5174 đã phục vụ giao diện mới.

## Giao diện Trang học

Trang học đưa phiên ôn lên đầu, tách số thẻ đến hạn và thẻ mới, đặt mục tiêu hôm nay cạnh chuỗi ngày học trên màn hình phù hợp. Thẻ mục tiêu mở Tiến độ. Quét và dịch chữ Hàn cùng Gia sư AI được đặt ở hàng đầu của Công cụ học tập. Các lối mở tiếp tục dùng nguồn điều hướng để quay về Trang học. Dữ liệu vẫn lấy từ `GET /me/stats` và `GET /review/queue`.

`flutter analyze --no-pub` và `flutter test --no-pub --reporter expanded` đạt ở Learner (16 bài). Đã nạp lại web học viên local và iPhone 17 Pro Simulator. Trên Simulator đã kiểm tra chế độ sáng/tối, mở Tiến độ từ mục tiêu, mở Quét ảnh và dùng mũi tên quay về Trang học. Đã trả lại chế độ sáng sau kiểm tra.

## Điều hướng Công cụ học tập và màn Tiến độ

Các lối mở trong Công cụ học tập ghi nguồn mở trong URL để mũi tên quay lại trả đúng về Trang học trên iPhone và sau khi tải lại trên web. Màn Tiến độ thêm mục tiêu ôn theo vòng tròn, bốn chỉ số và biểu đồ lượt ôn theo ngày có thể chọn từng cột. Bộ lọc Ngày, Tuần và Tháng tiếp tục dùng `GET /me/stats` theo múi giờ hồ sơ.

`flutter analyze --no-pub` và `flutter test --no-pub --reporter expanded` đạt ở Learner (14 bài). Đã nạp lại web học viên local tại cổng 5173. `./scripts/run-flutter.sh learner 15CF3077-52CF-4748-A149-FED57CF0986C --no-pub` build và mở trên iPhone 17 Pro Simulator. Đã thử quay lại từ Thư viện bộ thẻ và Nhập từ CSV hoặc Excel, xem Tiến độ sáng/tối, đổi kỳ Tháng và chọn một ngày trên biểu đồ. Đã trả lại chế độ sáng và kỳ Tuần sau kiểm tra.

## Sửa lỗi lưu bộ thẻ và thêm thẻ

Form tạo, sửa bộ thẻ và form thêm thẻ đợi hộp thoại đóng hẳn trước khi giải phóng bộ điều khiển nhập liệu. Chi tiết bộ thẻ cập nhật trạng thái đồng bộ khi tải lại danh sách sau khi lưu thẻ hoặc đổi trạng thái bộ. Chrome đã tái hiện màn hình đỏ khi tạo bộ trả phí, rồi xác nhận bản sửa mở đúng chi tiết và hiện thẻ tự nhập ngay sau khi lưu. Qua API local đã xác nhận một bộ kiểm thử xuất bản thành công, học viên thấy 1/3 thẻ xem thử và ưu đãi 39.000 đồng. Đã dọn các bộ kiểm thử tạm.

`flutter analyze --no-pub` và `flutter test --no-pub --reporter expanded` đạt ở Admin (9 bài) và Learner (13 bài). Bản Admin local đã được nạp lại và mở bộ nháp Hanyu Sơ cấp 1 của chủ dự án để tiếp tục nhập thẻ.

## Mục soạn bài Nghe và chép chính tả, Sắp xếp câu

Menu Kỹ năng trên Admin có hai mục riêng `/skills/listening` và `/skills/sentence`. Mỗi mục lọc danh sách và mở form theo đúng loại bài. Bài nghe lưu nháp rồi thêm WAV trước khi xuất bản. Bài xếp câu có ô nhập thẻ và thứ tự chấp nhận. Danh sách áp dụng ngay phản hồi sau khi lưu, tải audio hoặc xuất bản qua API sẵn có.

Đã chạy `flutter analyze --no-pub` và `flutter test --no-pub` trong Admin, đạt 8 bài. Đã mở hai mục từ thanh bên và kiểm tra form tạo trên Chrome tại cổng 5174. Kiểm tra qua API local bằng tài khoản Admin và học viên xác nhận bài nháp chưa hiện, bài nghe thiếu WAV bị từ chối xuất bản, sau khi xuất bản cả hai bài xuất hiện trong đúng danh sách học viên và tải được WAV. Hai bài kiểm thử tạm đã được dọn theo ID.

## Cập nhật ngay danh sách Ngữ pháp và Bài tập

Admin dùng bản ghi backend trả về sau khi tạo, sửa, đổi trạng thái hoặc cập nhật audio để cập nhật ngay mục tương ứng. Danh sách đã tải vẫn hiện khi đồng bộ, và Admin tự lấy bản mới khi API trả lỗi phiên bản `SKILL_CHANGED`. Trang ngữ pháp học viên áp dụng phản hồi hoàn thành trực tiếp và tải lại danh sách an toàn khi quay về.

Đã xác nhận qua API local rằng hai bài Hanyu do chủ dự án nhập đều đã xuất bản và học viên đọc được bài tập liên kết. Đã kiểm thử riêng luồng tạo nháp, yêu cầu có bài tập đã xuất bản, đổi phiên bản sau khi xuất bản bài tập, xuất bản bài mẹ và đọc bên học viên. Dữ liệu kiểm thử tạm đã được dọn theo ID. `flutter analyze --no-pub` và `flutter test --no-pub` đạt ở Admin (6 bài) và Learner (13 bài). Đã nạp bản mới vào hai web local và iPhone Simulator.

## Menu Kỹ năng trên Admin

Menu Kỹ năng có hai mục con Ngữ pháp và Bài tập với đường dẫn riêng. Đường dẫn `/skills` mở Ngữ pháp. Các form tạo và sửa ở hai mục dùng khoảng cách 18 px giữa các trường. Hai trường thiết lập nằm cạnh nhau trên màn hình rộng và xếp dọc trên màn hình hẹp. Chú thích định dạng nằm dưới các trường ví dụ và đáp án. Danh sách làm mới sau khi lưu qua API sẵn có.

Đã chạy `flutter analyze --no-pub` và `flutter test --no-pub` cho Admin, đạt 5 bài. Kiểm thử bao gồm tạo, sửa có phiên bản và chuyển loại sang bài tập ngữ pháp ở kích thước hẹp. Đã mở cả hai mục và hai form tạo trên Chrome tại cổng 5174 bằng dữ liệu local.

## Quay lại từ các công cụ học tập

Các màn hình công cụ có mũi tên quay lại trên thanh đầu trang. Mục Kho từ và Bộ thẻ hiển thị mũi tên khi mở từ Công cụ học tập. Mũi tên trong danh sách kỹ năng trả về menu Luyện kỹ năng, còn mục mở trực tiếp từ Trang học trả về Trang học. Trang chi tiết trên iPhone giữ thao tác vuốt mép trái khi có màn trước trong bộ điều hướng. Web, Android và các link chi tiết không có lịch sử giữ lối quay lại sẵn có.

Đã chạy `flutter analyze --no-pub` và `flutter test --no-pub` cho Learner và Admin. Learner đạt 12 bài, gồm quay về đúng menu theo đường mở và vuốt từ mép trái trong bộ điều hướng lồng nhau. Admin đạt 3 bài. Trên iPhone Simulator đã mở Luyện viết, bấm mũi tên để về Luyện kỹ năng và xác nhận bài Sắp xếp câu chi tiết không có mũi tên ở thanh đầu trang. Web local đã phục vụ mã điều hướng mới.

## Khung luyện viết Hangul

Học viên chạm chữ mẫu để mở bảng viết nổi. Bảng có bốn màu mực, hai cỡ nét, hoàn tác và xóa nét. Chạm vùng mờ hoặc chọn Xong sẽ đóng bảng và giữ nét đã viết ở mục Bài viết của bạn. Có thể mở lại từng chữ để viết tiếp. Hợp đồng lưu tiến độ và xuất phiếu PDF tiếp tục dùng API luyện viết hiện có.

Đã chạy `flutter analyze --no-pub` và `flutter test --no-pub` trong app học viên. Phân tích qua và 10 bài kiểm thử đạt, gồm kéo nét dọc trên màn hình thấp, chọn màu và cỡ nét, đóng bằng vùng mờ, xem nét đã viết, hoàn tác, xóa và lưu khi viết đủ chữ. Đã mở bản mới tại web local cổng 5173. Trên iPhone 17 Pro Simulator đã kéo nét dọc trên chữ `학`, chạm vùng mờ và thấy chữ ở mục Bài viết của bạn.

## Chạy lại các giao diện với backend local

Đã đặt `API_BASE_URL=http://localhost:8080` trong `.env` cục bộ và mở lại Spring Boot bằng `./scripts/run-backend.sh`. PostgreSQL local dùng schema `firebase_dev`, Flyway đã lên V21 và `/actuator/health` trả `UP`. Đã xác minh 30 chủ đề, 750 từ đã xuất bản và 30 bộ Hanyu. Tài khoản quản trị thử đọc được Kho từ qua API local, tài khoản học viên thử đọc được đủ 30 bộ Hanyu.

Đã chạy Admin web ở cổng 5174, web học viên ở cổng 5173, iPhone 17 Pro Simulator và Android Emulator Pixel 9a. Cả hai web đã được xác nhận dùng API local và qua kiểm tra CORS. Đã kiểm tra URL local trong hai bản mobile được build và mở lại. Android chuyển `localhost` thành `10.0.2.2` và gọi health trả `UP` ngay từ emulator. Kho từ trên iPhone đã tải dữ liệu. Môi trường local dùng thanh toán `FAKE_DEMO`. Service Render và PostgreSQL Render tiếp tục là môi trường riêng.

## Đồng bộ frontend với Render, flashcard và mục Đã lưu

Đã đặt `API_BASE_URL` trong `.env` cục bộ thành `https://hoc-han-api.onrender.com`. Hai lệnh `./scripts/run-flutter.sh admin web-server --no-pub` và `./scripts/run-flutter.sh learner web-server --no-pub` phục vụ web ở cổng 5174 và 5173. Đã xác nhận mô-đun cấu hình đã biên dịch của cả hai web chứa URL Render. App học viên đã build và cài trên iPhone 17 Pro Simulator với cùng URL. Tài khoản quản trị thử Giai đoạn 4 đã được cấp vai trò ADMIN trên Render bằng bootstrap một lần. `GET /api/v1/admin/session` thành công và đã gỡ biến bootstrap khỏi Environment. Ảnh minh họa `가족` đã được gắn vào từ trên Render qua API quản trị. API học viên trả được ảnh.

Commit backend `49c1d70` đang Live trên Render, Flyway đã áp dụng V21 và health trả `UP`. `GET /words?saved=true` lọc từ đã lưu theo học viên. API kiểm thử trên Render đã dịch văn bản mẫu qua Gemini, sửa gợi ý, lưu lặp cùng mã yêu cầu và tìm được đúng một mục trong cả Đã lưu lẫn Tất cả sau khi xóa bản quét. Đã lưu giữ được các mục có biên nhận nhập tại thời điểm migration chạy. Các từ cá nhân từ bản quét đã bị xóa trước migration vẫn tìm được trong Kho từ chung khi còn xuất bản.

Đã kiểm tra flashcard Hanyu Sơ cấp 2 · Du lịch trên iPhone. Mặt trước hiển thị `여행객` và `yeo-haeng-gaek`. Sau khi lật, mặt sau hiện nghĩa, ví dụ với `여행객` được tô màu và các nút đánh giá. Đã chạy `./mvnw -B -ntp clean verify` đạt 38 bài, `flutter analyze --no-pub` qua cho cả hai app, và `flutter test --no-pub` đạt 8 bài cho Learner, 3 bài cho Admin. Các thay đổi giao diện đã chạy trên máy. Commit đã push gồm backend và hợp đồng API.

## Khôi phục Hanyu và Gemini trên Render

PostgreSQL `hoc-han-db` dùng Flyway V20. Trước khi đồng bộ, schema `public` trên Render có dữ liệu mẫu từ migration. Bộ Hanyu được biên soạn và xuất bản trong schema `firebase_dev` cục bộ sau khi chạy migration. Đã xuất riêng catalog Hanyu bằng `docker compose exec -T postgres psql` và nhập bằng `psql` qua TLS. Đã chạy thử với `ROLLBACK` trước khi `COMMIT`. Bản nhập dùng lại ID từ, nghĩa và thẻ đã có trên Render để giữ các tham chiếu từ dữ liệu mẫu. Lần chạy thử sau khi ghi nhận không thêm hoặc cập nhật dòng nào trong catalog đích.

Sau khi nhập, mỗi cấp có 15 chủ đề, 375 từ có từ loại và phiên âm, 15 bộ miễn phí, mỗi bộ 25 thẻ. Tổng cộng có 760 câu ví dụ, trong đó 750 câu có dữ liệu tô màu UTF-16. API học viên trả đủ 30 bộ khi tìm `Hanyu` và 25 từ trong chủ đề Sở thích. Trên iPhone 17 Pro Simulator đã mở bộ **Hanyu Sơ cấp 2 · Du lịch** và kiểm tra chủ đề **Sơ cấp 1 · Gia đình**, gồm từ `가족`, phiên âm `ga-jok` và ví dụ tiếng Hàn.

Đã lưu `AI_PROVIDER=gemini`, khóa Gemini trong Environment, `GEMINI_MODEL=gemini-3.5-flash-lite` và `AI_TIMEOUT_SECONDS=45` cho `hoc-han-api`, rồi triển khai lại cấu hình trên Render. `curl -fsS https://hoc-han-api.onrender.com/actuator/health` trả `UP`. Với tài khoản học viên thử, API nhận diện và dịch ảnh mẫu trả bản dịch và hai gợi ý từ, Gia sư trả một câu trả lời và bốn gợi ý, còn bộ **Hanyu Sơ cấp 1 · Sở thích** sinh đủ hai câu trắc nghiệm làm thử. Màn hình Quét và dịch trên iPhone hiển thị Gemini và hạn mức. Các lần deploy lại backend dùng cùng PostgreSQL sẽ tiếp tục đọc catalog đã đồng bộ. Nếu thay database, cần sao lưu hoặc chuyển catalog sang database mới.

App học viên iOS đăng nhập Google qua GoogleSignIn-iOS 10.1.0 và Firebase Auth của dự án `learn-korea-2e608`. SDK native sử dụng OAuth client và URL scheme của bundle `com.koreanlearning.learner`. Sau khi Firebase xác thực, app dùng luồng đồng bộ hồ sơ hiện có trên Render. GoogleSignIn-iOS 10.1.0 hỗ trợ AppCheckCore 12 của Firebase iOS 13 với Swift Package Manager. `flutter analyze --no-pub` qua ở cả hai app và package dùng chung, `flutter test --no-pub` đạt Learner 7/7 và Admin 3/3. Bản Flutter Web học viên build thành công. Đã chạy app trên iPhone 17 Pro Simulator với `API_BASE_URL=https://hoc-han-api.onrender.com`, xác nhận kết nối, mở màn hình Google và thử hủy để kiểm tra nút hoạt động lại. Sau khi chủ dự án xác thực Google trực tiếp trên Simulator, app nhận phiên Firebase, đồng bộ hồ sơ qua Render và vào màn hình học viên.

Kiểm tra cảnh báo kết nối trên iPhone 17 Pro Simulator. Bản debug đã cài chứa URL API Render. `curl -fsS https://hoc-han-api.onrender.com/actuator/health` và phép thử Dio độc lập đều trả HTTP 200 với `UP`. Sau khi mở lại app bằng `xcrun simctl terminate` và `xcrun simctl launch` cho `com.koreanlearning.learner`, màn hình đăng nhập hiển thị “Backend và cơ sở dữ liệu đã kết nối” và vẫn báo kết nối khi bấm kiểm tra lại. Chưa xác định được nguyên nhân chính xác của lần báo lỗi ban đầu. Render Free có thể mất khoảng một phút để khởi động sau khi ngủ, còn thời gian chờ phản hồi của Dio hiện là 25 giây.

Trang giới thiệu Học Hàn trong `landing/` đã push lên `main` ở commit `2ca059b` và chạy trên Render Static Site `https://hoc-han-gioi-thieu.onrender.com`. Render dùng Root Directory `landing`, Build Command `test -f index.html` và Publish Directory `.`. Đã xác nhận deploy Live, mở giao diện Chrome, và kiểm tra HTTP 200 cho trang HTML cùng ảnh thương hiệu. URL này dùng cho ô Địa chỉ Website của VNPay Sandbox. IPN dùng endpoint của backend `https://hoc-han-api.onrender.com/api/v1/webhooks/payments/vnpay`.

Đã chạy `API_BASE_URL=https://hoc-han-api.onrender.com ./scripts/run-flutter.sh learner 15CF3077-52CF-4748-A149-FED57CF0986C --no-pub` và xác nhận iPhone 17 Pro Simulator vào màn hình Thiết lập hồ sơ trên staging. Render health trả `UP`. Phần đăng ký merchant, nhập cấu hình VNPay Sandbox và mua thử TOPIK I Cốt lõi sẽ được chủ dự án thực hiện trên bản app đang mở.

Staging Render đang Live ở `https://hoc-han-api.onrender.com` với commit `6e8598c` trên nhánh `main`. Backend dùng Web Service Free tại Singapore và kết nối PostgreSQL `hoc-han-db` qua mạng nội bộ. Firebase Admin JSON được lưu trong Secret Files và Cloudinary dùng Environment Variables. Build Docker cục bộ qua với `docker build --progress plain -t hoc-han-render-backend:local backend`. Bản build Render dùng image Maven 3.9.13 với Google Maven Central mirror sau lỗi HTTP 429. Backend CI và Flutter CI trên GitHub đều qua. Log Render xác nhận Flyway áp dụng đủ V1–V20 trên schema `public`, gồm ba bộ Premium mẫu của V14. `curl -fsS https://hoc-han-api.onrender.com/actuator/health` trả `UP`. Giữ `.env` local, chưa chuyển dữ liệu local lên Render. `PAYMENT_PROVIDER=OFF` để chủ dự án tự cấu hình VNPay Sandbox. Gemini trên staging chưa được cấu hình.

Sửa Backend CI trên Ubuntu bằng cách dùng Clock UTC chính xác đến micro giây như PostgreSQL, để thời hạn gói ôn và lượt đồng bộ trả cùng giá trị sau khi đọc lại. `./mvnw -B -ntp clean verify` qua 38/38. Đã sửa 20 lint dấu ngoặc của `platform_client`. Phân tích package dùng chung, kiểm tra định dạng, `flutter pub get --enforce-lockfile --offline`, phân tích hai app, các test 7/7 và 3/3, và build Web cho cả hai đều qua cục bộ. Dockerfile đặt GID 1000 để Spring Boot đọc Secret Files lúc chạy trên Render.

Trang học dùng lời chào “Hôm nay học tiếng Hàn nhé!”. Header Admin hiển thị nút sáng/tối, email, vai trò và ảnh đại diện hoặc biểu tượng tài khoản. Menu tài khoản chứa mục Đăng xuất. Cả hai app dùng bộ màu sáng/tối và lưu lựa chọn cục bộ. Trên iPhone 17 Pro Simulator và Chrome đã đổi qua lại hai chế độ và xác nhận chế độ tối được giữ khi mở app hoặc tải lại web. Đã mở menu tài khoản Admin để xác nhận mục Đăng xuất. `flutter analyze --no-pub` qua ở cả hai app, `flutter test --no-pub` đạt Learner 7/7 và Admin 3/3. Chạy bằng `./scripts/run-flutter.sh learner <simulator-id> --no-pub` và `./scripts/run-flutter.sh admin web-server --no-pub`.

App học viên Android đã đăng ký package `com.koreanlearning.learner` trong cùng dự án Firebase `learn-korea-2e608` với iOS. Cấu hình client Android được đọc từ `.env` local. `./scripts/run-flutter.sh learner emulator-5554 --no-pub` đã build, cài và mở app trên Pixel 9a (API 37). Log thiết bị xác nhận Firebase khởi tạo thành công. Máy ảo gọi `http://10.0.2.2:8080/actuator/health` và nhận HTTP 200 với `UP`. `flutter analyze --no-pub` qua và `flutter test --no-pub` đạt 7/7. Chưa thực hiện đăng nhập tài khoản hoặc kiểm thử từng luồng học trên Android.

Gia sư AI hiển thị nguyên thể và phiên âm có dấu gạch nối cho cả gợi ý cũ. Hộp xác nhận lưu từ dùng một bước, mặc định vào Kho từ và có tùy chọn bộ thẻ. Đề AI mở dưới dạng bài trắc nghiệm có thể chọn đáp án, chỉ trả điểm, đáp án và lời giải sau khi nộp. Nút Lưu đề nháp đưa đề vào Trợ lý → Tạo đề nháp → Đề đã lưu. Flyway V20 đã áp dụng trên `firebase_dev`. Đề cá nhân được kiểm tra quyền sở hữu và quyền học bộ thẻ gốc.

Đã chạy `./mvnw -B -ntp clean verify` đạt 38/38, `flutter analyze --no-pub` qua, `flutter test --no-pub` đạt 7/7 và build iOS Simulator thành công. Trên iPhone 17 Pro Simulator đã lưu `회사원` từ hội thoại Giới thiệu bản thân và xác nhận `hoe-sa-won` trong Kho từ qua API. Đề Sở thích với Gemini thật mở ở trạng thái 0/2, chấm 1/2 sau khi nộp, lưu và mở lại từ Đề đã lưu ở trạng thái sẵn sàng làm mới.

Đã kiểm tra lại với Gemini thật trên iPhone 17 Pro Simulator. Mở hội thoại đã lưu `Giới thiệu bản thân` và hỏi thêm về nghề nghiệp. Gia sư dựa trên hội thoại để giải thích `이에요/예요` và đưa ví dụ. Tạo lại đề từ bộ `Hanyu Sơ cấp 1 · Sở thích` trả hai câu về `취미` và `축구`, có đáp án và lời giải. Đề chỉ hiển thị ngay trên màn hình Tạo câu hỏi nháp. Mở lại màn hình sau khi rời trang không khôi phục đề cũ.

Kiểm tra Gemini thật trên iPhone 17 Pro Simulator. Gia sư trong hội thoại `Self introduction` (Bạn bè, Sơ cấp) trả lời câu hỏi ngắn về giới thiệu bản thân bằng mẫu tiếng Hàn, bản dịch và bốn gợi ý từ. Hai lượt gửi câu hỏi dài hơn trước đó báo `AI_INVALID_RESPONSE`. Tạo đề nháp từ `Hanyu Sơ cấp 1 · Sở thích` thành công sau khi thử lại lỗi `AI_PROVIDER_BUSY`. Đã mở cả hai câu `취미` và `독서`, mỗi câu có bốn lựa chọn, đáp án được đánh dấu và lời giải. Kiểm tra qua giao diện iOS và nhật ký AI trong PostgreSQL local. Đã bật lại backend bằng `./scripts/run-backend.sh` và xác nhận `/actuator/health` trả `UP`.

Gợi ý OCR hiển thị phiên âm mặt chữ và nguyên thể, tách âm tiết bằng dấu gạch nối. Lưu gợi ý OCR ghi phiên âm nguyên thể vào Kho từ và bổ sung phiên âm còn trống cho mục cá nhân trùng khớp. Phân tích phần bôi đen hiển thị danh sách riêng, cho chọn từng mục. Backend chỉ giữ gợi ý có vị trí UTF-16 khớp với nội dung trong vùng. [Tham khảo bảng phiên âm tiếng Hàn](https://www.korean.go.kr/front_eng/roman/roman_01.do)

Trên iPhone 17 Pro Simulator, lưu lại gợi ý `먹으러 → 먹다` và xác nhận `meok-da` ở chi tiết từ. Vùng `새로 생긴 식당` trả về `새로`, `생긴`, `식당` và cả cụm sau khi thử lại Gemini. Đã chọn riêng `생긴 → 생기다` và xác nhận Kho từ lưu `saeng-gi-da`. API local đọc lại đúng cả hai mục. `./mvnw -B -ntp verify` đạt 37/37, Flutter analyze qua, Flutter test đạt 6/6 và build iOS Simulator thành công.

Đã xác nhận hai bản quét iOS của ảnh hội thoại thử nhận đủ 5 câu nhưng bước phân tích báo `AI_INVALID_RESPONSE` sau khi Gemini phản hồi. Backend giữ bản dịch hợp lệ khi danh sách gợi ý thiếu hoặc có mục lỗi, chỉ lưu các từ gắn được với vùng UTF-16 hợp lệ và giới hạn 12 mục. `./mvnw -B -ntp verify` đạt 36/36. Sau khi khởi động lại backend local, kiểm tra đúng 5 câu qua API với Gemini thật trả `READY`, bản dịch tiếng Việt và 12 gợi ý có vị trí khớp văn bản.

Icon Học Hàn mới dùng PNG nền trong suốt đã tách từ ảnh người dùng, bỏ dấu xám ở góc dưới phải. Logo dùng chung cho giao diện học viên và Admin. Icon màn hình chính iOS, Android và icon Web/PWA đều đã cập nhật. App học viên phóng nhẹ và mờ logo trong 740 ms khi khởi động, bỏ qua hiệu ứng nếu thiết bị bật giảm chuyển động.

Hai app qua `flutter analyze --no-pub` và `flutter test --no-pub` (Learner 6/6, Admin 3/3). Build Web cả hai app, build iOS debug cho Simulator và Android APK debug đều thành công. Đã kiểm tra icon Học Hàn trên màn hình chính iPhone 17 Pro Simulator, bấm icon khi app đã đóng và thấy màn hình logo chuyển vào Trang học. Đã kiểm tra logo sidebar trên Chrome và đối chiếu favicon trong bản build Admin.

Dashboard Admin Web có biểu đồ học viên hoạt động và đạt mục tiêu theo ngày, bộ lọc hôm nay, 7 ngày và 30 ngày, cùng bảng xếp hạng chỉ dành cho ADMIN. Báo cáo dùng giờ Việt Nam và mục tiêu phút hiện tại của từng học viên. Thời lượng lấy từ nhật ký ôn flashcard, còn lượt nộp bài tổng hợp luyện kỹ năng, viết, kiểm tra tuần và TOPIK. Bảng ưu tiên số ngày đạt mục tiêu, số ngày có hoạt động và thời lượng ôn.

`./mvnw -B -ntp verify` đạt 34/34, gồm kiểm tra quyền báo cáo, khoảng ngày, phân trang và thứ hạng. `flutter analyze --no-pub`, `flutter test --no-pub` (3/3) và build Admin Web thành công. Dashboard chạy với dữ liệu local `firebase_dev`. Chrome đã mở báo cáo, đổi kỳ 7 và 30 ngày, chọn một ngày trên biểu đồ và hiển thị bảng xếp hạng.

Kho từ Admin đã nhập Hanyu Sơ cấp 1 và 2 vào `firebase_dev`, mỗi bộ 375 mục và 15 chủ đề. Tạo 740 bản nháp, cập nhật 10 mục trùng theo từ và nghĩa, giữ trạng thái xuất bản hiện có của các mục đó. Đã xác minh 750 câu ví dụ có vị trí tô màu UTF-16. Dấu gạch nối tách âm tiết từ phiên âm Latin đã cung cấp. Nút loa dùng giọng tiếng Hàn của thiết bị. Ảnh minh hoạ là tuỳ chọn có thể gắn từ chi tiết từ Admin.

Đã xuất bản qua Admin API 365 bản nháp Sơ cấp 1 và 375 bản nháp Sơ cấp 2. Tài khoản học viên đọc được đủ 750 mục trong 30 chủ đề. PostgreSQL xác nhận cả 750 mục có đoạn ví dụ được tô màu. Web học viên hiển thị 25 kết quả ở mỗi chủ đề kiểm tra, gồm Mua hàng và Gặp gỡ. Ví dụ hiển thị màu đúng cho `가게` và dạng chia `대화해요`. Chrome hiện báo thiếu giọng tiếng Hàn khi bấm loa. Trên iPhone 17 Pro Simulator, nút loa của `가게` chuyển sang trạng thái đang phát rồi khả dụng trở lại. Âm thanh đầu ra chưa được xác nhận qua bản thu.

Đã đối chiếu file Hanyu có từ loại với 750 mục đã xuất bản và áp dụng 12 mã từ loại chính. Có 741 mục cần sửa, 9 mục đã đúng. Tài khoản học viên đọc được toàn bộ 750 mục đã xuất bản và trả đúng số mục theo từng bộ lọc từ loại. iPhone 17 Pro Simulator hiển thị `가게` là Danh từ. `./mvnw -B -ntp verify` đạt 33/33. Hai app Flutter qua phân tích, kiểm thử và build Web.

Đã chạy `python3 -u .local/publish_hanyu_decks.py` để tạo và xuất bản 30 bộ flashcard miễn phí qua Admin API trên database local. Mỗi cấp có 15 bộ, mỗi bộ có 25 thẻ Hàn → Việt gắn với từ đã xuất bản. API học viên xác nhận đủ 30 bộ và 750 thẻ trong Catalog, có thể lọc theo từng chủ đề. 10 thẻ dùng câu ví dụ đầu tiên có sẵn trong từ điển và câu ví dụ Hanyu tương ứng vẫn có trong chi tiết từ. Trên iPhone 17 Pro Simulator đã mở phiên ôn và lật được thẻ `가게` ở Sơ cấp 1 · Mua hàng và `여행객` ở Sơ cấp 2 · Du lịch.

Flyway V19 đã áp dụng ở local. `./mvnw -B -ntp verify` đạt 33/33, gồm lưu vị trí tô màu và quyền ảnh trước và sau xuất bản. Hai app qua `flutter analyze --no-pub`, `flutter test --no-pub` (Learner 4/4, Admin 2/2) và build Web. Chrome đã mở bản nháp `가게` trong Hanyu Sơ cấp 1 để xác nhận `ga-ge`, nút loa, ví dụ tô màu và nút thêm ảnh. Nội dung Hanyu nằm trong database local.

Phiên ôn flashcard có nút loa ở góc trên bên phải. `flutter_tts` đọc mặt tiếng Hàn theo chiều thẻ, dùng giọng `ko-KR` của thiết bị hoặc trình duyệt. Nếu thiếu giọng, app thông báo và vẫn cho lật thẻ. Khởi động Web dùng CanvasKit cục bộ và `offline-worker.js` hiện có.

`flutter analyze --no-pub` và `flutter test --no-pub` đạt 4/4 bài ở Learner. `flutter build web --no-pub --pwa-strategy=none` và `./scripts/run-flutter.sh learner <id-iphone-17-pro> --no-pub` chạy được. Đã mở và bấm nút trên thẻ `계단` trong phiên thử có sẵn ở Chrome và iPhone 17 Pro Simulator. Phiên này chưa xác nhận âm thanh nghe được qua bản thu hệ thống. Bản Web JavaScript build thành công. Kiểm tra tương thích cho bản Flutter WebAssembly báo cảnh báo trong `flutter_tts`.

Bản giao diện Seoul Clean EdTech dùng Material 3, Be Vietnam Pro, Noto Sans KR và Gowun Batang. App học viên có Trang học, bộ thẻ, flashcard, OCR, gia sư và màn hình mua đã cập nhật. Admin Web có sidebar tối, KPI từ API hiện có và nhãn trạng thái.

Sau cập nhật giao diện, `flutter analyze --no-pub` và `flutter test --no-pub` đạt trên cả hai app, 2 bài kiểm thử mỗi app. `flutter build web --no-pub` thành công cho Admin. Đã mở Admin trên Chrome và chạy `./scripts/run-flutter.sh learner <id-iphone-17-pro> --no-pub` trên iPhone 17 Pro Simulator. Cả hai hiển thị màn hình đăng nhập và báo backend kết nối. Các API cấp dữ liệu Trang học và KPI đã kiểm tra bằng tài khoản thử. Cấu hình Firebase iOS chỉ lưu trong `.env` cục bộ.

PostgreSQL local giữ `firebase_dev` và `public`. Hai schema kiểm thử `phase2_smoke` và `phase3_smoke` được sao lưu cục bộ trước khi gỡ. Hai chỉ mục tìm kiếm từ vựng vẫn dùng `pg_trgm` ở `public`.

Bản hiện tại kết thúc ở M7.2 theo quyết định của chủ dự án. Đã gỡ giao diện, API và cấu hình M7.3. M7.4 và M7.5 nằm ngoài phạm vi. Flyway V18 được giữ trong lịch sử vì đã áp dụng vào `firebase_dev`.

Sau khi gỡ M7.3, `./mvnw -B -ntp clean verify` đạt 32/32 bài. Web học viên qua `flutter pub get --offline`, `flutter analyze --no-pub`, `flutter test --no-pub` (2/2) và `flutter build web --no-pub`. Localhost phục vụ bản build mới với SQLite WASM. Đã kiểm tra học viên mở bộ thẻ, truyện, đề TOPIK và WAV nghe chép. API M7.3 cũ trả 404 và web quản trị trả HTTP 200.

# Giai đoạn 7 — M7.2 Ôn offline và nhập xuất từ vựng

| Hạng mục | Kết quả |
| --- | --- |
| Ôn offline | Tải tối đa 30 thẻ đến hạn hoặc thẻ mới vào Drift/SQLite. Phiên dùng dữ liệu cục bộ theo tài khoản, giữ lượt chờ qua lần mở lại và xóa dữ liệu khi đăng xuất |
| Đồng bộ và quyền | Kiểm tra phiên bản, mã sự kiện và quyền của bộ. Gói miễn phí có quyền sao chép và gói cá nhân hạn 7 ngày. Gói Premium có quyền mua hạn tối đa 24 giờ. Kết nối lại sẽ loại gói hết hạn hoặc đã mất quyền. Lượt xung đột có lý do để học viên đối chiếu |
| Nhập từ | Xem trước CSV UTF-8 hoặc XLSX, chọn trang tính và ghép cột, báo dòng lỗi và trùng. Lưu vào kho hoặc bộ cá nhân, dùng lại kết quả khi gửi lại cùng yêu cầu |
| Xuất PDF | Xuất hai mặt thẻ với font Hàn–Việt cho bộ cá nhân và bộ miễn phí cho phép sao chép |

Flyway V17 đã áp dụng vào PostgreSQL `firebase_dev`. [Luồng kiểm tra](../README.md#thử-giai-đoạn-7-trên-máy) · [API](api.md#giai-đoạn-7) · [ERD](erd.md#giai-đoạn-7)

| Kiểm tra | Kết quả |
| --- | --- |
| `./mvnw -B -ntp verify` | 32/32 đạt, gồm gửi lặp, xung đột phiên bản, cách ly tài khoản, thu hồi Premium, CSV, XLSX và nội dung PDF |
| `flutter analyze --no-pub` và `flutter test --no-pub` | Hai app qua phân tích. Hai bài Learner và hai bài Admin đạt, gồm kiểm tra SQLite, hạn sử dụng và xóa gói |
| Chrome localhost | Nhập 2 từ từ CSV có 3 dòng vào bộ thử, xuất và lưu được PDF. Tải gói, bật Offline trong DevTools, ghi lượt ôn và tải lại trang. Bật lại mạng đồng bộ 1 lượt, hàng đợi còn 0 |
| `flutter build web --no-pub` · `flutter build apk --debug --no-pub` · `flutter build ios --simulator --debug --no-pub` | Hai bản Web, Android debug và iOS Simulator build thành công. Luồng thiết bị native được kiểm tra bằng build và bài test SQLite |

Web Learner phát hành cùng SQLite WASM và worker đúng phiên bản Drift, có [giấy phép và mã băm](../apps/learner-app/web/OFFLINE-LICENSES.txt). Mở web có mạng một lần trước khi dùng offline. Server cần phục vụ WASM bằng `application/wasm`. Học offline hiện áp dụng cho gói thẻ đã tải.

# Giai đoạn 6 — M7.1 Truyện tương tác và luyện TOPIK

| Hạng mục | Kết quả |
| --- | --- |
| Truyện tương tác | Hai truyện tự biên soạn. Lọc theo trình độ, dịch từng câu, tra từ, lưu vào kho hoặc bộ cá nhân, ghi tiến độ đọc và chấm câu hỏi đọc hiểu |
| Luyện TOPIK | Hai đề luyện ngắn tự biên soạn cho TOPIK I và II. Đồng hồ phía máy chủ, lưu từng lựa chọn, chấm khi nộp hoặc hết giờ, lịch sử và gợi ý ôn theo điểm từng kỹ năng |
| Kho từ | Hai nhóm từ theo cấp TOPIK, có ví dụ Hàn–Việt và lọc qua từ điển hiện có |
| Quản trị nội dung | Bản nháp, nguồn nội dung, câu hỏi và đáp án, preview quản trị, tải WAV cho truyện, gửi duyệt, xuất bản và nhật ký |

Flyway V15–V16 đã áp dụng vào PostgreSQL `firebase_dev`. Backend và hai web đang dùng cổng local hiện tại. [Luồng kiểm tra](../README.md#thử-giai-đoạn-6-trên-máy) · [API](api.md#giai-đoạn-6) · [ERD](erd.md#giai-đoạn-6)

| Kiểm tra | Kết quả |
| --- | --- |
| `./mvnw -B -ntp verify` | 29/29 đạt. Ca mới bao gồm ẩn bản nháp và audio, phân quyền, tiến độ riêng, lưu từ lặp, ẩn đáp án, lưu lựa chọn, hết giờ và nộp lặp |
| `flutter analyze --no-pub`, `flutter test --no-pub`, `flutter build web --no-pub` | Hai app sạch phân tích và build thành công. Ba widget test đạt |
| `flutter build apk --debug --no-pub` · `flutter build ios --simulator --debug --no-pub` | Build Android debug và iOS Simulator thành công |
| Chrome localhost với Firebase dev | Admin thấy hai truyện đã xuất bản. Học viên mở bản dịch, lưu tiến độ 1/2, làm đúng 2/2 câu đọc hiểu, lọc từ TOPIK II và nộp đề TOPIK I để đối chiếu đồng hồ, điểm theo kỹ năng và gợi ý ôn |

Sound đã tạo bản đọc mẫu nhưng bước chuyển WAV về workspace không thành công. Hai truyện mẫu hiện chạy phần đọc và câu hỏi. Kiểm thử API đã xác nhận tải WAV và phục vụ đúng tệp với quyền truy cập phù hợp. Giai đoạn này triển khai phần mở đầu M7.1 theo thứ tự của đặc tả.

# Giai đoạn 5 — M6 mua bộ thẻ Premium

| Hạng mục | Kết quả |
| --- | --- |
| Sản phẩm Premium | Mua từng bộ theo VND. Ba bộ mẫu có giá 49.000 ₫, 79.000 ₫ và 59.000 ₫, mỗi bộ có một thẻ xem thử. Admin có thể cập nhật giá và đóng mở bán |
| Fake Sandbox | `FAKE_DEMO` chạy trên local/test. Mô phỏng chờ, thành công, thất bại, hủy và hoàn tiền. Khôi phục giao dịch theo tài khoản, kiểm tra idempotency và cách ly đơn giữa học viên |
| VNPay Sandbox | `VNPAY_SANDBOX` tạo checkout ký HMAC-SHA512. IPN kiểm tra chữ ký, đơn, số tiền và trạng thái. Return URL xác thực callback rồi dùng QueryDr trước khi cấp quyền. App mở checkout qua trình duyệt và cập nhật trạng thái từ backend |
| Quyền truy cập | Mở đủ thẻ, ôn, luyện viết và quiz theo quyền từng bộ. Khi thu hồi quyền, các đường dẫn trực tiếp và phiên đang mở kiểm tra lại quyền. Quota OCR và AI giữ theo cấu hình hiện có |
| Admin thương mại | Sản phẩm, đơn hàng, hoàn tiền mô phỏng, đối soát VNPay và doanh thu theo cổng. Doanh thu hiển thị riêng số đã thu, khoản hoàn, số ròng và đơn chờ |

Flyway V13–V14 đã áp dụng lên PostgreSQL `firebase_dev`. Backend localhost đang chạy với `FAKE_DEMO`. [Hướng dẫn cấu hình và nghiệm thu](../README.md#giai-đoạn-5-trên-localhost) · [API](api.md#giai-đoạn-5) · [ERD](erd.md#giai-đoạn-5)

| Kiểm tra | Kết quả |
| --- | --- |
| `./mvnw -B -ntp verify` | 27/27 đạt, gồm mua và hoàn Fake Sandbox, khôi phục, khóa thẻ/phiên ôn/quiz sau hoàn tiền, chữ ký giả, sai số tiền, replay, hết hạn, IPN VNPay và Return URL đối chiếu QueryDr |
| `flutter analyze --no-pub`, `flutter test --no-pub`, `flutter build web --no-pub` | Hai app đạt phân tích và build Web. Ba bài widget test đạt |
| `flutter build apk --debug --no-pub` · `flutter build ios --simulator --debug --no-pub` | Build Android debug và iOS Simulator thành công |
| Localhost với Firebase dev | Backend UP, hai trang Web trả 200. Kiểm tra cả ba giá VND, mỗi bộ khóa chỉ trả một thẻ preview. Admin đọc được báo cáo doanh thu và học viên bị từ chối |
| Chrome localhost với `FAKE_DEMO` | Hai app chạy bản `flutter build web --no-pub` với cấu hình Firebase cục bộ. Đơn TOPIK lỗi giữ bộ ở chế độ xem thử. Đơn TOPIK 49.000 ₫ thành công mở 4/4 thẻ và nút học. Hai bộ còn lại vẫn xem thử. Khôi phục trả một quyền đang hoạt động. Admin hoàn đơn Công sở 79.000 ₫, học viên mất quyền và trở về một thẻ xem thử. Báo cáo ghi 128.000 ₫ đã thu, 79.000 ₫ đã hoàn, 49.000 ₫ ròng. Giữ đơn TOPIK đã thanh toán trên tài khoản học viên thử để đối chiếu |
| VNPay Sandbox | Các phản hồi có chữ ký được kiểm thử với gateway giả lập. Lượt thanh toán trực tiếp cần TmnCode và Hash Secret Sandbox |

# Giai đoạn 4 — M5 luyện kỹ năng và kiểm tra tuần

| Hạng mục | Phạm vi |
| --- | --- |
| M5.1 · WRITE-01 | Chọn bộ thẻ hoặc tự nhập Hangul, luyện trên ô vẽ có mẫu đường viền, hoàn tác và xóa nét, lưu hoàn thành, xuất PDF A4 với cỡ ô và số lượt tự viết |
| M5.2 · LISTEN-01 | Hai bài nghe có WAV mẫu, nghe lại ở ba tốc độ, chấm NFC theo biến thể đã duyệt, chỉ ra vị trí khác biệt và lưu câu sai. WAV tải lên từ Admin Web, hoặc tạo bằng Cloud Text-to-Speech khi đã bật và cấu hình |
| M5.3 · SENT-01 | Chạm thẻ để xếp, kéo để đổi thứ tự, hoàn tác và đặt lại. Backend chấm theo mã thẻ và công nhận nhiều thứ tự hợp lệ |
| M5.4 · QUIZ-01 | Snapshot tối đa 20 từ đã ôn theo tuần địa phương, ưu tiên từ yếu. Bài ngắn từ hai từ. Câu chọn nghĩa hoặc điền tiếng Hàn, một đề mỗi tuần. Scheduler chuẩn bị vào Chủ nhật. Điểm, giải thích và lỗi được lưu idempotent |
| M5.5 · GRAM-01 | Bài ngữ pháp theo trình độ, ví dụ Hàn–Việt, tra từ liên quan, bài tập và tiến độ. Admin Web soạn bài, gửi duyệt, xuất bản, ghi nhật ký và quản lý audio |

Flyway đã áp dụng V10–V12 vào PostgreSQL schema `firebase_dev`. Mở **Trang học → Luyện kỹ năng** trên cổng 5173 hoặc **Kỹ năng** trong Admin Web cổng 5174. [Luồng thử tay](../README.md#thử-giai-đoạn-4-trên-máy) · [API](api.md#giai-đoạn-4) · [ERD](erd.md#giai-đoạn-4)

| Kiểm tra | Kết quả |
| --- | --- |
| `./mvnw -B -ntp verify` | 23/23 bài qua với PostgreSQL Testcontainers. Gồm PDF nhúng Hangul, quyền truy cập, không trả lời giải trước khi nộp, kiểm định WAV, duyệt nội dung và nộp kiểm tra lặp |
| `flutter analyze --no-pub`, `flutter test --no-pub`, `flutter build web --no-pub` | Học viên và quản trị qua phân tích và build Web. Cả ba widget test đạt |
| `flutter build apk --debug --no-pub`, `flutter build ios --simulator --debug --no-pub` | Hai bản build mobile thành công. Thao tác trên thiết bị chưa được thử |
| Backend localhost với Firebase Auth thật | Lưu luyện viết, đọc PDF, chấm xếp câu, hoàn thành ngữ pháp, tạo và nộp quiz ngắn, chống ghi trùng sổ lỗi. Tải và giải mã hai WAV mẫu, chấm đúng/sai và lưu một lỗi nghe. Tài khoản và dữ liệu thử đã được dọn |

Hai WAV mẫu là bản thu của HappyMidnight, đã chuyển từ Ogg Vorbis sang WAV và giữ CC BY-SA 4.0. Sound đã tạo giọng được duyệt nhưng lần chuyển tệp về workspace thất bại. Cloud Text-to-Speech đang tắt ở local và chưa gọi thử dịch vụ thật. Lượt kiểm tra giao diện đăng nhập trực tiếp còn chờ truy cập trình duyệt. Truyện ngắn thuộc M7/P2 trong đặc tả. [Nguồn font và audio](../backend/src/main/resources/phase4/README.md)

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
