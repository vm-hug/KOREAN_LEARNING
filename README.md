# Học Hàn

Ứng dụng học tiếng Hàn cho người Việt. Giai đoạn 1 cung cấp app học viên Flutter trên Android, iOS, Web, app quản trị Flutter Web và backend chung Spring Boot.

| Thư mục | Nội dung |
| --- | --- |
| `apps/learner-app` | Đăng ký, đăng nhập, hồ sơ, mục tiêu và ảnh đại diện |
| `apps/admin-web` | Đăng nhập nhân viên, quản lý tài khoản và nhật ký |
| `packages/platform_client` | Firebase Auth, Dio và màn hình đăng nhập dùng chung |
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

## Điền cấu hình thật vào .env

`.env.example` chứa danh sách biến để chia sẻ qua Git. `.env` là bản cục bộ. Mỗi giá trị nằm trên một dòng dạng `KEY=value`, không bọc dấu nháy. Các script chỉ truyền cấu hình Firebase **client** và URL API sang Flutter.

### Firebase

1. Tạo Firebase project dev và bật Authentication → Sign-in method → **Email/Password**. Kiểm tra **Authorized domains** và thêm `localhost` nếu luồng Web cần dùng liên kết trên máy. [Firebase Flutter Auth](https://firebase.google.com/docs/auth/flutter/start)
2. Trong **Project settings → General → Your apps**, đăng ký hai Web apps dành cho learner và admin. Nếu chạy Android hoặc iOS, đăng ký thêm từng app với ID `com.koreanlearning.learner`. Điền `FIREBASE_PROJECT_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_AUTH_DOMAIN` và cặp `*_API_KEY` / `*_APP_ID` của từng app cần chạy. [Cấu hình Firebase cho Flutter](https://firebase.google.com/docs/flutter/setup)
3. Cấu hình Firebase Admin SDK bằng Application Default Credentials. Nếu dùng service account JSON cho máy dev, lưu file riêng ngoài repo và điền đường dẫn vào `GOOGLE_APPLICATION_CREDENTIALS`. Để trống `FIREBASE_AUTH_EMULATOR_HOST` và `ANDROID_FIREBASE_AUTH_EMULATOR_HOST` khi kết nối Firebase thật. [Cấu hình Firebase Admin SDK](https://firebase.google.com/docs/admin/setup)
4. Bật **Google** trong **Authentication → Sign-in method** và kiểm tra `localhost` trong **Authentication → Settings → Authorized domains**. Nút **Đăng nhập bằng Google** dùng Firebase popup trên Web học viên và Admin Web. [Đăng nhập liên kết với Firebase](https://firebase.google.com/docs/auth/flutter/federated-auth)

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
