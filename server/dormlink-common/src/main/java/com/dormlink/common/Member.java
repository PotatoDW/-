package com.dormlink.common;

import java.util.List;

public record Member(String userId, String displayName, List<String> roles, String dormId) {
    public boolean has(String role) {
        return roles.contains(role);
    }
}
