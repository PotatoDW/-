# devices · B 岗

[首轮任务及接口样例](../../../../../../docs/DormLink/B.md) · OpenAPI v0.1.0

## A 接入

从 pages/Index.ets 引入 `import { DeviceList } from '../devices/DeviceList';`，在登录后的滚动容器内挂载。

```arkts
if (this.api !== null && this.member !== null) {
  DeviceList({ api: this.api, dormId: this.member.dormId })
}
```

沿用登录会话的 Api。退出登录时销毁组件，新会话重新挂载。学生和宿舍长使用所属宿舍，其他角色由 A 提供有权访问的宿舍 ID，空值不请求。权限由后端核验。详情按 deviceId 在组件内切换，无独立路由、图标或公共资源。

页面若常驻，隐藏时传 active: false，重新显示时传 true。组件卸载或停用会停止轮询。设备和命令分别按 dormId、deviceId、commandId 查询。未确认的提交在同一 Api 会话和宿舍内保留，应用进程结束后不保留。

推送接通后可用可选参数 event 传入 DeviceModel.ets 导出的 DeviceEvent，每条消息用新对象。仅对匹配的 device.updated、command.updated 重查，按最近 128 个 eventId 去重。重连调用 deviceModel(api, dormId).refresh()。当前使用手动刷新和命令轮询，每轮间隔 2 秒，默认最多 30 轮，之后可手动刷新。只有服务端 TIMEOUT 表示设备回复超时。

## B 与 E 验证

仓库根目录使用 Node 24 执行 `node --test app/entry/src/test/devices/DeviceModel.test.mjs`。测试加载实际模型，替换系统 UUID 来源并注入隔离的接口样例。ArkUI 需另按 app/README.md 构建和上机。

- T2 由 A、D、E 配合核对跨宿舍查询和控制均被拒绝，并检查云端无下发。
- T3 检查温度变化、离线、未知和过期数据，核对 reportedAt。
- T4、T5 由 E 使用 MQTTX 分别演示成功、拒绝、仅回执、无回执，核对重新进入后设备上报。请求断网后点击重试，核对 clientRequestId 和目标不变。
- T7 由 A、D 接通推送后核对断线重查和事件去重。真机截图需遮盖身份和服务信息。
