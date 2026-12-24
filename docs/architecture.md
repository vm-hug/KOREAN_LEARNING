# Kiến trúc ứng dụng

```mermaid
flowchart LR
  Learner["Flutter học viên"]
  Admin["Flutter Admin Web"]
  Firebase["Firebase Authentication"]
  subgraph Backend["Spring Boot Modular Monolith"]
    Security["Spring Security"]
    Identity["Auth và hồ sơ"]
    Media["Media"]
    Operations["Admin và audit"]
    Security --> Identity
    Security --> Media
    Security --> Operations
    Media --> Identity
    Operations --> Identity
  end
  Learner --> Firebase
  Admin --> Firebase
  Learner -->|REST API và ID token| Security
  Admin -->|REST API và ID token| Security
  Security -->|Firebase Admin SDK| Firebase
  Identity --> DB[(PostgreSQL)]
  Operations --> DB
  Media --> DB
  Media --> Cloudinary["Cloudinary"]
```

- `auth` đồng bộ UID Firebase đã xác minh. `user` quản lý hồ sơ và cài đặt. `media` quản lý ảnh và kiểm tra chủ sở hữu. `admin` điều phối role và nhật ký qua API nội bộ của module.
- PostgreSQL lưu trạng thái nghiệp vụ, vai trò và metadata ảnh. Firebase Auth cấp ID token. Quyền Admin và quyền sở hữu được kiểm tra từ dữ liệu phía backend.
- Flutter dùng Riverpod để cấp client/session, GoRouter để điều hướng theo phiên, Dio để gắn token và làm mới một lần khi API trả 401. Upload multipart yêu cầu người dùng thử lại nếu lỗi.
- Admin Web dùng chung API. Biên soạn viên được vào khung quản trị sau khi xác minh email. API tài khoản và nhật ký yêu cầu ADMIN.
- Ảnh Cloudinary dùng delivery type `authenticated`. Backend tạo URL tải tạm thời bên trong adapter rồi trả nội dung ảnh sau khi kiểm tra chủ sở hữu. Lưu trữ ảnh local và Auth Emulator chỉ có ở local/test.
- API cloud và upload chạy ngoài transaction dài. Metadata ảnh có trạng thái, việc xóa có thể thử lại. Cập nhật quyền và ghi audit nằm trong cùng transaction.


## Luồng học tập Giai đoạn 2

- `vocabulary` quản lý từ chuẩn và từ riêng, phân biệt một từ với từng nghĩa. `deck` xử lý quyền đọc, chỉnh sửa, xem thử và sao chép. Thẻ chuẩn có thể được dùng chung giữa các bộ của người học.
- `review` lấy các thẻ còn quyền học, quản lý phiên, cập nhật tiến độ và lưu lịch sử đánh giá trong cùng giao dịch. Thống kê và sổ lỗi đọc từ lịch sử.
- `reminder` chọn lịch đến hạn theo múi giờ người học. Worker ghi một bản ghi cho mỗi lượt nhắc và dùng Firebase Cloud Messaging cho thiết bị đã đăng ký. Hộp thư đọc từ các bản ghi nhắc học.
- Nhật ký quản trị ghi các thay đổi vai trò, trạng thái tài khoản và chuyển trạng thái xuất bản của nội dung.
