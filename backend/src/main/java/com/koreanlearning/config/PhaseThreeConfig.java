package com.koreanlearning.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;

@Configuration
class PhaseThreeConfig {

    @Bean
    ThreadPoolTaskExecutor scanExecutor() {
        var executor = new ThreadPoolTaskExecutor();
        executor.setThreadNamePrefix("scan-worker-");
        executor.setCorePoolSize(2);
        executor.setMaxPoolSize(3);
        executor.setQueueCapacity(6);
        executor.setAwaitTerminationSeconds(5);
        return executor;
    }
}
