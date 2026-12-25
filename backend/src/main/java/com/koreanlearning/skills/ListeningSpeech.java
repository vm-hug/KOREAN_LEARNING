package com.koreanlearning.skills;

import com.fasterxml.jackson.databind.JsonNode;
import com.google.auth.oauth2.GoogleCredentials;
import com.koreanlearning.common.ApiFailure;
import java.io.IOException;
import java.net.URI;
import java.time.Duration;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

@Component
class ListeningSpeech {
    private static final String ENDPOINT = "https://texttospeech.googleapis.com/v1/text:synthesize";
    private final RestClient http;
    private final boolean enabled;

    ListeningSpeech(@Value("${app.skills.cloud-tts-enabled:false}") boolean enabled) {
        var requests = new SimpleClientHttpRequestFactory();
        requests.setConnectTimeout(Duration.ofSeconds(5));
        requests.setReadTimeout(Duration.ofSeconds(15));
        this.http = RestClient.builder().requestFactory(requests).build();
        this.enabled = enabled;
    }

    boolean enabled() { return enabled; }

    SkillDtos.Audio synthesize(String text) {
        if (!enabled) throw new ApiFailure(HttpStatus.SERVICE_UNAVAILABLE,"TTS_DISABLED","Tổng hợp giọng Hàn chưa được bật.");
        try {
            var credentials = GoogleCredentials.getApplicationDefault()
                    .createScoped(List.of("https://www.googleapis.com/auth/cloud-platform"));
            var headers = credentials.getRequestMetadata(URI.create(ENDPOINT));
            var response = http.post().uri(ENDPOINT).contentType(MediaType.APPLICATION_JSON)
                    .headers(values -> headers.forEach(values::put))
                    .body(Map.of("input",Map.of("text",text),"voice",Map.of("languageCode","ko-KR"),
                            "audioConfig",Map.of("audioEncoding","LINEAR16","sampleRateHertz",24000)))
                    .retrieve().body(JsonNode.class);
            byte[] data = response == null ? new byte[0] : Base64.getDecoder().decode(response.path("audioContent").asText());
            if (data.length < 44 || data.length > 3_000_000 || data[0]!='R' || data[1]!='I' || data[2]!='F' || data[3]!='F') {
                throw unavailable();
            }
            return new SkillDtos.Audio(data,"audio/wav");
        } catch (IOException | RestClientException | IllegalArgumentException error) {
            throw unavailable();
        }
    }

    private static ApiFailure unavailable() {
        return new ApiFailure(HttpStatus.BAD_GATEWAY,"TTS_UNAVAILABLE","Chưa tạo được giọng Hàn. Kiểm tra kết nối hoặc tải audio WAV.");
    }
}
