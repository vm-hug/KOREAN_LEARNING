# ERD Giai đoạn 1

```mermaid
erDiagram
    USERS ||--|| USER_SETTINGS : "có"
    USERS ||--o{ USER_DEVICES : "có thiết bị"
    USERS ||--o{ MEDIA_ASSETS : "sở hữu"
    USERS o|--o| MEDIA_ASSETS : "dùng làm avatar"
    USERS ||--o{ AUDIT_LOGS : "thực hiện"
    USERS {
        uuid id PK
        varchar firebase_uid UK
        varchar email
        varchar role
        varchar status
        varchar level
        uuid avatar_media_id FK
    }
    USER_SETTINGS {
        uuid user_id PK, FK
        integer daily_new_limit
        integer daily_minutes_goal
        varchar timezone
    }
    USER_DEVICES {
        uuid id PK
        uuid user_id FK
        text fcm_token UK
    }
    MEDIA_ASSETS {
        uuid id PK
        uuid owner_id FK
        text public_id UK
        text provider
        varchar purpose
        varchar status
    }
    AUDIT_LOGS {
        uuid id PK
        uuid actor_id FK
        uuid entity_id
        varchar action
        timestamptz occurred_at
    }
```

`V1` tạo hồ sơ, cài đặt và schema thiết bị. `V2` thêm metadata ảnh và tham chiếu avatar. `V3` thêm nhật ký quản trị. Module media kiểm tra ảnh dùng làm avatar thuộc cùng người dùng. Đăng ký FCM và lịch nhắc thuộc M3.

## Giai đoạn 3

- `scan_documents` thuộc học viên. Mỗi `scan_results` gắn với một revision. `scan_candidates` giữ vùng UTF-16 cùng từ gợi ý.
- `ai_conversations` thuộc học viên. `ai_messages` lưu vai trò, trạng thái và kết quả, duy nhất theo hội thoại, lượt gửi và vai trò.
- `ai_quota_counters` khóa hạn mức theo học viên, nhóm thao tác và ngày UTC. `ai_usage_logs` chỉ chứa metadata của lượt gọi.
- `learning_imports` giữ biên nhận lưu từ/thẻ theo yêu cầu. Từ và thẻ vẫn dùng các bảng và quy tắc sở hữu đã có.

## Giai đoạn 4

```mermaid
erDiagram
    USERS ||--o{ WRITING_ATTEMPTS : "luyện viết"
    DECKS o|--o{ WRITING_ATTEMPTS : "cung cấp mẫu"
    USERS ||--o{ LESSON_PROGRESS : "hoàn thành"
    GRAMMAR_LESSONS ||--o{ LESSON_PROGRESS : "ghi tiến độ"
    GRAMMAR_LESSONS o|--o{ EXERCISES : "gồm bài tập"
    USERS ||--o{ EXERCISE_ATTEMPTS : "nộp"
    EXERCISES ||--o{ EXERCISE_ATTEMPTS : "được chấm"
    USERS ||--o{ WEEKLY_QUIZZES : "một đề mỗi tuần địa phương"
    WEEKLY_QUIZZES ||--o| QUIZ_ATTEMPTS : "một lần làm"
    QUIZ_ATTEMPTS ||--o{ QUIZ_MISTAKES : "ghi câu sai"
```

`weekly_quizzes.questions` giữ đề, phiên bản câu và đáp án ở backend. Unique `(user_id,week_start)` giữ snapshot ổn định khi scheduler và học viên cùng tạo đề. `exercise_attempts.event_id` chống ghi trùng khi gửi lại. Lịch sử quiz và sổ lỗi bài luyện đều giới hạn theo học viên.

## Giai đoạn 5

```mermaid
erDiagram
    DECKS o|--o| PRODUCTS : "sản phẩm mua một lần"
    PRODUCTS ||--o{ PRODUCT_PROVIDER_IDS : "mã theo cổng"
    PRODUCTS ||--o{ ORDERS : "giữ snapshot giá"
    USERS ||--o{ ORDERS : "tạo đơn"
    ORDERS ||--o{ ORDER_REQUESTS : "yêu cầu lặp an toàn"
    ORDERS ||--o| PAYMENTS : "giao dịch đã xác minh"
    ORDERS ||--o{ PAYMENT_EVENTS : "sự kiện có chữ ký"
    ORDERS ||--o| MOCK_CHECKOUTS : "mô phỏng"
    ORDERS ||--o| VNPAY_CHECKOUTS : "VNPay Sandbox"
    PAYMENTS ||--o| ENTITLEMENTS : "nguồn cấp quyền"
    USERS ||--o{ ENTITLEMENTS : "sở hữu"
```

`study_paid_decks` cung cấp quyền hiện hành theo học viên và bộ đã xuất bản. View này nối với thư viện ôn tập. Hạn mua từng bộ để trống. Hoàn tiền được xác minh ghi trạng thái REVOKED và thời điểm thu hồi trong cùng transaction với payment và order.

## Giai đoạn 6

- `practice_materials` lưu truyện và đề TOPIK theo loại, cấp độ, chủ đề, nguồn, trạng thái, phiên bản, tác giả, đoạn văn và câu hỏi. WAV của truyện được quản lý trong bản nháp và được gỡ khi sửa đoạn văn.
- `story_progress` dùng khóa `(user_id, material_id)` và ghi số đoạn đọc theo phiên bản nội dung.
- `practice_attempts` lưu bản chụp câu hỏi, đáp án đã chọn, thời điểm bắt đầu, hạn nộp và thời điểm hoàn tất. Chỉ có một lượt chưa nộp trên mỗi cặp học viên và nội dung. Kết quả được tính từ cùng bản chụp khi truy vấn lại.
- Từ vựng TOPIK I và II dùng lại `categories`, `words`, `word_meanings`, `word_examples` và `word_categories`.

## Giai đoạn 7

- `offline_review_packs` liên kết một phiên `OFFLINE` đã chốt với phiên bản bộ và hạn gói. Phiên này dùng lại `study_session_cards.progress_version` để đối chiếu từng thẻ và không chiếm phiên ôn trực tuyến đang mở.
- `review_logs.client_created_at` ghi thời điểm thiết bị tạo lượt offline. `reviewed_at` và lịch SRS dùng thời điểm máy chủ chấp nhận lượt. Khóa `event_id` và phiên bản tiến độ bảo vệ việc phát lại và xung đột nhiều thiết bị.
- Drift lưu gói và lượt chờ theo tài khoản Firebase và địa chỉ backend. Native dùng SQLite. Web dùng SQLite WASM với vùng lưu trữ của trình duyệt. Service worker chỉ cache mã ứng dụng và tài nguyên tĩnh. Không đưa phản hồi API học viên vào Cache Storage.
- Nhập từ dùng lại `learning_imports` để xử lý yêu cầu lặp, cùng các bảng từ vựng và thẻ hiện có.
