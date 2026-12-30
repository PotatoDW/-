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

## 给 A、B、C

- A 维护 entry/src/main/ets/pages/Index.ets 中的登录和账号入口、shared/Palette.ets、core/Api.ets。登录成功后显示的身份与宿舍来自 GET /me。退出会清除本机会话，当前未实现服务端注销、令牌持久化或角色专属导航。
- B 在 devices/ 和 smart/ 导出自己的组件。C 在 service/、life/ 和 inbox/ 导出自己的组件。把导出名、文件、参数、可见角色、资源前缀交给 A 统一注册，首轮先做 DeviceList、TicketList 和 Inbox。业务组件不再声明 @Entry。
- 复用 A 登录时创建的 Api 实例，由父组件传入。请求示例为 `await api.get<Device[]>('/dorms/' + dormId + '/devices')`。先处理 dormId 为 null 的情况。定义自己的 ArkTS 数据接口，用 api.post<T> 传入有类型的请求对象。客户端拆出 data，失败抛 ApiError。WebSocket 订阅尚待 A+D 接入。
- 未对接的接口按岗位卡使用单独的测试用例。不要在服务器请求失败后静默返回示例。
