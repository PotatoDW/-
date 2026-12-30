package com.dormlink.service;

import com.dormlink.common.Member;
import com.fasterxml.jackson.annotation.JsonIgnore;

import java.time.Instant;
import java.util.Arrays;
import java.util.List;

public record TicketView(String ticketId, String dormId, String title, String description,
                         String creatorId, String assigneeId, TicketStatus status,
                         List<TicketAction> allowedActions, List<History> history) {
    public record History(@JsonIgnore String ticketId, String actorId, TicketStatus status, Instant occurredAt) {}

    static TicketView forMember(Ticket ticket, Member member, List<History> history) {
        var actions = Arrays.stream(TicketAction.values())
                .filter(action -> action.before == ticket.status() && action.acceptsRole(member) && action.inScope(member, ticket))
                .toList();
        return new TicketView(ticket.ticketId(), ticket.dormId(), ticket.title(), ticket.description(),
                ticket.creatorId(), ticket.assigneeId(), ticket.status(), actions, history);
    }
}
