package com.koreanlearning.common;

import java.util.List;
import org.springframework.http.HttpStatus;

public record Page<T>(List<T> items, int page, int size, long total) {

    public static long offset(int page, int size) {
        if (page < 0 || size < 1 || size > 100) {
            throw new ApiFailure(HttpStatus.BAD_REQUEST, "INVALID_PAGE", "Trang hoặc kích thước trang không hợp lệ.");
        }
        return (long) page * size;
    }
}
