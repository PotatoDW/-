package com.dormlink.iot;

import java.math.BigDecimal;
import java.time.Instant;

public interface LampCloud {
    record Report(Instant reportedAt, BigDecimal temperatureC, Boolean lampStatus) {}
    enum Outcome { SUCCESS, REJECTED, TIMEOUT, UNAVAILABLE }
    record Reply(String cloudRequestId, Outcome outcome) {}

    // null denotes an empty service shadow. Transport failures must propagate.
    Report read(String cloudDeviceId);
    Reply send(String cloudDeviceId, boolean on);
}
