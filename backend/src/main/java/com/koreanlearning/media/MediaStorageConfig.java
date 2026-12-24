package com.koreanlearning.media;

import com.cloudinary.Cloudinary;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;

@Configuration
class MediaStorageConfig {

    @Bean
    StorageProviders mediaStorage(
            @Value("${app.media.provider}") String selected,
            @Value("${app.media.local-directory}") Path localDirectory,
            @Value("${app.media.cloud-name}") String cloudName,
            @Value("${app.media.api-key}") String key,
            @Value("${app.media.api-secret}") String secret,
            Environment environment) {
        boolean local = environment.matchesProfiles("local | test")
                && !environment.matchesProfiles("staging | prod");
        Map<String, MediaStorage> providers = new HashMap<>();
        if (local) {
            providers.put("local", new LocalMediaStorage(localDirectory));
        }
        if (!cloudName.isBlank() && !key.isBlank() && !secret.isBlank()) {
            var cloud = new Cloudinary(Map.of(
                    "cloud_name", cloudName, "api_key", key, "api_secret", secret, "secure", true, "timeout", 15000));
            providers.put("cloudinary", new CloudinaryMediaStorage(cloud));
        }
        if (!providers.containsKey(selected)) {
            throw new IllegalStateException("Check MEDIA_PROVIDER and its credentials. Local storage is limited to local/test.");
        }
        return new StorageProviders(selected, Map.copyOf(providers));
    }

    record StorageProviders(String selected, Map<String, MediaStorage> providers) {}
}
