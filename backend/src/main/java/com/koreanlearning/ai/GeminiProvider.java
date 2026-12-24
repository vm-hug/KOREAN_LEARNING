package com.koreanlearning.ai;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.http.HttpClient;
import java.net.http.HttpTimeoutException;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;

final class GeminiProvider implements AiProvider {
    private static final Logger LOGGER = LoggerFactory.getLogger(GeminiProvider.class);
    private final RestClient http;
    private final ObjectMapper json;
    private final String model;

    GeminiProvider(String key, String model, ObjectMapper json, Duration timeout) {
        this(buildClient(key, timeout), model, json);
    }

    GeminiProvider(RestClient http, String model, ObjectMapper json) {
        if (!model.matches("[a-z0-9][a-z0-9.-]{1,78}")) {
            throw new IllegalArgumentException("Set a valid GEMINI_MODEL.");
        }
        this.http = http;
        this.json = json;
        this.model = model;
    }

    private static RestClient buildClient(String key, Duration timeout) {
        if (key.isBlank()) throw new IllegalArgumentException("Set GEMINI_API_KEY for AI_PROVIDER=gemini.");
        var factory = new JdkClientHttpRequestFactory(HttpClient.newBuilder()
                .connectTimeout(Duration.ofSeconds(5)).build());
        factory.setReadTimeout(timeout);
        return RestClient.builder().baseUrl("https://generativelanguage.googleapis.com")
                .defaultHeader("x-goog-api-key", key).defaultHeader("Api-Revision", "2026-05-20")
                .requestFactory(factory).build();
    }

    @Override public String name() { return "gemini"; }
    @Override public String model() { return model; }

    @Override
    public Reply generate(Operation operation, JsonNode data, Image image) {
        var parts = new ArrayList<Map<String, Object>>();
        parts.add(Map.of("type", "text", "text", data.toString()));
        if (image != null) {
            parts.add(Map.of("type", "image", "mime_type", image.mimeType(),
                    "data", Base64.getEncoder().encodeToString(image.bytes())));
        }
        var body = Map.of(
                "model", model, "system_instruction", AiContract.instruction(operation), "input", parts, "store", false,
                "response_format", Map.of("type", "text", "mime_type", "application/json",
                        "schema", AiContract.schema(operation)),
                "generation_config", Map.of("max_output_tokens", 8192));
        final JsonNode response;
        try {
            response = http.post().uri("/v1beta/interactions")
                    .contentType(MediaType.APPLICATION_JSON).body(body)
                    .retrieve().onStatus(status -> status.isError(), (request, result) -> {
                        int status = result.getStatusCode().value();
                        LOGGER.warn("Gemini returned HTTP {} for {} with model {}", status, operation, model);
                        if (status == 429 || status == 503) throw AiProblems.busy();
                        throw AiProblems.network();
                    }).body(JsonNode.class);
        } catch (ResourceAccessException error) {
            LOGGER.warn("Gemini connection failed for {} with model {} ({})", operation, model,
                    error.getMostSpecificCause().getClass().getSimpleName());
            if (error.contains(HttpTimeoutException.class)) throw AiProblems.timeout();
            throw AiProblems.network();
        } catch (org.springframework.web.client.RestClientException error) {
            throw AiProblems.invalidResponse();
        }
        if (response == null || !"completed".equals(response.path("status").asText())) {
            throw AiProblems.invalidResponse();
        }
        StringBuilder text = new StringBuilder();
        for (var step : response.path("steps")) {
            if (!"model_output".equals(step.path("type").asText())) continue;
            for (var part : step.path("content")) {
                if ("text".equals(part.path("type").asText()) && part.path("text").isTextual()) {
                    text.append(part.path("text").textValue());
                }
            }
        }
        if (text.isEmpty() || text.length() > 65_536) throw AiProblems.invalidResponse();
        try {
            JsonNode payload = json.readTree(text.toString());
            if (payload == null || !payload.isObject()) throw AiProblems.invalidResponse();
            var usage = response.path("usage");
            return new Reply(payload, tokens(usage, "total_input_tokens"), tokens(usage, "total_output_tokens"));
        } catch (JsonProcessingException error) {
            throw AiProblems.invalidResponse();
        }
    }

    private static Integer tokens(JsonNode usage, String name) {
        var number = usage.path(name);
        return number.isIntegralNumber() && number.canConvertToInt() && number.intValue() >= 0 ? number.intValue() : null;
    }
}
