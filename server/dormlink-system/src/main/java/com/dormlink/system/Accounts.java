package com.dormlink.system;

import cn.dev33.satoken.stp.StpUtil;
import com.dormlink.common.ApiException;
import com.dormlink.common.AuthContext;
import com.dormlink.common.Member;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;

@Service
public class Accounts implements AuthContext {
    private final JdbcClient db;
    private final BCryptPasswordEncoder passwords = new BCryptPasswordEncoder();

    public Accounts(JdbcClient db) {
        this.db = db;
    }

    private record LoginRow(String id, String hash) {}
    private record Identity(String id, String name, String dormId) {}

    public void authenticate(String username, String password) {
        var row = db.sql("SELECT id, password_hash FROM app_user WHERE enabled = TRUE AND username = ?")
                .param(username).query((rs, i) -> new LoginRow(rs.getString(1), rs.getString(2))).optional();
        if (row.isEmpty() || !passwords.matches(password, row.get().hash())) {
            throw new ApiException(401, "UNAUTHORIZED", "账号或密码错误");
        }
        StpUtil.login(row.get().id());
    }

    @Override
    public Member current() {
        var id = StpUtil.getLoginIdAsString();
        var identity = db.sql("SELECT id, display_name, dorm_id FROM app_user WHERE enabled = TRUE AND id = ?")
                .param(id).query((rs, i) -> new Identity(rs.getString(1), rs.getString(2), rs.getString(3)))
                .optional().orElseThrow(() -> new ApiException(401, "UNAUTHORIZED", "账号不可用"));
        var roles = db.sql("SELECT role_code FROM user_role WHERE user_id = ? ORDER BY role_code")
                .param(id).query(String.class).list();
        return new Member(id, identity.name(), roles, identity.dormId());
    }
}
