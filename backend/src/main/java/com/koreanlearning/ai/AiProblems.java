package com.koreanlearning.ai;

import com.koreanlearning.common.ApiFailure;
import org.springframework.http.HttpStatus;

final class AiProblems {
    private AiProblems() {}

    static ApiFailure unavailable() {
        return new ApiFailure(HttpStatus.SERVICE_UNAVAILABLE, "AI_DISABLED",
                "Tính năng này cần được cấu hình trên máy chủ.");
    }

    static ApiFailure invalidResponse() {
        return new ApiFailure(HttpStatus.BAD_GATEWAY, "AI_INVALID_RESPONSE",
                "Phản hồi AI chưa hợp lệ. Bạn có thể thử lại.");
    }

    static ApiFailure network() {
        return new ApiFailure(HttpStatus.BAD_GATEWAY, "AI_UNAVAILABLE",
                "Chưa kết nối được nhà cung cấp AI. Bạn có thể thử lại.");
    }

    static ApiFailure busy() {
        return new ApiFailure(HttpStatus.TOO_MANY_REQUESTS, "AI_PROVIDER_BUSY",
                "Nhà cung cấp AI đang quá tải hoặc hết hạn mức. Hãy thử lại sau.");
    }

    static ApiFailure timeout() {
        return new ApiFailure(HttpStatus.GATEWAY_TIMEOUT, "AI_TIMEOUT",
                "Máy chủ AI phản hồi quá chậm. Bạn có thể thử lại.");
    }
}
