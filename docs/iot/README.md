# E 岗 · 设备查询与宿舍灯控

首轮按 [OpenAPI v0.1.0](../DormLink/openapi.json) 和 [E 任务卡](../DormLink/E.md) 实现。联调前请先看文末的验证范围。真实 MQTTX 操作尚待记录。

## B 接入手机页面

复用 A 的 Api 和 D 的登录态。以下相对路径统一加一次 `/api/v1`。三条接口均要求当前用户是设备所在宿舍的学生或宿舍长，身份来自服务端。设备和命令分别查库确认宿舍归属。

| 操作 | 路径 | 页面行为 |
| --- | --- | --- |
| 列表 | GET /dorms/d-403/devices | 读取 data 数组，按设备 ID 展示，保留空值和上报时间。 |
| 开灯 | POST /devices/dev-01/commands | 发送下方 JSON。202 后保存 data.commandId，显示实际返回的状态。 |
| 刷新进度 | GET /commands/{commandId} | 处理下表状态，同时按需重查设备列表。 |

```json
{"clientRequestId":"req-001","commandName":"switchLamp","onOff":true}
```

每次新操作换一个 clientRequestId（非空，最多 128 字符），网络重试复用原值。同一用户同一编号修改设备或目标、设备正在处理其他命令均返回 409。400 检查参数，401 重新登录，403 停止操作，404 检查业务 ID，503 检查映射和云配置。保留响应 traceId 排查问题。

| status | 展示和处理 |
| --- | --- |
| PENDING | 已受理，等待设备回复。按约 2–3 秒间隔查进度。 |
| ACKED | 设备已回复，状态待确认。继续显示上一次实际灯状态。 |
| CONFIRMED | 成功回执及晚于本次受理时间的新上报均已出现，且灯值与 targetOn 相同。刷新设备列表。 |
| FAILED | 查看 reason，检查设备拒绝或云调用异常。 |
| TIMEOUT | 未在期限内取得回执。重新查询实际状态，用户决定是否发起新操作。 |

服务端经 UserEventPublisher 在写入提交后发送 device.updated 给本宿舍有效学生和宿舍长，command.updated 给发起者。事件携带业务资源 ID。当前 D 只提供进程内发布，手机端须保留 HTTP 刷新。后续由 A、D 接入 WebSocket，按 eventId 去重，重连后重查。

## E 与 D 配置

复用 V002 的 device、device_report 和 device_command，不新增迁移。测试前在获授权的隔离环境核对 device.id = dev-01、dorm_id = d-403，由负责人将该行的 cloud_device_id 绑定到本组真实设备。不要在有待执行命令时更换绑定。未绑定时列表只返回已有记录，无记录各属性为空且 stale=true，控制返回 503。禁止将设备密钥放入手机或后端代码。

| 服务端环境变量 | 内容 |
| --- | --- |
| DORMLINK_IOT_ENABLED | 默认关闭。其余三项就绪后设为 true。 |
| DORMLINK_IOT_ENDPOINT | 实例的 HTTPS 应用接入源地址，不含 API 路径，不能使用 MQTT 地址。 |
| DORMLINK_IOT_PROJECT | 该区域的 project_id。 |
| DORMLINK_IOT_TOKEN | 受控环境提供的项目级 IAM Token，用作 X-Auth-Token。到期后更换并重启。不要提交或截图。 |

启用前请确认应用有查询影子和下发同步命令的权限。首版支持项目 Token 鉴权；自动续期和多资源空间需额外请求头的环境未验证。云端失败不会返回演示数据。首次接入请先核对模型类型和 UTC 时钟。

| service1 数据 | 接口字段 | 规则 |
| --- | --- | --- |
| reported.properties.temperature | temperatureC | 数值，兼容可解析的数字字符串；App 加 ℃。 |
| reported.properties.lampStatus | lampStatus | 布尔，未知为空。忽略 desired。 |
| reported.event_time | reportedAt | 解析 UTC yyyyMMdd'T'HHmmss'Z'，返回含时区时间。不用 HTTP 请求时间替代。 |
| 无独立在线数据源 | online | 当前为 null，不从最近上报猜测在线。 |
| switchLamp / paras.on_off | onOff → targetOn | 布尔。回复须有 paras.result=true 且执行码成功。 |

本轮默认策略供 B、D 确认。无上报或上报满 5 分钟即 stale。每次上报同时携带温度和灯值，隔开至少 1 秒，避免相同时间戳。每台设备仅写入比已存记录更新的影子，忽略重复或倒序值。云端同步命令等待约 20 秒，HTTP 读取上限 25 秒，业务回执窗口从受理起 30 秒。成功回执后立即查影子，之后每 3 秒尝试一次，最长 60 秒。窗口结束还未核实的命令保留 ACKED 并释放设备，不会由下一次操作的上报补确认。重新启动后通过查询核对待处理命令，不自动重发。服务端只会记录实际收到的迟到回执，平台未转发的回复需在 MQTTX 侧检查。

## MQTTX 手工演示

使用授权设备的 MQTT 接入地址和受控凭证。以下 CLOUD_ID 代表云设备 ID。先订阅 `$oc/devices/CLOUD_ID/sys/commands/#`，关闭保留消息。不要将 MQTTX 导出配置、真实设备 ID 或令牌提交到仓库。

1. **T2** 用 stu404 访问 d-403 列表和 dev-01 控灯，均应为 403。核对 MQTTX 未收到下发。切回 stu403。
2. **T3** 发布到 `$oc/devices/CLOUD_ID/sys/properties/report`，在手机刷新。再将温度改成 29 并重发，核对时间变化。停止上报 5 分钟后应保留原时间并标为陈旧。

```json
{"services":[{"service_id":"service1","properties":{"temperature":26.5,"lampStatus":false}}]}
```

3. **T4** 手机开灯，从 `$oc/devices/CLOUD_ID/sys/commands/request_id=REQUEST_ID` 复制本次 REQUEST_ID。核对 switchLamp 和 on_off=true。尽快向 `$oc/devices/CLOUD_ID/sys/commands/response/request_id=REQUEST_ID` 回复以下内容。业务 commandId 和请求去重号均不可用于回复。同步 API 返回的 command_id 写入 cloud_request_id。

```json
{"result_code":0,"response_name":"switchLamp","paras":{"result":true}}
```

4. 查看 ACKED，再向步骤 2 原主题单独发布以下内容。核对 CONFIRMED 并重新进入页面检查灯开。另做一次先上报后回复，回复前仍应为 PENDING。

```json
{"services":[{"service_id":"service1","properties":{"temperature":29,"lampStatus":true}}]}
```

5. **T5** 先重新上报灯关。用新编号发起开灯，第一轮不回，等待 TIMEOUT。第二轮仅回成功，不上报灯开，核对 ACKED 和实际灯关。再用 result_code=1、result=false 验证拒绝。
6. **T7** 当前以手动刷新复查状态。待推送就绪，断线、重新连接并重查列表和命令，检查重复事件。

## 验证记录

从 server/ 使用 JDK 17 运行以下命令。测试使用测试作用域依赖、V001/V002 和随机命名的临时 H2 库，不需要真实云凭证。

```sh
mvn -pl dormlink-iot,dormlink-smart -am test
mvn test
mvn package
```

2026-12-30，本地基线 da1dfc3。原工程解析 Spring Boot 3.5.11 父 POM 时网络不可用，尚未完成上述构建。JDK 17 临时离线验证使用缓存中的 Boot 3.5.16、Spring Web 6.2.19、JDBC/TX 7.0.5。IoTDA 模拟 HTTP 测试 6 项、业务及 MockMvc 测试 18 项通过。业务测试在临时副本使用 SQLite，去掉不支持的 FOR UPDATE，适配布尔列读取。仓库保留 H2 测试和行锁 SQL。并发用例 concurrentRequestsLockSameDevice 尚待在 H2 执行。未覆盖 Sa-Token 登录拦截、MySQL 8、真实华为云、MQTTX、手机和 WebSocket 全链路。

真实记录待填写，每轮保留模型版本、服务端与 App 提交号、脱敏设备别名、操作时间及上报时间、业务命令号、回执时间、最终状态、异常与复测结果。

参考 [查询影子](https://support.huaweicloud.com/api-iothub/iot_06_v5_0079.html)、[同步命令](https://support.huaweicloud.com/api-iothub/iot_06_v5_0038.html)、[MQTT 命令主题](https://support.huaweicloud.com/api-iothub/iot_06_v5_3014.html)。
