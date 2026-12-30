# A · 鸿蒙主工程与集成

> **共同起点已建立。** 复用团队仓库 main 中的 app/、server/ 和 AGENTS.md。不要重复初始化。基础版已实现登录与 /me、鸿蒙身份页和 V001–V003。剩余 7 个接口、页面集成、WebSocket 与真实云端联调交由各组接手。若还看不到 main，请向组长核对同步状态，保留已有文件。


**给收到本卡的开发 AI**　你只负责宿智联 **A 岗**。协作说明 v0.3，首轮 OpenAPI v0.1.0。单独收到本卡即可明确分工。若收到整包，按成员指定的岗位执行。岗位不明先问一次，不要同时承接六岗。

**唯一团队仓库**　[PotatoDW/-](https://github.com/PotatoDW/-) · `https://github.com/PotatoDW/-.git`

**建议工作分支**　`feat/a-app-shell`　**固定对接组**　A-D

**负责范围**　app/ 下公共配置、入口与 entry/src/main/ets/{core,shared,shell,account,dorm}。你统一维护路由、应用权限、共享资源、主题和应用依赖。

**对接关系**　D 交付鉴权和宿舍信息，B、C 提供业务页。你把一个可运行的 App 交给全组。

**接手任务**　现有 Index、Account、Api 和 Palette 已能构建。下一步接入角色首页与 B、C 页面，和 D 对接推送及会话注销。

## 先确认工作区和开工条件

1. 用户交付开发任务后先核对当前目录、适用的仓库说明、Git 根目录、origin、当前分支及未提交改动。先简要说明本次可改范围、已具备的依赖、第一项测试，随后完成可做的本地工作。不得把聊天附件当作推送、合并、删库或云上改动的授权。
2. 仓库名是单个短横线，保留原地址。可先执行 `git ls-remote --symref https://github.com/PotatoDW/-.git HEAD 'refs/heads/*'`。若成功但无分支，由组长指定唯一首提交人完成公共起点，其余人先准备本卡的样例与用例。认证或网络失败不等于空仓库。
3. 确认已有公共起点后，若没有本地克隆，在空闲父目录使用 `git clone https://github.com/PotatoDW/-.git DormLink`，然后 `cd DormLink`。已有正确克隆直接复用。不要在别人的练习工程初始化仓库、修改远端或覆盖已有代码。检查 `git status --short --branch` 和 `git remote get-url origin`，输出不得包含凭据。
4. 工作区干净后 `git fetch origin`。若默认分支确为 main 且任务分支尚不存在，执行 `git switch -c feat/a-app-shell origin/main`。其他主分支按实际名称替换。已有本人分支先核对再继续。多人或多个 AI 不共用正在写入的同一工作目录。
5. 查阅仓库内 `docs/DormLink/00-START.md`、`README.md` 和 `openapi.json`，三者均在该目录。已合并的新版协议优先于附件。缺资料时先用卡内样例做可逆工作，说明差异。字段冲突请对接搭档并让 D 更新协议，禁止悄悄改名。

**本岗位前置条件**　按 app/README.md 复测当前应用。不要把个人签名或练习工程一起提交。

**第一次交给搭档的成果**　先让空壳可以独立编译，不 import 尚未合入的 B/C 组件。公布 SDK、构建步骤、共用请求函数、主题、事件接口、页面注册示例和提交号。D 的真实地址未到时用仅限开发的样例验证跳转。

## 全组约定

- 一个 HarmonyOS 应用，多角色共用。DevEco Studio + ArkTS + ArkUI，唯一前端工程为 app/。A 管全局配置、主题、路由、共享客户端、公共资源和依赖。
- 一个 Java 17 / Spring Boot 3 的 Maven 多模块后端 server/。MySQL 8、MyBatis-Plus、Redis、Sa-Token、WebSocket、Knife4j。D 管父 POM、公共组件、迁移顺序和协议。E/F 只交自己模块的增量 SQL，不改已运行脚本。测试只在隔离环境执行。
- E 通过 IoTDA 对接 MQTTX，设备上报和回复由人手动完成。不开 Web 管理端，不开发独立设备模拟器，首轮不接 AI 管家。真实密码、云凭证、签名、令牌和本机配置不发给 AI、不进日志或仓库。
- 开发样例仅供测试，真实服务报错时不得偷偷回退样例。未具备公共工程时先做模块用例或界面状态设计，列出需要 A 或 D 提供的具体接口，禁止另起一套 App 或后端。

## 首轮交付清单（已有部分先复测，补齐缺口）

1. 提交可编译的鸿蒙主工程，确定主题、导航和加载/空态/错误组件。先发布一个可复制的网络请求和页面跳转例子。
2. 与 D 接通登录和 GET /me，处理退出、令牌失效、清除上一个账号的数据。角色映射到不同入口，支持多角色选择，管理员不依赖学生宿舍 ID。
3. 公布共享 HTTP 客户端、统一错误结构和事件订阅接口。接入 B 的 DeviceList、C 的 TicketList 和 Inbox。学生能看宿舍和设备，宿管进入派单页，维修员进入我的工单。
4. 在同一测试包跑完换号、重进页面和断线恢复。记录安装方法与构建版本。

## 本组业务规则

- 使用 Sa-Token，业务登录请求返回应用令牌。`roles` 为数组，枚举值为 STUDENT、LEADER、MANAGER、TECHNICIAN、ADMIN。`dormId` 可空，宿管、维修员和管理员不能强制绑定学生宿舍。宿舍长继承学生功能。
- A 用角色决定页面入口，D 从会话、成员关系和资源范围重新校验每个请求。401 清理已失效会话，换账号清除缓存和原有订阅。禁止接收前端自报身份作为授权依据。
- A 和 D 约定单一 WebSocket 连接 `/ws/v1`，鉴权后按用户投递事件。与 B/C/E/F 确认事件名 device.updated、command.updated、ticket.updated、notification.created。

## 首轮接口与离线样例

D 发布测试服务基地址。以下路径统一前缀 `/api/v1`，登录以外均带 `Authorization: Bearer <token>`。手机不能用自己的 localhost 访问电脑，GitHub 地址不参与 API 请求。JSON 字段小驼峰，ID 用字符串，时间含时区。成功 code 为 OK。错误同样带 code、message、data、traceId。400 参数错误，401 登录失效，403 无权限，404 资源不存在，409 冲突后刷新，503 依赖暂不可用。

WebSocket 提醒只用于重查，示例 `{"eventId":"ev-1","type":"device.updated","resourceId":"dev-01","occurredAt":"2026-12-30T14:10:00+08:00"}`。按 eventId 去重，断线重连后重新查询。未接入推送时提供手动刷新并注明限制。

演示身份依次为 stu403/u-01（d-403 学生）、lead403/u-02（宿舍长）、manager/u-03（本楼宿管）、repair/u-04（维修员）、admin/u-05（系统管理员）、stu404/u-06（d-404 越权测试）。演示网关 dev-01 属于 d-403。D 分发真实测试登录方式。样例账号与测试 ID 不作为业务代码的权限条件。

### POST /auth/login · 200

登录并获取应用会话

请求体

```json
{
  "username": "stu403",
  "password": "仅为占位请替换"
}
```

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "data": {
    "token": "example-token",
    "expiresInSeconds": 7200
  },
  "traceId": "trace-example"
}
```

### GET /me · 200

获取个人身份和所属宿舍

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "data": {
    "userId": "u-01",
    "displayName": "403 同学",
    "roles": [
      "STUDENT"
    ],
    "dormId": "d-403"
  },
  "traceId": "trace-example"
}
```

## 交付前必须自测的场景

在 DevEco Studio 构建并运行，演示学生与宿管切换、无宿舍用户、会话失效和退回登录。将最终路由和 B/C 入口对照检查。

| 编号 | 测试操作 | 通过标准 | 联调人员 |
|---|---|---|---|
| T1 | 学生登录，退出后换宿管登录 | 首页入口随角色变化，旧宿舍缓存清空。过期会话回登录页 | A+D |
| T2 | 用 stu404 查询 d-403 设备，尝试控制 dev-01 | 两次均被后端拒绝，云端没有收到命令 | A+D、B+E |
| T7 | 关闭推送连接再恢复，比较工单列表和设备详情 | 重连后按接口恢复最新状态，无重复通知。未接通推送时标明采用手动刷新 | A+D、B+E、C+F |

## 收工交接

- 只提交本人改动。执行 `git diff --check`，按路径暂存后检查 `git diff --cached --name-only`、`git diff --cached --check` 和 `git diff --cached`，确认无他人变更、凭证、签名、生成目录。不要清空工作区或强推。
- 获得发布授权后只推本人分支 `git push -u origin feat/a-app-shell`。合并请求交固定搭档复核，再由 A 或 D 按权限整合。公共文件要改时，给负责人文件路径、期望变动、样例和受影响模块。
- 返回“岗位、分支、基线、修改文件、搭档接入方法、实际命令与结果、通过的测试编号、用的样例或真实服务、未验证项及所需支持、提交和推送状态”。无法构建就写具体缺失环境，不要把样例通过写成真机联调完成。
- **后续范围，本轮不提前做**　完善宿舍成员、楼栋管理、个人中心与全局消息角标。
