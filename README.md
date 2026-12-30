# 宿智联 · DormLink

面向校园宿舍的鸿蒙应用，Java 业务后端对接华为云 IoTDA。设备由 MQTTX 手动演示。此版本是六人共同开发的起点。

## 从这里开始

```sh
git clone https://github.com/PotatoDW/-.git DormLink
cd DormLink
git status --short --branch
```

已有克隆请先检查未提交的工作，确认 origin 后从最新 origin/main 创建个人分支。仓库名只有一个半角短横线。本地目录叫 DormLink。

1. 给开发 AI 指定一个岗位，先读 [AGENTS.md](AGENTS.md) 和下表对应的任务卡。文档已入库，避免重复建工程。
2. [启动 Java 服务](server/README.md)。JDK 17 + Maven 3.9，在 server/ 执行 mvn package。默认 sandbox 走 H2，只有设置临时环境变量 DORMLINK_DEMO_PASSWORD 才会创建演示账号。
3. [构建鸿蒙 App](app/README.md)。DevEco Studio 打开 app/，使用本地签名。服务设置输入手机可达的后端地址，使用 stu403 和临时密码登录。
4. [首轮 9 个 HTTP 接口的约定](docs/DormLink/openapi.json)与运行中已实现的接口请区分。当前实现登录和当前身份两个接口，剩余七个归 B/E、C/F 联调。

| 岗位 | 接手后先完成 | 建议分支 |
|---|---|---|
| [A 主工程](docs/DormLink/A.md) | 扩展角色导航和首页，接入 B/C 组件 | feat/a-app-shell |
| [B 设备界面](docs/DormLink/B.md) | 接入设备列表及控灯状态 | feat/b-lamp |
| [C 生活服务](docs/DormLink/C.md) | 报修及多角色工单页面 | feat/c-ticket-ui |
| [D 后端基础](docs/DormLink/D.md) | 共享环境、服务端注销与推送，协调接口版本 | feat/d-server-base |
| [E 物联网](docs/DormLink/E.md) | 设备查询、命令受理和命令进度三条接口，IoTDA + MQTTX 联调 | feat/e-lamp-api |
| [F 维修通知](docs/DormLink/F.md) | 创建、查询、动作和通知四条接口 | feat/f-ticket-api |

[团队协作规范](docs/DormLink/00-START.md) · [分工与验收清单](docs/DormLink/README.md) · [基础版测试说明](docs/qa/BASELINE.md)

当前包含原生登录和身份页、HTTP 客户端、十个 Maven 子模块、三个数据库迁移及本地集成测试。WebSocket 已预留进程内事件接口，尚无推送连接。MySQL 和 Redis 为 team 配置，尚未在共享实例联调。不要把本地 sandbox 作为对外服务。
