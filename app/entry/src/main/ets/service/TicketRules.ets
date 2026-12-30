import {
  Ticket,
  TicketActionInput,
  TicketEvent,
  TicketHistoryItem
} from './TicketModels';

export const DEFAULT_ASSIGNEE_ID: string = 'u-04';

/**
 * The first round has no technician-list endpoint. ASSIGN therefore uses the
 * agreed demo technician and the server still validates the real assignment.
 */
export function buildActionInput(action: string, note: string): TicketActionInput {
  const input: TicketActionInput = { action: action };
  if (action === 'ASSIGN') {
    input.assigneeId = DEFAULT_ASSIGNEE_ID;
  }
  const trimmedNote = note.trim();
  if (trimmedNote.length > 0) {
    input.note = trimmedNote;
  }
  return input;
}

export function canCreateTicket(roles: string[]): boolean {
  return roles.indexOf('STUDENT') >= 0 || roles.indexOf('LEADER') >= 0;
}

export function canCreateTicketInDorm(roles: string[], dormId: string | null): boolean {
  return canCreateTicket(roles) && dormId !== null && dormId.length > 0;
}

export function validateCreateTicket(roles: string[], dormId: string | null,
  title: string, description: string): string {
  if (!canCreateTicket(roles)) {
    return '当前身份不能创建报修单';
  }
  if (dormId === null || dormId.length === 0) {
    return '当前账号未绑定宿舍，无法创建报修单';
  }
  if (title.trim().length === 0) {
    return '请填写报修标题';
  }
  if (description.trim().length === 0) {
    return '请描述报修情况';
  }
  return '';
}

export function hasAction(ticket: Ticket, action: string): boolean {
  return ticket.allowedActions.indexOf(action) >= 0;
}

export function statusLabel(status: string): string {
  switch (status) {
    case 'OPEN':
      return '待处理';
    case 'ASSIGNED':
      return '已派单';
    case 'IN_PROGRESS':
      return '维修中';
    case 'RESOLVED':
      return '待确认';
    case 'CLOSED':
      return '已完成';
    default:
      return '未知状态';
  }
}

export function statusTextColor(status: string): string {
  switch (status) {
    case 'OPEN':
      return '#9A5B00';
    case 'ASSIGNED':
      return '#006D5D';
    case 'IN_PROGRESS':
      return '#2F5B9A';
    case 'RESOLVED':
      return '#006D5D';
    case 'CLOSED':
      return '#526D73';
    default:
      return '#526D73';
  }
}

export function statusBackgroundColor(status: string): string {
  switch (status) {
    case 'OPEN':
      return '#FFF3DE';
    case 'ASSIGNED':
      return '#E3F5EF';
    case 'IN_PROGRESS':
      return '#E8F0FB';
    case 'RESOLVED':
      return '#E3F5EF';
    case 'CLOSED':
      return '#E8EEEE';
    default:
      return '#E8EEEE';
  }
}

export function actionLabel(action: string): string {
  switch (action) {
    case 'ASSIGN':
      return '派单';
    case 'START':
      return '开始维修';
    case 'COMPLETE':
      return '完工';
    case 'CONFIRM':
      return '确认完成';
    default:
      return '操作';
  }
}

export function actionSuccessMessage(action: string): string {
  switch (action) {
    case 'ASSIGN':
      return '已派单给维修员';
    case 'START':
      return '已开始维修';
    case 'COMPLETE':
      return '已提交完工，等待报修人确认';
    case 'CONFIRM':
      return '已确认完成，工单已关闭';
    default:
      return '操作成功';
  }
}

export function actionSummary(actions: string[]): string {
  if (actions.length === 0) {
    return '';
  }
  const labels: string[] = [];
  for (let index = 0; index < actions.length; index++) {
    labels.push(actionLabel(actions[index]));
  }
  return labels.join(' / ');
}

export function latestHistory(ticket: Ticket): TicketHistoryItem | null {
  if (ticket.history.length === 0) {
    return null;
  }
  return ticket.history[ticket.history.length - 1];
}

export function latestOccurredAt(ticket: Ticket): string {
  const latest = latestHistory(ticket);
  return latest === null ? '' : formatTimestamp(latest.occurredAt);
}

export function formatTimestamp(value: string): string {
  if (value.length === 0) {
    return '';
  }
  return value.replace('T', ' ');
}

export function errorMessageForStatus(status: number, fallback: string): string {
  switch (status) {
    case 0:
      return fallback.length > 0 ? fallback : '网络异常，请检查服务地址后重试';
    case 400:
      return fallback.length > 0 ? fallback : '提交内容不符合要求，请检查后重试';
    case 401:
      return '登录已失效，请重新登录';
    case 403:
      return '当前身份无权执行该操作';
    case 404:
      return '工单不存在或已不在可见范围内，请刷新后确认';
    case 409:
      return '工单状态已发生变化，已重新查询，请确认最新状态';
    case 503:
      return '服务暂不可用，请稍后重试';
    default:
      return fallback.length > 0 ? fallback : '请求未成功，请稍后重试';
  }
}

export function isTicketRefreshEvent(type: string): boolean {
  return type === 'ticket.updated' || type === 'notification.created';
}

/**
 * A owns the single WebSocket. C can use this gate when A forwards events so
 * duplicate or unrelated events do not trigger extra refreshes.
 */
export class TicketEventGate {
  private seenEventIds: string[] = [];

  accept(event: TicketEvent): boolean {
    if (!isTicketRefreshEvent(event.type) || event.eventId.length === 0) {
      return false;
    }
    if (this.seenEventIds.indexOf(event.eventId) >= 0) {
      return false;
    }
    this.seenEventIds.push(event.eventId);
    if (this.seenEventIds.length > 100) {
      this.seenEventIds.shift();
    }
    return true;
  }

  reset(): void {
    this.seenEventIds = [];
  }
}

/**
 * Ignore responses that belong to an earlier identity or an older refresh.
 * Call begin() for each request and check isCurrent() before applying data.
 */
export class RequestGuard {
  private revision: number = 0;

  begin(): number {
    this.revision += 1;
    return this.revision;
  }

  invalidate(): void {
    this.revision += 1;
  }

  isCurrent(token: number): boolean {
    return token === this.revision;
  }
}

export function emptyTicket(): Ticket {
  return {
    ticketId: '',
    dormId: '',
    title: '',
    description: '',
    creatorId: '',
    assigneeId: null,
    status: '',
    allowedActions: [],
    history: []
  };
}

export function ticketInList(tickets: Ticket[], ticketId: string): Ticket | null {
  for (let index = 0; index < tickets.length; index++) {
    if (tickets[index].ticketId === ticketId) {
      return tickets[index];
    }
  }
  return null;
}
