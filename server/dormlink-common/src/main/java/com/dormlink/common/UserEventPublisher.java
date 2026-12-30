package com.dormlink.common;

public interface UserEventPublisher {
    void publish(String recipientId, String type, String resourceId);
}
