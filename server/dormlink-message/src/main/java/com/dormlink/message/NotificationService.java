package com.dormlink.message;

import com.dormlink.common.UserEventPublisher;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.time.Instant;
import java.util.Set;
import java.util.UUID;

@Service
public class NotificationService {
    private static final Logger log = LoggerFactory.getLogger(NotificationService.class);
    private final NotificationMapper notifications;
    private final UserEventPublisher events;

    public NotificationService(NotificationMapper notifications, UserEventPublisher events) {
        this.notifications = notifications;
        this.events = events;
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public void recordTicketUpdate(String eventId, String ticketId, String title, Instant occurredAt,
                                   Set<String> viewers, Set<String> recipients) {
        var viewerIds = Set.copyOf(viewers);
        var recipientIds = Set.copyOf(recipients);
        for (String recipient : recipientIds) {
            var notification = new Notification(UUID.randomUUID().toString(), ticketId, title, occurredAt);
            notifications.insert(eventId, recipient, notification);
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                viewerIds.forEach(user -> publish(user, "ticket.updated", ticketId));
                recipientIds.forEach(user -> publish(user, "notification.created", ticketId));
            }
        });
    }

    private void publish(String userId, String type, String ticketId) {
        try {
            events.publish(userId, type, ticketId);
        } catch (RuntimeException ex) {
            // The write is already committed. Other recipients can still refresh over HTTP.
            log.warn("Failed to publish {} for ticket {}: {}", type, ticketId, ex.getClass().getSimpleName());
        }
    }
}
