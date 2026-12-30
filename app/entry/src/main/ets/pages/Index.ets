import { Member, signIn } from '../account/Account';
import { Api, ApiError } from '../core/Api';
import { Palette } from '../shared/Palette';

import { Page } from '../shell/Routes';
import { Workspace } from '../shell/Workspace';

@Entry
@Component
struct Index {
  @State private origin: string = 'http://127.0.0.1:8080';
  @State private username: string = '';
  @State private password: string = '';
  @State private busy: boolean = false;
  @State private settings: boolean = false;
  @State private errorText: string = '';
  @State private member: Member | null = null;
  @State private page: Page = Page.Home;
  private api: Api | null = null;

  private clearSession(): void {
    this.api?.close();
    this.page = Page.Home;
    this.username = '';
    this.api = null;
    this.member = null;
    this.password = '';
    this.errorText = '';
  }

  onPageShow(): void {
    this.api?.resume();
  }

  onPageHide(): void {
    this.api?.events.disconnect();
  }

  aboutToDisappear(): void {
    this.api?.close();
    this.api = null;
  }

  onBackPress(): boolean {
    if (this.page !== Page.Home) {
      this.page = Page.Home;
      return true;
    }
    return false;
  }

  private async login(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.errorText = '';
    const origin = this.origin.trim();
    if (!/^https?:\/\/[a-zA-Z0-9.-]+(:[0-9]+)?\/?$/.test(origin)) {
      this.settings = true;
      this.errorText = '请填写完整的服务地址，不含 API 路径';
      return;
    }
    this.busy = true;
    try {
      const client = new Api(origin, () => {
        if (this.api === client) {
          this.clearSession();
          this.errorText = '登录已失效，请重新登录';
        }
      });
      this.api = client;
      const user = await signIn(client, this.username.trim(), this.password);
      if (client !== this.api) {
        return;
      }
      this.member = user;
      client.resume();
      this.settings = false;
    } catch (err) {
      const name = this.username;
      this.clearSession();
      this.username = name;
      this.errorText = err instanceof ApiError ? err.message : '暂时无法连接，请检查服务地址和网络';
    } finally {
      this.password = '';
      this.busy = false;
    }
  }

  @Builder
  masthead() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Image($r('app.media.campus')).width('52%').height(160).objectFit(ImageFit.Contain)
      Column({ space: 8 }) {
        Text('D O R M L I N K').fontSize(11).fontWeight(FontWeight.Bold).fontColor(Palette.mint)
        Text('宿智联').fontSize(34).fontWeight(FontWeight.Bold).fontColor(Color.White)
        Text('校园宿舍服务').fontSize(14).fontColor('#C6DFDB')
      }.alignItems(HorizontalAlign.Start).width('100%').padding(24)
    }.width('100%').height(178).borderRadius(26).clip(true).backgroundColor(Palette.ink)
  }

  @Builder
  loginForm() {
    Column({ space: 14 }) {
      Text('账号登录').width('100%').fontSize(23).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
      TextInput({ placeholder: '账号', text: this.username }).height(52).borderRadius(14)
        .backgroundColor(Palette.paper).fontColor(Palette.ink).enabled(!this.busy)
        .onChange((v: string) => { this.username = v; })
      TextInput({ placeholder: '密码', text: this.password }).height(52).borderRadius(14)
        .type(InputType.Password).backgroundColor(Palette.paper).fontColor(Palette.ink).enabled(!this.busy)
        .onChange((v: string) => { this.password = v; })
      if (this.errorText) {
        Text(this.errorText).width('100%').fontSize(14).fontColor('#B43432')
      }
      Button(this.busy ? '正在登录…' : '登录').width('100%').height(50).borderRadius(14)
        .backgroundColor(Palette.teal).fontSize(17).fontColor(Color.White)
        .enabled(!this.busy && this.username.trim().length > 0 && this.password.length > 0)
        .onClick(() => { this.login(); })
      Button(this.settings ? '收起服务设置' : '服务设置').backgroundColor(Color.Transparent)
        .fontSize(14).fontColor(Palette.teal).enabled(!this.busy)
        .onClick(() => { this.settings = !this.settings; })
      if (this.settings) {
        Text('测试服务地址').width('100%').fontSize(14).fontColor(Palette.muted)
        TextInput({ text: this.origin }).fontSize(14).fontColor(Palette.ink).backgroundColor(Palette.paper)
          .enabled(!this.busy).onChange((v: string) => { this.origin = v; })
        Text('真机请填写可访问的后端地址。HTTP 仅用于隔离环境的测试账号。')
          .fontSize(13).fontColor(Palette.muted)
      }
    }.padding(22).borderRadius(24).backgroundColor(Color.White)
  }

  build() {
    Column() {
      if (this.member !== null && this.api !== null) {
        Workspace({ user: this.member, api: this.api, page: this.$page, logout: () => { this.clearSession(); } })
      } else {
        Scroll() {
          Column({ space: 20 }) {
            this.masthead()
            this.loginForm()
          }.width('100%').constraintSize({ maxWidth: 500 })
          .padding({ left: 20, right: 20, top: 50, bottom: 42 })
        }.width('100%').height('100%').align(Alignment.Top)
      }
    }.width('100%').height('100%').backgroundColor(Palette.paper)
  }
}
