package com.dormlink.common;

import java.util.UUID;

public record ApiResult<T>(String code, String message, T data, String traceId) {
    public static <T> ApiResult<T> ok(T data) {
        return new ApiResult<>("OK", "成功", data, UUID.randomUUID().toString());
    }

    public static ApiResult<Void> error(String code, String message) {
        return new ApiResult<>(code, message, null, UUID.randomUUID().toString());
    }
}
