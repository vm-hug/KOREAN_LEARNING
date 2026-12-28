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
| `GET /api/v1/admin/dashboard` | ADMIN xem hoạt động, thời lượng ôn và xếp hạng theo `days` (1, 7, 30), `page` và `size` |
| `GET /api/v1/admin/users` | ADMIN, tham số `q`, `page`, `size` |
| `PATCH /api/v1/admin/users/{id}` | ADMIN gửi `role` hoặc `status`, ghi audit khi có thay đổi |
| `GET /api/v1/admin/audit` | ADMIN đọc audit, tham số `page` và `size` |

Trình độ nhận `BEGINNER`, `INTERMEDIATE`, `ADVANCED`. Vai trò nhận `USER`, `CONTENT_MANAGER`, `ADMIN`. Trạng thái nhận `ACTIVE` hoặc `SUSPENDED`. Phân trang bắt đầu từ 0, kích thước tối đa 100.

Báo cáo dashboard mặc định 7 ngày và 10 học viên mỗi trang. Khoảng ngày tính theo `Asia/Ho_Chi_Minh`, gồm ngày hiện tại. Hoạt động gồm lượt ôn flashcard và bài đã nộp trong luyện kỹ năng, luyện viết, kiểm tra tuần và TOPIK. Thời lượng tính từ lượt ôn flashcard. Mỗi ngày đạt mục tiêu khi tổng thời lượng ôn bằng hoặc vượt mục tiêu phút hiện tại của học viên. Bảng xếp hạng gồm các tài khoản học viên đang hoạt động có dữ liệu trong kỳ và ưu tiên số ngày đạt, số ngày có học, rồi thời lượng ôn. Khi các chỉ số bằng nhau, thứ tự theo ID giúp giữ phân trang ổn định.

Lỗi nghiệp vụ trả `code`, `message`, `fieldErrors` và `requestId`. Các trường hợp chính gồm 401 token thiếu/sai, 403 thiếu quyền, 404 media không thuộc yêu cầu, 409 ảnh đang được sử dụng và 422 ảnh hoặc dữ liệu không hợp lệ. Xem OpenAPI tại `/v3/api-docs` trên profile local.

## Kho từ và bộ thẻ

Các đường dẫn dưới đây dùng tiền tố `/api/v1`. Phân trang trả `items`, `page`, `size`, `total`.

| Phương thức và đường dẫn | Dữ liệu và quyền |
| --- | --- |
| `GET /categories` | Danh sách chủ đề |
| `GET /words` | Tìm `q` tiếng Hàn, phiên âm hoặc tiếng Việt, lọc `level`, `pos`, `category`, `favorites`, `saved` |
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
| `GET /study-sessions/{id}` · `POST /study-sessions/{id}/complete` | Nạp lại phiên hoặc hoàn tất và lấy tổng kết. Thẻ đang chờ có `romanization` và tọa độ UTF-16 tùy chọn `exampleHighlightStart`, `exampleHighlightEnd` trong `exampleKo` |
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
| `POST /scans/{id}/candidates/selection` | Cùng tham số vùng bôi đen, trả `candidates` gồm từng từ hoặc cụm có nghĩa trong vùng |
| `PATCH /scans/{id}/candidates/{candidateId}` | `revision, word` xác nhận chỉnh nghĩa, nguyên thể hoặc ví dụ cho cùng vùng chọn |
| `POST /scans/{id}/save` | `revision, requestId, candidateIds`, tùy chọn `target`. Ghi toàn bộ từ và thẻ trong một giao dịch |
| `GET /ai/usage` | Provider, model, hạn mức còn lại hôm nay theo UTC và cờ dùng dịch vụ ngoài |
| `GET/POST /ai/conversations` | Danh sách theo trang, hoặc tạo với `title, level, scenario` |
| `GET/PATCH/DELETE /ai/conversations/{id}` | Xem hội thoại, đổi tên hoặc xóa |
| `POST /ai/conversations/{id}/messages` | `requestId, text, consent`. Gửi lại cùng mã và nội dung không tạo tin nhắn trùng |
| `POST /ai/conversations/{id}/messages/{messageId}/save` | `requestId, index`, tùy chọn `edited, target`. Xác nhận lưu từ gợi ý |
| `POST /ai/quiz-drafts` | `deckId, count, consent`. Tạo 1–5 câu nháp từ bộ có quyền học, gồm đáp án và lời giải để người học kiểm tra |
| `POST /ai/quiz-drafts/practice` | Cùng dữ liệu tạo đề, trả đề cá nhân với mã đề, câu hỏi và lựa chọn để làm thử |
| `GET /ai/quiz-drafts` | Danh sách đề đã lưu của học viên, dùng `page` và `size` |
| `GET /ai/quiz-drafts/{id}` · `PUT /ai/quiz-drafts/{id}/saved` | Mở đề để làm hoặc lưu vào Đề đã lưu |
| `POST /ai/quiz-drafts/{id}/submit` | Gửi `{"answers":[0,2]}` theo thứ tự câu, máy chủ trả điểm, đáp án đúng và lời giải |

Đề luyện tập cần quyền học bộ thẻ gốc khi tạo, mở, lưu và nộp bài. Đề chưa lưu hết hạn sau một ngày. Đề đã lưu có thể mở lại và làm nhiều lượt. Hội thoại Gia sư trả `suggestionReadings` khớp theo thứ tự với `suggestions`. Khi lưu gợi ý, Kho từ ghi phiên âm nguyên thể.

Một bản quét mới từ văn bản có thể được gửi bằng `{"text":"학교에 갔어요.","history":true,"onDevice":false}`. Dùng `GET /scans/{id}` để xem trạng thái `PROCESSING`, `READY` hoặc `FAILED`. Mỗi lần sửa văn bản gửi revision đang thấy. HTTP 409 báo revision hoặc yêu cầu đã thay đổi. Khi đã có kết quả, mỗi candidate chứa đúng vùng `[startOffset,endOffset)` tính theo UTF-16. Có thể đặt `target` thành `{"newDeckTitle":"Từ bản quét","reverse":false}`, hoặc truyền `deckId` của bộ cá nhân đang sửa được. Bỏ `target` để chỉ lưu từ.

Gợi ý có `surfaceRomanization` cho mặt chữ trong bản quét và `romanization` cho nguyên thể. Dấu gạch nối phân tách các âm tiết, dấu cách phân tách các từ. Khi lưu vào Kho từ, hệ thống lưu phiên âm nguyên thể và chỉ bổ sung phiên âm còn trống cho từ cá nhân trùng khớp. Các gợi ý của vùng bôi đen dùng cùng định dạng và tọa độ UTF-16 so với toàn văn.

Từ lưu từ bản quét, Gia sư hoặc luồng nhập tệp xuất hiện trong `GET /words?saved=true` của chính học viên. Gắn lại cùng một từ giữ một mục Đã lưu kể cả khi dùng chung từ của catalog hoặc thêm vào nhiều bộ thẻ. Mục Đã lưu vẫn tồn tại sau khi xóa bản quét hoặc hội thoại. `GET /words` tiếp tục trả từ theo quyền và bộ lọc mặc định.

Ví dụ mở hội thoại `{"title":"Ở nhà hàng","level":"BEGINNER","scenario":"RESTAURANT"}`. Các tình huống còn lại là `AIRPORT`, `FRIENDS`, `TEACHER`, `DECK_PRACTICE`. Hạn mức hết trả 429. Provider bị gián đoạn hoặc trả sai schema cho phép thử lại. Backend giữ tin nhắn đã gửi và chỉ chấp nhận trả lời khớp với lần xử lý hiện tại.

## Giai đoạn 4

Các API dưới đây dùng tiền tố `/api/v1` và Firebase ID token.

| Endpoint | Hợp đồng |
| --- | --- |
| `GET /writing/templates` | `deckId` hoặc `text` tùy chọn. Kiểm quyền học bộ thẻ. Trả mẫu Hangul dạng đường viền ký tự |
| `POST /writing/attempts` | `eventId, deckId?, text, characterCount`. Lưu hoàn thành và trả cùng kết quả nếu gửi lại cùng dữ liệu |
| `POST /writing/worksheets` | `deckId?, text?, repetitions, cellMm`. Trả PDF A4 có font Hangul nhúng |
| `GET /exercises?skill=LISTENING` | Có thể lọc thêm `level`. Các loại hỗ trợ gồm `LISTENING`, `SENTENCE`, `GRAMMAR` |
| `GET /exercises/{id}` | Trả đề và thẻ xếp câu đã đảo thứ tự. Đáp án và lời giải nằm ở backend |
| `GET /exercises/{id}/audio?version=1` | Trả WAV với `Cache-Control: no-store`. Audio thiếu trả `503 SKILL_AUDIO_UNAVAILABLE` |
| `POST /exercises/{id}/attempts` | `eventId, version` và một trong `text` hoặc `tokenIds`. Trả kết quả, đáp án, giải thích và vị trí khác biệt. Nội dung đã đổi hoặc dùng lại event khác dữ liệu trả 409 |
| `GET /grammar/lessons` | Trả bài đã xuất bản, từ để tra cứu và tiến độ. Lọc theo `level` |
| `GET /grammar/lessons/{id}` · `POST /grammar/lessons/{id}/complete` | Trả ví dụ và bài tập. Đánh dấu hoàn thành khi đã giải đúng các bài tập đã xuất bản của phiên bản hiện tại |
| `GET /quizzes/weekly` · `POST /quizzes/weekly` | GET xem trạng thái hoặc đề có sẵn. POST tạo snapshot từ từ đã ôn trong tuần địa phương. Trả `NOT_ENOUGH`, `MINI` hoặc `READY` |
| `POST /quizzes/{id}/attempts` · `GET /quiz-attempts/{id}` | Bắt đầu hoặc mở lại bài của chính người học. Các câu hỏi có ID lựa chọn nhưng chưa trả đáp án |
| `POST /quiz-attempts/{id}/submit` | `answers` là object ánh xạ ID câu hỏi sang ID lựa chọn hoặc chuỗi tiếng Hàn. Chấm tại backend. Gửi lại nguyên payload trả kết quả cũ, đổi payload sau khi nộp trả 409 |
| `GET /quizzes/history` · `GET /quiz-mistakes` · `GET /skill-mistakes` | Kết quả tuần và sổ lỗi của chính học viên. Hai API sổ lỗi nhận `page, size` |
| `GET/POST /admin/grammar` · `GET/POST /admin/exercises` | Nhân viên liệt kê hoặc tạo nội dung nháp. DTO dành cho staff có đáp án và phiên bản |
| `PUT /admin/grammar/{id}` · `PUT /admin/exercises/{id}` | Chỉnh bản nháp theo `version`. `PATCH …/{id}/status` gửi duyệt, xuất bản hoặc lưu trữ theo vai trò |
| `POST /admin/exercises/{id}/audio?version=…` | Upload multipart `file` là WAV PCM 16 bit. Endpoint `/audio/synthesize` ở cùng tài nguyên dùng Google Cloud TTS khi được cấu hình |

Bài nghe bỏ qua khoảng trắng và dấu câu sau khi chuẩn hóa NFC. Các biến thể diễn đạt cần có trong danh sách đáp án của người soạn. Kết quả sai được lưu riêng khỏi điểm ôn flashcard. Mẫu luyện viết ghi hoàn thành theo ký tự và dùng đường viền font làm hướng dẫn.

## Giai đoạn 5

API thương mại có tiền tố `/api/v1`. API học viên dùng Firebase ID token và kiểm tra chủ sở hữu đơn. API quản trị yêu cầu role ADMIN và email đã xác minh.

| Endpoint | Hợp đồng |
| --- | --- |
| `GET /products?deckId=…` | Sản phẩm đang bán của bộ đã xuất bản, giá VND theo đồng, quyền đã mua và trạng thái checkout |
| `POST /orders` | `requestId, productId`, tùy chọn `returnChannel` (`WEB` mặc định hoặc `MOBILE`). Backend giữ snapshot giá/tên và gắn cổng thanh toán. Trả lại đơn cho mã yêu cầu đã dùng. Với VNPay Sandbox trả `checkoutUrl` đã ký khi đơn đang chờ |
| `GET /orders` · `GET /orders/{id}` | Lịch sử phân trang và trạng thái đơn của học viên |
| `POST /payments/verify` | `orderId`. Fake đọc trạng thái đã lưu ở adapter. VNPay Sandbox truy vấn QueryDr ngoài transaction cấp quyền, kiểm tra chữ ký và đối chiếu số tiền |
| `POST /payments/mock/orders/{id}` | `outcome` là `PAID`, `FAILED` hoặc `CANCELED`. Chỉ dùng với `FAKE_DEMO` và đơn của chính học viên |
| `GET /payments/vnpay/return` | Kiểm tra tham số ký do VNPay chuyển về, đối chiếu QueryDr đối với thanh toán thành công (fallback xác nhận bằng callback có chữ ký HMAC-SHA512 nếu QueryDr lỗi tạm thời). Đơn `WEB` trả `303` về trang đơn hàng; đơn `MOBILE` trả trang HTML chuyển hướng về deep link `hochan://app/purchases/{id}` trên iOS/Android |
| `GET /webhooks/payments/vnpay` | IPN VNPay, chữ ký HMAC-SHA512 theo tài liệu v2.1.0. Trả `RspCode` và `Message` theo giao thức của VNPay |
| `POST /webhooks/payments/mock` | Chỉ local/test. Nhận `eventId, orderId` và header `X-Payment-Timestamp`, `X-Payment-Signature`. HMAC-SHA256 trên timestamp, dấu chấm và body thô. Đối chiếu kết quả thật của adapter mô phỏng |
| `POST /payments/restore` · `GET /me/entitlements` | Xác minh lại giao dịch của tài khoản và liệt kê quyền ACTIVE hoặc REVOKED |
| `GET/POST /admin/products` · `PUT /admin/products/{id}` | Quản lý sản phẩm theo bộ trả phí, giá nguyên đồng, mã cổng và phiên bản cập nhật |
| `GET /admin/orders` · `GET /admin/commerce/revenue` | Duyệt đơn theo trạng thái, xem doanh thu theo cổng và tiền tệ từ payment đã xác minh |
| `POST /admin/commerce/mock/orders/{id}/refund` | Hoàn giao dịch mô phỏng, thu hồi quyền liên quan, ghi audit |
| `POST /admin/commerce/vnpay/orders/{id}/verify` | Truy vấn trạng thái VNPay Sandbox. Thu hồi quyền nếu kết quả có chữ ký xác nhận hoàn toàn phần |

Provider transaction ID và event ID được kiểm tra trùng ở PostgreSQL. Snapshot quiz có tham chiếu bộ Premium để quyền được kiểm tra lại khi mở đề hoặc sổ lỗi. Bộ đã mua tham gia thư viện, hàng đợi ôn, luyện viết và tạo đề như các bộ có quyền học. Mua bộ giữ nguyên quota AI/OCR của tài khoản.

## Giai đoạn 6

| Endpoint | Hành vi |
| --- | --- |
| `GET /api/v1/stories` · `GET /api/v1/stories/{id}` | Catalog đã xuất bản, lọc trình độ và trả tiến độ riêng theo học viên. Chi tiết gồm câu Hàn–Việt và từ gợi ý |
| `PUT /api/v1/stories/{id}/progress` | Nhận `version` và `paragraphsRead`. Tiến độ của cùng phiên bản chỉ tăng |
| `POST /api/v1/stories/{id}/words` | Nhận `version` và chỉ số `paragraph`, `word` bắt đầu từ 0. Có thể thêm `deckId` bộ cá nhân và `reverse` để lưu thẻ. Gửi lại cùng lựa chọn dùng từ và thẻ hiện có |
| `GET /api/v1/stories/{id}/audio?version=…` | Trả WAV có xác thực, kiểm tra phiên bản và trạng thái xuất bản |
| `GET /api/v1/topik/exams` · `GET /api/v1/topik/exams/{id}` | Catalog lọc `band=1` hoặc `2`. Chi tiết trả 20 lượt làm gần nhất của người gọi |
| `POST /api/v1/stories/{id}/attempts` · `POST /api/v1/topik/exams/{id}/attempts` | Bắt đầu hoặc mở lại một lượt chưa nộp. Đề được lưu theo phiên bản cùng hạn nộp phía máy chủ |
| `GET /api/v1/practice-attempts/{id}` · `PUT /api/v1/practice-attempts/{id}/answer` · `POST /api/v1/practice-attempts/{id}/submit` | Kiểm tra chủ lượt làm. Lưu lựa chọn `question` và `option` theo chỉ số từ 0. Trả điểm, kỹ năng và giải thích sau khi nộp hoặc hết giờ. Nộp lại trả kết quả đã lưu |
| `GET /api/v1/admin/practice-materials?kind=…` · `GET /api/v1/admin/practice-materials/{id}` | Danh sách phân trang theo `STORY` hoặc `TOPIK`, người soạn chỉ thấy nội dung mình phụ trách |
| `POST /api/v1/admin/practice-materials` · `PUT /api/v1/admin/practice-materials/{id}` | Tạo hoặc sửa bản nháp với nguồn nội dung, đoạn đọc và câu hỏi. Đề TOPIK có cấp đề và thời lượng |
| `POST /api/v1/admin/practice-materials/{id}/audio?version=…` · `PATCH /api/v1/admin/practice-materials/{id}/status` | Tải WAV vào bản nháp truyện. Chuyển trạng thái có đối chiếu phiên bản, phân quyền và nhật ký xuất bản |

## Giai đoạn 7

| Endpoint | Hành vi |
| --- | --- |
| `POST /api/v1/review/offline-packs` | Nhận `deckId`, trả tối đa 30 thẻ cùng phiên bản tiến độ, thời điểm cấp và hạn gói. Bộ miễn phí cần quyền sao chép. Bộ Premium cần quyền mua còn hiệu lực |
| `GET /api/v1/review/offline-packs/{id}/status` | Kiểm tra chủ gói, phiên bản bộ, hạn sử dụng và quyền hiện tại |
| `POST /api/v1/review/offline-packs/{id}/events` | Nhận `eventId`, `cardId`, `rating`, `baseVersion`, `clientCreatedAt` và `durationMs` tùy chọn. Gửi lại cùng lượt trả kết quả đã lưu. Máy chủ tính hạn ôn theo thời điểm ghi, từ chối thẻ đã đổi phiên bản hoặc hết quyền. Sau khi gói hết hạn, lượt đã làm trong hạn còn tối đa 30 ngày để gửi nếu quyền hiện vẫn hợp lệ |
| `POST /api/v1/vocabulary-imports/preview` | Multipart CSV UTF-8 hoặc XLSX với `file`, `header`, `separator` và `sheet`. Trả cột và các dòng để người dùng ghép cột |
| `POST /api/v1/vocabulary-imports/check` | Nhận các dòng đã ghép cột và trả `VALID`, `DUPLICATE` hoặc `INVALID` theo số dòng |
| `POST /api/v1/vocabulary-imports` | Lưu dòng hợp lệ với `requestId`, chọn kho từ, bộ cá nhân hoặc bộ cá nhân mới. Dùng từ sẵn có khi trùng và trả lại kết quả cũ khi gửi lại đúng yêu cầu |
| `GET /api/v1/decks/{id}/vocabulary.pdf` | Xuất PDF từ bộ cá nhân hoặc bộ miễn phí cho phép sao chép, tối đa 200 thẻ |
