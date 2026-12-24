# Korean Learning Platform

- Đọc đặc tả dự án, `docs/STATUS.md` và các hợp đồng trước khi sửa. Triển khai milestone do chủ dự án giao.
- Stack gồm Flutter/Riverpod, Spring Boot Modular Monolith, Java 21, PostgreSQL/Flyway, Firebase Auth và Cloudinary.
- Giữ module Spring Boot theo nghiệp vụ. Gọi service công khai của module khác. Dùng DTO tại ranh giới API.
- Xác minh quyền và sở hữu tại backend. Bí mật lấy từ môi trường máy chủ. Giữ `.env` và service account ngoài Git.
- Emulator và lưu trữ ảnh local dành cho profile local/test. Ghi rõ kết quả khi có dịch vụ thật cần cấu hình.
- Giữ migration đã áp dụng. Dùng migration mới cho thay đổi schema. Ghi lệnh đã chạy, kết quả và các điểm còn vướng trong `docs/STATUS.md`.
