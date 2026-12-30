import { Member, roleLabel } from '../account/Account';
import { Api, ApiError } from '../core/Api';
import { Palette } from '../shared/Palette';
import { Ticket, TicketCreateInput } from '../service/TicketModels';
import { validateCreateTicket, errorMessageForStatus, RequestGuard } from '../service/TicketRules';
import { createTicket } from '../service/TicketService';

/**
 * Student/leader repair form. The parent supplies the shared Api session and
 * the current member; switching members invalidates an in-flight submission.
 */
@Component
export struct TicketCreateForm {
  api: Api = new Api('http://127.0.0.1:8080', () => {});
  @Prop @Watch('onMemberChanged') member: Member;
  onCreated: (ticket: Ticket) => void = () => {};
  onCancel: () => void = () => {};
  onConflict: () => void = () => {};
  @State private title: string = '';
  @State private description: string = '';
  @State private submitting: boolean = false;
  @State private errorText: string = '';
  private guard: RequestGuard = new RequestGuard();

  private onMemberChanged(): void {
    this.guard.invalidate();
    this.title = '';
    this.description = '';
    this.errorText = '';
    this.submitting = false;
  }

  private identityText(): string {
    if (this.member.roles.length === 0) {
      return '成员';
    }
    return this.member.roles.map((role: string) => roleLabel(role)).join(' · ');
  }

  private async submit(): Promise<void> {
    if (this.submitting) {
      return;
    }
    this.errorText = '';
    const validation = validateCreateTicket(this.member.roles, this.member.dormId,
      this.title, this.description);
    if (validation.length > 0) {
      this.errorText = validation;
      return;
    }
    const dormId = this.member.dormId;
    if (dormId === null) {
      this.errorText = '当前账号未绑定宿舍，无法创建报修单';
      return;
    }
    const input: TicketCreateInput = {
      dormId: dormId,
      title: this.title.trim(),
      description: this.description.trim()
    };
    const requestToken = this.guard.begin();
    this.submitting = true;
    try {
      const created = await createTicket(this.api, input);
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      this.title = '';
      this.description = '';
      this.onCreated(created);
    } catch (err) {
      if (!this.guard.isCurrent(requestToken)) {
        return;
      }
      if (err instanceof ApiError) {
        this.errorText = errorMessageForStatus(err.status, err.message);
        if (err.status === 409) {
          this.onConflict();
        }
      } else {
        this.errorText = '提交失败，请检查网络后重试';
      }
    } finally {
      if (this.guard.isCurrent(requestToken)) {
        this.submitting = false;
      }
    }
  }

  @Builder
  fieldLabel(text: string) {
    Text(text).width('100%').fontSize(13).fontWeight(FontWeight.Medium).fontColor(Palette.muted)
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 4 }) {
          Text('新建报修').fontSize(24).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
          Text(this.identityText()).fontSize(13).fontColor(Palette.teal)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Button('返回列表').height(34).fontSize(13).fontColor(Palette.teal)
          .backgroundColor(Palette.paper).enabled(!this.submitting)
          .onClick(() => { this.onCancel(); })
      }.width('100%').alignItems(VerticalAlign.Top)

      Column({ space: 6 }) {
        this.fieldLabel('所属宿舍')
        Text(this.member.dormId === null ? '当前账号未绑定宿舍' : this.member.dormId)
          .width('100%').padding(14).borderRadius(14).backgroundColor(Palette.paper)
          .fontSize(15).fontColor(Palette.ink)
      }.width('100%').alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        this.fieldLabel('报修标题')
        TextInput({ placeholder: '例如：主灯闪烁', text: this.title })
          .height(50).borderRadius(14).backgroundColor(Palette.paper).fontColor(Palette.ink)
          .enabled(!this.submitting).onChange((value: string) => { this.title = value; })
      }.width('100%').alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        this.fieldLabel('问题描述')
        TextArea({ placeholder: '请描述问题、出现时间和影响范围', text: this.description })
          .height(116).borderRadius(14).backgroundColor(Palette.paper).fontColor(Palette.ink)
          .enabled(!this.submitting).onChange((value: string) => { this.description = value; })
      }.width('100%').alignItems(HorizontalAlign.Start)

      if (this.errorText.length > 0) {
        Text(this.errorText).width('100%').fontSize(13).fontColor('#B43432')
          .padding(12).borderRadius(12).backgroundColor('#FDECEC')
      }

      Button(this.submitting ? '正在提交…' : '提交报修').width('100%').height(50)
        .borderRadius(14).backgroundColor(Palette.teal).fontColor(Color.White)
        .enabled(!this.submitting).onClick(() => { this.submit(); })
      Text('提交成功后工单状态为“待处理”，由所在楼栋宿管派单。')
        .width('100%').fontSize(12).fontColor(Palette.muted)
    }.width('100%').padding(20).borderRadius(22).backgroundColor(Color.White)
  }
}
