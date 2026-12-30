package com.dormlink.dormitory;

import com.dormlink.common.ApiException;
import com.dormlink.common.AuthContext;
import com.dormlink.common.DormAccess;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

@Service
public class RoomPermissions implements DormAccess {
    private final AuthContext auth;
    private final JdbcClient db;

    public RoomPermissions(AuthContext auth, JdbcClient db) {
        this.auth = auth;
        this.db = db;
    }

    @Override
    public void requireResident(String dormId) {
        var user = auth.current();
        if (dormId == null || !dormId.equals(user.dormId()) || !(user.has("STUDENT") || user.has("LEADER"))) {
            throw ApiException.forbidden();
        }
    }

    @Override
    public void requireManager(String dormId) {
        var user = auth.current();
        if (!user.has("MANAGER") || db.sql("""
                SELECT COUNT(*) FROM building_manager m JOIN dorm d ON m.building_id = d.building_id
                WHERE m.user_id = ? AND d.id = ?
                """).params(user.userId(), dormId).query(Long.class).single() == 0) {
            throw ApiException.forbidden();
        }
    }
}
