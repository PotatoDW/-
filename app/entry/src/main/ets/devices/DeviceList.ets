import { Api } from '../core/Api';
import { Palette } from '../shared/Palette';
import { Device, DeviceEvent, DeviceModel, deviceModel, LampAction } from './DeviceModel';

class DeviceRow {
  device: Device;
  progress: string;
  error: string;
  locked: boolean;
  retry: boolean;

  constructor(device: Device, action?: LampAction) {
    this.device = device;
    this.progress = action?.label() ?? '';
    this.error = action?.error ?? '';
    this.locked = action?.locked() ?? false;
    this.retry = action?.retry ?? false;
  }
}

@Component
export struct DeviceList {
  @Require api: Api;
  @Prop @Watch('connect') dormId: string | null = null;
  @Prop @Watch('connect') active: boolean = true;
  @Prop @Watch('onEvent') event: DeviceEvent | null = null;
  @State private rows: DeviceRow[] = [];
  @State private selected: string = '';
  @State private loading: boolean = false;
  @State private error: string = '';
  private model: DeviceModel | null = null;

  aboutToAppear(): void {
    this.connect();
  }

  aboutToDisappear(): void {
    this.model?.leave();
  }

  private onEvent(): void {
    if (this.event) {
      this.model?.onEvent(this.event);
    }
  }

  private connect(): void {
    this.model?.leave();
    this.model = null;
    this.rows = [];
    this.selected = '';
    this.loading = false;
    this.error = '';
    if (this.active && this.dormId) {
      const model = deviceModel(this.api, this.dormId);
      this.model = model;
      model.enter(() => {
        this.loading = model.loading;
        this.error = model.error;
        this.rows = model.devices.map((d: Device) => new DeviceRow(d, model.actions.get(d.deviceId)));
        if (!this.rows.some((row: DeviceRow) => row.device.deviceId === this.selected)) {
          this.selected = '';
        }
      });
    }
  }

  @Builder
  controls(row: DeviceRow) {
    Column({ space: 12 }) {
      Text('设备编号  ' + row.device.deviceId).fontSize(13).fontColor(Palette.muted)
      if (row.device.online !== true) {
        Text('设备在线后可控制灯光').fontColor(Palette.muted).fontSize(14)
      }
      if (row.retry) {
        Button('重试原命令').backgroundColor(Palette.teal).enabled(row.device.online === true && !this.loading && !this.error)
          .onClick(() => { this.model?.retry(row.device.deviceId); })
      } else {
        Row({ space: 12 }) {
          Button('开灯').layoutWeight(1).backgroundColor(Palette.teal)
            .onClick(() => { this.model?.send(row.device.deviceId, true); })
          Button('关灯').layoutWeight(1).backgroundColor(Palette.ink)
            .onClick(() => { this.model?.send(row.device.deviceId, false); })
        }.width('100%').enabled(row.device.online === true && !row.locked && !this.loading && !this.error)
      }
      Button('返回设备列表').backgroundColor(Palette.paper).fontColor(Palette.teal)
        .onClick(() => { this.selected = ''; })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  card(row: DeviceRow) {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text(row.device.name).fontSize(19).fontWeight(FontWeight.Bold).fontColor(Palette.ink).layoutWeight(1)
        Text(row.device.online === null ? '在线未知' : (row.device.online ? '在线' : '离线'))
          .fontSize(13).fontColor(Palette.ink).borderRadius(12).padding(7)
          .backgroundColor(row.device.online ? Palette.mint : Palette.paper)
      }.width('100%')
      Divider()
      Row({ space: 16 }) {
        Text(row.device.temperatureC === null ? '温度未知' : row.device.temperatureC + ' ℃')
          .fontSize(23).fontWeight(FontWeight.Medium).fontColor(Palette.ink)
        Text(row.device.lampStatus === null ? '灯光未知' : (row.device.lampStatus ? '灯已开' : '灯已关'))
          .fontSize(18).fontColor(Palette.ink)
      }
      Text('最近上报  ' + (row.device.reportedAt?.replace('T', ' ') ?? '暂无记录'))
        .fontSize(13).fontColor(Palette.muted)
      if (row.device.stale) {
        Text('上报已过期，以上为历史数据').fontSize(14).fontColor('#945300')
      }
      if (row.progress) {
        Text(row.progress).fontSize(15).fontWeight(FontWeight.Medium).fontColor(Palette.ink)
      }
      if (row.error) {
        Text(row.error).fontSize(14).fontColor('#B43432')
      }
      if (this.selected) {
        this.controls(row)
      } else {
        Button('详情与灯控').width('100%').backgroundColor(Palette.paper).fontColor(Palette.teal)
          .onClick(() => { this.selected = row.device.deviceId; })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(20).borderRadius(22).backgroundColor(Color.White)
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Text(this.selected ? '设备详情' : '宿舍设备').fontSize(23).fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink).layoutWeight(1)
        if (this.dormId) {
          Button(this.loading ? '刷新中…' : '刷新').fontColor(Color.White).backgroundColor(Palette.teal)
            .enabled(!this.loading).onClick(() => { this.model?.refresh(); })
        }
      }.width('100%')
      if (!this.dormId) {
        Text('当前账号未绑定宿舍').fontColor(Palette.muted)
      } else {
        Text('暂未接入推送，可手动刷新设备和命令进度').fontSize(13).fontColor(Palette.muted)
        if (this.error) {
          Text('加载失败 · ' + this.error + (this.rows.length ? '。下方为上次数据' : ''))
            .fontColor('#B43432').fontSize(14)
        } else if (!this.loading && this.rows.length === 0) {
          Text('本宿舍暂无设备').fontColor(Palette.muted)
        }
        ForEach(this.rows, (row: DeviceRow) => {
          if (!this.selected || this.selected === row.device.deviceId) {
            this.card(row)
          }
        })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
