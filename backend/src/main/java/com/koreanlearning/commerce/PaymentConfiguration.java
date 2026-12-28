package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import java.time.Clock;
import java.time.Duration;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.web.client.RestClient;

@Configuration
class PaymentConfiguration {
    @Bean
    PaymentProvider paymentProvider(@Value("${app.commerce.provider:OFF}") String provider, JdbcClient jdbc,
                                    Clock clock, Environment environment,
                                    @Value("${app.commerce.vnpay.tmn-code:}") String merchant,
                                    @Value("${app.commerce.vnpay.hash-secret:}") String secret,
                                    @Value("${app.commerce.vnpay.pay-url}") String pay,
                                    @Value("${app.commerce.vnpay.query-url}") String query,
                                    @Value("${app.commerce.vnpay.return-url}") String returned,
                                    @Value("${app.commerce.vnpay.ipn-url:}") String ipn,
                                    @Value("${app.commerce.learner-origin}") String learner,
                                    @Value("${app.commerce.mobile-return-scheme:hochan}") String mobileScheme,
                                    @Value("${app.commerce.vnpay.server-ip}") String ip) {
        if ("FAKE_DEMO".equalsIgnoreCase(provider)) {
            if (!environment.matchesProfiles("local | test") || environment.matchesProfiles("staging | prod")) {
                throw new IllegalStateException("Fake payments require a local or test profile.");
            }
            return new MockPaymentProvider(jdbc,clock);
        }
        if (VnPayProtocol.NAME.equalsIgnoreCase(provider)) {
            if (environment.matchesProfiles("prod")) throw new IllegalStateException("VNPay Sandbox cannot be used in production.");
            var client=java.net.http.HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(4)).build();
            var http=new JdkClientHttpRequestFactory(client);
            http.setReadTimeout(Duration.ofSeconds(8));
            return new VnPaySandboxProvider(jdbc,RestClient.builder().requestFactory(http).build(),clock,
                    merchant,secret,pay,query,returned,ipn,learner,mobileScheme,ip);
        }
        if (!"OFF".equalsIgnoreCase(provider)) throw new IllegalStateException("Unknown payment provider.");
        return new PaymentProvider() {
            @Override public String name() { return "OFF"; }
            @Override public void begin(Order order,String clientIp) { throw CommerceErrors.disabled(); }
            @Override public Confirmation verify(Order order) { throw CommerceErrors.disabled(); }
        };
    }
}
