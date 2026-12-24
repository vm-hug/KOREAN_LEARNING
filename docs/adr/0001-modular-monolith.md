# ADR 0001 — Modular Monolith

**Trạng thái** Áp dụng ở Giai đoạn 1.

**Bối cảnh** Hai frontend dùng chung các quy tắc hồ sơ, quyền truy cập và media. Giai đoạn 1 cần môi trường local có thể chạy lại.

**Quyết định** Dùng Spring Boot 3.5.16, đích biên dịch Java 21, PostgreSQL 16 và Flyway. Các module Spring giữ ranh giới nghiệp vụ trong một ứng dụng. Dùng Spring JDBC cho repository Giai đoạn 1 để thể hiện trực tiếp truy vấn đồng bộ UID, kiểm tra quyền và khóa hàng. Hai frontend dùng Flutter 3.44.3. Tên package `com.koreanlearning.learner` là tên phát triển ban đầu.

**Phương án đã xem xét** JPA cho persistence và triển khai dịch vụ riêng theo module.

**Hệ quả** Flyway quản lý schema. DTO API giữ độc lập với chi tiết SQL. CI chạy Maven trên Java 21 và build Web cho cả hai app.
