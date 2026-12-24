package com.koreanlearning.config;

import com.google.auth.oauth2.AccessToken;
import com.google.auth.oauth2.GoogleCredentials;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import com.google.firebase.auth.FirebaseAuth;
import java.io.IOException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.util.StringUtils;

@Configuration
public class FirebaseConfig {

    @Bean(destroyMethod = "delete")
    FirebaseApp firebaseApp(@Value("${app.firebase.project-id}") String projectId, Environment environment)
            throws IOException {
        if (!StringUtils.hasText(projectId)) {
            throw new IllegalStateException("Set FIREBASE_PROJECT_ID.");
        }

        boolean emulator = StringUtils.hasText(System.getenv("FIREBASE_AUTH_EMULATOR_HOST"));
        boolean nonProduction = environment.matchesProfiles("local | test")
                && !environment.matchesProfiles("staging | prod");
        if (emulator && (!nonProduction || !projectId.startsWith("demo-"))) {
            throw new IllegalStateException("Use the Firebase Auth emulator only with a demo project in local/test.");
        }

        GoogleCredentials credentials = emulator
                ? GoogleCredentials.create(new AccessToken("owner", null))
                : GoogleCredentials.getApplicationDefault();
        return FirebaseApp.initializeApp(FirebaseOptions.builder()
                .setProjectId(projectId)
                .setCredentials(credentials)
                .setConnectTimeout(5000)
                .setReadTimeout(10000)
                .build());
    }

    @Bean
    FirebaseAuth firebaseAuth(FirebaseApp app) {
        return FirebaseAuth.getInstance(app);
    }
}
