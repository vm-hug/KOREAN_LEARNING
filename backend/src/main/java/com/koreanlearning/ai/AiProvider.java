package com.koreanlearning.ai;

import com.fasterxml.jackson.databind.JsonNode;

interface AiProvider {

    enum Operation { OCR, ANALYZE_TEXT, SELECT_PHRASE, SELECT_TERMS, TUTOR_CHAT, GENERATE_QUIZ }

    record Image(byte[] bytes, String mimeType) {}
    record Reply(JsonNode content, Integer inputTokens, Integer outputTokens) {}

    String name();

    String model();

    Reply generate(Operation operation, JsonNode data, Image image);
}
