package com.koreanlearning.ai;

import static org.assertj.core.api.Assertions.*;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.*;
import static org.springframework.test.web.client.response.MockRestResponseCreators.*;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.koreanlearning.common.ApiFailure;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

class GeminiProviderTest {

    private final ObjectMapper json = new ObjectMapper();
    private final RestClient.Builder builder = RestClient.builder().baseUrl("https://example.invalid");
    private final MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
    private final GeminiProvider provider = new GeminiProvider(builder.build(), "gemini-helium", json);

    @Test
    void sendsStatelessStructuredImageRequestAndReadsTokenUsage() {
        server.expect(requestTo("https://example.invalid/v1beta/interactions"))
                .andExpect(jsonPath("$.model").value("gemini-helium"))
                .andExpect(jsonPath("$.store").value(false))
                .andExpect(jsonPath("$.input[1].type").value("image"))
                .andExpect(jsonPath("$.input[1].mime_type").value("image/png"))
                .andExpect(jsonPath("$.response_format.mime_type").value("application/json"))
                .andRespond(withSuccess(json.valueToTree(Map.of(
                        "status","completed","steps",java.util.List.of(Map.of(
                                "type","model_output","content",java.util.List.of(Map.of(
                                        "type","text","text",json.valueToTree(Map.of("text","학교")).toString())))),
                        "usage",Map.of("total_input_tokens",14,"total_output_tokens",4))).toString(),
                        MediaType.APPLICATION_JSON));
        var result=provider.generate(AiProvider.Operation.OCR,json.createObjectNode(),new AiProvider.Image(new byte[]{1,2},"image/png"));
        assertThat(result.content().path("text").textValue()).isEqualTo("학교");
        assertThat(result.inputTokens()).isEqualTo(14);
        assertThat(result.outputTokens()).isEqualTo(4);
        server.verify();
    }

    @ParameterizedTest
    @EnumSource(value = HttpStatus.class, names = {"TOO_MANY_REQUESTS", "SERVICE_UNAVAILABLE"})
    void mapsBusyProviderWithoutExposingErrorBody(HttpStatus status) {
        server.expect(requestTo("https://example.invalid/v1beta/interactions"))
                .andRespond(withStatus(status).body("provider details"));
        assertThatThrownBy(() -> provider.generate(AiProvider.Operation.TUTOR_CHAT,json.createObjectNode(),null))
                .isInstanceOfSatisfying(ApiFailure.class,error -> assertThat(error.code()).isEqualTo("AI_PROVIDER_BUSY"))
                .hasMessageNotContaining("provider details");
    }

    @Test
    void rejectsNonJsonOutputFromCompletedInteraction() {
        server.expect(requestTo("https://example.invalid/v1beta/interactions"))
                .andRespond(withSuccess("""
                        {"status":"completed","steps":[{"type":"model_output","content":[{"type":"text","text":"not JSON"}]}]}
                        """,MediaType.APPLICATION_JSON));
        assertThatThrownBy(() -> provider.generate(AiProvider.Operation.ANALYZE_TEXT,json.createObjectNode(),null))
                .isInstanceOfSatisfying(ApiFailure.class,error -> assertThat(error.code()).isEqualTo("AI_INVALID_RESPONSE"));
    }
}
