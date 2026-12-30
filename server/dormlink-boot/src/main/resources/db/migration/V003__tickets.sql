CREATE TABLE ticket (
    id VARCHAR(48) PRIMARY KEY,
    dorm_id VARCHAR(48) NOT NULL,
    creator_id VARCHAR(48) NOT NULL,
    assignee_id VARCHAR(48),
    title VARCHAR(120) NOT NULL,
    description VARCHAR(2000) NOT NULL,
    status VARCHAR(24) NOT NULL,
    created_at TIMESTAMP(3) NOT NULL,
    updated_at TIMESTAMP(3) NOT NULL,
    FOREIGN KEY (dorm_id) REFERENCES dorm(id),
    FOREIGN KEY (creator_id) REFERENCES app_user(id),
    FOREIGN KEY (assignee_id) REFERENCES app_user(id)
);

CREATE TABLE ticket_history (
    id VARCHAR(48) PRIMARY KEY,
    ticket_id VARCHAR(48) NOT NULL,
    actor_id VARCHAR(48) NOT NULL,
    status VARCHAR(24) NOT NULL,
    note VARCHAR(500),
    occurred_at TIMESTAMP(3) NOT NULL,
    FOREIGN KEY (ticket_id) REFERENCES ticket(id),
    FOREIGN KEY (actor_id) REFERENCES app_user(id)
);

CREATE TABLE notification (
    id VARCHAR(48) PRIMARY KEY,
    event_id VARCHAR(64) NOT NULL,
    recipient_id VARCHAR(48) NOT NULL,
    resource_id VARCHAR(48) NOT NULL,
    title VARCHAR(160) NOT NULL,
    created_at TIMESTAMP(3) NOT NULL,
    UNIQUE (recipient_id, event_id),
    FOREIGN KEY (recipient_id) REFERENCES app_user(id)
);
