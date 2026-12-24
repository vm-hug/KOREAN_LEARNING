# ADR 0002 — Firebase Authentication

**Trạng thái** Áp dụng ở Giai đoạn 1.

**Bối cảnh** Learner và Admin Web dùng chung danh tính trên Android, iOS và Web. Vai trò và tạm khóa là dữ liệu nghiệp vụ cần thực thi tại backend.

**Quyết định** Bắt đầu với Firebase Email/Password. Backend kiểm tra ID token bằng Firebase Admin SDK và đồng bộ hồ sơ theo UID duy nhất. PostgreSQL lưu role và trạng thái. Phiên staff yêu cầu email đã xác minh. Bootstrap admin đầu tiên bằng UID đã đồng bộ và được xác minh trực tiếp.

**Phương án đã xem xét** Backend tự quản lý mật khẩu và phát hành token riêng.

**Hệ quả** Client dùng cấu hình Firebase theo nền tảng. Local chỉ dùng Auth Emulator với project demo hoặc kết nối một project Firebase dev tùy `.env`. Các nhà cung cấp Google/Apple cần cấu hình thêm khi đưa vào phạm vi triển khai.
