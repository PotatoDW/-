package com.dormlink.smart;

import com.dormlink.common.ApiException;
import com.dormlink.common.AuthContext;
import com.dormlink.common.DormAccess;
import com.dormlink.common.UserEventPublisher;
import com.dormlink.iot.LampCloud;
import com.dormlink.iot.LampCloud.Report;
import com.dormlink.iot.LampCloud.Reply;
import com.dormlink.smart.LampController.Command;
import com.dormlink.smart.LampController.Device;
import com.dormlink.smart.LampController.LampRequest;
import com.dormlink.smart.LampStore.Entry;
import com.dormlink.smart.LampStore.Gateway;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.scheduling.TaskScheduler;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.RejectedExecutionException;

@Service
class LampService {
    private static final Logger LOG = LoggerFactory.getLogger(LampService.class);
    private static final Duration STALE = Duration.ofMinutes(5);
    private static final Duration REPLY_WINDOW = Duration.ofSeconds(30);
    private static final Duration REPORT_WINDOW = Duration.ofSeconds(60);

    private final LampStore store;
    private final DormAccess access;
    private final AuthContext auth;
    private final UserEventPublisher events;
    private final TransactionTemplate tx;
    private final TaskScheduler scheduler;
    private final Optional<LampCloud> cloud;

    LampService(LampStore store, DormAccess access, AuthContext auth, UserEventPublisher events,
                TransactionTemplate tx, @Qualifier("lampScheduler") TaskScheduler scheduler,
                Optional<LampCloud> cloud) {
        this.store = store;
        this.access = access;
        this.auth = auth;
        this.events = events;
        this.tx = tx;
        this.scheduler = scheduler;
        this.cloud = cloud;
    }

    private Instant now() {
        return scheduler.getClock().instant().truncatedTo(ChronoUnit.MILLIS);
    }

    List<Device> list(String dorm) {
        access.requireResident(dorm);
        return store.devices(dorm).stream().map(this::readDevice).toList();
    }

    private Device readDevice(Gateway device) {
        Report report = mapped(device) ? refresh(device) : store.latest(device.id());
        boolean stale = report == null || !now().isBefore(report.reportedAt().plus(STALE));
        return new Device(device.id(), device.dorm(), device.name(), null, stale,
                report == null ? null : report.temperatureC(), report == null ? null : report.lampStatus(),
                report == null ? null : report.reportedAt());
    }

    private boolean mapped(Gateway device) {
        return device.cloudId() != null && !device.cloudId().isBlank();
    }

    private static ApiException unavailable() {
        return new ApiException(503, "UNAVAILABLE", "设备映射或云服务暂不可用");
    }

    private Report refresh(Gateway device) {
        Report incoming;
        try {
            incoming = cloud.orElseThrow().read(device.cloudId());
        } catch (RuntimeException ex) {
            throw unavailable();
        }
        if (incoming == null) return store.latest(device.id());
        if (incoming.reportedAt().isAfter(now())) throw unavailable();
        boolean changed = Boolean.TRUE.equals(tx.execute(status -> {
            Gateway locked = store.device(device.id(), true);
            if (!device.equals(locked)) throw unavailable();
            Report previous = store.latest(device.id());
            if (previous != null && !incoming.reportedAt().isAfter(previous.reportedAt())) return false;
            store.record(device.id(), incoming);
            return true;
        }));
        if (changed) {
            for (String user : store.residents(device.dorm())) publish(user, "device.updated", device.id());
            store.active(device.id()).ifPresent(entry -> reconcile(entry, null));
        }
        return store.latest(device.id());
    }

    Command submit(String deviceId, LampRequest request) {
        String user = auth.current().userId();
        Gateway device = store.device(deviceId, false);
        access.requireResident(device.dorm());
        String key = request.clientRequestId();
        store.active(device.id()).filter(e -> "PENDING".equals(e.view().status()) && !waiting(e))
                .ifPresent(e -> reconcile(e, null));
        String id = UUID.randomUUID().toString();
        Command accepted;
        try {
            accepted = tx.execute(status -> {
                Gateway locked = store.device(device.id(), true);
                if (!locked.equals(device)) throw new ApiException(409, "CONFLICT", "设备信息已变化");
                var retry = store.retry(user, key);
                if (retry.isPresent()) return original(retry.get(), device, request);
                if (!mapped(device) || cloud.isEmpty()) throw unavailable();
                var active = store.active(device.id());
                if (active.isPresent() && ("PENDING".equals(active.get().view().status()) || waiting(active.get()))) {
                    throw new ApiException(409, "CONFLICT", "该设备已有待处理命令");
                }
                Command command = new Command(id, device.id(), "PENDING", request.onOff(), now(), null);
                store.insert(command, user, key);
                return command;
            });
        } catch (DuplicateKeyException ex) {
            return original(store.retry(user, key).orElseThrow(() -> ex), device, request);
        }
        if (!id.equals(accepted.commandId())) return accepted;

        // The insert has committed. No HTTP request or database lock waits for MQTTX.
        Entry entry = new Entry(accepted, user, accepted.updatedAt());
        publish(user, "command.updated", id);
        try {
            scheduler.schedule(() -> dispatch(device, entry), now());
        } catch (RejectedExecutionException ex) {
            reconcile(entry, new Reply(null, LampCloud.Outcome.UNAVAILABLE));
        }
        return accepted;
    }

    private Command original(Entry prior, Gateway device, LampRequest request) {
        Command command = prior.view();
        if (!command.deviceId().equals(device.id()) || command.targetOn() != request.onOff()) {
            throw new ApiException(409, "CONFLICT", "操作编号已用于其他请求");
        }
        return command;
    }

    private boolean waiting(Entry entry) {
        return switch (entry.view().status()) {
            case "PENDING" -> now().isBefore(entry.createdAt().plus(REPLY_WINDOW));
            case "ACKED" -> now().isBefore(entry.view().updatedAt().plus(REPORT_WINDOW));
            default -> false;
        };
    }

    private void dispatch(Gateway device, Entry entry) {
        if (!waiting(entry)) {
            reconcile(entry, null);
            return;
        }
        if (!device.equals(store.device(device.id(), false))) {
            reconcile(entry, new Reply(null, LampCloud.Outcome.UNAVAILABLE));
            return;
        }
        Reply reply;
        try {
            reply = cloud.orElseThrow().send(device.cloudId(), entry.view().targetOn());
        } catch (RuntimeException ex) {
            reply = new Reply(null, LampCloud.Outcome.UNAVAILABLE);
        }
        Command result = reconcile(entry, reply);
        if ("ACKED".equals(result.status())) followReport(device, result.commandId());
    }

    // Bound background polling so an ACK alone never causes a permanent busy device.
    private void followReport(Gateway device, String id) {
        Entry entry = store.command(id);
        if (!"ACKED".equals(entry.view().status()) || !waiting(entry)
                || !device.equals(store.device(device.id(), false))) return;
        tryRefresh(device);
        Entry latest = store.command(id);
        if ("ACKED".equals(latest.view().status()) && waiting(latest)) {
            scheduler.schedule(() -> followReport(device, id), now().plusSeconds(3));
        }
    }

    Command progress(String id) {
        Entry entry = store.command(id);
        Gateway device = store.device(entry.view().deviceId(), false);
        access.requireResident(device.dorm());
        if ("PENDING".equals(entry.view().status()) && !waiting(entry)) return reconcile(entry, null);
        if ("ACKED".equals(entry.view().status()) && waiting(entry) && mapped(device)) {
            tryRefresh(device);
            return reconcile(entry, null);
        }
        return entry.view();
    }

    private void tryRefresh(Gateway device) {
        try {
            refresh(device);
        } catch (ApiException ex) {
            // Never erase an ACK just because a subsequent shadow read failed.
            LOG.warn("Lamp shadow unavailable for device {}", device.id());
        }
    }

    private Command reconcile(Entry entry, Reply reply) {
        String id = entry.view().commandId();
        Entry result = tx.execute(status -> {
            store.device(entry.view().deviceId(), true);
            Entry current = store.command(id);
            Command before = current.view();
            if (reply != null && (!"PENDING".equals(before.status()) || !waiting(current))) {
                LOG.warn("Late lamp reply for command {}", id);
                if (reply.cloudRequestId() != null) store.correlateLate(id, reply.cloudRequestId());
            }
            if ("PENDING".equals(before.status())) {
                if (reply == null && waiting(current)) return null;
                applyReply(current, reply);
                current = store.command(id);
            }
            if ("ACKED".equals(current.view().status()) && waiting(current)) {
                Report report = store.latest(before.deviceId());
                if (report != null && report.reportedAt().isAfter(current.createdAt())
                        && Objects.equals(report.lampStatus(), before.targetOn())) {
                    store.update(id, "CONFIRMED", null, null, now());
                    current = store.command(id);
                }
            }
            return before.equals(current.view()) ? null : current;
        });
        if (result == null) return store.command(id).view();
        publish(result.owner(), "command.updated", id);
        return result.view();
    }

    private void applyReply(Entry entry, Reply reply) {
        String id = entry.view().commandId();
        String cloudId = reply == null ? null : reply.cloudRequestId();
        LampCloud.Outcome outcome = reply == null || !waiting(entry)
                ? LampCloud.Outcome.TIMEOUT : reply.outcome();
        switch (outcome) {
            case SUCCESS -> store.update(id, "ACKED", null, cloudId, now());
            case TIMEOUT -> store.update(id, "TIMEOUT", "等待设备回执超时", cloudId, now());
            case REJECTED -> store.update(id, "FAILED", "设备拒绝命令", cloudId, now());
            case UNAVAILABLE -> store.update(id, "FAILED", "云服务请求失败", cloudId, now());
        }
    }

    private void publish(String user, String type, String resource) {
        try {
            events.publish(user, type, resource);
        } catch (RuntimeException ex) {
            LOG.warn("Refresh event unavailable for {} {}", type, resource);
        }
    }
}
