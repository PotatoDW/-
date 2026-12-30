import { Member, roleLabel, signIn } from '../account/Account';
import { Api, ApiError } from '../core/Api';
import { Palette } from '../shared/Palette';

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
  private api: Api | null = null;

  private clearSession(): void {
    this.api?.setToken('');
    this.api = null;
    this.member = null;
    this.password = '';
    this.errorText = '';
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
      const client = new Api(origin, () => this.clearSession());
      this.api = client;
      this.member = await signIn(client, this.username.trim(), this.password);
      this.settings = false;
    } catch (err) {
      this.clearSession();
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

  @Builder
  home(user: Member) {
    Column({ space: 16 }) {
      Text(user.displayName).fontSize(26).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
      Text(user.roles.map((role: string) => roleLabel(role)).join(' · ')).fontSize(16).fontColor(Palette.teal)
      Divider()
      Text(user.dormId ? '所属宿舍  ·  ' + user.dormId : '当前账号未绑定个人宿舍')
        .fontSize(16).fontColor(Palette.muted)
      Button('退出登录').width('100%').height(48).backgroundColor(Palette.teal)
        .fontColor(Color.White).onClick(() => { this.clearSession(); })
    }.alignItems(HorizontalAlign.Start).width('100%').padding(24).borderRadius(24).backgroundColor(Color.White)
  }

  build() {
    Scroll() {
      Column({ space: 20 }) {
        this.masthead()
        if (this.member !== null) {
          this.home(this.member)
        } else {
          this.loginForm()
        }
      }.width('100%').constraintSize({ maxWidth: 500 }).padding({ left: 20, right: 20, top: 50, bottom: 42 })
    }.width('100%').height('100%').align(Alignment.Top).backgroundColor(Palette.paper)
  }
}
