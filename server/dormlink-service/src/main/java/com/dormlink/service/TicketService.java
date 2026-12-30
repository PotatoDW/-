package com.dormlink.service;

import com.dormlink.common.ApiException;
import com.dormlink.common.AuthContext;
import com.dormlink.common.DormAccess;
import com.dormlink.common.Member;
import com.dormlink.message.NotificationService;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.HashSet;
import java.util.List;
import java.util.UUID;
import java.util.stream.Collectors;

@Service
public class TicketService {
    private final AuthContext auth;
    private final DormAccess access;
    private final TicketMapper tickets;
    private final NotificationService notifications;

    public TicketService(AuthContext auth, DormAccess access, TicketMapper tickets, NotificationService notifications) {
        this.auth = auth;
        this.access = access;
        this.tickets = tickets;
        this.notifications = notifications;
    }

    @Transactional
    public TicketView create(TicketController.Create request) {
        var member = auth.current();
        access.requireResident(request.dormId());
        var id = UUID.randomUUID().toString();
        tickets.insert(id, request, member.userId(), Instant.now().truncatedTo(ChronoUnit.MILLIS));
        return recordChange(find(id, member), member, null);
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public List<TicketView> list() {
        var member = auth.current();
        var visible = tickets.visible(member.userId(), member.has("STUDENT") || member.has("LEADER"),
                member.has("TECHNICIAN"), member.has("MANAGER"));
        if (visible.isEmpty()) {
            return List.of();
        }
        var ids = visible.stream().map(Ticket::ticketId).toList();
        var history = tickets.history(ids).stream().collect(Collectors.groupingBy(TicketView.History::ticketId));
        return visible.stream()
                .map(ticket -> TicketView.forMember(ticket, member, history.getOrDefault(ticket.ticketId(), List.of())))
                .toList();
    }

    @Transactional
    public TicketView advance(String ticketId, TicketController.Change request) {
        var member = auth.current();
        var action = request.action();
        if (!action.acceptsRole(member)) {
            throw ApiException.forbidden();
        }
        var ticket = find(ticketId, member);
        if (!action.inScope(member, ticket)) {
            throw ApiException.forbidden();
        }
        if (action == TicketAction.ASSIGN) {
            access.requireManager(ticket.dormId());
        }
        if (ticket.status() != action.before) {
            throw conflict();
        }
        var assignee = assigneeFor(request, ticket);
        var time = Instant.now().truncatedTo(ChronoUnit.MILLIS);
        // Keep history in transition order even if two changes happen within one millisecond.
        if (!time.isAfter(ticket.updatedAt())) {
            time = ticket.updatedAt().plusMillis(1);
        }
        if (tickets.advance(ticketId, action.before, action.after, assignee, time) != 1) {
            throw conflict();
        }
        return recordChange(find(ticketId, member), member, request.note());
    }

    private Ticket find(String ticketId, Member member) {
        return tickets.find(ticketId, member.userId())
                .orElseThrow(() -> new ApiException(404, "NOT_FOUND", "资源不存在"));
    }

    private String assigneeFor(TicketController.Change request, Ticket ticket) {
        var id = request.assigneeId();
        if (request.action() == TicketAction.ASSIGN) {
            if (id == null || id.isBlank()) {
                throw new ApiException(400, "INVALID_REQUEST", "派单时必须指定维修人员");
            }
            return tickets.technician(id)
                    .orElseThrow(() -> new ApiException(400, "INVALID_REQUEST", "请选择有效的维修人员"));
        }
        if (id != null) {
            throw new ApiException(400, "INVALID_REQUEST", "仅派单时可以指定维修人员");
        }
        return ticket.assigneeId();
    }

    private TicketView recordChange(Ticket ticket, Member member, String note) {
        var eventId = UUID.randomUUID().toString();
        tickets.addHistory(eventId, ticket, member.userId(), note);
        var managers = tickets.managers(ticket.dormId());
        var viewers = new HashSet<>(managers);
        var recipients = new HashSet<String>();
        var status = ticket.status();
        if (status == TicketStatus.OPEN) {
            recipients.addAll(managers);
        }
        if (tickets.activeResident(ticket.creatorId())) {
            viewers.add(ticket.creatorId());
            if (status == TicketStatus.ASSIGNED || status == TicketStatus.IN_PROGRESS || status == TicketStatus.RESOLVED) {
                recipients.add(ticket.creatorId());
            }
        }
        if (ticket.assigneeId() != null && tickets.technician(ticket.assigneeId()).isPresent()) {
            viewers.add(ticket.assigneeId());
            if (status == TicketStatus.ASSIGNED || status == TicketStatus.CLOSED) {
                recipients.add(ticket.assigneeId());
            }
        }
        var title = ticket.roomNumber() + " 宿舍" + switch (ticket.status()) {
            case OPEN -> "有新报修";
            case ASSIGNED -> "报修已派单";
            case IN_PROGRESS -> "报修已接单";
            case RESOLVED -> "报修已完工，待确认";
            case CLOSED -> "报修已结单";
        };
        notifications.recordTicketUpdate(eventId, ticket.ticketId(), title, ticket.updatedAt(), viewers, recipients);
        return TicketView.forMember(ticket, member, tickets.history(List.of(ticket.ticketId())));
    }

    private ApiException conflict() {
        return new ApiException(409, "CONFLICT", "状态已改变，请刷新后重试");
    }
}
