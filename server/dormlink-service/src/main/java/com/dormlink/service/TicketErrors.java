package com.dormlink.service;

import com.dormlink.common.ApiResult;
import com.dormlink.message.NotificationController;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.dao.RecoverableDataAccessException;
import org.springframework.dao.TransientDataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.CannotCreateTransactionException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice(assignableTypes = {TicketController.class, NotificationController.class})
class TicketErrors {
    @ExceptionHandler({CannotCreateTransactionException.class, DataAccessResourceFailureException.class,
            TransientDataAccessException.class, RecoverableDataAccessException.class})
    @ResponseStatus(HttpStatus.SERVICE_UNAVAILABLE)
    ApiResult<Void> unavailable() {
        return ApiResult.error("UNAVAILABLE", "依赖服务暂不可用");
    }
}
