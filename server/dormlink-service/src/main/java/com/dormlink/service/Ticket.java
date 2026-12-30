package com.dormlink.service;

import java.time.Instant;

record Ticket(String ticketId, String dormId, String title, String description,
              String creatorId, String assigneeId, TicketStatus status, Instant updatedAt,
              String roomNumber, boolean managed) {}
