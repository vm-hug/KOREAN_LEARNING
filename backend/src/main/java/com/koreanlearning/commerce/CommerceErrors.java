package com.koreanlearning.commerce;

import com.koreanlearning.common.ApiFailure;
import org.springframework.http.HttpStatus;

final class CommerceErrors {
    private CommerceErrors() {}

    static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"COMMERCE_NOT_FOUND","Không tìm thấy sản phẩm hoặc đơn hàng.");
    }

    static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"COMMERCE_INVALID",message);
    }

    static ApiFailure changed(String message) {
        return new ApiFailure(HttpStatus.CONFLICT,"COMMERCE_CONFLICT",message);
    }

    static ApiFailure disabled() {
        return new ApiFailure(HttpStatus.SERVICE_UNAVAILABLE,"PAYMENT_DISABLED","Thanh toán chưa được bật.");
    }

    static ApiFailure signature() {
        return new ApiFailure(HttpStatus.UNAUTHORIZED,"PAYMENT_SIGNATURE","Chữ ký xác nhận thanh toán không hợp lệ.");
    }
}
