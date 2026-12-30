package com.dormlink.smart;

import com.dormlink.common.ApiException;
import com.dormlink.iot.LampCloud.Report;
import com.dormlink.smart.LampController.Command;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Optional;

@Repository
class LampStore {
    record Gateway(String id, String dorm, String name, String cloudId) {}
    record Entry(Command view, String owner, Instant createdAt) {}

    private static final RowMapper<Gateway> GATEWAY = (r, n) -> new Gateway(r.getString("id"),
            r.getString("dorm_id"), r.getString("name"), r.getString("cloud_device_id"));
    private static final RowMapper<Entry> ENTRY = (r, n) -> new Entry(new Command(r.getString("id"),
            r.getString("device_id"), r.getString("status"), r.getBoolean("target_on"),
            r.getTimestamp("updated_at").toInstant(), r.getString("reason")),
            r.getString("user_id"), r.getTimestamp("created_at").toInstant());
    private final JdbcClient db;

    LampStore(JdbcClient db) {
        this.db = db;
    }

    List<Gateway> devices(String dorm) {
        return db.sql("SELECT * FROM device WHERE dorm_id=? ORDER BY id").param(dorm).query(GATEWAY).list();
    }

    Gateway device(String id, boolean lock) {
        return db.sql("SELECT * FROM device WHERE id=?" + (lock ? " FOR UPDATE" : ""))
                .param(id).query(GATEWAY).optional()
                .orElseThrow(() -> new ApiException(404, "NOT_FOUND", "设备不存在"));
    }

    List<String> residents(String dorm) {
        return db.sql("""
                SELECT DISTINCT u.id FROM app_user u JOIN user_role r ON r.user_id=u.id
                WHERE u.enabled=TRUE AND u.dorm_id=? AND r.role_code IN ('STUDENT','LEADER')
                """).param(dorm).query(String.class).list();
    }

    Report latest(String id) {
        return db.sql("SELECT * FROM device_report WHERE device_id=? ORDER BY reported_at DESC LIMIT 1")
                .param(id).query((r, n) -> new Report(r.getTimestamp("reported_at").toInstant(),
                        r.getBigDecimal("temperature_c"), r.getObject("lamp_status", Boolean.class)))
                .optional().orElse(null);
    }

    void record(String device, Report report) {
        db.sql("INSERT INTO device_report(device_id,reported_at,temperature_c,lamp_status) VALUES (?,?,?,?)")
                .params(device, Timestamp.from(report.reportedAt()), report.temperatureC(), report.lampStatus())
                .update();
    }

    Optional<Entry> retry(String user, String clientId) {
        return db.sql("SELECT * FROM device_command WHERE user_id=? AND client_request_id=?")
                .params(user, clientId).query(ENTRY).optional();
    }

    Entry command(String id) {
        return db.sql("SELECT * FROM device_command WHERE id=?").param(id).query(ENTRY).optional()
                .orElseThrow(() -> new ApiException(404, "NOT_FOUND", "命令不存在"));
    }

    Optional<Entry> active(String device) {
        return db.sql("""
                SELECT * FROM device_command WHERE device_id=? AND status IN ('PENDING','ACKED')
                ORDER BY created_at DESC LIMIT 1
                """).param(device).query(ENTRY).optional();
    }

    void insert(Command command, String owner, String clientId) {
        Timestamp at = Timestamp.from(command.updatedAt());
        db.sql("""
                INSERT INTO device_command(id,device_id,user_id,client_request_id,target_on,status,created_at,updated_at)
                VALUES (?,?,?,?,?,'PENDING',?,?)
                """).params(command.commandId(), command.deviceId(), owner, clientId, command.targetOn(), at, at)
                .update();
    }

    void update(String id, String status, String reason, String cloudId, Instant at) {
        db.sql("""
                UPDATE device_command SET status=?, reason=?, cloud_request_id=COALESCE(?,cloud_request_id),
                updated_at=? WHERE id=?
                """).params(status, reason, cloudId, Timestamp.from(at), id).update();
    }

    void correlateLate(String id, String cloudId) {
        db.sql("UPDATE device_command SET cloud_request_id=? WHERE id=? AND cloud_request_id IS NULL")
                .params(cloudId, id).update();
    }
}
