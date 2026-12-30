package com.dormlink;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

@Component
@Profile("sandbox & !team")
public class SandboxData implements ApplicationRunner {
    private final JdbcTemplate db;
    private final Environment env;

    public SandboxData(JdbcTemplate db, Environment env) {
        this.db = db;
        this.env = env;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) throws Exception {
        String password = env.getProperty("DORMLINK_DEMO_PASSWORD");
        if (password == null || password.isBlank()) {
            System.out.println("No demo users. Set DORMLINK_DEMO_PASSWORD to enable sandbox data.");
            return;
        }
        if (!"H2".equals(db.execute((org.springframework.jdbc.core.ConnectionCallback<String>)
                c -> c.getMetaData().getDatabaseProductName()))) {
            throw new IllegalStateException("Demo users are restricted to H2");
        }
        db.update("INSERT INTO dorm VALUES (?,?,?)", "d-403", "block-1", "403");
        db.update("INSERT INTO dorm VALUES (?,?,?)", "d-404", "block-2", "404");
        String hash = new BCryptPasswordEncoder().encode(password);
        add("u-01", "stu403", "403 同学", "STUDENT", "d-403", hash);
        add("u-02", "lead403", "403 宿舍长", "LEADER", "d-403", hash);
        add("u-03", "manager", "一号楼宿管", "MANAGER", null, hash);
        add("u-04", "repair", "维修人员", "TECHNICIAN", null, hash);
        add("u-05", "admin", "系统管理员", "ADMIN", null, hash);
        add("u-06", "stu404", "404 同学", "STUDENT", "d-404", hash);
        db.update("INSERT INTO building_manager VALUES (?,?)", "u-03", "block-1");
        db.update("INSERT INTO device (id,dorm_id,name) VALUES (?,?,?)", "dev-01", "d-403", "403 宿舍网关");
    }

    private void add(String id, String username, String display, String role, String dorm, String hash) {
        db.update("INSERT INTO app_user (id,username,display_name,dorm_id,password_hash) VALUES (?,?,?,?,?)",
                id, username, display, dorm, hash);
        db.update("INSERT INTO user_role VALUES (?,?)", id, role);
    }
}
