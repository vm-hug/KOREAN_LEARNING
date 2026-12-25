-- Original sample content written for Học Hàn.
INSERT INTO grammar_lessons(id,title,level,topic,explanation_vi,examples,related_words,status) VALUES
('51100000-0000-4000-8000-000000000001','Trợ từ chỉ đích đến 에','BEGINNER','Địa điểm',
 'Đặt 에 sau địa điểm khi nói về nơi đi đến. 가다 (đi) đổi thành 가요 ở hiện tại và 갔어요 ở quá khứ trong lối nói lịch sự thân mật. Khi nói nơi diễn ra một hành động như học hoặc làm việc, thường dùng 에서.',
 '[{"korean":"학교에 가요.","vietnamese":"Tôi đi đến trường."},{"korean":"어제 학교에 갔어요.","vietnamese":"Hôm qua tôi đã đến trường."}]','["학교","가다"]','PUBLISHED'),
('51100000-0000-4000-8000-000000000002','Nhờ ai đó với -(으)세요','BEGINNER','Kính ngữ',
 'Dùng -(으)세요 khi nhờ người khác một cách lịch sự. Gắn -으세요 sau gốc kết thúc bằng phụ âm (trừ ㄹ) và -세요 sau gốc kết thúc bằng nguyên âm. Với gốc có ㄹ như 만들다, bỏ ㄹ trước -세요. 주세요 là dạng lịch sự của 주다, thường dùng khi xin một món đồ.',
 '[{"korean":"물 좀 주세요.","vietnamese":"Cho tôi xin chút nước ạ."},{"korean":"여기에 앉으세요.","vietnamese":"Mời bạn ngồi ở đây."}]','["물","주다","앉다"]','PUBLISHED');

INSERT INTO exercises(id,skill,level,lesson_id,prompt,explanation,tokens,accepted_orders,accepted_texts,audio_asset,status) VALUES
('51200000-0000-4000-8000-000000000001','SENTENCE','BEGINNER',NULL,'Tôi ăn táo.',
 '저는 là chủ đề, 사과를 đánh dấu tân ngữ. Động từ 먹어요 đứng cuối câu.',
 '[{"id":"a","text":"저는"},{"id":"b","text":"사과를"},{"id":"c","text":"먹어요"}]', '[["a","b","c"],["b","a","c"]]', '[]',NULL,'PUBLISHED'),
('51200000-0000-4000-8000-000000000002','SENTENCE','INTERMEDIATE',NULL,'Hôm qua tôi đã gặp bạn ở công viên.',
 '어제 chỉ thời gian, 공원에서 chỉ nơi gặp và 만났어요 là dạng quá khứ.',
 '[{"id":"a","text":"어제"},{"id":"b","text":"저는"},{"id":"c","text":"공원에서"},{"id":"d","text":"친구를"},{"id":"e","text":"만났어요"}]', '[["a","b","c","d","e"],["b","a","c","d","e"]]', '[]',NULL,'PUBLISHED'),
('51200000-0000-4000-8000-000000000003','GRAMMAR','BEGINNER','51100000-0000-4000-8000-000000000001',
 'Viết “Tôi đi đến trường” bằng mẫu địa điểm + 에.',
 '학교 là trường học, 에 chỉ đích đến. 가요 là dạng lịch sự của 가다.',
 '[]','[]','["학교에 가요","저는 학교에 가요","제가 학교에 가요"]',NULL,'PUBLISHED'),
('51200000-0000-4000-8000-000000000004','GRAMMAR','BEGINNER','51100000-0000-4000-8000-000000000002',
 'Điền dạng lịch sự của 주다 vào câu 물 좀 ___.',
 '주다 dùng với -세요 thành 주세요. Cả câu có nghĩa “Cho tôi xin chút nước ạ”.',
 '[]','[]','["주세요","물 좀 주세요"]',NULL,'PUBLISHED'),
('51200000-0000-4000-8000-000000000005','LISTENING','BEGINNER',NULL,'Nghe câu rồi viết lại bằng tiếng Hàn.',
 '학교에 chỉ đích đến và 갔어요 là dạng quá khứ của 가다.',
 '[]','[]','["학교에 갔어요"]','school.wav','PUBLISHED'),
('51200000-0000-4000-8000-000000000006','LISTENING','BEGINNER',NULL,'Nghe và chép lại lời xin nước.',
 '물 là nước, 좀 làm lời nhờ mềm hơn và 주세요 là cách yêu cầu lịch sự.',
 '[]','[]','["물 좀 주세요"]','water.wav','PUBLISHED');

WITH content(hangul,meaning,ko,vi) AS (
    VALUES ('주다','cho','친구에게 책을 줘요.','Tôi cho bạn một quyển sách.'),
           ('앉다','ngồi','여기에 앉아요.','Tôi ngồi ở đây.')
), added AS (
    INSERT INTO words(hangul,normalized_hangul,lemma,pos,level,primary_meaning,status,source)
    SELECT hangul,hangul,hangul,'VERB','BEGINNER',meaning,'PUBLISHED','SEED' FROM content
    ON CONFLICT DO NOTHING RETURNING id,hangul,primary_meaning
), meanings AS (
    INSERT INTO word_meanings(word_id,meaning_vi,normalized_meaning,sort_order)
    SELECT id,primary_meaning,primary_meaning,0 FROM added RETURNING word_id
), examples AS (
    INSERT INTO word_examples(word_id,sentence_ko,translation_vi,sort_order)
    SELECT a.id,c.ko,c.vi,0 FROM added a JOIN content c USING (hangul) RETURNING word_id
)
INSERT INTO word_categories(word_id,category_id)
SELECT a.id,c.id FROM added a CROSS JOIN categories c WHERE c.slug='doi-song';
