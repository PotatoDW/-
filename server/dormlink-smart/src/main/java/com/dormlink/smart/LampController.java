package com.dormlink.smart;

import com.dormlink.common.ApiException;
import com.dormlink.common.ApiResult;
import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonFormat;
import com.fasterxml.jackson.annotation.JsonProperty;
import com.fasterxml.jackson.databind.JsonNode;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;

@RestController
@RequestMapping("/api/v1")
public class LampController {
    private final LampService lamps;

    public LampController(LampService lamps) {
        this.lamps = lamps;
    }

    public record Device(String deviceId, String dormId, String name, Boolean online, boolean stale,
                         BigDecimal temperatureC, Boolean lampStatus,
                         @JsonFormat(shape = JsonFormat.Shape.STRING) Instant reportedAt) {}
    public record Command(String commandId, String deviceId, String status, boolean targetOn,
                          @JsonFormat(shape = JsonFormat.Shape.STRING) Instant updatedAt, String reason) {}

    public record LampRequest(String clientRequestId, String commandName, Boolean onOff) {
        // Reject strings and numbers before Jackson can coerce them into booleans.
        @JsonCreator
        public static LampRequest from(@JsonProperty("clientRequestId") JsonNode id,
                                       @JsonProperty("commandName") JsonNode name,
                                       @JsonProperty("onOff") JsonNode on) {
            return new LampRequest(id == null ? null : id.textValue(), name == null ? null : name.textValue(),
                    on != null && on.isBoolean() ? on.booleanValue() : null);
        }

        void validate() {
            if (clientRequestId == null || clientRequestId.isBlank() || clientRequestId.length() > 128
                    || !"switchLamp".equals(commandName) || onOff == null) {
                throw new ApiException(400, "INVALID_REQUEST", "请检查操作编号、灯控命令和开关值");
            }
        }
    }

    @GetMapping("/dorms/{dormId}/devices")
    public ApiResult<List<Device>> listDevices(@PathVariable String dormId) {
        return ApiResult.ok(lamps.list(dormId));
    }

    @PostMapping("/devices/{deviceId}/commands")
    public ResponseEntity<ApiResult<Command>> submitCommand(@PathVariable String deviceId,
                                                           @RequestBody LampRequest request) {
        request.validate();
        return ResponseEntity.accepted().body(ApiResult.ok(lamps.submit(deviceId, request)));
    }

    @GetMapping("/commands/{commandId}")
    public ApiResult<Command> getCommand(@PathVariable String commandId) {
        return ApiResult.ok(lamps.progress(commandId));
    }
}
