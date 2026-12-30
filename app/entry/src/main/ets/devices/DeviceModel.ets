import { util } from '@kit.ArkTS';
import { Api, ApiError } from '../core/Api';

export interface Device {
  deviceId: string;
  dormId: string;
  name: string;
  online: boolean | null;
  stale: boolean;
  temperatureC: number | null;
  lampStatus: boolean | null;
  reportedAt: string | null;
}

export interface DeviceEvent {
  eventId: string;
  type: string;
  resourceId: string;
  occurredAt: string;
}

interface LampRequest {
  clientRequestId: string;
  commandName: string;
  onOff: boolean;
}

interface Command {
  commandId: string;
  deviceId: string;
  targetOn: boolean;
  status: string;
  updatedAt: string;
  reason: string | null;
}

export class LampAction {
  request: LampRequest;
  command: Command | null = null;
  busy: boolean = false;
  error: string = '';
  retry: boolean = false;

  constructor(id: string, on: boolean) {
    this.request = { clientRequestId: id, commandName: 'switchLamp', onOff: on };
  }

  pending(): boolean {
    return this.command?.status === 'PENDING' || this.command?.status === 'ACKED';
  }

  locked(): boolean {
    return this.busy || this.retry || this.pending();
  }

  label(): string {
    const target = this.request.onOff ? '开灯' : '关灯';
    let state = '正在提交';
    if (this.command !== null) {
      switch (this.command.status) {
        case 'PENDING': state = '已受理，执行中'; break;
        case 'ACKED': state = '已回复，状态待确认'; break;
        case 'CONFIRMED': state = '已确认'; break;
        case 'FAILED': state = '执行失败'; break;
        case 'TIMEOUT': state = '设备回复超时'; break;
      }
      if (this.command.reason) {
        state += ' · ' + this.command.reason;
      }
    } else if (this.error) {
      state = this.retry ? '提交结果未知' : '提交失败';
    }
    return target + ' · ' + state;
  }
}

function failure(err: Error): string {
  if (err instanceof ApiError) {
    switch (err.status) {
      case 401: return '登录已失效，请重新登录';
      case 403: return '无权访问该设备或宿舍';
      case 409: return '状态冲突，请核对刷新后的设备信息';
    }
  }
  return err.message || '请求失败，请重试';
}

// Keep operations across remounts only within the same login and dorm.
const sessions = new WeakMap<Api, Map<string, DeviceModel>>();

export function deviceModel(api: Api, dormId: string): DeviceModel {
  let rooms = sessions.get(api);
  if (!rooms) {
    rooms = new Map<string, DeviceModel>();
    sessions.set(api, rooms);
  }
  let model = rooms.get(dormId);
  if (!model) {
    model = new DeviceModel(api, dormId);
    rooms.set(dormId, model);
  }
  return model;
}

export class DeviceModel {
  devices: Device[] = [];
  actions: Map<string, LampAction> = new Map<string, LampAction>();
  error: string = '';
  loading: boolean = false;
  private api: Api;
  private dorm: string;
  private revision: number = 0;
  private events: string[] = [];
  private timer: number = -1;
  private remaining: number = 0;
  private notify: (() => void) | null = null;

  constructor(api: Api, dorm: string) {
    this.api = api;
    this.dorm = dorm;
  }

  enter(notify: () => void): void {
    this.leave();
    this.notify = notify;
    this.refresh();
  }

  leave(): void {
    this.notify = null;
    clearTimeout(this.timer);
    this.revision++;
    this.loading = false;
  }

  onEvent(event: DeviceEvent): void {
    if (!this.notify || !event.eventId || this.events.includes(event.eventId)) {
      return;
    }
    this.events.push(event.eventId);
    if (this.events.length > 128) {
      this.events.shift();
    }
    if (event.type === 'device.updated' && this.devices.some((d: Device) => d.deviceId === event.resourceId)) {
      this.load();
    } else if (event.type === 'command.updated') {
      this.actions.forEach((action: LampAction, id: string) => {
        if (action.command?.commandId === event.resourceId && action.pending() && !action.busy) {
          this.update(id, action);
        }
      });
    }
  }

  refresh(): void {
    this.remaining = 30;
    this.load();
    this.poll();
  }

  private async load(): Promise<void> {
    const revision = ++this.revision;
    this.loading = true;
    this.notify?.();
    try {
      const rows = await this.api.get<Device[]>('/dorms/' + encodeURIComponent(this.dorm) + '/devices');
      if (revision !== this.revision) {
        return;
      }
      if (!Array.isArray(rows) || rows.some((d: Device) => d.dormId !== this.dorm || !d.deviceId)) {
        throw new Error('设备信息与宿舍不匹配');
      }
      this.devices = rows;
      this.error = '';
    } catch (err) {
      if (revision === this.revision) {
        this.error = failure(err as Error);
        if (err instanceof ApiError && (err.status === 401 || err.status === 403)) {
          this.devices = [];
        }
      }
    } finally {
      if (revision === this.revision) {
        this.loading = false;
        this.notify?.();
      }
    }
  }

  send(deviceId: string, on: boolean): void {
    const device = this.devices.find((d: Device) => d.deviceId === deviceId);
    if (!device || device.online !== true || this.error || this.loading || this.actions.get(deviceId)?.locked()) {
      return;
    }
    const action = new LampAction(util.generateRandomUUID(), on);
    this.actions.set(deviceId, action);
    this.remaining = 30;
    this.update(deviceId, action);
  }

  retry(deviceId: string): void {
    const action = this.actions.get(deviceId);
    const device = this.devices.find((d: Device) => d.deviceId === deviceId);
    if (device?.online === true && action?.retry && !action.busy && !this.error && !this.loading) {
      this.remaining = 30;
      this.update(deviceId, action);
    }
  }

  private poll(): void {
    if (!this.notify) {
      return;
    }
    clearTimeout(this.timer);
    this.actions.forEach((action: LampAction, id: string) => {
      if (action.pending() && !action.busy) {
        this.update(id, action);
      }
    });
  }

  private schedule(): void {
    if (this.notify && this.remaining > 0) {
      clearTimeout(this.timer);
      this.timer = setTimeout(() => {
        this.remaining--;
        this.poll();
      }, 2000);
    }
  }

  private async update(id: string, action: LampAction): Promise<void> {
    action.busy = true;
    action.error = '';
    action.retry = false;
    this.notify?.();
    const old = action.command;
    try {
      const result = old === null ?
        await this.api.post<Command>('/devices/' + encodeURIComponent(id) + '/commands', action.request) :
        await this.api.get<Command>('/commands/' + encodeURIComponent(old.commandId));
      if (!result.commandId || result.deviceId !== id || result.targetOn !== action.request.onOff ||
        (old && old.commandId !== result.commandId) ||
        !['PENDING', 'ACKED', 'CONFIRMED', 'FAILED', 'TIMEOUT'].includes(result.status)) {
        throw new Error('命令响应不匹配，请重新查询');
      }
      action.command = result;
      if (!action.pending() && this.notify) {
        this.load();
      }
    } catch (err) {
      action.error = failure(err as Error);
      action.retry = !old && (!(err instanceof ApiError) || err.status === 0 || err.status >= 500);
      if (err instanceof ApiError && err.status === 409 && this.notify) {
        this.load();
      }
    } finally {
      action.busy = false;
      this.notify?.();
      if (action.pending()) {
        this.schedule();
      }
    }
  }
}
