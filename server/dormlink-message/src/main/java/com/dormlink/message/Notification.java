package com.dormlink.message;

import java.time.Instant;

public record Notification(String notificationId, String resourceId, String title, Instant createdAt) {}
