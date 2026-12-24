package com.koreanlearning.media;

import com.koreanlearning.common.ApiFailure;
import java.io.IOException;
import java.util.Locale;
import javax.imageio.ImageIO;
import javax.imageio.stream.MemoryCacheImageInputStream;
import org.springframework.http.HttpStatus;
import org.springframework.web.multipart.MultipartFile;

public final class ImageValidation {

    static final int MAX_BYTES = 10 * 1024 * 1024;
    private static final long MAX_PIXELS = 16_000_000;

    private ImageValidation() {}

    public static String format(MultipartFile file) {
        if (file.isEmpty()) {
            throw invalidImage();
        }
        if (file.getSize() > MAX_BYTES) {
            throw new ApiFailure(HttpStatus.PAYLOAD_TOO_LARGE, "FILE_TOO_LARGE", "Ảnh tối đa 10 MB.");
        }
        try (var stream = new MemoryCacheImageInputStream(file.getInputStream())) {
            var readers = ImageIO.getImageReaders(stream);
            if (!readers.hasNext()) {
                throw invalidImage();
            }
            var reader = readers.next();
            try {
                String format = switch (reader.getFormatName().toLowerCase(Locale.ROOT)) {
                    case "png" -> "png";
                    case "jpeg", "jpg" -> "jpg";
                    default -> throw invalidImage();
                };
                String contentType = format.equals("png") ? "image/png" : "image/jpeg";
                if (!contentType.equalsIgnoreCase(file.getContentType())) {
                    throw invalidImage();
                }
                reader.setInput(stream, true, true);
                if ((long) reader.getWidth(0) * reader.getHeight(0) > MAX_PIXELS) {
                    throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "IMAGE_DIMENSIONS", "Ảnh tối đa 16 megapixel.");
                }
                reader.read(0);
                return format;
            } finally {
                reader.dispose();
            }
        } catch (IOException error) {
            throw invalidImage();
        }
    }

    private static ApiFailure invalidImage() {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_IMAGE", "Hãy chọn ảnh PNG hoặc JPEG hợp lệ.");
    }
}
