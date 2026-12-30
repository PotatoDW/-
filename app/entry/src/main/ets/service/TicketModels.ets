export interface TicketHistoryItem {
  actorId: string;
  status: string;
  occurredAt: string;
}

export interface Ticket {
  ticketId: string;
  dormId: string;
  title: string;
  description: string;
  creatorId: string;
  assigneeId: string | null;
  status: string;
  allowedActions: string[];
  history: TicketHistoryItem[];
}

export interface TicketCreateInput {
  dormId: string;
  title: string;
  description: string;
}

export interface TicketActionInput {
  action: string;
  assigneeId?: string;
  note?: string;
}

export interface NotificationItem {
  notificationId: string;
  resourceId: string;
  title: string;
  createdAt: string;
}

export interface TicketEvent {
  eventId: string;
  type: string;
  resourceId: string;
  occurredAt: string;
}
