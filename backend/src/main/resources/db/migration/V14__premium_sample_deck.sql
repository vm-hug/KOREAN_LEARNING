-- Original Korean learning content. Products and prices are set separately by an administrator.
INSERT INTO decks(id,title,description,level,visibility,publication_status,access_type)
VALUES ('65000000-0000-4000-8000-000000000001','Tiếng Hàn khi đi mua sắm',
        'Luyện hỏi chất liệu, thử đồ và yêu cầu đổi món trong cửa hàng.',
        'BEGINNER','PUBLISHED_CATALOG','PUBLISHED','PAID');

WITH samples(id,ko,vi) AS (
    VALUES ('65000000-0000-4000-8000-000000000011'::uuid,'이거 입어 봐도 돼요?','Tôi mặc thử cái này được không?'),
           ('65000000-0000-4000-8000-000000000012'::uuid,'어떤 소재로 만들었어요?','Cái này làm từ chất liệu gì?'),
           ('65000000-0000-4000-8000-000000000013'::uuid,'다른 색으로 교환할 수 있어요?','Tôi có thể đổi sang màu khác không?'),
           ('65000000-0000-4000-8000-000000000014'::uuid,'영수증도 주세요.','Cho tôi xin cả hóa đơn.')
), inserted AS (
    INSERT INTO cards(id,direction,front,back) SELECT id,'KO_VI',ko,vi FROM samples RETURNING id
)
INSERT INTO deck_cards(deck_id,card_id,sort_order,preview)
SELECT '65000000-0000-4000-8000-000000000001',id,(row_number() OVER (ORDER BY id)-1)::integer,
       id='65000000-0000-4000-8000-000000000011'
FROM inserted;

INSERT INTO decks(id,title,description,level,visibility,publication_status,access_type) VALUES
('65000000-0000-4000-8000-000000000101','TOPIK I Cốt lõi','Từ thường gặp khi học tiếng Hàn sơ cấp.','BEGINNER','PUBLISHED_CATALOG','PUBLISHED','PAID'),
('65000000-0000-4000-8000-000000000102','Tiếng Hàn Giao tiếp Công sở','Cách diễn đạt trong cuộc họp và khi làm việc với đồng nghiệp.','INTERMEDIATE','PUBLISHED_CATALOG','PUBLISHED','PAID'),
('65000000-0000-4000-8000-000000000103','Từ vựng Du lịch Hàn Quốc','Mẫu câu khi hỏi đường, di chuyển và nhận phòng.','BEGINNER','PUBLISHED_CATALOG','PUBLISHED','PAID');

WITH samples(seq,deck,ko,vi,preview) AS (
    VALUES
    (1,101,'연습','luyện tập',true),(2,101,'약속','cuộc hẹn',false),(3,101,'날씨','thời tiết',false),(4,101,'준비하다','chuẩn bị',false),
    (5,102,'회의','cuộc họp',true),(6,102,'일정을 조정하다','điều chỉnh lịch trình',false),(7,102,'자료를 검토하다','xem xét tài liệu',false),(8,102,'마감일','hạn chót',false),
    (9,103,'공항','sân bay',true),(10,103,'환승역','ga chuyển tuyến',false),(11,103,'예약을 확인하다','xác nhận đặt chỗ',false),(12,103,'짐을 맡기다','gửi hành lý',false)
), cards_added AS (
    INSERT INTO cards(id,direction,front,back)
    SELECT ('65100000-0000-4000-8000-' || lpad(seq::text,12,'0'))::uuid,'KO_VI',ko,vi
    FROM samples RETURNING id
)
INSERT INTO deck_cards(deck_id,card_id,sort_order,preview)
SELECT ('65000000-0000-4000-8000-' || lpad(s.deck::text,12,'0'))::uuid,a.id,s.seq,s.preview
FROM samples s JOIN cards_added a ON a.id=('65100000-0000-4000-8000-' || lpad(s.seq::text,12,'0'))::uuid;

INSERT INTO products(id,deck_id,name,price_minor,currency,active) VALUES
('65200000-0000-4000-8000-000000000101','65000000-0000-4000-8000-000000000101','TOPIK I Cốt lõi',49000,'VND',true),
('65200000-0000-4000-8000-000000000102','65000000-0000-4000-8000-000000000102','Tiếng Hàn Giao tiếp Công sở',79000,'VND',true),
('65200000-0000-4000-8000-000000000103','65000000-0000-4000-8000-000000000103','Từ vựng Du lịch Hàn Quốc',59000,'VND',true);
