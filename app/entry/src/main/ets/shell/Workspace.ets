import { Member, roleLabel } from '../account/Account';
import { Api } from '../core/Api';
import { Palette } from '../shared/Palette';
import { caption, Page, resident, roomLabel, routes, title } from './Routes';
import { ServiceFeed } from './ServiceFeed';

function icon(page: Page): Resource {
  switch (page) {
    case Page.Home: return $r('app.media.nav_home');
    case Page.Devices: return $r('app.media.nav_devices');
    case Page.Tickets: return $r('app.media.nav_tickets');
    case Page.Inbox: return $r('app.media.nav_inbox');
    case Page.Profile: return $r('app.media.nav_profile');
  }
}

@Component
export struct Workspace {
  @Require @Prop user: Member;
  api?: Api;
  @Link page: Page;
  logout: () => void = () => {};
  @State private role: string = '';
  @State private live: boolean = false;
  @State private picking: boolean = false;
  private detach: () => void = () => {};
  private scroll: Scroller = new Scroller();

  aboutToAppear(): void {
    if (!this.api) {
      throw new Error('Authenticated API required');
    }
    this.role = this.user.roles[0] || '';
    this.picking = this.user.roles.length > 1;
    this.detach = this.api.events.onStatus((connected: boolean) => { this.live = connected; });
  }

  aboutToDisappear(): void {
    this.detach();
  }

  private open(next: Page): void {
    if (routes(this.role, this.user.dormId).includes(next)) {
      this.page = next;
      this.picking = false;
      this.scroll.scrollEdge(Edge.Top);
    }
  }

  @Builder
  roleChooser() {
    Column({ space: 8 }) {
      Text('选择使用身份').width('100%').fontSize(20).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
      ForEach(this.user.roles, (role: string) => {
        Button(roleLabel(role)).width('100%').height(48).borderRadius(14)
          .backgroundColor(this.role === role ? Palette.teal : Palette.soft)
          .fontColor(this.role === role ? Color.White : Palette.teal)
          .onClick(() => {
            this.role = role;
            this.open(Page.Home);
          })
      })
    }.padding(20).borderRadius(20).backgroundColor(Color.White)
  }

  @Builder
  hero() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Image($r('app.media.campus')).width('48%').height(155).objectFit(ImageFit.Contain)
      Column({ space: 12 }) {
        Text(roleLabel(this.role)).fontColor(Palette.mint).fontSize(14).fontWeight(FontWeight.Medium)
        Text(resident(this.role) ? roomLabel(this.user.dormId) :
          (this.role === 'MANAGER' ? '楼栋管理' : this.role === 'TECHNICIAN' ? '维修服务' :
            this.role === 'ADMIN' ? '系统管理' : '个人空间'))
          .fontWeight(FontWeight.Bold).fontSize(28).fontColor(Color.White)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.user.displayName).fontSize(15).fontColor('#C6DFDB').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).width('100%').padding({ left: 22, right: '43%', bottom: 24 })
    }.width('100%').height(166).borderRadius(24).backgroundColor(Palette.ink).clip(true)
  }

  @Builder
  shortcut(target: Page) {
    Row({ space: 14 }) {
      Row() {
        Image(icon(target)).width(23).height(23).fillColor(Palette.teal)
      }.width(44).height(44).justifyContent(FlexAlign.Center).backgroundColor(Palette.soft).borderRadius(14)
      Column({ space: 5 }) {
        Text(title(target, this.role)).fontSize(17).fontWeight(FontWeight.Medium).fontColor(Palette.ink)
        Text(target === Page.Devices ? '查看温度与灯光状态' :
          target === Page.Inbox ? '接收服务与设备通知' :
          this.role === 'MANAGER' ? '查看楼栋报修与分派进度' :
          this.role === 'TECHNICIAN' ? '查看指派给我的维修任务' : '查询维修进度')
          .fontSize(13).fontColor(Palette.muted)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Text('›').fontSize(24).fontColor(Palette.muted)
    }.width('100%').padding(17).borderRadius(18).backgroundColor(Color.White)
    .onClick(() => this.open(target))
  }

  @Builder
  home() {
    this.hero()
    if (resident(this.role) && !this.user.dormId) {
      Text('请联系宿管确认宿舍归属，绑定后即可查看设备与报修。')
        .width('100%').fontColor(Palette.muted).fontSize(14)
    }
    Text('常用服务').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
      .width('100%').margin({ top: 8 })
    ForEach(routes(this.role, this.user.dormId), (target: Page) => {
      if (target !== Page.Home && target !== Page.Profile) {
        this.shortcut(target)
      }
    }, (target: Page) => this.role + target)
  }

  @Builder
  profile() {
    Column({ space: 14 }) {
      Text(this.user.displayName).fontWeight(FontWeight.Bold).fontSize(23).fontColor(Palette.ink)
      Text('当前身份　' + roleLabel(this.role)).fontSize(15).fontColor(Palette.teal)
      if (resident(this.role)) {
        Text('所属宿舍　' + roomLabel(this.user.dormId)).fontColor(Palette.muted).fontSize(15)
      }
      Text('用户编号　' + this.user.userId).fontColor(Palette.muted).fontSize(15)
      if (this.user.roles.length > 1) {
        Button('切换身份').width('100%').fontColor(Palette.teal).backgroundColor(Palette.soft)
          .onClick(() => { this.picking = true; })
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(22).borderRadius(20).backgroundColor(Color.White)
    Button('退出登录').width('100%').height(50).borderRadius(16)
      .backgroundColor(Color.White).fontColor('#B43432').onClick(() => this.logout())
  }

  @Builder
  navigation() {
    Row() {
      ForEach(routes(this.role, this.user.dormId), (tab: Page) => {
        Column({ space: 5 }) {
          Image(icon(tab)).width(23).height(23).fillColor(this.page === tab ? Palette.teal : Palette.muted)
          Text(caption(tab, this.role)).fontSize(12).fontColor(this.page === tab ? Palette.teal : Palette.muted)
            .fontWeight(this.page === tab ? FontWeight.Bold : FontWeight.Regular)
        }.layoutWeight(1).height(58).justifyContent(FlexAlign.Center)
        .backgroundColor(this.page === tab ? Palette.soft : Color.Transparent).borderRadius(17)
        .onClick(() => this.open(tab))
      }, (tab: Page) => this.role + tab)
    }.padding({ left: 12, right: 12, top: 9, bottom: 16 }).width('100%').backgroundColor(Color.White)
  }

  build() {
    Column() {
      Scroll(this.scroll) {
        Column({ space: 13 }) {
          Row() {
            Text(title(this.page, this.role)).fontSize(26).fontWeight(FontWeight.Bold).fontColor(Palette.ink)
            Blank()
            Text(this.live ? '实时更新' : '手动刷新').fontSize(12).fontColor(Palette.muted)
          }.width('100%').margin({ bottom: 6 })
          if (this.picking) {
            this.roleChooser()
          } else if (this.page === Page.Home) {
            this.home()
          } else if (this.page === Page.Profile) {
            this.profile()
          } else if (routes(this.role, this.user.dormId).includes(this.page)) {
            ServiceFeed({ api: this.api, page: this.page, dormId: this.user.dormId })
          }
        }.width('100%').constraintSize({ maxWidth: 540 }).padding({ top: 46, bottom: 26, left: 20, right: 20 })
      }.layoutWeight(1).width('100%').align(Alignment.Top)
      if (!this.picking) {
        this.navigation()
      }
    }.width('100%').height('100%').backgroundColor(Palette.paper)
  }
}
