import { webSocket } from '@kit.NetworkKit';

export interface Update {
  eventId: string;
  type: string;
  resourceId: string;
  occurredAt: string;
}

type Listener = (event: Update) => void;
type StatusListener = (connected: boolean) => void;

// One instance per session, shared across all screens. Refresh via HTTP after (re)connecting.
export class Events {
  private socket: webSocket.WebSocket | null = null;
  private retryTimer: number = -1;
  private failures: number = 0;
  private recent: string[] = [];
  private listeners: Set<Listener> = new Set<Listener>();
  private statusListeners: Set<StatusListener> = new Set<StatusListener>();
  private online: boolean = false;

  subscribe(listener: Listener): () => void {
    this.listeners.add(listener);
    return () => { this.listeners.delete(listener); };
  }

  onStatus(listener: StatusListener): () => void {
    this.statusListeners.add(listener);
    listener(this.online);
    return () => { this.statusListeners.delete(listener); };
  }

  private notify(online: boolean): void {
    if (this.online !== online) {
      this.online = online;
      this.statusListeners.forEach((listener: StatusListener) => listener(online));
    }
  }

  private accept(text: string): void {
    let event: Update;
    try {
      event = JSON.parse(text) as Update;
    } catch {
      return;
    }
    if (!event || typeof event.eventId !== 'string' || !event.eventId ||
      typeof event.resourceId !== 'string' || typeof event.occurredAt !== 'string' ||
      !['device.updated', 'command.updated', 'ticket.updated', 'notification.created'].includes(event.type) ||
      this.recent.includes(event.eventId)) {
      return;
    }
    this.recent.push(event.eventId);
    if (this.recent.length > 128) {
      this.recent.shift();
    }
    this.listeners.forEach((listener: Listener) => listener(event));
  }

  connect(origin: string, token: string): void {
    if (this.socket || this.retryTimer !== -1 || !token) {
      return;
    }
    let socket: webSocket.WebSocket;
    try {
      socket = webSocket.createWebSocket();
    } catch {
      this.schedule(origin, token);
      return;
    }
    this.socket = socket;
    const retry = (): void => {
      if (this.socket !== socket) {
        return;
      }
      this.disconnect();
      this.schedule(origin, token);
    };
    try {
      socket.on('open', () => {
        if (this.socket === socket) {
          this.failures = 0;
          this.notify(true);
        }
      });
      socket.on('message', (err, data) => {
        if (!err && this.socket === socket && typeof data === 'string') {
          this.accept(data);
        }
      });
      socket.on('error', retry);
      socket.on('close', retry);
      const headers: Record<string, string> = { 'Authorization': 'Bearer ' + token };
      socket.connect(origin.replace(/^http/, 'ws') + '/ws/v1', { header: headers })
        .then((ok: boolean) => { if (!ok) { retry(); } })
        .catch(retry);
    } catch {
      retry();
    }
  }

  private schedule(origin: string, token: string): void {
    const delay = Math.min(60000, 2000 * Math.pow(2, this.failures++));
    this.retryTimer = setTimeout(() => {
      this.retryTimer = -1;
      this.connect(origin, token);
    }, delay);
  }

  disconnect(): void {
    clearTimeout(this.retryTimer);
    this.retryTimer = -1;
    const socket = this.socket;
    this.socket = null;
    this.notify(false);
    if (socket) {
      try {
        socket.off('open');
        socket.off('message');
        socket.off('error');
        socket.off('close');
        socket.close().catch(() => {});
      } catch {
        // Already disconnected.
      }
    }
  }

  clear(): void {
    this.listeners.clear();
    this.statusListeners.clear();
    this.recent = [];
    this.failures = 0;
    this.disconnect();
  }
}
