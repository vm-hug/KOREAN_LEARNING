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
