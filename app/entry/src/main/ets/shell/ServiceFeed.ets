import { Api, ApiError } from '../core/Api';
import { Update } from '../core/Events';
import { Feedback } from '../shared/Feedback';
import { Palette } from '../shared/Palette';
import { Page } from './Routes';

interface Device {
  name: string;
  temperatureC: number | null;
  lampStatus: boolean | null;
  reportedAt: string | null;
  stale: boolean;
  online: boolean | null;
}

interface Ticket {
  title: string;
  description: string;
  status: string;
}

interface Notice {
  title: string;
  createdAt: string;
}

interface RowInfo {
  heading: string;
  detail: string;
  note: string;
}

function deviceRow(device: Device): RowInfo {
  const temp = device.temperatureC === null ? '暂无温度' : device.temperatureC + ' ℃';
  const lamp = device.lampStatus === null ? '灯光未知' : (device.lampStatus ? '灯已开' : '灯已关');
  const online = device.online === null ? '连接未知' : (device.online ? '在线' : '离线');
  return {
    heading: device.name, detail: online + '  ·  ' + temp + '  ·  ' + lamp,
    note: (device.stale ? '已过期  ·  ' : '') + (device.reportedAt || '暂无上报')
  };
}

function ticketRow(ticket: Ticket): RowInfo {
  const labels: Record<string, string> = {
    'OPEN': '待派单', 'ASSIGNED': '已指派', 'IN_PROGRESS': '维修中',
    'RESOLVED': '待确认', 'CLOSED': '已完成'
  };
  return { heading: ticket.title, detail: ticket.description, note: labels[ticket.status] || ticket.status };
}

// Read-only shell integration. Replace the matching branch in Workspace as B/C pages land.
@Component
export struct ServiceFeed {
  api?: Api;
  @Prop @Watch('reset') page: Page;
  dormId: string | null = null;
  @State private rows: RowInfo[] = [];
  @State private loading: boolean = true;
  @State private errorText: string = '';
  private revision: number = 0;
  private unsubscribe: () => void = () => {};
  private stopStatus: () => void = () => {};

  aboutToAppear(): void {
    if (!this.api) {
      throw new Error('Authenticated API required');
    }
    this.unsubscribe = this.api.events.subscribe((event: Update) => {
      if ((this.page === Page.Devices && ['device.updated', 'command.updated'].includes(event.type)) ||
          (this.page === Page.Tickets && event.type === 'ticket.updated') ||
          (this.page === Page.Inbox && event.type === 'notification.created')) {
        this.load();
      }
    });
    let first = true;
    this.stopStatus = this.api.events.onStatus((online: boolean) => {
      if (!first && online) {
        this.load();
      }
      first = false;
    });
    this.reset();
  }

  aboutToDisappear(): void {
    this.revision++;
    this.unsubscribe();
    this.stopStatus();
  }

  private reset(): void {
    this.rows = [];
    this.load();
  }

  private async query(): Promise<RowInfo[]> {
    if (!this.api) {
      throw new Error('Authenticated API required');
    }
    if (this.page === Page.Devices && this.dormId) {
      const devices = await this.api.get<Device[]>('/dorms/' + encodeURIComponent(this.dormId) + '/devices');
      return devices.map(deviceRow);
    }
    if (this.page === Page.Tickets) {
      const tickets = await this.api.get<Ticket[]>('/tickets');
      return tickets.map(ticketRow);
    }
    if (this.page === Page.Inbox) {
      const notices = await this.api.get<Notice[]>('/notifications');
      return notices.map((item: Notice): RowInfo => {
        return { heading: item.title, detail: '', note: item.createdAt };
      });
    }
    return [];
  }

  private async load(): Promise<void> {
    const current = ++this.revision;
    this.loading = true;
    this.errorText = '';
    try {
      const result = await this.query();
      if (current === this.revision) {
        this.rows = result;
      }
    } catch (err) {
      if (current === this.revision) {
        this.errorText = err instanceof ApiError ? err.message : '获取数据失败';
      }
    } finally {
      if (current === this.revision) {
        this.loading = false;
      }
    }
  }

  build() {
    Column({ space: 12 }) {
      if (this.loading || this.errorText || !this.rows.length) {
        Feedback({
          loading: this.loading, errorText: this.errorText, retry: () => { this.load(); },
          emptyText: this.page === Page.Devices ? '暂无已绑定设备' :
            (this.page === Page.Inbox ? '暂无消息' : '暂无工单')
        })
      } else {
        Row() {
          Text('共 ' + this.rows.length + ' 条').fontColor(Palette.muted).fontSize(14)
          Blank()
          Button('刷新').height(42).fontColor(Palette.teal).backgroundColor(Palette.soft)
            .onClick(() => { this.load(); })
        }.width('100%')
        ForEach(this.rows, (item: RowInfo) => {
          Column({ space: 9 }) {
            Text(item.heading).fontColor(Palette.ink).fontSize(18).fontWeight(FontWeight.Medium)
            if (item.detail) {
              Text(item.detail).fontSize(15).fontColor(Palette.muted)
            }
            Text(item.note).fontSize(13).fontColor(Palette.teal)
          }.alignItems(HorizontalAlign.Start).padding(20).width('100%')
          .borderRadius(18).backgroundColor(Color.White)
        })
      }
    }.width('100%')
  }
}
