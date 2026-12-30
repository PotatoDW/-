# inbox · C 岗

[首轮任务及接口样例](../../../../../../docs/DormLink/C.md)。使用共享 `Api` 实例，交给 A 统一接入导航。

`Inbox` 不声明 `@Entry`，供 A 注册路由或在 Tab 中挂载：

```ts
Inbox({ api: this.api, member: this.member, reloadKey: this.ticketReloadKey })
```

- 列表来自 `GET /notifications`，展示通知标题、关联 `resourceId` 和 `createdAt`。
- 首轮没有通知详情接口：点击通知时先用共享 `Api` 调用 `GET /tickets`，按 `resourceId` 找到当前身份可见的工单，再复用 `life/TicketDetail` 展示与操作。找不到时提示“关联工单已不可见或尚未出现在你的列表中”，不伪造一条记录。
- 可执行按钮仍只来自工单的 `allowedActions`；动作成功后刷新通知和当前工单；409/404 会重查；无权限、空列表、失败、打开中均有提示。
- 切换 `member` 会清空通知和已打开工单，并用请求版本号丢弃旧身份返回的结果。通知和工单列表都支持手动刷新。
- 组件不建立第二套 WebSocket。A 的单连接分发器收到 `notification.created` 或 `ticket.updated` 后递增 `reloadKey`；事件只用于触发重查。推送尚未接通时，以手动刷新结果为准。
