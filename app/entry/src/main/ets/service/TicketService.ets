import { Api, ApiError } from '../core/Api';
import {
  NotificationItem,
  Ticket,
  TicketActionInput,
  TicketCreateInput
} from './TicketModels';

export async function fetchTickets(api: Api): Promise<Ticket[]> {
  const tickets = await api.get<Ticket[]>('/tickets');
  if (!Array.isArray(tickets)) {
    throw new ApiError(0, '工单响应格式异常');
  }
  return tickets;
}

export async function fetchTicketById(api: Api, ticketId: string): Promise<Ticket | null> {
  const tickets = await fetchTickets(api);
  for (let index = 0; index < tickets.length; index++) {
    if (tickets[index].ticketId === ticketId) {
      return tickets[index];
    }
  }
  return null;
}

export async function createTicket(api: Api, input: TicketCreateInput): Promise<Ticket> {
  return api.post<Ticket>('/tickets', input);
}

export async function submitTicketAction(api: Api, ticketId: string, input: TicketActionInput): Promise<Ticket> {
  return api.post<Ticket>('/tickets/' + encodeURIComponent(ticketId) + '/actions', input);
}

export async function fetchNotifications(api: Api): Promise<NotificationItem[]> {
  const notifications = await api.get<NotificationItem[]>('/notifications');
  if (!Array.isArray(notifications)) {
    throw new ApiError(0, '通知响应格式异常');
  }
  return notifications;
}
