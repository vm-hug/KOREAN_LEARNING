INSERT INTO practice_materials(id,kind,title,level,topic,source,minutes,topik_band,status,paragraphs,questions)
VALUES
(
    '66000000-0000-4000-8000-000000000101','STORY','Một ngày mưa ở thư viện','BEGINNER','Sinh hoạt',
    'Truyện và câu hỏi tự biên soạn cho dự án Học Hàn.',NULL,NULL,'PUBLISHED',
    '[
        {"sentences":[{"korean":"토요일에 비가 왔어요.","vietnamese":"Thứ Bảy trời mưa."},{"korean":"민지는 우산을 쓰고 도서관에 갔어요.","vietnamese":"Minji che ô và đi đến thư viện."}],"words":[{"korean":"우산","vietnamese":"cái ô"},{"korean":"도서관","vietnamese":"thư viện"}]},
        {"sentences":[{"korean":"도서관에서 친구를 만났어요.","vietnamese":"Cô ấy gặp bạn ở thư viện."},{"korean":"두 사람은 창가에 앉아서 책을 읽었어요.","vietnamese":"Hai người ngồi bên cửa sổ và đọc sách."}],"words":[{"korean":"창가","vietnamese":"chỗ bên cửa sổ"},{"korean":"책","vietnamese":"sách"}]}
    ]',
    '[
        {"skill":"READING","prompt":"Minji đi đâu vào thứ Bảy?","options":["Đến thư viện","Đến trường","Về nhà bạn"],"correctIndex":0,"explanation":"도서관에 갔어요 nghĩa là đã đi đến thư viện."},
        {"skill":"READING","prompt":"Hai người làm gì bên cửa sổ?","options":["Ăn cơm","Đọc sách","Viết thư"],"correctIndex":1,"explanation":"책을 읽었어요 nghĩa là đã đọc sách."}
    ]'
),
(
    '66000000-0000-4000-8000-000000000102','STORY','Bữa tối đầu tiên ở nhà mới','INTERMEDIATE','Gia đình',
    'Truyện và câu hỏi tự biên soạn cho dự án Học Hàn.',NULL,NULL,'PUBLISHED',
    '[
        {"sentences":[{"korean":"이사를 마치고 보니 냉장고에 달걀과 파밖에 없었어요.","vietnamese":"Sau khi chuyển nhà xong, tôi mới thấy trong tủ lạnh chỉ có trứng và hành."},{"korean":"그래도 동생과 함께 달걀볶음밥을 만들었어요.","vietnamese":"Dù vậy, tôi vẫn cùng em làm cơm chiên trứng."}],"words":[{"korean":"냉장고","vietnamese":"tủ lạnh"},{"korean":"볶음밥","vietnamese":"cơm chiên"}]},
        {"sentences":[{"korean":"식탁이 아직 도착하지 않아서 바닥에 앉아 먹었어요.","vietnamese":"Vì bàn ăn chưa được giao tới, chúng tôi ngồi dưới sàn ăn."},{"korean":"불편했지만 오래 기억에 남을 저녁이었어요.","vietnamese":"Tuy bất tiện, đó là một bữa tối sẽ còn đọng lại lâu trong ký ức."}],"words":[{"korean":"식탁","vietnamese":"bàn ăn"},{"korean":"기억","vietnamese":"ký ức"}]}
    ]',
    '[
        {"skill":"READING","prompt":"Vì sao hai anh em ngồi dưới sàn ăn?","options":["Tủ lạnh bị hỏng","Bàn ăn chưa tới","Không còn cơm"],"correctIndex":1,"explanation":"식탁이 아직 도착하지 않아서 nghĩa là vì bàn ăn vẫn chưa tới."}
    ]'
),
(
    '66000000-0000-4000-8000-000000000201','TOPIK','TOPIK I · Đề luyện ngắn số 1','BEGINNER','Sinh hoạt',
    'Câu hỏi tự biên soạn. Điểm dùng để luyện tập, không quy đổi điểm thi thật.',8,1,'PUBLISHED','[]',
    '[
        {"skill":"VOCABULARY","prompt":"Điền từ phù hợp vào chỗ trống.","passage":"책을 빌리려고 (     )에 갔어요.","options":["도서관","병원","은행","공원"],"correctIndex":0,"explanation":"도서관 là thư viện, nơi có thể mượn sách."},
        {"skill":"GRAMMAR","prompt":"Chọn trợ từ phù hợp.","passage":"저는 아침에 물(     ) 마셔요.","options":["이","을","에서","와"],"correctIndex":1,"explanation":"물을 dùng trợ từ tân ngữ 을 sau danh từ có phụ âm cuối."},
        {"skill":"READING","prompt":"Khi nào quán bán bánh?","passage":"이 가게는 오전 아홉 시에 문을 엽니다. 빵은 열 시부터 팝니다.","options":["8 giờ","9 giờ","10 giờ","11 giờ"],"correctIndex":2,"explanation":"열 시부터 팝니다 nghĩa là bán từ 10 giờ."},
        {"skill":"VOCABULARY","prompt":"Trong cụm 처리가 빠르다, từ nào gần nghĩa nhất với 빠르다?","options":["느리다","이르다","가깝다","신속하다"],"correctIndex":3,"explanation":"신속하다 nghĩa là nhanh chóng, phù hợp khi nói về tốc độ xử lý."},
        {"skill":"GRAMMAR","prompt":"Chọn đuôi câu diễn tả mong muốn.","passage":"이번 주말에 바다에 (     ).","options":["가고 싶어요","가고 있어요","가고 왔어요","가고 없어요"],"correctIndex":0,"explanation":"Đuôi -고 싶어요 diễn tả điều người nói muốn làm."},
        {"skill":"READING","prompt":"Chọn thông tin đúng.","passage":"수진 씨는 버스로 회사에 갑니다. 오늘은 버스가 늦어서 지하철을 탔습니다.","options":["Hôm nay Sujin đi xe buýt","Hôm nay Sujin đi tàu điện ngầm","Sujin làm việc ở ga tàu","Hôm nay Sujin nghỉ làm"],"correctIndex":1,"explanation":"지하철을 탔습니다 nghĩa là đã đi tàu điện ngầm."}
    ]'
),
(
    '66000000-0000-4000-8000-000000000202','TOPIK','TOPIK II · Đề luyện ngắn số 1','INTERMEDIATE','Học tập và công việc',
    'Câu hỏi tự biên soạn. Điểm dùng để luyện tập, không quy đổi điểm thi thật.',10,2,'PUBLISHED','[]',
    '[
        {"skill":"READING","prompt":"Vì sao trung tâm bắt đầu khóa học muộn một tuần?","passage":"강의실 공사가 예정보다 늦어져서 센터는 첫 수업을 다음 주로 미뤘다. 수업 시간과 강사는 그대로이다.","options":["Giảng viên đổi giờ","Phòng học sửa xong muộn hơn dự kiến","Học viên xin đổi lịch","Trung tâm đổi giảng viên"],"correctIndex":1,"explanation":"강의실 공사가 예정보다 늦어져서 nêu lý do phòng học thi công chậm hơn kế hoạch."},
        {"skill":"VOCABULARY","prompt":"Chọn từ phù hợp với ngữ cảnh.","passage":"이 도서관은 주민들이 책을 더 쉽게 빌릴 수 있도록 운영 시간을 (     )했다.","options":["거절","금지","연장","반납"],"correctIndex":2,"explanation":"운영 시간을 연장하다 nghĩa là kéo dài giờ hoạt động."},
        {"skill":"GRAMMAR","prompt":"Chọn cách nối câu thể hiện một việc xảy ra ngoài dự tính sau khi thử làm.","passage":"새로 나온 앱을 (     ) 생각보다 사용하기 쉬웠다.","options":["써 보니","쓰기 위해","쓰지 말고","쓰든지"],"correctIndex":0,"explanation":"-아/어 보니 giới thiệu điều nhận ra sau khi thử làm."},
        {"skill":"READING","prompt":"Ý chính của đoạn văn là gì?","passage":"공유 우산을 이용하는 사람이 많아졌지만 반납률은 낮았다. 그래서 구청은 반납 장소를 늘리고 우산마다 반납 안내를 붙였다.","options":["Nên ngừng chia sẻ ô","Ô dùng chung luôn được trả đúng hạn","Quận mở rộng nơi trả và bổ sung hướng dẫn","Người dân cần tự mua ô mới"],"correctIndex":2,"explanation":"Hai biện pháp là tăng chỗ trả ô và gắn hướng dẫn trả trên mỗi ô."}
    ]'
);

INSERT INTO categories(slug,name) VALUES ('topik-i','TOPIK I'),('topik-ii','TOPIK II')
ON CONFLICT (slug) DO NOTHING;

CREATE TEMP TABLE practice_seed_words ON COMMIT DROP AS
SELECT * FROM (VALUES
    ('topik-i','도서관','thư viện','NOUN','BEGINNER','도서관에서 책을 빌려요.','Tôi mượn sách ở thư viện.'),
    ('topik-i','우산','cái ô','NOUN','BEGINNER','비가 와서 우산을 써요.','Tôi che ô vì trời mưa.'),
    ('topik-i','빌리다','mượn','VERB','BEGINNER','친구에게 책을 빌려요.','Tôi mượn sách của bạn.'),
    ('topik-i','지하철','tàu điện ngầm','NOUN','BEGINNER','지하철로 학교에 가요.','Tôi đến trường bằng tàu điện ngầm.'),
    ('topik-ii','연장하다','kéo dài','VERB','INTERMEDIATE','도서관이 운영 시간을 연장했어요.','Thư viện đã kéo dài giờ hoạt động.'),
    ('topik-ii','반납하다','trả lại','VERB','INTERMEDIATE','내일까지 책을 반납해야 해요.','Tôi phải trả sách trước hết ngày mai.'),
    ('topik-ii','미루다','hoãn lại','VERB','INTERMEDIATE','회의를 다음 주로 미뤘어요.','Chúng tôi hoãn cuộc họp sang tuần sau.'),
    ('topik-ii','공유하다','chia sẻ','VERB','INTERMEDIATE','수업 자료를 친구와 공유했어요.','Tôi chia sẻ tài liệu học với bạn.')
) AS seed(band,ko,vi,pos,level,example_ko,example_vi);

INSERT INTO words(hangul,normalized_hangul,lemma,pos,level,primary_meaning,status,source)
SELECT ko,ko,ko,pos,level,vi,'PUBLISHED','SEED' FROM practice_seed_words
ON CONFLICT DO NOTHING;

INSERT INTO word_meanings(word_id,meaning_vi,normalized_meaning,sort_order)
SELECT w.id,s.vi,s.vi,0 FROM practice_seed_words s
JOIN words w ON w.owner_id IS NULL AND w.normalized_hangul=s.ko AND w.primary_meaning=s.vi AND w.status='PUBLISHED'
ON CONFLICT DO NOTHING;

INSERT INTO word_examples(word_id,sentence_ko,translation_vi,sort_order)
SELECT w.id,s.example_ko,s.example_vi,0 FROM practice_seed_words s
JOIN words w ON w.owner_id IS NULL AND w.normalized_hangul=s.ko AND w.primary_meaning=s.vi AND w.status='PUBLISHED'
WHERE NOT EXISTS (SELECT 1 FROM word_examples e WHERE e.word_id=w.id AND e.sentence_ko=s.example_ko);

INSERT INTO word_categories(word_id,category_id)
SELECT w.id,c.id FROM practice_seed_words s
JOIN categories c ON c.slug=s.band
JOIN words w ON w.owner_id IS NULL AND w.normalized_hangul=s.ko AND w.primary_meaning=s.vi AND w.status='PUBLISHED'
ON CONFLICT DO NOTHING;
