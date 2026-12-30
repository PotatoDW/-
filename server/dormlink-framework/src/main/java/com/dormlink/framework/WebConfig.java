package com.dormlink.framework;

import cn.dev33.satoken.interceptor.SaInterceptor;
import cn.dev33.satoken.stp.StpUtil;
import com.dormlink.common.UserEvent;
import com.dormlink.common.UserEventPublisher;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

import java.time.Instant;
import java.util.UUID;

@Configuration
public class WebConfig implements WebMvcConfigurer {
    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(new SaInterceptor(handler -> StpUtil.checkLogin()))
                .addPathPatterns("/api/v1/**").excludePathPatterns("/api/v1/auth/login");
    }

    @Bean
    UserEventPublisher events(ApplicationEventPublisher publisher) {
        return (recipient, type, resource) -> publisher.publishEvent(
                new UserEvent(UUID.randomUUID().toString(), recipient, type, resource, Instant.now()));
    }
}
