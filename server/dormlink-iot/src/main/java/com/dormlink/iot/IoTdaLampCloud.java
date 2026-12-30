package com.dormlink.iot;

import com.fasterxml.jackson.databind.JsonNode;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

import java.math.BigDecimal;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpTimeoutException;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.time.format.ResolverStyle;
import java.util.Map;
import java.util.function.Supplier;

public final class IoTdaLampCloud implements LampCloud {
    private static final String DEVICE = "/v5/iot/{project}/devices/{device}";
    private static final DateTimeFormatter UTC = DateTimeFormatter
            .ofPattern("uuuuMMdd'T'HHmmss'Z'").withResolverStyle(ResolverStyle.STRICT);
    private final RestClient reader;
    private final RestClient sender;
    private final String project;
    private final Supplier<String> token;

    public IoTdaLampCloud(URI endpoint, String project, Supplier<String> token) {
        this(client(endpoint, 5), client(endpoint, 25), project, token);
    }

    IoTdaLampCloud(RestClient reader, RestClient sender, String project, Supplier<String> token) {
        this.reader = reader;
        this.sender = sender;
        this.project = project;
        this.token = token;
    }

    private static RestClient client(URI endpoint, int seconds) {
        if (!"https".equalsIgnoreCase(endpoint.getScheme()) || endpoint.getHost() == null
                || endpoint.getUserInfo() != null || endpoint.getQuery() != null
                || endpoint.getFragment() != null) {
            throw new IllegalArgumentException("需要 IoTDA HTTPS 应用接入地址");
        }
        var http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();
        var factory = new JdkClientHttpRequestFactory(http);
        factory.setReadTimeout(Duration.ofSeconds(seconds));
        return RestClient.builder().baseUrl(endpoint.toString()).requestFactory(factory).build();
    }

    private String credential() {
        String value = token.get();
        if (value == null || value.isBlank()) throw new IllegalStateException("缺少 IoTDA 鉴权配置");
        return value;
    }

    @Override
    public Report read(String device) {
        JsonNode body = reader.get().uri(DEVICE + "/shadow", project, device)
                .header("X-Auth-Token", credential()).retrieve().body(JsonNode.class);
        if (body == null || !body.path("shadow").isArray()
                || (body.hasNonNull("device_id") && !device.equals(body.path("device_id").asText()))) {
            throw new IllegalStateException("无效设备影子");
        }
        for (JsonNode service : body.path("shadow")) {
            if (!"service1".equals(service.path("service_id").asText())) continue;
            JsonNode report = service.path("reported");
            if (report.isMissingNode() || report.isNull() || report.isEmpty()) return null;
            Instant at = LocalDateTime.parse(report.path("event_time").asText(), UTC)
                    .toInstant(ZoneOffset.UTC);
            JsonNode values = report.path("properties");
            if (!values.isObject()) throw new IllegalStateException("缺少上报属性");
            JsonNode lamp = values.path("lampStatus");
            JsonNode temp = values.path("temperature");
            BigDecimal degrees = temp.isNumber() || temp.isTextual()
                    ? new BigDecimal(temp.asText().trim()) : null;
            return new Report(at, degrees, lamp.isBoolean() ? lamp.booleanValue() : null);
        }
        return null;
    }

    @Override
    public Reply send(String device, boolean on) {
        try {
            JsonNode result = sender.post().uri(DEVICE + "/commands", project, device)
                    .header("X-Auth-Token", credential()).contentType(MediaType.APPLICATION_JSON)
                    .body(Map.of("service_id", "service1", "command_name", "switchLamp",
                            "paras", Map.of("on_off", on))).retrieve().body(JsonNode.class);
            return decode(result);
        } catch (ResourceAccessException ex) {
            return new Reply(null, ex.getMostSpecificCause() instanceof HttpTimeoutException
                    ? Outcome.TIMEOUT : Outcome.UNAVAILABLE);
        } catch (RestClientException ex) {
            return new Reply(null, Outcome.UNAVAILABLE);
        }
    }

    static Reply decode(JsonNode result) {
        if (result == null) return new Reply(null, Outcome.UNAVAILABLE);
        String id = result.path("command_id").asText(null);
        String error = result.path("error_code").asText("");
        if ("IOTDA.014111".equals(error)) return new Reply(id, Outcome.TIMEOUT);
        if (!error.isBlank() || id == null || id.isBlank()) return new Reply(id, Outcome.UNAVAILABLE);
        JsonNode response = result.path("response");
        JsonNode code = response.path("result_code");
        JsonNode accepted = response.path("paras").path("result");
        boolean success = (code.isMissingNode() || (code.isIntegralNumber() && code.asText().equals("0")))
                && accepted.isBoolean() && accepted.booleanValue()
                && "switchLamp".equals(response.path("response_name").asText("switchLamp"));
        return new Reply(id, success ? Outcome.SUCCESS : Outcome.REJECTED);
    }
}
