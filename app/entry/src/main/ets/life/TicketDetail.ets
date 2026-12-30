import { Member, roleLabel } from '../account/Account';
import { Api, ApiError } from '../core/Api';
import { Palette } from '../shared/Palette';
import { Ticket, TicketHistoryItem } from '../service/TicketModels';
import {
  actionLabel,
  actionSuccessMessage,
  actionSummary,
  buildActionInput,
  DEFAULT_ASSIGNEE_ID,
  emptyTicket,
  errorMessageForStatus,
  formatTimestamp,
  hasAction,
  RequestGuard,
  statusBackgroundColor,
  statusLabel,
  statusTextColor
} from '../service/TicketRules';
import { fetchTicketById, submitTicketAction } from '../service/TicketService';

/**
 * Shared ticket detail and progress view. Buttons come only from
 * allowedActions; the Java service validates the action again on submit.
 */
@Component
export struct TicketDetail {
  api: Api = new Api('http://127.0.0.1:8080', () => {});
  @Prop @Watch('onMemberChanged') member: Member;
  @Prop @Watch('onTicketChanged') ticket: Ticket;
  @Prop @Watch('onRefreshSignalChanged') refreshSignal: number = 0;
  onBack: () => void = () => {};
  onChanged: () => void = () => {};
  onUnavailable: () => void = () => {};
  @State private current: Ticket = emptyTicket();
  @State private note: string = '';
  @State private busy: boolean = false;
  @State private refreshing: boolean = false;
  @State private submittingAction: string = '';
  @State private errorText: string = '';
  @State private noticeText: string = '';
  private guard: RequestGuard = new RequestGuard();

  aboutToAppear(): void {
    this.current = this.ticket;
  }

  private onMemberChanged(): void {
    this.guard.invalidate();
    this.note = '';
    this.errorText = '';
    this.noticeText = '';
    this.busy = false;
    this.refreshing = false;
    this.submittingAction = '';
    this.current = this.ticket;
  }

  private onTicketChanged(): void {
    if (!this.busy) {
      this.current = this.ticket;
    }
  }

  private onRefreshSignalChanged(): void {
    if (this.refreshSignal > 0) {
      this.refreshDetail('已重新查询工单');
    }
  }

  private identityText(): string {
    if (this.member.roles.length === 0) {
      return '成员';
    }
    return this.member.roles.map((role: string) => roleLabel(role)).join(' · ');
  }

  private async refreshDetail(notice: string): Promise<void> {
    if (this.busy || this.refreshing) {
      return;
    }
    this.refreshing = true;
    this.errorText = '';
    this.noticeText = '';
    const requestToken = this.guard.begin();
    try {
      const latest = await fetchTicketById(this.api, this.current.ticketId);
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      if (latest === null) {
        this.onUnavailable();
        return;
      }
      this.current = latest;
      this.noticeText = notice;
    } catch (err) {
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      if (err instanceof ApiError) {
        this.errorText = errorMessageForStatus(err.status, err.message);
      } else {
        this.errorText = '刷新失败，请检查网络后重试';
      }
    } finally {
      if (this.guard.isCurrent(requestToken)) {
        this.refreshing = false;
      }
    }
  }

  private async act(action: string): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.submittingAction = action;
    this.errorText = '';
    this.noticeText = '';
    const requestToken = this.guard.begin();
    let shouldRefresh = false;
    try {
      const input = buildActionInput(action, this.note);
      const updated = await submitTicketAction(this.api, this.current.ticketId, input);
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      this.current = updated;
      this.note = '';
      this.noticeText = actionSuccessMessage(action);
      this.onChanged();
    } catch (err) {
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      if (err instanceof ApiError) {
        this.errorText = errorMessageForStatus(err.status, err.message);
        shouldRefresh = err.status === 409 || err.status === 404;
      } else {
        this.errorText = '操作失败，请检查网络后重试';
      }
    } finally {
      if (this.guard.isCurrent(requestToken)) {
        this.busy = false;
        this.submittingAction = '';
      }
    }
    if (shouldRefresh) {
      this.onChanged();
      await this.refreshDetail('工单状态已变化，已重新查询');
    }
  }

  private actionButtonText(action: string): string {
    if (this.submittingAction === action) {
      return '正在' + actionLabel(action) + '…';
    }
    if (action === 'ASSIGN') {
      return '派单给 ' + DEFAULT_ASSIGNEE_ID;
    }
    return actionLabel(action);
  }

  @Builder
  header() {
    Row({ space: 8 }) {
      Button('返回').height(34).fontSize(13).fontColor(Palette.teal)
        .backgroundColor(Palette.paper).enabled(!this.busy)
        .onClick(() => { this.onBack(); })
      Text('工单详情').fontSize(20).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
        .layoutWeight(1).textAlign(TextAlign.Center)
      Button(this.refreshing ? '刷新中' : '刷新').height(34).fontSize(13)
        .fontColor(Palette.teal).backgroundColor(Palette.paper)
        .enabled(!this.refreshing && !this.busy)
        .onClick(() => { this.refreshDetail('已刷新'); })
    }.width('100%').alignItems(VerticalAlign.Center)
  }

  @Builder
  metaRow(label: string, value: string) {
    Row() {
      Text(label).width(68).fontSize(13).fontColor(Palette.muted)
      Text(value).layoutWeight(1).fontSize(14).fontColor(Palette.ink)
    }.width('100%').alignItems(VerticalAlign.Top)
  }

  @Builder
  feedback() {
    if (this.errorText.length > 0) {
      Text(this.errorText).width('100%').fontSize(13).fontColor('#B43432')
        .padding(12).borderRadius(12).backgroundColor('#FDECEC')
    }
    if (this.noticeText.length > 0) {
      Text(this.noticeText).width('100%').fontSize(13).fontColor(Palette.teal)
        .padding(12).borderRadius(12).backgroundColor('#E3F5EF')
    }
  }

  @Builder
  actionButton(action: string) {
    Button(this.actionButtonText(action)).width('100%').height(46).borderRadius(14)
      .backgroundColor(Palette.teal).fontColor(Color.White).fontSize(15)
      .enabled(!this.busy && !this.refreshing)
      .onClick(() => { this.act(action); })
  }

  @Builder
  historyList() {
    if (this.current.history.length === 0) {
      Text('暂无处理记录').width('100%').fontSize(13).fontColor(Palette.muted)
    } else {
      ForEach(this.current.history, (item: TicketHistoryItem, index: number) => {
        Row({ space: 10 }) {
          Text((index + 1).toString()).width(26).height(26).textAlign(TextAlign.Center)
            .fontSize(12).fontColor(statusTextColor(item.status))
            .backgroundColor(statusBackgroundColor(item.status)).borderRadius(13)
          Column({ space: 2 }) {
            Text(statusLabel(item.status)).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
            Text('操作人 ' + item.actorId + '  ·  ' + formatTimestamp(item.occurredAt))
              .fontSize(12).fontColor(Palette.muted)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Top)
      }, (item: TicketHistoryItem, index: number) => item.status + '-' + item.occurredAt + '-' + index)
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        this.header()
        Text('当前身份：' + this.identityText()).width('100%').fontSize(12).fontColor(Palette.muted)

        Column({ space: 12 }) {
          Row() {
            Text('#' + this.current.ticketId).fontSize(12).fontColor(Palette.muted).layoutWeight(1)
            Text(statusLabel(this.current.status)).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(statusTextColor(this.current.status))
              .backgroundColor(statusBackgroundColor(this.current.status))
              .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(10)
          }.width('100%')
          Text(this.current.title).width('100%').fontSize(22).fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.current.description).width('100%').fontSize(15).lineHeight(22)
            .fontColor(Palette.ink)
          Divider().color('#E4ECEC')
          this.metaRow('所属宿舍', this.current.dormId)
          this.metaRow('报修人', this.current.creatorId)
          this.metaRow('维修员', this.current.assigneeId === null ||
            this.current.assigneeId.length === 0 ? '待派单' : this.current.assigneeId)
          if (actionSummary(this.current.allowedActions).length > 0) {
            this.metaRow('可执行', actionSummary(this.current.allowedActions))
          }
        }.width('100%').padding(18).borderRadius(20).backgroundColor(Color.White)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 12 }) {
          Text('处理进度').width('100%').fontSize(17).fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          this.historyList()
        }.width('100%').padding(18).borderRadius(20).backgroundColor(Color.White)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 10 }) {
          Text('工单操作').width('100%').fontSize(17).fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          if (this.errorText.length > 0 || this.noticeText.length > 0) {
            this.feedback()
          }
          if (this.current.allowedActions.length === 0) {
            Text(this.current.status === 'CLOSED' ? '工单已关闭，无需继续操作。' :
              '当前身份暂无可执行操作，请等待对应角色处理。')
              .width('100%').fontSize(13).fontColor(Palette.muted)
          } else {
            if (hasAction(this.current, 'ASSIGN')) {
              Text('首轮约定：派单给维修员 ' + DEFAULT_ASSIGNEE_ID + '，由服务端再次校验权限。')
                .width('100%').fontSize(12).fontColor(Palette.muted)
            }
            TextInput({ placeholder: '处理备注（可选）', text: this.note })
              .height(46).borderRadius(14).backgroundColor(Palette.paper).fontColor(Palette.ink)
              .enabled(!this.busy && !this.refreshing)
              .onChange((value: string) => { this.note = value; })
            if (hasAction(this.current, 'ASSIGN')) {
              this.actionButton('ASSIGN')
            }
            if (hasAction(this.current, 'START')) {
              this.actionButton('START')
            }
            if (hasAction(this.current, 'COMPLETE')) {
              this.actionButton('COMPLETE')
            }
            if (hasAction(this.current, 'CONFIRM')) {
              this.actionButton('CONFIRM')
            }
          }
        }.width('100%').padding(18).borderRadius(20).backgroundColor(Color.White)
        .alignItems(HorizontalAlign.Start)
      }.width('100%').padding({ left: 20, right: 20, top: 20, bottom: 34 })
    }.width('100%').height('100%').align(Alignment.Top).backgroundColor(Palette.paper)
  }
}
