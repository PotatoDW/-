import { Member, roleLabel } from '../account/Account';
import { Api, ApiError } from '../core/Api';
import { Palette } from '../shared/Palette';
import { NotificationItem, Ticket } from '../service/TicketModels';
import { formatTimestamp, RequestGuard } from '../service/TicketRules';
import { fetchNotifications, fetchTicketById } from '../service/TicketService';
import { TicketDetail } from '../life/TicketDetail';

/**
 * Notification list entry for A. Tapping a notification finds the ticket in the
 * existing GET /tickets response (first round has no ticket-detail endpoint).
 * The component has no push connection of its own; A can increment reloadKey
 * and the user can always refresh manually.
 */
@Component
export struct Inbox {
  api: Api = new Api('http://127.0.0.1:8080', () => {});
  @Prop @Watch('onMemberChanged') member: Member;
  @Prop @Watch('onReloadKeyChanged') reloadKey: number = 0;
  @State private notifications: NotificationItem[] = [];
  @State private loading: boolean = true;
  @State private refreshing: boolean = false;
  @State private openingId: string = '';
  @State private selectedTicket: Ticket | null = null;
  @State private errorText: string = '';
  private listGuard: RequestGuard = new RequestGuard();
  private openGuard: RequestGuard = new RequestGuard();

  aboutToAppear(): void {
    this.loadNotifications(true, false);
  }

  private onMemberChanged(): void {
    this.listGuard.invalidate();
    this.openGuard.invalidate();
    this.notifications = [];
    this.loading = true;
    this.refreshing = false;
    this.openingId = '';
    this.selectedTicket = null;
    this.errorText = '';
    this.loadNotifications(true, false);
  }

  private onReloadKeyChanged(): void {
    if (this.reloadKey > 0) {
      this.loadNotifications(false, false);
    }
    // TicketDetail also receives reloadKey, so an open ticket is refreshed there.
  }

  private identityText(): string {
    if (this.member.roles.length === 0) {
      return '成员';
    }
    return this.member.roles.map((role: string) => roleLabel(role)).join(' · ');
  }

  private async loadNotifications(fullLoading: boolean, keepError: boolean): Promise<void> {
    const requestToken = this.listGuard.begin();
    if (fullLoading) {
      this.loading = true;
    } else {
      this.refreshing = true;
    }
    if (!keepError) {
      this.errorText = '';
    }
    try {
      const data = await fetchNotifications(this.api);
      if (!this.listGuard.isCurrent(requestToken)) {
        return;
      }
      this.notifications = data;
    } catch (err) {
      if (!this.listGuard.isCurrent(requestToken)) {
        return;
      }
      if (err instanceof ApiError) {
        this.errorText = this.listErrorText(err);
      } else {
        this.errorText = '查询通知失败，请检查网络后重试';
      }
    } finally {
      if (this.listGuard.isCurrent(requestToken)) {
        this.loading = false;
        this.refreshing = false;
      }
    }
  }

  private listErrorText(err: ApiError): string {
    switch (err.status) {
      case 401:
        return '登录已失效，请重新登录';
      case 403:
        return '当前身份无权查看通知';
      case 503:
        return '通知服务暂不可用，请稍后重试';
      default:
        return err.message.length > 0 ? err.message : '查询通知失败，请检查网络后重试';
    }
  }

  private async openNotification(item: NotificationItem): Promise<void> {
    if (this.openingId.length > 0) {
      return;
    }
    this.openingId = item.notificationId;
    this.errorText = '';
    const requestToken = this.openGuard.begin();
    try {
      const ticket = await fetchTicketById(this.api, item.resourceId);
      if (!this.openGuard.isCurrent(requestToken)) {
        return;
      }
      if (ticket === null) {
        this.errorText = '关联工单已不可见或尚未出现在你的列表中';
        return;
      }
      this.selectedTicket = ticket;
    } catch (err) {
      if (!this.openGuard.isCurrent(requestToken)) {
        return;
      }
      if (err instanceof ApiError) {
        this.errorText = err.status === 404 ?
          '关联工单已不可见或尚未出现在你的列表中' :
          (err.message.length > 0 ? err.message : '打开工单失败，请稍后重试');
      } else {
        this.errorText = '打开工单失败，请检查网络后重试';
      }
    } finally {
      if (this.openGuard.isCurrent(requestToken)) {
        this.openingId = '';
      }
    }
  }

  private async refreshSelectedTicket(): Promise<void> {
    if (this.selectedTicket === null) {
      return;
    }
    const ticketId = this.selectedTicket.ticketId;
    const requestToken = this.openGuard.begin();
    try {
      const latest = await fetchTicketById(this.api, ticketId);
      if (!this.openGuard.isCurrent(requestToken)) {
        return;
      }
      if (latest === null) {
        this.selectedTicket = null;
        this.errorText = '该工单已不可见或已删除，已返回通知列表';
        return;
      }
      this.selectedTicket = latest;
    } catch (err) {
      // TicketDetail reports its own refresh errors; keep the current detail visible here.
    }
  }

  private handleDetailUnavailable(): void {
    this.selectedTicket = null;
    this.errorText = '该工单已不可见或已删除，已返回通知列表';
    this.loadNotifications(false, true);
  }

  @Builder
  header() {
    Column({ space: 14 }) {
      Column({ space: 4 }) {
        Text('消息通知').width('100%').fontSize(26).fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
        Text('当前身份：' + this.identityText()).width('100%').fontSize(13)
          .fontColor(Palette.muted)
      }.alignItems(HorizontalAlign.Start).width('100%')
      Button(this.refreshing ? '刷新中…' : '刷新通知').width('100%').height(42)
        .borderRadius(13).backgroundColor(Color.White).fontColor(Palette.teal)
        .enabled(!this.refreshing && !this.loading)
        .onClick(() => { this.loadNotifications(false, false); })
      Text('当前可手动刷新；推送未接入时，以本次查询结果为准。')
        .width('100%').fontSize(12).fontColor(Palette.muted)
    }.width('100%').padding({ left: 20, right: 20, top: 20, bottom: 8 })
  }

  @Builder
  errorBlock() {
    Column({ space: 10 }) {
      Text(this.errorText).width('100%').fontSize(13).fontColor('#B43432')
      if (this.notifications.length > 0) {
        Text('刷新失败，当前仍显示上一次查询结果。').width('100%').fontSize(12)
          .fontColor(Palette.muted)
      }
      Button('重新查询').height(38).borderRadius(12).fontSize(13)
        .backgroundColor(Color.White).fontColor(Palette.teal)
        .enabled(!this.refreshing && !this.loading)
        .onClick(() => { this.loadNotifications(this.notifications.length === 0, false); })
    }.width('100%').padding(14).borderRadius(16).backgroundColor('#FDECEC')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  loadingBlock() {
    Column({ space: 10 }) {
      LoadingProgress().width(30).height(30).color(Palette.teal)
      Text('正在查询通知…').fontSize(13).fontColor(Palette.muted)
    }.width('100%').height(180).justifyContent(FlexAlign.Center)
  }

  @Builder
  emptyBlock() {
    Column({ space: 8 }) {
      Text('暂无通知').fontSize(17).fontWeight(FontWeight.Medium).fontColor(Palette.ink)
      Text('有新的报修状态变化时，这里会出现对应提醒。').fontSize(13)
        .fontColor(Palette.muted).textAlign(TextAlign.Center)
    }.width('100%').padding({ top: 70, bottom: 70 }).justifyContent(FlexAlign.Center)
  }

  @Builder
  notificationCard(item: NotificationItem) {
    Column({ space: 7 }) {
      Text(item.title).width('100%').fontSize(16).fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text('关联工单 ' + item.resourceId).width('100%').fontSize(12)
        .fontColor(Palette.muted)
      Row() {
        Text(formatTimestamp(item.createdAt)).fontSize(11).fontColor(Palette.muted)
          .layoutWeight(1)
        Text(this.openingId === item.notificationId ? '正在打开…' : '查看工单 ›')
          .fontSize(12).fontColor(Palette.teal)
      }.width('100%')
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
    .alignItems(HorizontalAlign.Start)
    .onClick(() => { this.openNotification(item); })
  }

  @Builder
  detail(ticket: Ticket) {
    TicketDetail({
      api: this.api,
      member: this.member,
      ticket: ticket,
      refreshSignal: this.reloadKey,
      onBack: () => {
        this.selectedTicket = null;
        this.loadNotifications(false, false);
      },
      onChanged: () => {
        this.loadNotifications(false, false);
        this.refreshSelectedTicket();
      },
      onUnavailable: () => {
        this.handleDetailUnavailable();
      }
    })
  }

  build() {
    if (this.selectedTicket !== null) {
      this.detail(this.selectedTicket)
    } else {
      Column() {
        this.header()
        if (this.errorText.length > 0) {
          Column() {
            this.errorBlock()
          }.width('100%').padding({ left: 20, right: 20, bottom: 10 })
        }
        if (this.loading) {
          this.loadingBlock()
        } else {
          if (this.notifications.length === 0 && this.errorText.length === 0) {
            this.emptyBlock()
          } else {
            Scroll() {
              Column({ space: 12 }) {
                ForEach(this.notifications, (item: NotificationItem) => {
                  this.notificationCard(item)
                }, (item: NotificationItem) => item.notificationId + '-' + item.createdAt + '-' +
                  item.title)
              }.width('100%').padding({ left: 20, right: 20, bottom: 30 })
            }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
          }
        }
      }.width('100%').height('100%').backgroundColor(Palette.paper)
    }
  }
}
