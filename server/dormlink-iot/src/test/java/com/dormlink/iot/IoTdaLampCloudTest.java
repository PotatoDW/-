package com.dormlink.iot;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

import java.net.URI;
import java.time.Instant;

import static com.dormlink.iot.LampCloud.Outcome.*;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.*;
import static org.springframework.test.web.client.response.MockRestResponseCreators.*;

class IoTdaLampCloudTest {
    private static final String BASE = "https://example.invalid/v5/iot/p/devices/cloud-01";
    private final RestClient.Builder builder = RestClient.builder().baseUrl("https://example.invalid");
    private final MockRestServiceServer http = MockRestServiceServer.bindTo(builder).build();
    private final RestClient client = builder.build();
    private final LampCloud cloud = new IoTdaLampCloud(client, client, "p", () -> "test-only");
    private final ObjectMapper json = new ObjectMapper();

    @Test void readsReportedNotDesired() {
        http.expect(requestTo(BASE + "/shadow")).andExpect(method(HttpMethod.GET))
                .andExpect(header("X-Auth-Token","test-only")).andRespond(withSuccess("""
                {"shadow":[{"service_id":"other"},{"service_id":"service1",
                "desired":{"properties":{"lampStatus":true}},
                "reported":{"event_time":"20261230T061000Z",
                "properties":{"temperature":"26.5","lampStatus":false}}}]}
                """, MediaType.APPLICATION_JSON));
        var report = cloud.read("cloud-01");
        assertEquals(Instant.parse("2026-12-30T06:10:00Z"),report.reportedAt());
        assertEquals("26.5",report.temperatureC().toPlainString());
        assertEquals(false, report.lampStatus());
        http.verify();
    }

    @Test void sendsBooleanAndReadsCloudId() {
        http.expect(requestTo(BASE + "/commands")).andExpect(method(HttpMethod.POST))
                .andExpect(content().json("""
                {"service_id":"service1","command_name":"switchLamp","paras":{"on_off":true}}
                """)).andRespond(withSuccess("""
                {"command_id":"cloud-request","response":{"result_code":0,
                "response_name":"switchLamp","paras":{"result":true}}}
                """, MediaType.APPLICATION_JSON));
        assertEquals(new LampCloud.Reply("cloud-request", SUCCESS),cloud.send("cloud-01",true));
        http.verify();
    }

    @Test void detectsTimeoutEvenWithHttp200() throws Exception {
        assertEquals(TIMEOUT, IoTdaLampCloud.decode(json.readTree("""
                {"error_code":"IOTDA.014111","command_id":"cloud"}
                """)).outcome());
    }

    @Test void replyNeedsPositiveResultAndMatchingCommand() throws Exception {
        for (String response : new String[]{"{}", "{\"result_code\":1,\"paras\":{\"result\":true}}",
                "{\"paras\":{\"result\":false}}", "{\"paras\":{\"result\":\"true\"}}",
                "{\"response_name\":\"other\",\"paras\":{\"result\":true}}"}) {
            assertEquals(REJECTED, IoTdaLampCloud.decode(json.readTree(
                    "{\"command_id\":\"c\",\"response\":" + response + "}")).outcome());
        }
    }

    @Test void emptyShadowAndServiceFailureAreDistinct() {
        http.expect(requestTo(BASE + "/shadow")).andRespond(withSuccess("{\"shadow\":[]}", MediaType.APPLICATION_JSON));
        http.expect(requestTo(BASE + "/shadow")).andRespond(withServerError());
        assertNull(cloud.read("cloud-01"));
        assertThrows(org.springframework.web.client.RestClientException.class, () -> cloud.read("cloud-01"));
        http.verify();
    }

    @Test void rejectsInsecureEndpoint() {
        assertThrows(IllegalArgumentException.class, () ->
                new IoTdaLampCloud(URI.create("http://example.invalid"), "p", () -> "test-only"));
    }
}
