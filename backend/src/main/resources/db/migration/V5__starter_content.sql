INSERT INTO categories(id, slug, name) VALUES
('43b9c464-3d1c-4179-9b7c-98dd3aa68851','chao-hoi','Chào hỏi'),
('43b9c464-3d1c-4179-9b7c-98dd3aa68852','doi-song','Đời sống'),
('43b9c464-3d1c-4179-9b7c-98dd3aa68853','an-uong','Ăn uống');

WITH starter(n, hangul, pos, meaning, ko, vi, topic) AS (
    VALUES
    (1, '안녕하세요', 'PHRASE', 'xin chào', '안녕하세요, 저는 민수예요.', 'Xin chào, tôi là Minsu.', 'chao-hoi'),
    (2, '감사합니다', 'PHRASE', 'cảm ơn', '도와주셔서 감사합니다.', 'Cảm ơn bạn đã giúp đỡ.', 'chao-hoi'),
    (3, '괜찮아요', 'PHRASE', 'không sao', '네, 괜찮아요.', 'Vâng, không sao đâu.', 'chao-hoi'),
    (4, '친구', 'NOUN', 'bạn bè', '친구를 만나요.', 'Tôi gặp bạn.', 'doi-song'),
    (5, '학교', 'NOUN', 'trường học', '학교에 가요.', 'Tôi đến trường.', 'doi-song'),
    (6, '책', 'NOUN', 'sách', '책을 읽어요.', 'Tôi đọc sách.', 'doi-song'),
    (7, '물', 'NOUN', 'nước', '물을 마셔요.', 'Tôi uống nước.', 'an-uong'),
    (8, '밥', 'NOUN', 'cơm', '밥을 먹어요.', 'Tôi ăn cơm.', 'an-uong'),
    (9, '먹다', 'VERB', 'ăn', '사과를 먹어요.', 'Tôi ăn táo.', 'an-uong'),
    (10, '가다', 'VERB', 'đi', '집에 가요.', 'Tôi đi về nhà.', 'doi-song'),
    (11, '사과', 'NOUN', 'quả táo', '사과가 맛있어요.', 'Quả táo ngon.', 'an-uong'),
    (12, '사과', 'NOUN', 'lời xin lỗi', '그의 사과를 받아요.', 'Tôi chấp nhận lời xin lỗi của anh ấy.', 'chao-hoi')
), inserted_words AS (
    INSERT INTO words(id, hangul, normalized_hangul, lemma, pos, level, primary_meaning, status, source)
    SELECT ('a579629e-4b7d-4b9d-9a0d-' || lpad(n::text,12,'0'))::uuid,
           hangul, hangul, hangul, pos, 'BEGINNER', meaning, 'PUBLISHED', 'SEED'
    FROM starter
    RETURNING id, primary_meaning
), inserted_meanings AS (
    INSERT INTO word_meanings(word_id, meaning_vi, normalized_meaning, sort_order)
    SELECT id, primary_meaning, primary_meaning, 0 FROM inserted_words
    RETURNING word_id
), inserted_examples AS (
    INSERT INTO word_examples(word_id,sentence_ko,translation_vi,sort_order)
    SELECT w.id,s.ko,s.vi,0 FROM starter s JOIN inserted_words w
    ON w.id = ('a579629e-4b7d-4b9d-9a0d-' || lpad(s.n::text,12,'0'))::uuid
    RETURNING word_id
)
INSERT INTO word_categories(word_id,category_id)
SELECT w.id,c.id FROM starter s JOIN inserted_words w
ON w.id = ('a579629e-4b7d-4b9d-9a0d-' || lpad(s.n::text,12,'0'))::uuid
JOIN categories c ON c.slug=s.topic;

INSERT INTO decks(id, title, description, level, visibility, publication_status, access_type) VALUES
('63f2dd20-94c9-4fd9-96f8-c9be3a103128','Tiếng Hàn mỗi ngày','Từ vựng và lời chào trong những tình huống quen thuộc.','BEGINNER','PUBLISHED_CATALOG','PUBLISHED','FREE');

WITH seeded AS (
    INSERT INTO cards(word_id, meaning_id, direction, front, back, example_ko, example_vi)
    SELECT w.id,m.id,'KO_VI',w.hangul,m.meaning_vi,e.sentence_ko,e.translation_vi
    FROM words w JOIN word_meanings m ON m.word_id=w.id JOIN word_examples e ON e.word_id=w.id
    WHERE w.source='SEED'
    RETURNING id, word_id
)
INSERT INTO deck_cards(deck_id,card_id,sort_order,preview)
SELECT '63f2dd20-94c9-4fd9-96f8-c9be3a103128',id,CAST(row_number() OVER (ORDER BY word_id) AS integer),false
FROM seeded;
