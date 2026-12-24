package com.koreanlearning.media;

import com.cloudinary.Cloudinary;
import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import java.time.Instant;
import java.util.Map;
import org.springframework.web.client.RestClient;
import org.springframework.http.client.SimpleClientHttpRequestFactory;

final class CloudinaryMediaStorage implements MediaStorage {

    private final Cloudinary cloud;
    private final RestClient http;

    CloudinaryMediaStorage(Cloudinary cloud) {
        this.cloud = cloud;
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(5000);
        factory.setReadTimeout(15000);
        this.http = RestClient.builder().requestFactory(factory).build();
    }

    @Override
    public Upload upload(MediaAsset asset, InputStream input) throws IOException {
        byte[] content = input.readNBytes(ImageValidation.MAX_BYTES + 1);
        if (content.length > ImageValidation.MAX_BYTES) {
            throw new IOException("Cloudinary upload exceeded the maximum image size.");
        }
        Map<?, ?> result = cloud.uploader().upload(content, Map.of(
                "resource_type", "image", "type", "authenticated", "public_id", asset.publicId(),
                "overwrite", false, "allowed_formats", "png,jpg,jpeg"));
        if (!(result.get("asset_id") instanceof String id)
                || !(result.get("format") instanceof String format)
                || !(result.get("bytes") instanceof Number size)) {
            throw new IOException("Cloudinary returned incomplete upload metadata.");
        }
        return new Upload(id, format.equals("jpeg") ? "jpg" : format, size.longValue());
    }

    @Override
    public byte[] read(MediaAsset asset) throws IOException {
        try {
            String url = cloud.privateDownload(asset.publicId(), asset.format(), Map.of(
                    "resource_type", "image", "type", "authenticated",
                    "expires_at", Instant.now().plusSeconds(60).getEpochSecond()));
            return http.get().uri(URI.create(url)).exchange((request, response) -> {
                if (!response.getStatusCode().is2xxSuccessful()) {
                    throw new IOException("Cloudinary download failed.");
                }
                byte[] bytes = response.getBody().readNBytes(ImageValidation.MAX_BYTES + 1);
                if (bytes.length > ImageValidation.MAX_BYTES) {
                    throw new IOException("Cloudinary response exceeded the maximum image size.");
                }
                return bytes;
            });
        } catch (Exception error) {
            throw new IOException("Cloudinary download failed.", error);
        }
    }

    @Override
    public void delete(MediaAsset asset) throws IOException {
        Map<?, ?> result = cloud.uploader().destroy(asset.publicId(),
                Map.of("resource_type", "image", "type", "authenticated", "invalidate", true));
        if (!"ok".equals(result.get("result")) && !"not found".equals(result.get("result"))) {
            throw new IOException("Cloudinary deletion failed.");
        }
    }
}
