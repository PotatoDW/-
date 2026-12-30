# life · C 岗

[首轮任务及接口样例](../../../../../../docs/DormLink/C.md)。使用共享 `Api` 实例，交给 A 统一接入导航。

## 给 A 的两个页面入口

`TicketList` 是首轮报修入口，`Inbox` 是通知入口。两者都不声明 `@Entry`，由 A 注册路由或在 Tab 中挂载。完整页面建议独占一个 Tab 或路由页，组件根节点按 100% 宽高工作。

```ts
import { TicketList } from '../life/TicketList';
import { Inbox } from '../inbox/Inbox';

TicketList({ api: this.api, member: this.member, reloadKey: this.ticketReloadKey })
Inbox({ api: this.api, member: this.member, reloadKey: this.ticketReloadKey })
```

- `api`：A 登录成功后创建的同一个 `Api` 实例。
- `member`：`GET /me` 返回的当前身份。页面用它显示角色、绑定宿舍和创建权限；登录换人后 A 重建页面，C 也会清掉旧列表并丢弃旧会话请求。
- `reloadKey`（可选，默认 0）：A 收到 `ticket.updated` 或 `notification.created` 并去重后递增。页面收到变化会重查；详情页也会同步重查。A 未接推送时保留组件的“刷新”按钮。

## 首轮页面

- `TicketList`：学生/宿舍长可新建报修（`POST /tickets`），列表来自 `GET /tickets`，点击记录进入公开的 `TicketDetail`。标题、描述、宿舍、报修人、维修员、状态和 `history` 全部按接口展示。管理员、宿管和维修员复用同一详情页。
- `TicketDetail`：只渲染 `allowedActions` 中的按钮（ASSIGN/START/COMPLETE/CONFIRM）；派单首轮传给 `u-04`，备注可选。成功先更新当前记录再重查；409/404 重新查询并提示状态冲突；403 提示无权限；按钮在处理中禁用，防止重复提交。
- `TicketCreateForm`：校验身份、绑定宿舍、标题和描述后提交，成功后回到列表并打开新工单；不使用示例数据兜底。
- 空列表、加载中、刷新失败、无可见工单、工单已不可见、登录失效和服务暂不可用都有独立提示。刷新失败时如保留旧记录，会明确标注“上一次查询结果”。
- 首轮没有工单详情接口、维修员列表接口或推送通道，因此详情从 `GET /tickets` 的记录取得、派单固定 `u-04`、手动刷新始终可用；这些均为当前约定，不是绕过服务端鉴权。

## 本地模块测试

纯规则测试在 `entry/src/test/TicketRules.test.ets`，命令见 `service/README.md`。页面 ArkTS 已通过 HAP 编译验证；真机 T6/T7 仍需 A 的导航、D 的服务和 F 的四个业务接口就绪后联合执行。
