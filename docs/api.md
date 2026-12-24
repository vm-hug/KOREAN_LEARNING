# REST API

Dùng JSON UTF-8, UUID và tiền tố `/api/v1`. Tất cả endpoint nghiệp vụ nhận `Authorization: Bearer <Firebase ID token>`. Health và Swagger local có đường dẫn riêng.

| Phương thức và đường dẫn | Dữ liệu và quyền |
| --- | --- |
| `GET /actuator/health` | Trạng thái Spring Boot và DB |
| `POST /api/v1/auth/sync` | Tạo hoặc đồng bộ hồ sơ theo Firebase UID, trả hồ sơ |
| `GET /api/v1/me` | Đọc hồ sơ của phiên hiện tại |
| `PATCH /api/v1/me` | `displayName`, `level` |
| `GET /api/v1/me/settings` | Đọc cài đặt cá nhân |
| `PATCH /api/v1/me/settings` | `dailyNewLimit` 1–100, `dailyMinutesGoal` 1–180, múi giờ IANA, `remindersEnabled` |
| `PUT /api/v1/me/avatar` | `mediaId` của ảnh AVATAR thuộc phiên hoặc `null` để gỡ |
| `POST /api/v1/media?purpose=AVATAR` | Multipart `file` PNG/JPEG, tối đa 10 MB và 16 MP. Dùng purpose DECK_COVER cho ảnh bìa bộ thẻ |
| `GET /api/v1/media/{id}` | Metadata của ảnh thuộc người dùng |
| `GET /api/v1/media/{id}/content` | Nội dung ảnh riêng tư |
| `DELETE /api/v1/media/{id}` | Xóa ảnh sở hữu sau khi gỡ tham chiếu |
| `GET /api/v1/admin/session` | Phiên ADMIN hoặc CONTENT_MANAGER đã xác minh email |
| `GET /api/v1/admin/users` | ADMIN, tham số `q`, `page`, `size` |
| `PATCH /api/v1/admin/users/{id}` | ADMIN gửi `role` hoặc `status`, ghi audit khi có thay đổi |
| `GET /api/v1/admin/audit` | ADMIN đọc audit, tham số `page` và `size` |

Trình độ nhận `BEGINNER`, `INTERMEDIATE`, `ADVANCED`. Vai trò nhận `USER`, `CONTENT_MANAGER`, `ADMIN`. Trạng thái nhận `ACTIVE` hoặc `SUSPENDED`. Phân trang bắt đầu từ 0, kích thước tối đa 100.

Lỗi nghiệp vụ trả `code`, `message`, `fieldErrors` và `requestId`. Các trường hợp chính gồm 401 token thiếu/sai, 403 thiếu quyền, 404 media không thuộc yêu cầu, 409 ảnh đang được sử dụng và 422 ảnh hoặc dữ liệu không hợp lệ. Xem OpenAPI tại `/v3/api-docs` trên profile local.

## Kho từ và bộ thẻ

Các đường dẫn dưới đây dùng tiền tố `/api/v1`. Phân trang trả `items`, `page`, `size`, `total`.

| Phương thức và đường dẫn | Dữ liệu và quyền |
| --- | --- |
| `GET /categories` | Danh sách chủ đề |
| `GET /words` | Tìm `q` tiếng Hàn hoặc tiếng Việt, lọc `level`, `pos`, `category`, `favorites` |
| `GET /words/{id}` | Từ, từng nghĩa, ví dụ và chủ đề |
| `POST /words` · `PATCH /words/{id}` · `DELETE /words/{id}` | Tạo, sửa, lưu trữ từ thuộc học viên |
| `POST/DELETE /me/favorites/words/{id}` | Đánh dấu hoặc bỏ yêu thích |
| `GET /decks` · `GET /catalog/decks` | Thư viện hoặc catalog. Lọc `q`, `category` và phân trang |
| `GET /decks/{id}` · `GET /decks/{id}/cover` | Thông tin bộ và ảnh bìa khi có quyền xem |
| `POST /decks` · `PATCH/DELETE /decks/{id}` | Tạo, sửa, lưu trữ bộ cá nhân |
| `POST /decks/{id}/copy` | Sao chép bộ đã xuất bản, miễn phí và cho phép sao chép. Trả bộ riêng mới |
| `GET/POST /decks/{id}/cards` | Danh sách thẻ theo thứ tự, hoặc thêm thẻ |
| `PATCH/DELETE /decks/{id}/cards/{cardId}` | Sửa vị trí bắt đầu từ 0, hoặc gỡ liên kết với bộ |
| `POST/DELETE /me/decks/{id}` | Lưu hoặc bỏ lưu bộ. Khi gửi POST có thể truyền `{"favorite": true}` |
| `/admin/words` · `/admin/decks` | Staff xem, tạo và sửa nội dung chung. Các API thẻ dùng cùng cấu trúc đường dẫn với bộ cá nhân |
| `PATCH /admin/words/{id}/publication` · `PATCH /admin/decks/{id}/publication` | `{"status":"IN_REVIEW"}` gửi duyệt. ADMIN xuất bản bằng `PUBLISHED` hoặc lưu trữ bằng `ARCHIVED` |
| `POST /admin/categories` | Staff thêm chủ đề với `name` và `slug` |

Ví dụ `POST /words`

```json
{
  "hangul": "연습",
  "pos": "NOUN",
  "level": "BEGINNER",
  "meanings": ["luyện tập"],
  "examples": [{"sentenceKo": "매일 연습해요.", "translationVi": "Tôi luyện tập mỗi ngày."}]
}
```

Sau khi tạo bộ với `{"title":"Từ vựng hôm nay","level":"BEGINNER"}`, gửi `POST /decks/{id}/cards` với `wordId`, `meaningId` lấy từ chi tiết từ và `direction` là `KO_VI` hoặc `VI_KO`. Thẻ tự nhập cần `front`, `back` và `direction`. Admin có thể bật `preview` cho từng thẻ. Admin chọn `visibility` là `PUBLIC` (dùng liên kết) hoặc `PUBLISHED_CATALOG` (hiển thị trong catalog). Cờ `allowCopy` áp dụng cho bộ miễn phí. Nhật ký quản trị ghi tác giả, nội dung, trạng thái trước/sau và thời điểm chuyển trạng thái xuất bản. Bộ trả phí chỉ trả tối đa 3 thẻ đã đánh dấu xem thử từ endpoint học viên, và API mở phiên ôn trả 404 cho bộ này.

## Ôn tập và lịch học

| Phương thức và đường dẫn | Dữ liệu và quyền |
| --- | --- |
| `GET /review/queue` | Ưu tiên thẻ đến hạn rồi tới thẻ mới theo hạn mức. Có thể dùng `deckId` và `limit` |
| `POST /study-sessions` | Có thể truyền `deckId`, `order`, `direction` hoặc `mistakeCardId`. Trả phiên đang mở nếu có |
| `GET /study-sessions/{id}` · `POST /study-sessions/{id}/complete` | Nạp lại phiên hoặc hoàn tất và lấy tổng kết |
| `POST /reviews` | Gửi `sessionId`, `cardId`, `rating`, `eventId`, `baseVersion`, `durationMs` tùy chọn. Trả `dueAt`, trạng thái và phiên bản mới |
| `GET /me/stats?period=WEEK` | `DAY`, `WEEK`, `MONTH` theo múi giờ hồ sơ |
| `GET /me/mistakes` | Sổ lỗi có phân trang |
| `GET/POST /reminders` · `PATCH/DELETE /reminders/{id}` | Quản lý lịch theo ngày trong tuần và giờ địa phương |
| `GET/PUT /reminders/preferences` | Công tắc nhắc học, `quietStart`, `quietEnd` |
| `GET /me/notifications` | Hộp thư nhắc học |
| `POST /me/devices` · `DELETE /me/devices/{id}` | Đăng ký Firebase Installation ID qua `fid`, `platform` WEB, ANDROID hoặc IOS. Xóa đăng ký của phiên hiện tại bằng `id` trả về |

Ví dụ `POST /reminders`

```json
{"localTime":"19:30","weekdays":[1,3,5],"enabled":true}
```

Thứ Hai là 1, Chủ Nhật là 7. Múi giờ lấy từ `/me/settings`. Lịch cần cả cài đặt nhắc học chung và cờ `enabled`. Giờ yên lặng dời lượt nhắc đến thời điểm kết thúc khung giờ này.

Ví dụ `POST /reviews`

```json
{
  "sessionId": "a72dc5e4-a8db-4697-a536-61f53c418dc9",
  "cardId": "6ab4b2a4-5276-42be-a3c1-eba53f51bbb0",
  "rating": "AGAIN",
  "eventId": "6fd4c04b-bdea-4405-bf28-4c60da77a992",
  "baseVersion": 0,
  "durationMs": 2500
}
```

`rating` nhận `AGAIN`, `HARD`, `GOOD`, `EASY`. Sau lỗi mạng, gửi lại cùng `eventId` và nội dung đánh giá. HTTP 409 yêu cầu nạp lại phiên trước khi cập nhật, xem [ADR ôn tập](adr/0003-srs-strategy.md).

## Quét văn bản và gia sư

Các đường dẫn dùng tiền tố `/api/v1`. Gửi Firebase ID token của học viên. Dữ liệu quét và hội thoại theo owner. Gemini thật yêu cầu `consent: true` cho thao tác gửi nội dung học tới nhà cung cấp.

| Phương thức và đường dẫn | Dữ liệu và quyền |
| --- | --- |
| `POST /scans` | JSON `text, history, onDevice` tạo bản văn. Multipart `file` PNG/JPEG cùng tham số `history, consent` tạo tác vụ nhận diện |
| `GET /scans/sample-image` · `POST /scans/demo` | Ảnh mẫu. Điểm chạy OCR mô phỏng chỉ khả dụng khi provider là demo |
| `GET /scans` · `GET /scans/{id}` · `DELETE /scans/{id}` | Lịch sử đã bật theo trang, chi tiết gồm văn bản/revision/trạng thái, xóa bản quét |
| `PATCH /scans/{id}/text` | `revision, text` chỉnh văn bản, tăng revision và gỡ kết quả cũ |
| `POST /scans/{id}/analyze` | `revision, consent` yêu cầu dịch và gợi ý từ. Trả 202 cùng `jobId` trong lúc xử lý |
| `POST /scans/{id}/candidates` | `revision, startOffset, endOffset, consent` phân tích thêm phần bôi đen |
| `PATCH /scans/{id}/candidates/{candidateId}` | `revision, word` xác nhận chỉnh nghĩa, nguyên thể hoặc ví dụ cho cùng vùng chọn |
| `POST /scans/{id}/save` | `revision, requestId, candidateIds`, tùy chọn `target`. Ghi toàn bộ từ và thẻ trong một giao dịch |
| `GET /ai/usage` | Provider, model, hạn mức còn lại hôm nay theo UTC và cờ dùng dịch vụ ngoài |
| `GET/POST /ai/conversations` | Danh sách theo trang, hoặc tạo với `title, level, scenario` |
| `GET/PATCH/DELETE /ai/conversations/{id}` | Xem hội thoại, đổi tên hoặc xóa |
| `POST /ai/conversations/{id}/messages` | `requestId, text, consent`. Gửi lại cùng mã và nội dung không tạo tin nhắn trùng |
| `POST /ai/conversations/{id}/messages/{messageId}/save` | `requestId, index`, tùy chọn `edited, target`. Xác nhận lưu từ gợi ý |
| `POST /ai/quiz-drafts` | `deckId, count, consent`. Tạo 1–5 câu nháp từ bộ có quyền học, gồm đáp án và lời giải để người học kiểm tra |

Một bản quét mới từ văn bản có thể được gửi bằng `{"text":"학교에 갔어요.","history":true,"onDevice":false}`. Dùng `GET /scans/{id}` để xem trạng thái `PROCESSING`, `READY` hoặc `FAILED`. Mỗi lần sửa văn bản gửi revision đang thấy. HTTP 409 báo revision hoặc yêu cầu đã thay đổi. Khi đã có kết quả, mỗi candidate chứa đúng vùng `[startOffset,endOffset)` tính theo UTF-16. Có thể đặt `target` thành `{"newDeckTitle":"Từ bản quét","reverse":false}`, hoặc truyền `deckId` của bộ cá nhân đang sửa được. Bỏ `target` để chỉ lưu từ.

Ví dụ mở hội thoại `{"title":"Ở nhà hàng","level":"BEGINNER","scenario":"RESTAURANT"}`. Các tình huống còn lại là `AIRPORT`, `FRIENDS`, `TEACHER`, `DECK_PRACTICE`. Hạn mức hết trả 429. Provider bị gián đoạn hoặc trả sai schema cho phép thử lại. Backend giữ tin nhắn đã gửi và chỉ chấp nhận trả lời khớp với lần xử lý hiện tại.
