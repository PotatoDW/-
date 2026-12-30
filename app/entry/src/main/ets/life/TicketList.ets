import { Member, roleLabel } from '../account/Account';
import { Api, ApiError } from '../core/Api';
import { Palette } from '../shared/Palette';
import { Ticket } from '../service/TicketModels';
import {
  actionSummary,
  canCreateTicket,
  canCreateTicketInDorm,
  errorMessageForStatus,
  latestOccurredAt,
  RequestGuard,
  statusBackgroundColor,
  statusLabel,
  statusTextColor,
  ticketInList
} from '../service/TicketRules';
import { fetchTickets } from '../service/TicketService';
import { TicketCreateForm } from './TicketCreateForm';
import { TicketDetail } from './TicketDetail';

/**
 * First-round repair list entry for A.
 *
 * Usage: TicketList({ api: api, member: member, reloadKey: this.ticketReloadKey })
 * A owns the single Api/WebSocket. Increment reloadKey for ticket.updated or
 * notification.created; this component also exposes manual refresh for the
 * period before A's push channel is available.
 */
@Component
export struct TicketList {
  api: Api = new Api('http://127.0.0.1:8080', () => {});
  @Prop @Watch('onMemberChanged') member: Member;
  @Prop @Watch('onReloadKeyChanged') reloadKey: number = 0;
  @State private tickets: Ticket[] = [];
  @State private loading: boolean = true;
  @State private refreshing: boolean = false;
  @State private creating: boolean = false;
  @State private selectedTicket: Ticket | null = null;
  @State private errorText: string = '';
  private guard: RequestGuard = new RequestGuard();

  aboutToAppear(): void {
    this.loadTickets(true, false);
  }

  private onMemberChanged(): void {
    this.guard.invalidate();
    this.tickets = [];
    this.loading = true;
    this.refreshing = false;
    this.creating = false;
    this.selectedTicket = null;
    this.errorText = '';
    this.loadTickets(true, false);
  }

  private onReloadKeyChanged(): void {
    if (this.reloadKey > 0) {
      this.loadTickets(false, false);
    }
  }

  private identityText(): string {
    if (this.member.roles.length === 0) {
      return '成员';
    }
    return this.member.roles.map((role: string) => roleLabel(role)).join(' · ');
  }

  private async loadTickets(fullLoading: boolean, keepError: boolean): Promise<void> {
    const requestToken = this.guard.begin();
    if (fullLoading) {
      this.loading = true;
    } else {
      this.refreshing = true;
    }
    if (!keepError) {
      this.errorText = '';
    }
    try {
      const data = await fetchTickets(this.api);
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      this.tickets = data;
      this.syncSelectedTicket();
    } catch (err) {
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      if (err instanceof ApiError) {
        this.errorText = errorMessageForStatus(err.status, err.message);
      } else {
        this.errorText = '查询工单失败，请检查网络后重试';
      }
    } finally {
      if (this.guard.isCurrent(requestToken)) {
        this.loading = false;
        this.refreshing = false;
      }
    }
  }

  private syncSelectedTicket(): void {
    if (this.selectedTicket === null) {
      return;
    }
    const currentId = this.selectedTicket.ticketId;
    const latest = ticketInList(this.tickets, currentId);
    if (latest === null) {
      this.selectedTicket = null;
      this.errorText = '该工单已不在当前可见列表，已返回列表';
    } else {
      this.selectedTicket = latest;
    }
  }

  private handleCreated(ticket: Ticket): void {
    this.creating = false;
    this.tickets = [ticket];
    this.selectedTicket = ticket;
    this.errorText = '';
    this.loadTickets(false, false);
  }

  private handleDetailUnavailable(): void {
    this.selectedTicket = null;
    this.errorText = '该工单已不可见或已删除，已返回列表';
    this.loadTickets(false, true);
  }

  @Builder
  header() {
    Column({ space: 14 }) {
      Column({ space: 4 }) {
        Text('报修工单').width('100%').fontSize(26).fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
        Text('当前身份：' + this.identityText()).width('100%').fontSize(13)
          .fontColor(Palette.muted)
      }.alignItems(HorizontalAlign.Start).width('100%')
      Row({ space: 10 }) {
        Button(this.refreshing ? '刷新中…' : '刷新').layoutWeight(1).height(42)
          .borderRadius(13).backgroundColor(Color.White).fontColor(Palette.teal)
          .enabled(!this.refreshing && !this.loading)
          .onClick(() => { this.loadTickets(false, false); })
        if (canCreateTicket(this.member.roles)) {
          Button('新建报修').layoutWeight(1).height(42).borderRadius(13)
            .backgroundColor(Palette.teal).fontColor(Color.White)
            .enabled(canCreateTicketInDorm(this.member.roles, this.member.dormId) &&
              !this.refreshing && !this.loading)
            .onClick(() => {
              this.creating = true;
              this.errorText = '';
            })
        }
      }.width('100%')
      if (canCreateTicket(this.member.roles) &&
        !canCreateTicketInDorm(this.member.roles, this.member.dormId)) {
        Text('当前账号未绑定宿舍，暂时不能新建报修单。').width('100%').fontSize(12)
          .fontColor('#9A5B00')
      }
      Text('推送未接通时请手动刷新；事件提醒只用于重查当前可见记录。')
        .width('100%').fontSize(12).fontColor(Palette.muted)
    }.width('100%').padding({ left: 20, right: 20, top: 20, bottom: 8 })
  }

  @Builder
  errorBlock() {
    Column({ space: 10 }) {
      Text(this.errorText).width('100%').fontSize(13).fontColor('#B43432')
      if (this.tickets.length > 0) {
        Text('刷新失败，当前仍显示上一次查询结果。').width('100%').fontSize(12)
          .fontColor(Palette.muted)
      }
      Button('重新查询').height(38).borderRadius(12).fontSize(13)
        .backgroundColor(Color.White).fontColor(Palette.teal)
        .enabled(!this.refreshing && !this.loading)
        .onClick(() => { this.loadTickets(this.tickets.length === 0, false); })
    }.width('100%').padding(14).borderRadius(16).backgroundColor('#FDECEC')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  loadingBlock() {
    Column({ space: 10 }) {
      LoadingProgress().width(30).height(30).color(Palette.teal)
      Text('正在查询工单…').fontSize(13).fontColor(Palette.muted)
    }.width('100%').height(180).justifyContent(FlexAlign.Center)
  }

  @Builder
  emptyBlock() {
    Column({ space: 8 }) {
      Text('暂无可见的报修工单').fontSize(17).fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
      Text(canCreateTicket(this.member.roles) ?
        '学生或宿舍长可以点击“新建报修”提交问题。' :
        '当前身份暂时没有需要处理的工单。').fontSize(13).fontColor(Palette.muted)
        .textAlign(TextAlign.Center)
    }.width('100%').padding({ top: 70, bottom: 70 }).justifyContent(FlexAlign.Center)
  }

  @Builder
  ticketCard(ticket: Ticket) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(ticket.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text(statusLabel(ticket.status)).fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(statusTextColor(ticket.status))
          .backgroundColor(statusBackgroundColor(ticket.status))
          .padding({ left: 9, right: 9, top: 4, bottom: 4 }).borderRadius(10)
      }.width('100%').alignItems(VerticalAlign.Top)
      Text('宿舍 ' + ticket.dormId + '  ·  报修人 ' + ticket.creatorId)
        .width('100%').fontSize(12).fontColor(Palette.muted)
      Text(ticket.description).width('100%').fontSize(14).fontColor(Palette.ink)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (actionSummary(ticket.allowedActions).length > 0) {
        Text('待你操作：' + actionSummary(ticket.allowedActions)).width('100%')
          .fontSize(12).fontColor(Palette.teal)
      }
      Row() {
        Text(latestOccurredAt(ticket).length === 0 ? '暂无处理记录' :
          '最近变动 ' + latestOccurredAt(ticket))
          .fontSize(11).fontColor(Palette.muted).layoutWeight(1)
        Text('查看与处理 ›').fontSize(12).fontColor(Palette.teal)
      }.width('100%')
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      this.selectedTicket = ticket;
      this.errorText = '';
    })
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
        this.loadTickets(false, false);
      },
      onChanged: () => {
        this.loadTickets(false, false);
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
        if (this.creating) {
          Scroll() {
            TicketCreateForm({
              api: this.api,
              member: this.member,
              onCreated: (created: Ticket) => { this.handleCreated(created); },
              onCancel: () => { this.creating = false; },
              onConflict: () => { this.loadTickets(false, true); }
            })
          }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
          .padding({ left: 20, right: 20, bottom: 24 })
        } else {
          if (this.errorText.length > 0) {
            Column() {
              this.errorBlock()
            }.width('100%').padding({ left: 20, right: 20, bottom: 10 })
          }
          if (this.loading) {
            this.loadingBlock()
          } else {
            if (this.tickets.length === 0 && this.errorText.length === 0) {
              this.emptyBlock()
            } else {
              Scroll() {
                Column({ space: 12 }) {
                  ForEach(this.tickets, (ticket: Ticket) => {
                    this.ticketCard(ticket)
                  }, (ticket: Ticket) => ticket.ticketId + '-' + ticket.status + '-' +
                    ticket.history.length + '-' + ticket.allowedActions.join(','))
                }.width('100%').padding({ left: 20, right: 20, bottom: 30 })
              }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
            }
          }
        }
      }.width('100%').height('100%').backgroundColor(Palette.paper)
    }
  }
}
