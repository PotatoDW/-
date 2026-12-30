# service · C 岗

[首轮任务及接口样例](../../../../../../docs/DormLink/C.md)。使用 A 创建的共享 `Api` 实例，不创建第二套登录、Token、路由或 HTTP 封装。

## 文件

- `TicketModels.ets`：`Ticket`、`TicketHistoryItem`、`TicketCreateInput`、`TicketActionInput`、`NotificationItem`、`TicketEvent`，字段与 `openapi.json` 一致。
- `TicketService.ets`：调用 `GET /tickets`、`POST /tickets`、`POST /tickets/{ticketId}/actions`、`GET /notifications`。`GET /tickets` 返回的记录就是首轮详情数据，没有自行新增详情接口。
- `TicketRules.ets`：仅放在 C 岗位页面里的纯逻辑，包括状态/动作文案、创建校验、动作请求体、事件过滤、事件 ID 去重和过期请求保护。

## 给 A 的接入约定

- 页面只接收 A 的 `Api` 和 `Member`。切换登录身份时 A 必须清空并重建当前会话；C 页面也会监听 `member`，清空上一人的列表并拒绝旧请求结果。
- `TicketEventGate` 供 A 的单连接 WebSocket 分发器使用：只接受 `ticket.updated`、`notification.created`，按 `eventId` 去重。A 收到事件后更新传给 `TicketList` / `Inbox` 的 `reloadKey`；组件本身不建立 WebSocket。
- 事件到达前或推送尚未接通时，页面始终提供手动刷新。事件只触发重查，不把事件内容当作工单状态。
- `ApiError` 保留现有 HTTP 状态和 `message`。错误提示按 400/401/403/404/409/503 区分；409 和 404 会重新查询，不把点击提交当作业务成功。

## 模块测试

在 `app/` 下执行：

```sh
hvigorw test -p module=entry -p coverage=false --no-daemon
```

`entry/src/test/TicketRules.test.ets` 覆盖五种状态、角色创建权限、创建校验、`allowedActions`、派单请求体、错误映射、事件去重和旧请求丢弃，共 11 项本地测试。
