package com.koreanlearning.ai;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Duration;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;

@Configuration
class AiConfiguration {

    @Bean
    AiProvider aiProvider(@Value("${app.phase3.provider:off}") String mode,
                          @Value("${app.phase3.gemini-key:}") String key,
                          @Value("${app.phase3.gemini-model:gemini-helium}") String model,
                          @Value("${app.phase3.timeout-seconds:25}") int timeout,
                          ObjectMapper json, Environment env) {
        return switch (mode) {
            case "demo" -> {
                if (!env.matchesProfiles("local | test") || env.matchesProfiles("staging | prod")) {
                    throw new IllegalStateException("AI demo is available only in local/test.");
                }
                yield new DemoAiProvider(json);
            }
            case "gemini" -> new GeminiProvider(key, model, json, Duration.ofSeconds(Math.clamp(timeout, 5, 45)));
            case "off" -> new AiProvider() {
                @Override public String name() { return "off"; }
                @Override public String model() { return "off"; }
                @Override public Reply generate(Operation operation, com.fasterxml.jackson.databind.JsonNode data, Image image) {
                    throw AiProblems.unavailable();
                }
            };
            default -> throw new IllegalArgumentException("AI_PROVIDER must be off, demo or gemini.");
        };
    }
}
