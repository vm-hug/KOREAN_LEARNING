package com.koreanlearning.common;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingRequestValueException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.servlet.resource.NoResourceFoundException;

@RestControllerAdvice
public class ApiErrors {

    private static final Logger LOGGER = LoggerFactory.getLogger(ApiErrors.class);
    private final ObjectMapper json;

    public ApiErrors(ObjectMapper json) {
        this.json = json;
    }

    record Body(String code, String message, Map<String, String> fieldErrors, String requestId) {
        Body(String code, String message) {
            this(code, message, Map.of(), UUID.randomUUID().toString());
        }
    }

    public void authenticationRequired(HttpServletResponse response) throws IOException {
        response.setStatus(HttpStatus.UNAUTHORIZED.value());
        response.setHeader("WWW-Authenticate", "Bearer");
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        json.writeValue(response.getOutputStream(),
                new Body("UNAUTHORIZED", "Phiên đăng nhập không hợp lệ hoặc đã hết hạn."));
    }

    @ExceptionHandler(ApiFailure.class)
    ResponseEntity<Body> failure(ApiFailure error) {
        return ResponseEntity.status(error.status()).body(new Body(error.code(), error.getMessage()));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    ResponseEntity<Body> fields(MethodArgumentNotValidException error) {
        Map<String, String> fields = new LinkedHashMap<>();
        for (FieldError field : error.getBindingResult().getFieldErrors()) {
            fields.putIfAbsent(field.getField(), field.getDefaultMessage());
        }
        return ResponseEntity.badRequest()
                .body(new Body("VALIDATION_ERROR", "Dữ liệu không hợp lệ.", fields, UUID.randomUUID().toString()));
    }

    @ExceptionHandler({
        HttpMessageNotReadableException.class, MethodArgumentTypeMismatchException.class, MissingRequestValueException.class
    })
    ResponseEntity<Body> badRequest() {
        return ResponseEntity.badRequest().body(new Body("INVALID_REQUEST", "Yêu cầu không hợp lệ."));
    }

    @ExceptionHandler(MaxUploadSizeExceededException.class)
    ResponseEntity<Body> uploadTooLarge() {
        return ResponseEntity.status(HttpStatus.PAYLOAD_TOO_LARGE).body(new Body("FILE_TOO_LARGE", "Ảnh tối đa 10 MB."));
    }

    @ExceptionHandler(NoResourceFoundException.class)
    ResponseEntity<Body> notFound() {
        return ResponseEntity.status(HttpStatus.NOT_FOUND).body(new Body("NOT_FOUND", "Không tìm thấy tài nguyên."));
    }

    @ExceptionHandler(Exception.class)
    ResponseEntity<Body> unexpected(Exception error) {
        Body body = new Body("INTERNAL_ERROR", "Không thể hoàn tất yêu cầu. Vui lòng thử lại.");
        LOGGER.error("API failure {} ({})", body.requestId(), error.getClass().getSimpleName());
        return ResponseEntity.internalServerError().body(body);
    }
}
