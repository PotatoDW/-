package com.dormlink.smart;

import com.dormlink.iot.IoTdaLampCloud;
import com.dormlink.iot.LampCloud;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler;

import java.net.URI;

@Configuration(proxyBeanMethods = false)
class LampConfiguration {
    @Bean
    @ConditionalOnProperty(name = "dormlink.iot.enabled", havingValue = "true")
    LampCloud lampCloud(Environment env) {
        URI endpoint = URI.create(env.getRequiredProperty("dormlink.iot.endpoint"));
        String project = env.getRequiredProperty("dormlink.iot.project");
        String token = env.getRequiredProperty("dormlink.iot.token");
        if (token.isBlank() || project.isBlank()) throw new IllegalArgumentException("IoTDA 配置不完整");
        return new IoTdaLampCloud(endpoint, project, () -> token);
    }

    @Bean
    ThreadPoolTaskScheduler lampScheduler() {
        var scheduler = new ThreadPoolTaskScheduler();
        scheduler.setPoolSize(3);
        scheduler.setThreadNamePrefix("lamp-");
        scheduler.setRemoveOnCancelPolicy(true);
        return scheduler;
    }
}
