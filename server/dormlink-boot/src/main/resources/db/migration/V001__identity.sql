CREATE TABLE dorm (
    id VARCHAR(48) PRIMARY KEY,
    building_id VARCHAR(48) NOT NULL,
    room_number VARCHAR(32) NOT NULL,
    UNIQUE (building_id, room_number)
);

CREATE TABLE app_user (
    id VARCHAR(48) PRIMARY KEY,
    username VARCHAR(64) UNIQUE NOT NULL,
    password_hash VARCHAR(100) NOT NULL,
    display_name VARCHAR(64) NOT NULL,
    dorm_id VARCHAR(48),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    FOREIGN KEY (dorm_id) REFERENCES dorm(id)
);

CREATE TABLE user_role (
    user_id VARCHAR(48) NOT NULL,
    role_code VARCHAR(32) NOT NULL,
    PRIMARY KEY (user_id, role_code),
    FOREIGN KEY (user_id) REFERENCES app_user(id)
);

CREATE TABLE building_manager (
    user_id VARCHAR(48) NOT NULL,
    building_id VARCHAR(48) NOT NULL,
    PRIMARY KEY (user_id, building_id),
    FOREIGN KEY (user_id) REFERENCES app_user(id)
);
