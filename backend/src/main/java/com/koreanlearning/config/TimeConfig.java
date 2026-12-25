package com.koreanlearning.config;

import java.time.Clock;
import java.time.Duration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

@Configuration
@EnableScheduling
class TimeConfig {
    @Bean
    Clock clock() {
        // PostgreSQL stores timestamps at microsecond precision.
        return Clock.tick(Clock.systemUTC(), Duration.ofNanos(1_000));
    }
}
