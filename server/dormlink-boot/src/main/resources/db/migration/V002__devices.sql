CREATE TABLE device (
    id VARCHAR(48) PRIMARY KEY,
    dorm_id VARCHAR(48) NOT NULL,
    name VARCHAR(80) NOT NULL,
    cloud_device_id VARCHAR(128) UNIQUE,
    FOREIGN KEY (dorm_id) REFERENCES dorm(id)
);

CREATE TABLE device_report (
    device_id VARCHAR(48) NOT NULL,
    reported_at TIMESTAMP(3) NOT NULL,
    temperature_c DECIMAL(6,2),
    lamp_status BOOLEAN,
    PRIMARY KEY (device_id, reported_at),
    FOREIGN KEY (device_id) REFERENCES device(id)
);

CREATE TABLE device_command (
    id VARCHAR(48) PRIMARY KEY,
    device_id VARCHAR(48) NOT NULL,
    user_id VARCHAR(48) NOT NULL,
    client_request_id VARCHAR(128) NOT NULL,
    cloud_request_id VARCHAR(128),
    target_on BOOLEAN NOT NULL,
    status VARCHAR(24) NOT NULL,
    reason VARCHAR(255),
    created_at TIMESTAMP(3) NOT NULL,
    updated_at TIMESTAMP(3) NOT NULL,
    UNIQUE (user_id, client_request_id),
    FOREIGN KEY (device_id) REFERENCES device(id),
    FOREIGN KEY (user_id) REFERENCES app_user(id)
);
