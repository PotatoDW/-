package com.dormlink.framework;

import cn.dev33.satoken.exception.NotLoginException;
import com.dormlink.common.ApiException;
import com.dormlink.common.ApiResult;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice
public class Errors {
    @ExceptionHandler(ApiException.class)
    ResponseEntity<ApiResult<Void>> business(ApiException ex) {
        return ResponseEntity.status(ex.status()).body(ApiResult.error(ex.code(), ex.getMessage()));
    }

    @ExceptionHandler(NotLoginException.class)
    ResponseEntity<ApiResult<Void>> unauthenticated() {
        return ResponseEntity.status(401).body(ApiResult.error("UNAUTHORIZED", "请重新登录"));
    }

    @ExceptionHandler({HttpMessageNotReadableException.class, MethodArgumentNotValidException.class})
    ResponseEntity<ApiResult<Void>> invalid() {
        return ResponseEntity.badRequest().body(ApiResult.error("INVALID_REQUEST", "请检查输入内容"));
    }
}
