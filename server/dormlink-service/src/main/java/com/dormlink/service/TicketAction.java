package com.dormlink.service;

import com.dormlink.common.Member;
import com.fasterxml.jackson.annotation.JsonCreator;

public enum TicketAction {
    ASSIGN(TicketStatus.OPEN, TicketStatus.ASSIGNED),
    START(TicketStatus.ASSIGNED, TicketStatus.IN_PROGRESS),
    COMPLETE(TicketStatus.IN_PROGRESS, TicketStatus.RESOLVED),
    CONFIRM(TicketStatus.RESOLVED, TicketStatus.CLOSED);

    final TicketStatus before;
    final TicketStatus after;

    TicketAction(TicketStatus before, TicketStatus after) {
        this.before = before;
        this.after = after;
    }

    @JsonCreator
    public static TicketAction parse(String value) {
        return valueOf(value);
    }

    boolean acceptsRole(Member member) {
        return switch (this) {
            case ASSIGN -> member.has("MANAGER");
            case START, COMPLETE -> member.has("TECHNICIAN");
            case CONFIRM -> member.has("STUDENT") || member.has("LEADER");
        };
    }

    boolean inScope(Member member, Ticket ticket) {
        return switch (this) {
            case ASSIGN -> ticket.managed();
            case START, COMPLETE -> member.userId().equals(ticket.assigneeId());
            case CONFIRM -> member.userId().equals(ticket.creatorId());
        };
    }
}
