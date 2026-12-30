package com.dormlink.common;

public interface DormAccess {
    void requireResident(String dormId);
    void requireManager(String dormId);
}
