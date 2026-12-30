package com.dormlink.common;

import java.time.Instant;

public record UserEvent(String eventId, String recipientId, String type, String resourceId, Instant occurredAt) {}
