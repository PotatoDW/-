package com.dormlink.service;

import com.dormlink.common.Member;
import com.fasterxml.jackson.annotation.JsonCreator;

import java.time.Instant;

record Ticket(String ticketId, String dormId, String title, String description,
              String creatorId, String assigneeId, Status status, Instant updatedAt,
              String roomNumber, boolean managed) {
    enum Status {
        OPEN, ASSIGNED, IN_PROGRESS, RESOLVED, CLOSED
    }

    enum Action {
        ASSIGN(Status.OPEN, Status.ASSIGNED),
        START(Status.ASSIGNED, Status.IN_PROGRESS),
        COMPLETE(Status.IN_PROGRESS, Status.RESOLVED),
        CONFIRM(Status.RESOLVED, Status.CLOSED);

        final Status before;
        final Status after;

        Action(Status before, Status after) {
            this.before = before;
            this.after = after;
        }

        @JsonCreator
        public static Action parse(String value) {
            return valueOf(value);
        }

        boolean permitted(Member member, Ticket ticket) {
            return switch (this) {
                case ASSIGN -> member.has("MANAGER") && ticket.managed();
                case START, COMPLETE -> member.has("TECHNICIAN") && member.userId().equals(ticket.assigneeId());
                case CONFIRM -> (member.has("STUDENT") || member.has("LEADER"))
                        && member.userId().equals(ticket.creatorId());
            };
        }
    }
}
