# E · Java 物联网与 MQTTX 联调

> **共同起点已建立。** 复用团队仓库 main 中的 app/、server/ 和 AGENTS.md。不要重复初始化。基础版已实现登录与 /me、鸿蒙身份页和 V001–V003。剩余 7 个接口、页面集成、WebSocket 与真实云端联调交由各组接手。若还看不到 main，请向组长核对同步状态，保留已有文件。


**给收到本卡的开发 AI**　你只负责宿智联 **E 岗**。协作说明 v0.3，首轮 OpenAPI v0.1.0。单独收到本卡即可明确分工。若收到整包，按成员指定的岗位执行。岗位不明先问一次，不要同时承接六岗。

**唯一团队仓库**　[PotatoDW/-](https://github.com/PotatoDW/-) · `https://github.com/PotatoDW/-.git`

**建议工作分支**　`feat/e-lamp-api`　**固定对接组**　B-E

**负责范围**　server/dormlink-{iot,smart}、对应数据库脚本与测试、docs/iot/。维护云端物模型和 MQTTX 操作说明。

**对接关系**　B 消费你的 HTTP 接口和状态事件，D 提供宿舍授权与推送，F 接收告警。云端凭证只在需要的环境配置。

**接手任务**　从 server/dormlink-iot 和 dormlink-smart 接手，复用 V002 与公共权限服务。完成下列三个设备接口，主工程不需要重建。

## 先确认工作区和开工条件

1. 用户交付开发任务后先核对当前目录、适用的仓库说明、Git 根目录、origin、当前分支及未提交改动。先简要说明本次可改范围、已具备的依赖、第一项测试，随后完成可做的本地工作。不得把聊天附件当作推送、合并、删库或云上改动的授权。
2. 仓库名是单个短横线，保留原地址。可先执行 `git ls-remote --symref https://github.com/PotatoDW/-.git HEAD 'refs/heads/*'`。若成功但无分支，由组长指定唯一首提交人完成公共起点，其余人先准备本卡的样例与用例。认证或网络失败不等于空仓库。
3. 确认已有公共起点后，若没有本地克隆，在空闲父目录使用 `git clone https://github.com/PotatoDW/-.git DormLink`，然后 `cd DormLink`。已有正确克隆直接复用。不要在别人的练习工程初始化仓库、修改远端或覆盖已有代码。检查 `git status --short --branch` 和 `git remote get-url origin`，输出不得包含凭据。
4. 工作区干净后 `git fetch origin`。若默认分支确为 main 且任务分支尚不存在，执行 `git switch -c feat/e-lamp-api origin/main`。其他主分支按实际名称替换。已有本人分支先核对再继续。多人或多个 AI 不共用正在写入的同一工作目录。
5. 查阅仓库内 `docs/DormLink/00-START.md`、`README.md` 和 `openapi.json`，三者均在该目录。已合并的新版协议优先于附件。缺资料时先用卡内样例做可逆工作，说明差异。字段冲突请对接搭档并让 D 更新协议，禁止悄悄改名。

**本岗位前置条件**　先核对 D 的启动模块、当前用户与宿舍访问接口、迁移序号和事件通道。缺工程时先做模型映射、接口样例及 MQTTX 操作清单。不得擅自创建云资源或把云设备密钥发进群。

**第一次交给搭档的成果**　交 B 设备字段映射、待确认和超时处理、上报过期判据。将 dev-01 映射到真实云设备。只有授权的测试设备参与演示，应用侧凭证由服务端加载。

## 全组约定

- 一个 HarmonyOS 应用，多角色共用。DevEco Studio + ArkTS + ArkUI，唯一前端工程为 app/。A 管全局配置、主题、路由、共享客户端、公共资源和依赖。
- 一个 Java 17 / Spring Boot 3 的 Maven 多模块后端 server/。MySQL 8、MyBatis-Plus、Redis、Sa-Token、WebSocket、Knife4j。D 管父 POM、公共组件、迁移顺序和协议。E/F 只交自己模块的增量 SQL，不改已运行脚本。测试只在隔离环境执行。
- E 通过 IoTDA 对接 MQTTX，设备上报和回复由人手动完成。不开 Web 管理端，不开发独立设备模拟器，首轮不接 AI 管家。真实密码、云凭证、签名、令牌和本机配置不发给 AI、不进日志或仓库。
- 开发样例仅供测试，真实服务报错时不得偷偷回退样例。未具备公共工程时先做模块用例或界面状态设计，列出需要 A 或 D 提供的具体接口，禁止另起一套 App 或后端。

## 首轮交付清单（已有部分先复测，补齐缺口）

1. 先与 B 确认云端物模型到 App 字段的映射。建议首轮一个 service1，温度 temperature 为数值、lampStatus 为布尔，命令 switchLamp 参数 on_off，回执 result。若复用课堂字符串温度，先转换再返回 temperatureC。
2. 使用本组设备和 MQTTX 上报温度和灯状态。Java 后端查询设备影子，映射业务设备 dev-01 至云设备 ID。保留上报时间，重复读取同一条上报不重复入库。
3. 提交灯控时先查权限，按用户与 clientRequestId 去重。后端保存并返回业务 commandId，后台执行云端请求，切勿让 App 等待人工操作而阻塞。业务 ID 与云端 request_id 分开记录关联。
4. MQTTX 根据收到的本次 request_id 回复，然后单独上报新灯状态。成功回执后先 ACKED，收到比控制前更新且符合目标的上报后再 CONFIRMED。命令拒绝为 FAILED，无回执为 TIMEOUT，迟到回执保留日志。只有回执时标记状态待确认。
5. 将脱敏的 Topic、请求、回复及再次上报的操作步骤给 B 和 D。没有云环境时注明未联调，不把模拟 HTTP 结果标成云端验证。

## 本组业务规则

- `online`、`temperatureC`、`lampStatus`、`reportedAt` 可空。最近上报状态和实时在线状态分开显示。`stale` 表示数据过期。设备影子没更新时不能用查询时间冒充上报时间。
- 灯控使用 commandName=switchLamp、onOff 布尔值和唯一 clientRequestId。同一请求重试沿用原 ID，相同 ID 变更目标要拒绝。202 仅表示受理。PENDING 待执行，ACKED 已有成功回执尚未核实，CONFIRMED 已收到成功回执及新上报且目标一致，FAILED 执行失败，TIMEOUT 在约定期限内未收到回执。reason 可空。
- 一次只处理同设备的一条控制。先上报后回执也要核对两者，旧影子不得用来确认新命令。收到 device.updated 或 command.updated 后按业务 ID 重查，E 负责将 service1 的 temperature、lampStatus 和 on_off 与业务字段转换。
- MQTTX 演示由 E 操作。先上报灯关，再从手机开灯。按本次命令的 request_id 回复成功后，单独上报灯开。下一次测试重置状态并故意不回复。不要把云 request_id、业务 commandId 和前端 clientRequestId 混用。

### MQTTX 手工演示检查

将下面的 {deviceId} 替换为团队注册的实际云设备 ID，{request_id} 取本轮命令主题里的值。课堂账号、示例密码、个人设备 ID 均不复用。上报示例按数值型温度设计，实际类型以团队物模型为准。

| 次序 | 主题和操作 | 消息示例 |
|---|---|---|
| 1 | 上报 `$oc/devices/{deviceId}/sys/properties/report` | `{"services":[{"service_id":"service1","properties":{"temperature":26.5,"lampStatus":false}}]}` |
| 2 | 在 App 点击开灯，MQTTX 查收 `$oc/devices/{deviceId}/sys/commands/request_id={request_id}` | 核对 switchLamp 及 on_off，记下本次 request_id |
| 3 | 回复 `$oc/devices/{deviceId}/sys/commands/response/request_id={request_id}` | `{"result_code":0,"response_name":"switchLamp","paras":{"result":true}}` |
| 4 | 再向步骤 1 的主题上报 | `{"services":[{"service_id":"service1","properties":{"temperature":26.5,"lampStatus":true}}]}` |

## 首轮接口与离线样例

D 发布测试服务基地址。以下路径统一前缀 `/api/v1`，登录以外均带 `Authorization: Bearer <token>`。手机不能用自己的 localhost 访问电脑，GitHub 地址不参与 API 请求。JSON 字段小驼峰，ID 用字符串，时间含时区。成功 code 为 OK。错误同样带 code、message、data、traceId。400 参数错误，401 登录失效，403 无权限，404 资源不存在，409 冲突后刷新，503 依赖暂不可用。

WebSocket 提醒只用于重查，示例 `{"eventId":"ev-1","type":"device.updated","resourceId":"dev-01","occurredAt":"2026-12-30T14:10:00+08:00"}`。按 eventId 去重，断线重连后重新查询。未接入推送时提供手动刷新并注明限制。

演示身份依次为 stu403/u-01（d-403 学生）、lead403/u-02（宿舍长）、manager/u-03（本楼宿管）、repair/u-04（维修员）、admin/u-05（系统管理员）、stu404/u-06（d-404 越权测试）。演示网关 dev-01 属于 d-403。D 分发真实测试登录方式。样例账号与测试 ID 不作为业务代码的权限条件。

### GET /dorms/{dormId}/devices · 200

查询有权访问的宿舍设备

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "data": [
    {
      "deviceId": "dev-01",
      "dormId": "d-403",
      "name": "403 宿舍网关",
      "online": true,
      "stale": false,
      "temperatureC": 26.5,
      "lampStatus": false,
      "reportedAt": "2026-12-30T14:10:00+08:00"
    }
  ],
  "traceId": "trace-example"
}
```

### POST /devices/{deviceId}/commands · 202

提交灯控命令，重复请求返回原命令

请求体

```json
{
  "clientRequestId": "req-001",
  "commandName": "switchLamp",
  "onOff": true
}
```

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "data": {
    "commandId": "cmd-01",
    "deviceId": "dev-01",
    "status": "PENDING",
    "targetOn": true,
    "updatedAt": "2026-12-30T14:10:00+08:00",
    "reason": ""
  },
  "traceId": "trace-example"
}
```

### GET /commands/{commandId} · 200

查询命令进度，示例为回执与上报均已确认

成功响应

```json
{
  "code": "OK",
  "message": "成功",
  "traceId": "trace-example",
  "data": {
    "commandId": "cmd-01",
    "deviceId": "dev-01",
    "status": "CONFIRMED",
    "targetOn": true,
    "updatedAt": "2026-12-30T14:10:12+08:00",
    "reason": null
  }
}
```

## 交付前必须自测的场景

在 server/ 执行 mvn -pl dormlink-iot,dormlink-smart -am test 或等价包装命令。覆盖重试去重、越权拒绝、上报与回执乱序。另记一次 MQTTX 真实操作步骤及时间，脱敏后交 B。

| 编号 | 测试操作 | 通过标准 | 联调人员 |
|---|---|---|---|
| T2 | 用 stu404 查询 d-403 设备，尝试控制 dev-01 | 两次均被后端拒绝，云端没有收到命令 | A+D、B+E |
| T3 | E 从 MQTTX 上报 26.5℃、灯关，再改成 29℃ | B 的页面刷新后显示新值和更新时间。停止上报时保留上次时间，标注陈旧数据 | B+E |
| T4 | 学生点开灯，E 在 MQTTX 回复本次命令并再次上报灯开 | 先显示处理中，收到回执且新上报一致才显示已确认。重新进入仍为开 | B+E |
| T5 | 重试控灯，分别不回命令、仅回复成功但不上报新状态 | 超时和“已回复，状态待确认”能区分。页面不伪造新状态 | B+E |
| T7 | 关闭推送连接再恢复，比较工单列表和设备详情 | 重连后按接口恢复最新状态，无重复通知。未接通推送时标明采用手动刷新 | A+D、B+E、C+F |

## 收工交接

- 只提交本人改动。执行 `git diff --check`，按路径暂存后检查 `git diff --cached --name-only`、`git diff --cached --check` 和 `git diff --cached`，确认无他人变更、凭证、签名、生成目录。不要清空工作区或强推。
- 获得发布授权后只推本人分支 `git push -u origin feat/e-lamp-api`。合并请求交固定搭档复核，再由 A 或 D 按权限整合。公共文件要改时，给负责人文件路径、期望变动、样例和受影响模块。
- 返回“岗位、分支、基线、修改文件、搭档接入方法、实际命令与结果、通过的测试编号、用的样例或真实服务、未验证项及所需支持、提交和推送状态”。无法构建就写具体缺失环境，不要把样例通过写成真机联调完成。
- **后续范围，本轮不提前做**　增加环境采样、能耗、告警和自动化规则，同一设备同时只发一条待处理命令。
