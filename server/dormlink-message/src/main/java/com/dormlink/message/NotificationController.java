package com.dormlink.message;

import com.dormlink.common.ApiResult;
import com.dormlink.common.AuthContext;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
public class NotificationController {
    private final AuthContext auth;
    private final NotificationMapper notifications;

    public NotificationController(AuthContext auth, NotificationMapper notifications) {
        this.auth = auth;
        this.notifications = notifications;
    }

    @GetMapping("/api/v1/notifications")
    public ApiResult<List<Notification>> listNotifications() {
        return ApiResult.ok(notifications.forRecipient(auth.current().userId()));
    }
}
