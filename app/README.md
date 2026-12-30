# 宿智联鸿蒙客户端

DevEco Studio 打开本目录，安装依赖并选择 entry/default。工程沿用 SDK 26.0.1，兼容配置 6.1.1(24)。ArkTS + ArkUI。已有 AppScope 与 entry，请不要在根目录再建工程。

## 运行

1. 先按 [后端说明](../server/README.md) 启动 sandbox 并设置个人临时演示密码。
2. 通过 DevEco Studio 同步工程，选择 Build Hap(s)。命令行已配置工具路径及 SDK 时也可在本目录运行以下命令。

```sh
ohpm install
hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon
```

3. 调试安装使用自己的本地签名。不要提交证书、密码以及 IDE 在 build-profile.json5 中写入的签名配置。构建成功仅证明可以生成未签名包。
4. “服务设置”中输入 **Java 服务源地址**，不加 /api/v1。默认 127.0.0.1:8080 仅适合已做端口映射的环境。真机或模拟器要用实际可达地址，调试优先使用可信 HTTPS 或本地端口映射。不在公共网络开放测试账号。用 stu403 输入本机设置的临时密码登录。退出后切换 manager 可查看不同身份。

## A 岗交接 · 首轮

登录后由 pages/Index.ets 管理会话，shell/Workspace.ets 负责身份选择、个人中心和底部导航。入口策略集中在 shell/Routes.ets。设备、工单和消息采用 shell/ServiceFeed.ets 只读接入层。它请求真实 HTTP 接口，服务未部署时展示错误和重试。控灯、报修提交与工单动作由 B/C 完成。当前 Java 基线仅支持登录和身份查询。

| 身份 | 首页与底部入口 |
|---|---|
| STUDENT、LEADER | 我的宿舍、设备、报修、消息、我的。未绑定宿舍时隐藏设备与报修 |
| MANAGER | 楼栋管理、派单、消息、我的 |
| TECHNICIAN | 维修服务、我的工单、消息、我的 |
| ADMIN | 系统管理、消息、我的，首轮不展示未定义的管理操作 |

多角色账号登录后先选择身份，之后可在“我的”切换。角色切换只改变页面，服务端始终独立检查访问范围。App 退出、超时或收到登录后的 401 会清理令牌、连接、重试任务和订阅。没有持久化密码或令牌。当前 D 未提供注销接口，本机退出不提前撤销服务端会话。

### B/C 组件接入

先从 GitHub 获取 A 分支已审核的版本，主分支合入后直接从 main 开发。B 在 devices/ 导出 DeviceList，C 在 service/、inbox/ 导出 TicketList、Inbox，均使用普通 @Component。各方将文件名、导出名和参数交给 A。在 Workspace 的 build() 内、当前 routes 校验之后，按页逐个替换 ServiceFeed 分支，不在入口处引用尚未合并的组件。示例为约定的接入形式。

```ts
if (this.page === Page.Devices && this.user.dormId) {
  DeviceList({ api: this.api, dormId: this.user.dormId })
} else if (this.page === Page.Tickets) {
  TicketList({ api: this.api, role: this.role, user: this.user })
} else if (this.page === Page.Inbox) {
  Inbox({ api: this.api })
}
```

A 统一处理页面跳转。如首页跳到工单，用 `this.open(Page.Tickets)`，内部先检查当前身份。业务组件通过父组件提供的回调跳转。复用 shared/Palette.ets 的色值和 shared/Feedback.ets 的加载、空态及错误显示。下方代码放在业务组件内，使用父级传入的 Api 实例和业务端自己定义的 DTO。普通成员 api 保留共享对象引用，不要用 @Prop 深拷贝。

```ts
api?: Api;
private removeEvent: () => void = () => {};
private removeStatus: () => void = () => {};

aboutToAppear(): void {
  if (!this.api) { return; }
  this.removeEvent = this.api.events.subscribe((event: Update) => {
    if (event.type === 'ticket.updated') { this.reload(); }
  });
  // 注册时立即收到当前状态，以后在重新连上时重查。
  let first = true;
  this.removeStatus = this.api.events.onStatus((online: boolean) => {
    if (first || online) { this.reload(); }
    first = false;
  });
}

aboutToDisappear(): void {
  this.removeEvent();
  this.removeStatus();
}
```

- 从 core/Api 导入 Api、ApiError，从 core/Events 导入 Update。业务侧调用如 `await this.api.get<Ticket[]>('/tickets')`，POST 使用有类型的请求对象。统一客户端添加 /api/v1 和 Bearer，成功直接返回 data，失败抛 ApiError。只读列表内有完整的请求序号与过期响应丢弃示例。
- 每个会话只连一个 /ws/v1，头部携带 Authorization，事件体见团队手册。B 监听 device.updated 和 command.updated，C 监听 ticket.updated 和 notification.created。只按事件刷新，不把事件当成最终设备状态。保留最近 128 个 eventId 去重。断开退避 2 至 60 秒，页面后台时暂停，前台再连。没有推送时点刷新。
- 不要在组件里保存 session token、云凭证或业务服务地址，也不要让业务页自己生成 WebSocket 客户端。

## 验证

在 app/ 下用 Node 24 执行 `node --test tests/shell.test.mjs`。测试从实际 ArkTS 源文件加载非 UI 逻辑，仅在测试进程中替换 NetworkKit。默认跑角色与无宿舍、旧会话迟到响应、重连去重和超时、未开放接口四项。已启动本机 sandbox 时，在同一终端设置与服务相同的 DORMLINK_DEMO_PASSWORD 和 DORMLINK_TEST_PORT（端口号）可启用第五项，真实请求六个账号的登录和身份接口。测试不依赖安装 npm 包。

真机验收另做。用 stu403 登录检查设备与报修入口，退出再换 manager、repair、admin，检查没有旧宿舍和上个账号数据。账号过期后应返回登录。待 D 推送上线后切断再恢复网络，确认当前页重查。待 E 接入后用 stu404 验证越权被后端拒绝。编译和主机测试不代表完成这些设备联调步骤。
