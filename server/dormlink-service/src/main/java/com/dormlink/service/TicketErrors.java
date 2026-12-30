package com.dormlink.service;

import com.dormlink.common.ApiResult;
import com.dormlink.message.NotificationController;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.NestedExceptionUtils;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.dao.RecoverableDataAccessException;
import org.springframework.dao.TransientDataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.CannotCreateTransactionException;
import org.springframework.transaction.TransactionSystemException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice(assignableTypes = {TicketController.class, NotificationController.class})
class TicketErrors {
    private static final Logger log = LoggerFactory.getLogger(TicketErrors.class);

    @ExceptionHandler({CannotCreateTransactionException.class, TransactionSystemException.class,
            DataAccessResourceFailureException.class,
            TransientDataAccessException.class, RecoverableDataAccessException.class})
    @ResponseStatus(HttpStatus.SERVICE_UNAVAILABLE)
    ApiResult<Void> unavailable(Exception failure) {
        var result = ApiResult.error("UNAVAILABLE", "依赖服务暂不可用");
        var cause = NestedExceptionUtils.getMostSpecificCause(failure);
        // Exception messages can contain SQL parameters and connection details.
        log.warn("Ticket dependency unavailable traceId={} exception={} cause={}",
                result.traceId(), failure.getClass().getName(), cause.getClass().getName());
        return result;
    }
}
