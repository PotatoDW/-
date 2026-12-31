# DormLink 首轮联调 · C 与 F 的工单和通知

使用 D 提供的服务地址和 [OpenAPI v0.1.0](../../docs/DormLink/openapi.json)。以下路径统一加 `/api/v1`，请求头带 `Authorization: Bearer <token>`。换账号时清空上一个账号的工单和通知，再用新令牌查询。

| 接口 | 成功响应 | 页面用法 |
|---|---|---|
| `POST /tickets` | 201，`data` 为新工单 | 提交报修，保存返回的 `ticketId` |
| `GET /tickets` | 200，`data` 为工单数组 | 列表和详情共用，最新工单在前，`history` 按操作先后排列 |
| `POST /tickets/{ticketId}/actions` | 200，`data` 为更新后的工单 | 提交动作后刷新工单和通知 |
| `GET /notifications` | 200，`data` 为个人通知数组 | 最新通知在前，按 `notificationId` 识别每条通知 |

## 谁能看、谁能点

学生和宿舍长只看自己提交的工单，宿管看所管楼栋的工单，维修员看派给自己的工单。仅有系统管理员角色的账号首轮返回空列表。详情页只显示当前工单 `allowedActions` 中的按钮，空数组表示当前账号没有可执行的动作。

| 当前状态 | 操作人 | 操作 | 新状态 |
|---|---|---|---|
| 新建 | 本宿舍学生或宿舍长 | 提交报修 | `OPEN` 待派单 |
| `OPEN` | 本楼宿管 | `ASSIGN` 派单 | `ASSIGNED` 已派单 |
| `ASSIGNED` | 指定维修员 | `START` 接单 | `IN_PROGRESS` 维修中 |
| `IN_PROGRESS` | 同一维修员 | `COMPLETE` 完工 | `RESOLVED` 待确认 |
| `RESOLVED` | 原报修人 | `CONFIRM` 确认 | `CLOSED` 已结单 |

## T6 换账号走一张报修单

1. 用 `stu403` 提交 `{"dormId":"d-403","title":"主灯闪烁","description":"主灯开启后持续闪烁"}`。报修人看到 `OPEN`，此时 `allowedActions` 为 `[]`。
2. 换 `manager` 查询列表。同一张单的 `allowedActions` 为 `["ASSIGN"]`。向该工单的动作接口提交 `{"action":"ASSIGN","assigneeId":"u-04","note":"请检查主灯"}`。派单必须提供有效的 `assigneeId`，其他动作请省略该字段，传空字符串会返回 400。备注可选。这里的维修员 ID 只用于首轮联调。
3. 换 `repair` 查询列表，按顺序提交 `{"action":"START"}` 和 `{"action":"COMPLETE"}`。每次操作后刷新，接单后只显示完工按钮。
4. 换回 `stu403`，确认 `allowedActions` 为 `["CONFIRM"]`，提交 `{"action":"CONFIRM"}`。刷新后应看到 `CLOSED`、空动作数组和五条历史记录。

维修员刚收到派单时，`GET /tickets` 的响应示例。时间使用 UTC。

```json
{
  "code": "OK",
  "message": "成功",
  "traceId": "trace-example",
  "data": [
    {
      "ticketId": "tk-01",
      "dormId": "d-403",
      "title": "主灯闪烁",
      "description": "主灯开启后持续闪烁",
      "creatorId": "u-01",
      "assigneeId": "u-04",
      "status": "ASSIGNED",
      "allowedActions": ["START"],
      "history": [
        {"actorId": "u-01", "status": "OPEN", "occurredAt": "2026-12-30T06:10:00Z"},
        {"actorId": "u-03", "status": "ASSIGNED", "occurredAt": "2026-12-30T06:11:00Z"}
      ]
    }
  ]
}
```

用 `stu404` 尝试给这张单派单，应收到 403。指定维修员重复完工应收到 409，提示状态已变化并刷新工单。两种失败都应保留 `traceId` 供排查。

```json
{"code":"FORBIDDEN","message":"无权操作此资源","data":null,"traceId":"trace-403"}
```

```json
{"code":"CONFLICT","message":"状态已改变，请刷新后重试","data":null,"traceId":"trace-409"}
```

## 通知与 T7 断线恢复

以下收件人规则待 C、D 确认。每次状态变更给每位收件人保存一条通知。账号停用或对应角色撤销后，停止按该身份发送新通知和刷新事件，已保存的通知保留。

| 新状态 | 收件人 | 标题示例 |
|---|---|---|
| `OPEN` | 本楼所有启用的宿管 | 403 宿舍有新报修 |
| `ASSIGNED` | 报修人、指定维修员 | 403 宿舍报修已派单 |
| `IN_PROGRESS` | 报修人 | 403 宿舍报修已接单 |
| `RESOLVED` | 报修人 | 403 宿舍报修已完工，待确认 |
| `CLOSED` | 指定维修员 | 403 宿舍报修已结单 |

维修员收到的派单通知示例。通过 `resourceId` 对应工单的 `ticketId`，同一张工单可能有多条通知。

```json
{
  "code": "OK",
  "message": "成功",
  "traceId": "trace-example",
  "data": [
    {"notificationId": "nt-01", "resourceId": "tk-01", "title": "403 宿舍报修已派单", "createdAt": "2026-12-30T06:11:00Z"}
  ]
}
```

事务提交后，后端向可见该工单的用户发出 `ticket.updated`，向通知收件人发出 `notification.created`。WebSocket 仍待 A、D 接入，当前使用 HTTP 手动刷新。

断网期间由另一账号推进工单，恢复网络后重新查询工单和通知。核对状态、历史和通知，再刷新一次，确认同一 `notificationId` 只出现一次。推送接通后，再验证断开并恢复 WebSocket 时能自动重查，重复事件按 `eventId` 去重。

## 本机复跑 T6 和 T7 的 HTTP 部分

在 `server/` 目录使用 JDK 17、Maven 和 Python 3.9+。脚本只依赖 Python 标准库。

```sh
mvn package
python3 dormlink-service/scripts/check_tickets.py
```

脚本从 `dormlink-boot/target/` 选取唯一的可执行 JAR。若有多个版本，先执行 `mvn clean package`。每次运行都在临时目录启动一个仅监听本机随机端口的 sandbox，使用独立的 H2 内存库和随机演示密码，无需提供账号凭据或启动已有服务。退出时自动关闭本次启动的进程。

- T6 用学生、宿管、维修员轮换完成五个状态，逐步检查按钮、历史和操作人。跨楼学生派单应为 403，重复完工应为 409。
- T7 在不订阅推送的情况下重查最终工单，核对学生、宿管、维修员和跨楼学生的通知分别为 3、1、2、0 条，再次刷新结果应完全一致。该数量只适用于默认单宿管演示数据。
- 成功时打印两行 PASS。失败时以非零状态退出。此脚本不连接团队服务，也不验证鸿蒙 UI 或真实 WebSocket 断线重连。

## C 端接入核对

对照 C 分支 `6290490` 的 `TicketService.ets`、`TicketModels.ets`、`TicketRules.ets` 和共享 `Api.ets` 静态检查。四个请求路径、创建返回 201、其余成功返回 200、未派单的空值、动作数组和通知关联字段一致。详情从列表按 `ticketId` 查找。派单以外的操作省略 `assigneeId`，备注为空时可省略。

C 端创建表单已检查必填项。建议在提交前提示长度限制，标题最多 120、描述最多 2000、动作备注最多 500（按 UTF-16 代码单元计）。超长返回 400。多角色账号按各身份的可见范围取并集，同一工单只显示一次，动作还受当前状态和归属约束。真机验收请用 A 集成 C 页面后的应用和 D 提供的可达服务地址，按上面的 T6 步骤操作。
