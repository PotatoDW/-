package com.dormlink;

import com.dormlink.common.AuthContext;
import com.dormlink.common.UserEventPublisher;
import com.dormlink.message.NotificationService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.test.context.transaction.TestTransaction;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.TransactionSystemException;
import org.springframework.transaction.annotation.Transactional;

import java.sql.SQLException;
import java.time.OffsetDateTime;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(classes = TicketApiTest.TestApplication.class, properties = {
        "spring.datasource.url=jdbc:h2:mem:ticket-test;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "spring.sql.init.schema-locations=classpath:db/migration/V001__identity.sql,"
                + "classpath:db/migration/V003__tickets.sql"
})
@AutoConfigureMockMvc
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class TicketApiTest {
    @SpringBootApplication
    static class TestApplication {}

    private static final String TICKETS = "/api/v1/tickets";
    private static final String NOTIFICATIONS = "/api/v1/notifications";
    private static final String NEW_TICKET = """
            {"dormId":"d-403","title":"主灯闪烁","description":"开灯后持续闪烁"}
            """;
    private static final String ASSIGN = """
            {"action":"ASSIGN","assigneeId":"u-04","note":"检查主灯"}
            """;
    private static final String START = """
            {"action":"START"}
            """;
    private static final String COMPLETE = """
            {"action":"COMPLETE"}
            """;
    private static final String CONFIRM = """
            {"action":"CONFIRM"}
            """;

    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate db;
    @Autowired ObjectMapper json;
    @MockitoSpyBean AuthContext auth;
    @MockitoSpyBean NotificationService notificationService;
    @MockitoBean UserEventPublisher events;
    private final Map<String, String> tokens = new HashMap<>();

    @BeforeAll
    void prepareAccounts() throws Exception {
        db.update("INSERT INTO dorm VALUES ('d-403','block-1','403'), ('d-404','block-2','404')");
        String hash = new BCryptPasswordEncoder().encode("unit-test-only");
        addUser("u-01", "stu403", "STUDENT", "d-403", hash);
        addUser("u-02", "lead403", "LEADER", "d-403", hash);
        addUser("u-03", "manager", "MANAGER", null, hash);
        addUser("u-04", "repair", "TECHNICIAN", null, hash);
        addUser("u-05", "admin", "ADMIN", null, hash);
        addUser("u-06", "stu404", "STUDENT", "d-404", hash);
        addUser("u-07", "otherManager", "MANAGER", null, hash);
        addUser("u-08", "otherRepair", "TECHNICIAN", null, hash);
        addUser("u-09", "secondManager", "MANAGER", null, hash);
        db.update("INSERT INTO building_manager VALUES ('u-03','block-1'), ('u-07','block-2'), ('u-09','block-1')");
    }

    private void addUser(String id, String username, String role, String dorm, String hash) throws Exception {
        db.update("INSERT INTO app_user (id, username, display_name, dorm_id, password_hash) VALUES (?,?,?,?,?)",
                id, username, username, dorm, hash);
        db.update("INSERT INTO user_role VALUES (?,?)", id, role);
        var login = mvc.perform(post("/api/v1/auth/login").contentType(APPLICATION_JSON)
                        .content(json.writeValueAsBytes(Map.of("username", username, "password", "unit-test-only"))))
                .andExpect(status().isOk()).andReturn().getResponse();
        tokens.put(username, "Bearer " + json.readTree(login.getContentAsByteArray()).at("/data/token").asText());
    }

    @BeforeEach
    void clearTicketData() {
        db.update("DELETE FROM notification");
        db.update("DELETE FROM ticket_history");
        db.update("DELETE FROM ticket");
    }

    @Test
    void ticketLifecycleShowsOnlyTheCurrentUsersActionsAndKeepsHistoryAndNotifications() throws Exception {
        var opened = request("stu403", post(TICKETS).content(NEW_TICKET), 201, "OK");
        var id = opened.path("ticketId").asText();
        assertThat(id).isNotBlank();
        assertThat(opened.path("creatorId").asText()).isEqualTo("u-01");
        assertThat(opened.path("assigneeId").isNull()).isTrue();
        assertThat(opened.path("status").asText()).isEqualTo("OPEN");
        assertThat(opened.path("allowedActions")).isEmpty();
        assertThat(list("manager", TICKETS).at("/0/allowedActions/0").asText()).isEqualTo("ASSIGN");
        assertThat(list("repair", TICKETS)).isEmpty();
        assertThat(list("manager", NOTIFICATIONS).at("/0/resourceId").asText()).isEqualTo(id);

        var assigned = advance("manager", id, ASSIGN, "ASSIGNED");
        assertThat(assigned.path("assigneeId").asText()).isEqualTo("u-04");
        assertThat(assigned.path("allowedActions")).isEmpty();
        assertThat(list("repair", TICKETS).at("/0/allowedActions/0").asText()).isEqualTo("START");
        assertThat(db.queryForObject("SELECT note FROM ticket_history WHERE status='ASSIGNED'", String.class))
                .isEqualTo("检查主灯");
        request("manager", action(id, ASSIGN), 409, "CONFLICT");
        request("repair", action(id, "{\"action\":\"START\",\"assigneeId\":\"\"}"), 400, "INVALID_REQUEST");
        assertThat(advance("repair", id, START, "IN_PROGRESS").at("/allowedActions/0").asText())
                .isEqualTo("COMPLETE");
        request("repair", action(id, START), 409, "CONFLICT");
        advance("repair", id, COMPLETE, "RESOLVED");
        assertThat(list("stu403", TICKETS).at("/0/allowedActions/0").asText()).isEqualTo("CONFIRM");
        request("lead403", action(id, CONFIRM), 403, "FORBIDDEN");
        request("repair", action(id, COMPLETE), 409, "CONFLICT");
        var closed = advance("stu403", id, CONFIRM, "CLOSED");
        request("stu403", action(id, CONFIRM), 409, "CONFLICT");
        assertThat(closed.path("allowedActions")).isEmpty();
        closed.path("history").forEach(row -> {
            assertThat(row.has("ticketId")).isFalse();
            assertThat(row.has("note")).isFalse();
        });
        assertThat(closed.path("history")).extracting(row -> row.path("status").asText())
                .containsExactly("OPEN", "ASSIGNED", "IN_PROGRESS", "RESOLVED", "CLOSED");
        assertThat(closed.path("history")).extracting(row -> row.path("actorId").asText())
                .containsExactly("u-01", "u-03", "u-04", "u-04", "u-01");
        closed.path("history").forEach(row -> OffsetDateTime.parse(row.path("occurredAt").asText()));
        assertThat(list("manager", TICKETS).get(0)).isEqualTo(closed);
        assertThat(list("stu403", NOTIFICATIONS)).hasSize(3);
        assertThat(list("manager", NOTIFICATIONS)).hasSize(1);
        assertThat(list("secondManager", NOTIFICATIONS)).hasSize(1);
        var inbox = list("repair", NOTIFICATIONS);
        assertThat(inbox).hasSize(2);
        assertThat(inbox).extracting(row -> row.path("notificationId").asText()).doesNotHaveDuplicates();
        assertThat(list("repair", NOTIFICATIONS)).isEqualTo(inbox);
        verify(events, times(3)).publish("u-01", "notification.created", id);
        verify(events, times(2)).publish("u-04", "notification.created", id);
        verify(events).publish("u-03", "notification.created", id);
        verify(events).publish("u-09", "notification.created", id);
        verify(events, times(5)).publish("u-03", "ticket.updated", id);
        verify(events, times(4)).publish("u-04", "ticket.updated", id);
        for (String outsider : List.of("u-02", "u-05", "u-06", "u-07", "u-08")) {
            verify(events, never()).publish(eq(outsider), anyString(), anyString());
        }
    }

    @Test
    void permissionsAreCheckedOnReadsAndWritesEvenWithAValidTicketId() throws Exception {
        mvc.perform(get(TICKETS)).andExpect(status().isUnauthorized());
        mvc.perform(get(NOTIFICATIONS)).andExpect(status().isUnauthorized());
        request("stu404", post(TICKETS).content(NEW_TICKET), 403, "FORBIDDEN");
        request("admin", post(TICKETS).content(NEW_TICKET), 403, "FORBIDDEN");
        var id = create("lead403");
        request("otherManager", action(id, ASSIGN), 403, "FORBIDDEN");
        request("stu403", action(id, ASSIGN), 403, "FORBIDDEN");
        advance("manager", id, ASSIGN, "ASSIGNED");
        request("otherRepair", action(id, START), 403, "FORBIDDEN");
        request("repair", action(id, COMPLETE), 409, "CONFLICT");
        for (String user : List.of("stu403", "stu404", "otherManager", "otherRepair", "admin")) {
            assertThat(list(user, TICKETS)).isEmpty();
            assertThat(list(user, NOTIFICATIONS)).isEmpty();
        }
        assertThat(list("lead403", TICKETS).at("/0/history")).hasSize(2);
    }

    @Test
    void invalidRequestsDoNotAdvanceTheTicket() throws Exception {
        request("stu403", post(TICKETS).content(NEW_TICKET.replace("主灯闪烁", " ")), 400, "INVALID_REQUEST");
        request("stu403", post(TICKETS).content(NEW_TICKET.replace("\"主灯闪烁\"", "42")), 400, "INVALID_REQUEST");
        request("stu403", post(TICKETS).content(NEW_TICKET.replace("\"d-403\"", "true")), 400, "INVALID_REQUEST");
        request("stu403", post(TICKETS).content(NEW_TICKET.replace("主灯闪烁", "灯".repeat(121))),
                400, "INVALID_REQUEST");
        var id = create("stu403");
        request("manager", action("missing", ASSIGN), 404, "NOT_FOUND");
        for (String input : List.of("{}", "{\"action\":0}", "{\"action\":\"UNKNOWN\"}", "{\"action\":\"ASSIGN\"}",
                ASSIGN.replace("u-04", " "), ASSIGN.replace("u-04", "missing"),
                ASSIGN.replace("u-04", "u-01"), ASSIGN.replace("\"检查主灯\"", "false"),
                ASSIGN.replace("检查主灯", "灯".repeat(501)))) {
            request("manager", action(id, input), 400, "INVALID_REQUEST");
        }
        assertThat(list("manager", TICKETS).at("/0/history")).hasSize(1);
        assertThat(list("repair", NOTIFICATIONS)).isEmpty();
    }

    @Test
    void dependencyOutageReturnsTheStandardErrorForBothControllers() throws Exception {
        doThrow(new DataAccessResourceFailureException("test outage")).when(auth).current();
        request("stu403", get(TICKETS), 503, "UNAVAILABLE");
        request("stu403", get(NOTIFICATIONS), 503, "UNAVAILABLE");
    }

    @Test
    void pushFailureDoesNotUndoACommittedReportOrBlockOtherRecipients() throws Exception {
        doThrow(new IllegalStateException("push unavailable"))
                .when(events).publish(eq("u-03"), eq("ticket.updated"), anyString());
        var id = create("stu403");
        assertThat(list("manager", TICKETS).get(0).path("ticketId").asText()).isEqualTo(id);
        assertThat(list("manager", NOTIFICATIONS).at("/0/resourceId").asText()).isEqualTo(id);
        verify(events).publish("u-09", "ticket.updated", id);
        verify(events).publish("u-03", "notification.created", id);
        verify(events).publish("u-09", "notification.created", id);
    }

    @Test
    void concurrentAssignmentProducesOneChangeAndOneNotificationPerRecipient() throws Exception {
        String id = create("stu403");
        var ready = new CountDownLatch(2);
        var start = new CountDownLatch(1);
        var pool = Executors.newFixedThreadPool(2);
        try {
            var assignments = Map.of("manager", "u-04", "secondManager", "u-08");
            var results = assignments.entrySet().stream().map(entry -> pool.submit(() -> {
                ready.countDown();
                if (!start.await(5, TimeUnit.SECONDS)) throw new IllegalStateException("等待并发派单超时");
                return mvc.perform(action(id, ASSIGN.replace("u-04", entry.getValue()))
                                .header("Authorization", tokens.get(entry.getKey())).contentType(APPLICATION_JSON))
                        .andReturn().getResponse().getStatus();
            })).toList();
            assertThat(ready.await(5, TimeUnit.SECONDS)).isTrue();
            start.countDown();
            assertThat(List.of(results.get(0).get(10, TimeUnit.SECONDS), results.get(1).get(10, TimeUnit.SECONDS)))
                    .containsExactlyInAnyOrder(200, 409);
        } finally {
            pool.shutdownNow();
        }
        assertThat(list("manager", TICKETS).at("/0/history")).hasSize(2);
        assertThat(list("stu403", NOTIFICATIONS)).hasSize(1);
        String winner = list("manager", TICKETS).at("/0/assigneeId").asText();
        assertThat(winner).isIn("u-04", "u-08");
        assertThat(list("repair", NOTIFICATIONS)).hasSize(winner.equals("u-04") ? 1 : 0);
        assertThat(list("otherRepair", NOTIFICATIONS)).hasSize(winner.equals("u-08") ? 1 : 0);
        verify(events).publish(winner, "notification.created", id);
        verify(events).publish("u-01", "notification.created", id);
    }

    @Test
    @Transactional
    void rollbackRemovesEveryWriteAndSuppressesEvents() throws Exception {
        String id = create("stu403");
        advance("manager", id, ASSIGN, "ASSIGNED");
        assertThat(list("manager", TICKETS).at("/0/history")).hasSize(2);
        assertThat(list("repair", NOTIFICATIONS)).hasSize(1);
        verifyNoInteractions(events);
        TestTransaction.flagForRollback();
        TestTransaction.end();
        assertThat(db.queryForObject("SELECT COUNT(*) FROM ticket WHERE id=?", Integer.class, id)).isZero();
        assertThat(db.queryForObject("SELECT COUNT(*) FROM ticket_history WHERE ticket_id=?", Integer.class, id))
                .isZero();
        assertThat(db.queryForObject("SELECT COUNT(*) FROM notification WHERE resource_id=?", Integer.class, id))
                .isZero();
        verifyNoInteractions(events);
    }

    @Test
    void failureAfterNotificationWritesRollsBackCreateAndAdvance() throws Exception {
        String id = create("stu403");
        clearInvocations(events);
        NotificationService target = AopTestUtils.getUltimateTargetObject(notificationService);
        doAnswer(call -> {
            call.callRealMethod();
            throw new DataAccessResourceFailureException("Injected failure after writing notifications");
        }).when(target).recordTicketUpdate(anyString(), anyString(), anyString(), any(), anySet(), anySet());
        request("stu403", post(TICKETS).content(NEW_TICKET), 503, "UNAVAILABLE");
        request("manager", action(id, ASSIGN), 503, "UNAVAILABLE");
        assertThat(db.queryForObject("SELECT COUNT(*) FROM ticket", Integer.class)).isEqualTo(1);
        assertThat(db.queryForObject("SELECT status FROM ticket", String.class)).isEqualTo("OPEN");
        assertThat(db.queryForObject("SELECT COUNT(*) FROM ticket_history", Integer.class)).isEqualTo(1);
        assertThat(db.queryForObject("SELECT COUNT(*) FROM notification", Integer.class)).isEqualTo(2);
        verifyNoInteractions(events);
    }

    @Test
    @ExtendWith(OutputCaptureExtension.class)
    void transactionFailureLogsOnlyTraceIdAndExceptionTypes(CapturedOutput output) throws Exception {
        doThrow(new TransactionSystemException("internal-detail", new SQLException("private-detail")))
                .when(auth).current();
        var response = mvc.perform(post(TICKETS).header("Authorization", tokens.get("stu403"))
                        .contentType(APPLICATION_JSON).content(NEW_TICKET))
                .andExpect(status().isServiceUnavailable())
                .andExpect(jsonPath("$.code").value("UNAVAILABLE")).andReturn().getResponse();
        var trace = json.readTree(response.getContentAsByteArray()).path("traceId").asText();
        assertThat(trace).isNotBlank();
        assertThat(output.getAll()).contains("traceId=" + trace, "TransactionSystemException", "java.sql.SQLException")
                .doesNotContain("internal-detail", "private-detail");
        assertThat(response.getContentAsString()).doesNotContain("internal-detail", "private-detail");
    }

    @Test
    @Transactional
    void noNewNotificationWhenTechnicianRoleRemovedAfterCompletion() throws Exception {
        String id = create("stu403");
        advance("manager", id, ASSIGN, "ASSIGNED");
        advance("repair", id, START, "IN_PROGRESS");
        request("repair", action(id, START), 409, "CONFLICT");
        advance("repair", id, COMPLETE, "RESOLVED");
        db.update("UPDATE user_role SET role_code='STUDENT' WHERE user_id='u-04' AND role_code='TECHNICIAN'");
        assertThat(list("repair", TICKETS)).isEmpty();
        assertThat(list("repair", NOTIFICATIONS)).hasSize(1);
        advance("stu403", id, CONFIRM, "CLOSED");
        assertThat(list("repair", TICKETS)).isEmpty();
        assertThat(list("repair", NOTIFICATIONS)).hasSize(1);
    }

    @Test
    @Transactional
    void disabledTechnicianCannotBeAssigned() throws Exception {
        var id = create("stu403");
        db.update("UPDATE app_user SET enabled=FALSE WHERE id='u-04'");
        request("manager", action(id, ASSIGN), 400, "INVALID_REQUEST");
        assertThat(list("manager", TICKETS).at("/0/history")).hasSize(1);
    }

    @Test
    void unauthorizedRoleCannotDistinguishMissingTickets() throws Exception {
        String id = create("stu403");
        request("stu404", action(id, ASSIGN), 403, "FORBIDDEN");
        request("stu404", action("missing", ASSIGN), 403, "FORBIDDEN");
    }

    @Test
    void disabledCreatorReceivesNeitherEventsNorNotifications() throws Exception {
        var id = create("stu403");
        clearInvocations(events);
        db.update("UPDATE app_user SET enabled=FALSE WHERE id='u-01'");
        try {
            advance("manager", id, ASSIGN, "ASSIGNED");
            verify(events, never()).publish(eq("u-01"), anyString(), anyString());
            verify(events).publish("u-04", "notification.created", id);
        } finally {
            db.update("UPDATE app_user SET enabled=TRUE WHERE id='u-01'");
        }
        assertThat(list("stu403", NOTIFICATIONS)).isEmpty();
    }

    private String create(String user) throws Exception {
        return request(user, post(TICKETS).content(NEW_TICKET), 201, "OK").path("ticketId").asText();
    }

    private MockHttpServletRequestBuilder action(String id, String body) {
        return post(TICKETS + "/{id}/actions", id).content(body);
    }

    private JsonNode advance(String user, String id, String body, String expectedStatus) throws Exception {
        var ticket = request(user, action(id, body), 200, "OK");
        assertThat(ticket.path("status").asText()).isEqualTo(expectedStatus);
        return ticket;
    }

    private JsonNode list(String user, String path) throws Exception {
        return request(user, get(path), 200, "OK");
    }

    private JsonNode request(String user, MockHttpServletRequestBuilder req, int httpStatus, String code)
            throws Exception {
        var response = mvc.perform(req.header("Authorization", tokens.get(user)).contentType(APPLICATION_JSON))
                .andExpect(status().is(httpStatus))
                .andExpect(jsonPath("$.code").value(code))
                .andExpect(jsonPath("$.traceId").isString())
                .andReturn().getResponse();
        return json.readTree(response.getContentAsByteArray()).get("data");
    }
}
