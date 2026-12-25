package com.koreanlearning.commerce;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.HexFormat;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
class PaymentSignature {
    private static final Duration TOLERANCE = Duration.ofMinutes(5);
    private final SecretKeySpec key;
    private final Clock clock;

    PaymentSignature(@Value("${app.commerce.webhook-secret:}") String secret, Clock clock) {
        byte[] bytes=secret.getBytes(StandardCharsets.UTF_8);
        if (bytes.length == 0) {
            bytes=new byte[32];
            new SecureRandom().nextBytes(bytes);
        } else if (bytes.length < 32) {
            throw new IllegalStateException("Configure a payment webhook secret of at least 32 bytes.");
        }
        this.key=new SecretKeySpec(bytes,"HmacSHA256");
        this.clock=clock;
    }

    void verify(byte[] body, String timestamp, String signature) {
        if (timestamp == null || !timestamp.matches("[0-9]{1,12}") || signature == null || !signature.matches("[a-fA-F0-9]{64}")) {
            throw CommerceErrors.signature();
        }
        Instant sent=Instant.ofEpochSecond(Long.parseLong(timestamp));
        if (Duration.between(sent,clock.instant()).abs().compareTo(TOLERANCE)>0) throw CommerceErrors.signature();
        try {
            var hmac=Mac.getInstance("HmacSHA256");
            hmac.init(key);
            hmac.update((timestamp+".").getBytes(StandardCharsets.US_ASCII));
            var expected=hmac.doFinal(body);
            if (!MessageDigest.isEqual(expected,HexFormat.of().parseHex(signature))) throw CommerceErrors.signature();
        } catch (GeneralSecurityException error) { throw new IllegalStateException("Webhook verifier unavailable",error); }
    }
}
