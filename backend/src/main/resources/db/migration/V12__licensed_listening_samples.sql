-- Keep staff revisions intact if a sample already has custom audio or content.
UPDATE exercises SET
    prompt='Nghe lời chào và chép lại bằng tiếng Hàn.',
    explanation='안녕하세요 là lời chào lịch sự khi gặp người khác.',
    accepted_texts='["안녕하세요"]',
    audio_asset='listen-01.wav',
    version=version+1
WHERE id='51200000-0000-4000-8000-000000000005'
  AND version=1 AND audio_asset='school.wav' AND audio_bytes IS NULL;

UPDATE exercises SET
    prompt='Nghe lời cảm ơn và chép lại bằng tiếng Hàn.',
    explanation='감사합니다 là cách nói cảm ơn trang trọng và lịch sự.',
    accepted_texts='["감사합니다"]',
    audio_asset='listen-02.wav',
    version=version+1
WHERE id='51200000-0000-4000-8000-000000000006'
  AND version=1 AND audio_asset='water.wav' AND audio_bytes IS NULL;
