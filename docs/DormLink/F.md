# F · Java 工单、宿舍生活与通知

> **共同起点已建立。** 复用团队仓库 main 中的 app/、server/ 和 AGENTS.md。不要重复初始化。基础版已实现登录与 /me、鸿蒙身份页和 V001–V003。剩余 7 个接口、页面集成、WebSocket 与真实云端联调交由各组接手。若还看不到 main，请向组长核对同步状态，保留已有文件。


**给收到本卡的开发 AI**　你只负责宿智联 **F 岗**。协作说明 v0.3，首轮 OpenAPI v0.1.0。单独收到本卡即可明确分工。若收到整包，按成员指定的岗位执行。岗位不明先问一次，不要同时承接六岗。

**唯一团队仓库**　[PotatoDW/-](https://github.com/PotatoDW/-) · `https://github.com/PotatoDW/-.git`

**建议工作分支**　`feat/f-ticket-api`　**固定对接组**　C-F

**负责范围**　server/dormlink-{life,service,message}、对应数据库脚本和模块测试。

**对接关系**　C 消费业务接口，D 提供身份、权限和推送，E 给出告警事件。你维护通知记录和业务收件人规则。

**接手任务**　从 server/dormlink-service、dormlink-message 和 dormlink-life 接手，复用 V003。按下列四个接口推进工单与通知。

## 先确认工作区和开工条件

1. 用户交付开发任务后先核对当前目录、适用的仓库说明、Git 根目录、origin、当前分支及未提交改动。先简要说明本次可改范围、已具备的依赖、第一项测试，随后完成可做的本地工作。不得把聊天附件当作推送、合并、删库或云上改动的授权。
2. 仓库名是单个短横线，保留原地址。可先执行 `git ls-remote --symref https://github.com/PotatoDW/-.git HEAD 'refs/heads/*'`。若成功但无分支，由组长指定唯一首提交人完成公共起点，其余人先准备本卡的样例与用例。认证或网络失败不等于空仓库。
3. 确认已有公共起点后，若没有本地克隆，在空闲父目录使用 `git clone https://github.com/PotatoDW/-.git DormLink`，然后 `cd DormLink`。已有正确克隆直接复用。不要在别人的练习工程初始化仓库、修改远端或覆盖已有代码。检查 `git status --short --branch` 和 `git remote get-url origin`，输出不得包含凭据。
4. 工作区干净后 `git fetch origin`。若默认分支确为 main 且任务分支尚不存在，执行 `git switch -c feat/f-ticket-api origin/main`。其他主分支按实际名称替换。已有本人分支先核对再继续。多人或多个 AI 不共用正在写入的同一工作目录。
5. 查阅仓库内 `docs/DormLink/00-START.md`、`README.md` 和 `openapi.json`，三者均在该目录。已合并的新版协议优先于附件。缺资料时先用卡内样例做可逆工作，说明差异。字段冲突请对接搭档并让 D 更新协议，禁止悄悄改名。

**本岗位前置条件**　先核对 D 的用户、宿舍及楼栋权限接口、迁移顺序和通知推送接口。缺骨架时先交角色和动作矩阵、SQL 草案和测试用例，不引入另一套身份或数据源。

**第一次交给搭档的成果**　交 C 每个身份可见的数据、allowedActions 和 403/409 样例。维修员 u-04 仅为联调数据。运行时按记录归属鉴权，不硬编码账号。

## 全组约定

- 一个 HarmonyOS 应用，多角色共用。DevEco Studio + ArkTS + ArkUI，唯一前端工程为 app/。A 管全局配置、主题、路由、共享客户端、公共资源和依赖。
- 一个 Java 17 / Spring Boot 3 的 Maven 多模块后端 server/。MySQL 8、MyBatis-Plus、Redis、Sa-Token、WebSocket、Knife4j。D 管父 POM、公共组件、迁移顺序和协议。E/F 只交自己模块的增量 SQL，不改已运行脚本。测试只在隔离环境执行。
- E 通过 IoTDA 对接 MQTTX，设备上报和回复由人手动完成。不开 Web 管理端，不开发独立设备模拟器，首轮不接 AI 管家。真实密码、云凭证、签名、令牌和本机配置不发给 AI、不进日志或仓库。
- 开发样例仅供测试，真实服务报错时不得偷偷回退样例。未具备公共工程时先做模块用例或界面状态设计，列出需要 A 或 D 提供的具体接口，禁止另起一套 App 或后端。

## 首轮交付清单（已有部分先复测，补齐缺口）

1. 先实现一张报修单的完整流转。学生或宿舍长创建 OPEN，所在楼栋宿管 ASSIGN 到 ASSIGNED，指定维修员 START 到 IN_PROGRESS、COMPLETE 到 RESOLVED，报修人 CONFIRM 到 CLOSED。
2. 列表按本人、楼栋或指派范围过滤。返回 allowedActions 给 C。动作接口按当前身份、工单归属和前置状态重新校验，禁止越级或重复提交。并发更新只允许一次成功。
3. 每次变更记录操作人、时间和新状态，写入对应收件人通知。事务提交后通过 D 的通道投递 ticket.updated、notification.created。断线后 GET /notifications 仍能查询。
4. 给 C 提供测试工单、角色切换步骤、合法与非法操作样例。与 E 约定告警事件 ID、宿舍和收件人，避免重复通知。

## 本组业务规则

- 学生/宿舍长创建 OPEN → 本楼宿管 ASSIGN 到 ASSIGNED → 被指派维修员 START 到 IN_PROGRESS → 该维修员 COMPLETE 到 RESOLVED → 报修人 CONFIRM 到 CLOSED。仅 ASSIGN 需要 assigneeId，note 可选。assigneeId 未派单时为空。
- C 按 allowedActions 决定按钮，F 服务端再次校验身份、范围和前置状态。无权限 403，过期动作或重复提交 409 并重查。列表返回当前身份可见的全部首轮记录。样例中创建者与宿管的按钮不同。
- F 保存每步操作者、状态和时间。通知按收件人查询，事务成功后才触发提醒。C 处理 ticket.updated 和 notification.created，断线或切换账号后重查。

## 首轮接口与离线样例

D 发布测试服务基地址。以下路径统一前缀 `/api/v1`，登录以外均带 `Authorization: Bearer <token>`。手机不能用自己的 localhost 访问电脑，GitHub 地址不参与 API 请求。JSON 字段小驼峰，ID 用字符串，时间含时区。成功 code 为 OK。错误同样带 code、message、data、traceId。400 参数错误，401 登录失效，403 无权限，404 资源不存在，409 冲突后刷新，503 依赖暂不可用。

WebSocket 提醒只用于重查，示例 `{"eventId":"ev-1","type":"device.updated","resourceId":"dev-01","occurredAt":"2026-12-30T14:10:00+08:00"}`。按 eventId 去重，断线重连后重新查询。未接入推送时提供手动刷新并注明限制。

演示身份依次为 stu403/u-01（d-403 学生）、lead403/u-02（宿舍长）、manager/u-03（本楼宿管）、repair/u-04（维修员）、admin/u-05（系统管理员）、stu404/u-06（d-404 越权测试）。演示网关 dev-01 属于 d-403。D 分发真实测试登录方式。样例账号与测试 ID 不作为业务代码的权限条件。

### POST /tickets · 201

学生或宿舍长创建报修单

请求体

```json
{
  "dormId": "d-403",
  "title": "主灯闪烁",
  "description": "403 宿舍主灯开启后持续闪烁"
}
```

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "traceId": "trace-example",
  "data": {
    "ticketId": "tk-01",
    "dormId": "d-403",
    "title": "主灯闪烁",
    "description": "403 宿舍主灯开启后持续闪烁",
    "creatorId": "u-01",
    "assigneeId": null,
    "status": "OPEN",
    "allowedActions": [],
    "history": [
      {
        "actorId": "u-01",
        "status": "OPEN",
        "occurredAt": "2026-12-30T14:10:00+08:00"
      }
    ]
  }
}
```

### GET /tickets · 200

查询当前身份可见的工单及详情，样例为宿管视角

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "data": [
    {
      "ticketId": "tk-01",
      "dormId": "d-403",
      "title": "主灯闪烁",
      "description": "403 宿舍主灯开启后持续闪烁",
      "creatorId": "u-01",
      "assigneeId": null,
      "status": "OPEN",
      "allowedActions": [
        "ASSIGN"
      ],
      "history": [
        {
          "actorId": "u-01",
          "status": "OPEN",
          "occurredAt": "2026-12-30T14:10:00+08:00"
        }
      ]
    }
  ],
  "traceId": "trace-example"
}
```

### POST /tickets/{ticketId}/actions · 200

推动工单状态，示例为宿管派单后的结果

请求体

```json
{
  "action": "ASSIGN",
  "assigneeId": "u-04",
  "note": "请检查主灯"
}
```

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "traceId": "trace-example",
  "data": {
    "ticketId": "tk-01",
    "dormId": "d-403",
    "title": "主灯闪烁",
    "description": "403 宿舍主灯开启后持续闪烁",
    "creatorId": "u-01",
    "assigneeId": "u-04",
    "status": "ASSIGNED",
    "allowedActions": [],
    "history": [
      {
        "actorId": "u-01",
        "status": "OPEN",
        "occurredAt": "2026-12-30T14:10:00+08:00"
      },
      {
        "actorId": "u-03",
        "status": "ASSIGNED",
        "occurredAt": "2026-12-30T14:11:00+08:00"
      }
    ]
  }
}
```

### GET /notifications · 200

当前用户通知列表，样例为宿管视角

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "data": [
    {
      "notificationId": "nt-01",
      "resourceId": "tk-01",
      "title": "403 宿舍有新报修",
      "createdAt": "2026-12-30T14:10:00+08:00"
    }
  ],
  "traceId": "trace-example"
}
```

## 交付前必须自测的场景

在 server/ 执行 mvn -pl dormlink-life,dormlink-service,dormlink-message -am test 或等价包装命令。使用隔离库验证两人并发操作、重复提交、跨楼栋拒绝、回滚不推送。

| 编号 | 测试操作 | 通过标准 | 联调人员 |
|---|---|---|---|
| T6 | u-01 报修，u-03 派给 u-04，u-04 接单完工，u-01 确认 | 每次换账号后工单状态正确，通知可查，刷新仍保留。重复完工或越权派单被拒绝 | C+F |
| T7 | 关闭推送连接再恢复，比较工单列表和设备详情 | 重连后按接口恢复最新状态，无重复通知。未接通推送时标明采用手动刷新 | A+D、B+E、C+F |

## 收工交接

- 只提交本人改动。执行 `git diff --check`，按路径暂存后检查 `git diff --cached --name-only`、`git diff --cached --check` 和 `git diff --cached`，确认无他人变更、凭证、签名、生成目录。不要清空工作区或强推。
- 获得发布授权后只推本人分支 `git push -u origin feat/f-ticket-api`。合并请求交固定搭档复核，再由 A 或 D 按权限整合。公共文件要改时，给负责人文件路径、期望变动、样例和受影响模块。
- 返回“岗位、分支、基线、修改文件、搭档接入方法、实际命令与结果、通过的测试编号、用的样例或真实服务、未验证项及所需支持、提交和推送状态”。无法构建就写具体缺失环境，不要把样例通过写成真机联调完成。
- **后续范围，本轮不提前做**　补公告、访客、值日、账单分摊、共享待办和告警通知。
