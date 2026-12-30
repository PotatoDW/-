package com.dormlink.smart;

import com.dormlink.common.ApiException;
import com.dormlink.common.AuthContext;
import com.dormlink.common.Member;
import com.dormlink.dormitory.RoomPermissions;
import com.dormlink.iot.LampCloud;
import com.dormlink.iot.LampCloud.Outcome;
import com.dormlink.iot.LampCloud.Report;
import com.dormlink.smart.LampController.LampRequest;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.core.io.FileSystemResource;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.jdbc.datasource.init.ResourceDatabasePopulator;
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.support.TransactionTemplate;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.*;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class LampServiceTest {
    private static final String DEVICE = "dev-01";
    private static final String ROOM = "d-403";
    private static final LampRequest ON = new LampRequest("req-1","switchLamp",true);
    private static final Instant START = Instant.parse("2026-12-30T06:10:00Z");
    private Instant time = START;
    private final List<String> events = new ArrayList<>();
    private final Queue<Runnable> jobs = new ConcurrentLinkedQueue<>();
    private Member user = new Member("u-01","403",List.of("STUDENT"),ROOM);
    private JdbcClient db;
    private LampService service;
    private Report report;
    private Outcome outcome = Outcome.SUCCESS;
    private int reads;
    private int sent;
    private Runnable duringSend = () -> {};

    private final LampCloud cloud = new LampCloud() {
        public Report read(String device) {
            assertEquals("cloud-01", device);
            reads++;
            return report;
        }

        public Reply send(String device, boolean on) {
            assertEquals("cloud-01", device);
            sent++;
            duringSend.run();
            return new Reply("cloud-" + sent, outcome);
        }
    };

    private final ThreadPoolTaskScheduler tasks = new ThreadPoolTaskScheduler() {
        @Override public Clock getClock() { return Clock.fixed(time, ZoneOffset.UTC); }
        @Override public ScheduledFuture<?> schedule(Runnable task, Instant start) {
            jobs.add(task);
            return null;
        }
    };

    @BeforeEach void setup() {
        var source = new DriverManagerDataSource(
                "jdbc:h2:mem:" + UUID.randomUUID() + ";MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1","sa","");
        String path = "../dormlink-boot/src/main/resources/db/migration/";
        new ResourceDatabasePopulator(new FileSystemResource(path+"V001__identity.sql"),
                new FileSystemResource(path+"V002__devices.sql")).execute(source);
        db = JdbcClient.create(source);
        db.sql("INSERT INTO dorm VALUES ('d-403','b1','403'),('d-404','b2','404')").update();
        db.sql("""
                INSERT INTO app_user(id,username,password_hash,display_name,dorm_id) VALUES
                ('u-01','stu403','x','student','d-403'),('u-02','lead403','x','leader','d-403'),
                ('u-06','stu404','x','outsider','d-404')
                """).update();
        db.sql("INSERT INTO user_role VALUES ('u-01','STUDENT'),('u-02','LEADER'),('u-06','STUDENT')").update();
        db.sql("INSERT INTO device VALUES ('dev-01','d-403','403 gateway','cloud-01')").update();
        AuthContext auth = () -> user;
        service = new LampService(new LampStore(db), new RoomPermissions(auth,db), auth,
                (recipient,type,id) -> events.add(recipient+"/"+type+"/"+id),
                new TransactionTemplate(new DataSourceTransactionManager(source)), tasks, Optional.of(cloud));
    }

    private void advance(long seconds) { time = time.plusSeconds(seconds); }

    private void update(String degrees, Boolean lamp) {
        report = new Report(time, new BigDecimal(degrees), lamp);
    }

    private void error(int status, Runnable operation) {
        assertEquals(status, assertThrows(ApiException.class, operation::run).status());
    }

    @Test void t2DeniesOtherRoomBeforeCloudCall() {
        user = new Member("u-06","404",List.of("STUDENT"),"d-404");
        error(403, () -> service.list(ROOM));
        error(403, () -> service.submit(DEVICE,ON));
        assertEquals(0, reads);
        assertEquals(0, sent);
        assertTrue(jobs.isEmpty());
        assertEquals(0, db.sql("SELECT COUNT(*) FROM device_command").query(Integer.class).single());
    }

    @Test void t2AlsoProtectsCommandDetails() {
        var cmd = service.submit(DEVICE,ON);
        user = new Member("u-06","404",List.of("STUDENT"),"d-404");
        error(403, () -> service.progress(cmd.commandId()));
        assertEquals(0, reads);
    }

    @Test void t3NoDataNewDataDuplicateOlderAndStale() {
        var empty = service.list(ROOM).get(0);
        assertTrue(empty.stale());
        assertNull(empty.online());
        assertNull(empty.reportedAt());
        assertNull(empty.lampStatus());
        update("26.5",false);
        var first = service.list(ROOM).get(0);
        assertFalse(first.stale());
        assertFalse(first.lampStatus());
        assertEquals(26.5,first.temperatureC().doubleValue());
        service.list(ROOM);
        assertEquals(List.of("u-01/device.updated/dev-01","u-02/device.updated/dev-01"),
                events.stream().sorted().toList());
        advance(2);
        update("29",false);
        assertEquals(29,service.list(ROOM).get(0).temperatureC().intValue());
        advance(300);
        report = new Report(START, BigDecimal.ONE,true);
        var old = service.list(ROOM).get(0);
        assertTrue(old.stale());
        assertFalse(old.lampStatus());
        assertEquals(START.plusSeconds(2),old.reportedAt());
        assertEquals(2,db.sql("SELECT COUNT(*) FROM device_report").query(Integer.class).single());
    }

    @Test void t4AckNeedsNewMatchingReportAndCanBeReadAgain() {
        update("26.5",true);
        service.list(ROOM);
        String id = service.submit(DEVICE,ON).commandId();
        assertEquals(0,sent);
        assertEquals("PENDING",service.progress(id).status());
        jobs.remove().run();
        assertEquals("ACKED",service.progress(id).status());
        advance(1);
        update("28",false);
        assertEquals("ACKED",service.progress(id).status());
        advance(1);
        update("29",true);
        assertEquals("CONFIRMED",service.progress(id).status());
        assertTrue(service.list(ROOM).get(0).lampStatus());
        assertEquals("CONFIRMED",service.progress(id).status());
        assertEquals("cloud-1",db.sql("SELECT cloud_request_id FROM device_command").query(String.class).single());
        assertTrue(events.contains("u-01/command.updated/"+id));
        assertFalse(events.stream().anyMatch(e -> e.startsWith("u-06/")));
    }

    @Test void t4ReportBeforeReplyStillRequiresAck() {
        String id = service.submit(DEVICE,ON).commandId();
        duringSend = () -> {
            advance(1);
            update("26.5",true);
            service.list(ROOM);
            assertEquals("PENDING",service.progress(id).status());
        };
        jobs.remove().run();
        assertEquals("CONFIRMED",service.progress(id).status());
    }

    @Test void t5OnlyAckRemainsUnconfirmedAndReleasesDevice() {
        String id = service.submit(DEVICE,ON).commandId();
        jobs.remove().run();
        var off = new LampRequest("req-2","switchLamp",false);
        error(409, () -> service.submit(DEVICE,off));
        advance(61);
        assertEquals("ACKED",service.progress(id).status());
        assertEquals("PENDING",service.submit(DEVICE,off).status());
        assertNull(service.list(ROOM).get(0).lampStatus());
    }

    @Test void t5TimeoutIsTerminal() {
        outcome = Outcome.TIMEOUT;
        String id = service.submit(DEVICE,ON).commandId();
        jobs.remove().run();
        advance(1);
        update("28",true);
        service.list(ROOM);
        assertEquals("TIMEOUT",service.progress(id).status());
    }

    @Test void expiredQueuedCommandIsNotSent() {
        String id = service.submit(DEVICE,ON).commandId();
        advance(30);
        jobs.remove().run();
        assertEquals("TIMEOUT",service.progress(id).status());
        assertEquals(0,sent);
    }

    @Test void rejectedCommandNeverChangesLamp() {
        update("26.5",false);
        outcome = Outcome.REJECTED;
        String id = service.submit(DEVICE,ON).commandId();
        jobs.remove().run();
        assertEquals("FAILED",service.progress(id).status());
        assertFalse(service.list(ROOM).get(0).lampStatus());
    }

    @Test void deduplicatesPerUserAndRejectsChangedTargetAndBusyDevice() {
        var first = service.submit(DEVICE,ON);
        assertEquals(first,service.submit(DEVICE,ON));
        error(409, () -> service.submit(DEVICE,new LampRequest("req-1","switchLamp",false)));
        error(409, () -> service.submit(DEVICE,new LampRequest("req-2","switchLamp",true)));
        assertEquals(1,jobs.size());
        outcome = Outcome.REJECTED;
        jobs.remove().run();
        assertEquals(first.commandId(),service.submit(DEVICE,ON).commandId());
        assertEquals(1,sent);
        user = new Member("u-02","leader",List.of("LEADER"),ROOM);
        assertNotEquals(first.commandId(),service.submit(DEVICE,ON).commandId());
    }

    @Test void unmappedDeviceDoesNotFabricateData() {
        db.sql("UPDATE device SET cloud_device_id=NULL").update();
        assertNull(service.list(ROOM).get(0).reportedAt());
        error(503, () -> service.submit(DEVICE,ON));
        error(404, () -> service.progress("unknown"));
        error(404, () -> service.submit("unknown",ON));
        assertEquals(0, reads);
        assertTrue(jobs.isEmpty());
    }

    @Test void malformedInputsAreRejected() throws Exception {
        var json = new ObjectMapper();
        for (String input : List.of("{}", """
                {"clientRequestId":"a","commandName":"switchLamp","onOff":"true"}
                """, """
                {"clientRequestId":"a","commandName":"other","onOff":true}
                """, """
                {"clientRequestId":12,"commandName":"switchLamp","onOff":true}
                """)) {
            LampRequest request = json.readValue(input,LampRequest.class);
            error(400,request::validate);
        }
    }

    @Test void httpContractAndT7RefreshWithoutWebSocket() throws Exception {
        var mvc = MockMvcBuilders.standaloneSetup(new LampController(service)).build();
        var json = new ObjectMapper();
        var response = mvc.perform(post("/api/v1/devices/dev-01/commands")
                .contentType(MediaType.APPLICATION_JSON).content("""
                {"clientRequestId":"req-001","commandName":"switchLamp","onOff":true}
                """)).andExpect(status().isAccepted()).andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.status").value("PENDING"))
                .andExpect(jsonPath("$.data.updatedAt").value(START.toString()))
                .andExpect(jsonPath("$.traceId").isString()).andReturn().getResponse();
        String id = json.readTree(response.getContentAsByteArray()).at("/data/commandId").asText();
        jobs.remove().run();
        advance(2);
        update("26.5",true);
        mvc.perform(get("/api/v1/dorms/d-403/devices")).andExpect(status().isOk())
                .andExpect(jsonPath("$.data[0].lampStatus").value(true))
                .andExpect(jsonPath("$.data[0].reportedAt").value(time.toString()))
                .andExpect(jsonPath("$.data[0].cloudId").doesNotExist());
        mvc.perform(get("/api/v1/commands/"+id)).andExpect(status().isOk())
                .andExpect(jsonPath("$.data.status").value("CONFIRMED"))
                .andExpect(jsonPath("$.data.targetOn").value(true))
                .andExpect(jsonPath("$.data.cloudRequestId").doesNotExist());
    }

    @Test void lateReplyIsCorrelatedButCannotReviveTimedOutCommand() {
        String id = service.submit(DEVICE,ON).commandId();
        duringSend = () -> {
            advance(31);
            assertEquals("TIMEOUT",service.progress(id).status());
        };
        jobs.remove().run();
        assertEquals("TIMEOUT",service.progress(id).status());
        assertEquals("cloud-1",db.sql("SELECT cloud_request_id FROM device_command").query(String.class).single());
    }

    @Test void changingMappingBeforeDispatchDoesNotControlOldDevice() {
        String id = service.submit(DEVICE,ON).commandId();
        db.sql("UPDATE device SET cloud_device_id='different'").update();
        jobs.remove().run();
        assertEquals(0,sent);
        assertEquals("FAILED",service.progress(id).status());
    }

    @Test void sameKeyCannotBeReusedForAnotherDevice() {
        db.sql("INSERT INTO device VALUES ('dev-02','d-403','lamp','cloud-02')").update();
        service.submit(DEVICE,ON);
        error(409, () -> service.submit("dev-02",ON));
        assertEquals(1,jobs.size());
    }

    @Test void futureReportCannotConfirm() {
        String id = service.submit(DEVICE,ON).commandId();
        jobs.remove().run();
        report = new Report(time.plusSeconds(5),BigDecimal.TEN,true);
        error(503, () -> service.list(ROOM));
        assertEquals("ACKED",service.progress(id).status());
        assertEquals(0,db.sql("SELECT COUNT(*) FROM device_report").query(Integer.class).single());
    }

    @Test void concurrentRequestsLockSameDevice() throws Exception {
        var start = new CountDownLatch(1);
        var pool = Executors.newFixedThreadPool(2);
        try {
            var results = List.of("one","two").stream().map(key -> pool.submit(() -> {
                start.await();
                try {
                    return service.submit(DEVICE,new LampRequest(key,"switchLamp",true)).status();
                } catch (ApiException ex) {
                    return ex.code();
                }
            })).toList();
            start.countDown();
            assertEquals(Set.of("PENDING","CONFLICT"),
                    Set.of(results.get(0).get(5,TimeUnit.SECONDS),results.get(1).get(5,TimeUnit.SECONDS)));
            assertEquals(1,jobs.size());
        } finally {
            pool.shutdownNow();
        }
    }

    @Test void backgroundRefreshConfirmsWithoutAnHttpPoll() {
        String id = service.submit(DEVICE,ON).commandId();
        jobs.remove().run();
        advance(3);
        update("27",true);
        jobs.remove().run();
        assertEquals("CONFIRMED",new LampStore(db).command(id).view().status());
        assertTrue(jobs.isEmpty());
    }
}
