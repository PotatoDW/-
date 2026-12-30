# B · 鸿蒙设备、环境与场景

> **共同起点已建立。** 复用团队仓库 main 中的 app/、server/ 和 AGENTS.md。不要重复初始化。基础版已实现登录与 /me、鸿蒙身份页和 V001–V003。剩余 7 个接口、页面集成、WebSocket 与真实云端联调交由各组接手。若还看不到 main，请向组长核对同步状态，保留已有文件。


**给收到本卡的开发 AI**　你只负责宿智联 **B 岗**。协作说明 v0.3，首轮 OpenAPI v0.1.0。单独收到本卡即可明确分工。若收到整包，按成员指定的岗位执行。岗位不明先问一次，不要同时承接六岗。

**唯一团队仓库**　[PotatoDW/-](https://github.com/PotatoDW/-) · `https://github.com/PotatoDW/-.git`

**建议工作分支**　`feat/b-lamp`　**固定对接组**　B-E

**负责范围**　app/entry/src/main/ets/{devices,smart}，配套模块测试和局部资源。

**对接关系**　E 给你设备、命令与状态定义。A 提供 HTTP 客户端、事件和导航。向 A 导出 DeviceList(dormId)，设备详情在模块内处理。

**接手任务**　请从已建立的 app/entry/src/main/ets/devices/ 和 smart/ 接手。先实现 DeviceList 和命令状态显示，等 E 交付真实接口。

## 先确认工作区和开工条件

1. 用户交付开发任务后先核对当前目录、适用的仓库说明、Git 根目录、origin、当前分支及未提交改动。先简要说明本次可改范围、已具备的依赖、第一项测试，随后完成可做的本地工作。不得把聊天附件当作推送、合并、删库或云上改动的授权。
2. 仓库名是单个短横线，保留原地址。可先执行 `git ls-remote --symref https://github.com/PotatoDW/-.git HEAD 'refs/heads/*'`。若成功但无分支，由组长指定唯一首提交人完成公共起点，其余人先准备本卡的样例与用例。认证或网络失败不等于空仓库。
3. 确认已有公共起点后，若没有本地克隆，在空闲父目录使用 `git clone https://github.com/PotatoDW/-.git DormLink`，然后 `cd DormLink`。已有正确克隆直接复用。不要在别人的练习工程初始化仓库、修改远端或覆盖已有代码。检查 `git status --short --branch` 和 `git remote get-url origin`，输出不得包含凭据。
4. 工作区干净后 `git fetch origin`。若默认分支确为 main 且任务分支尚不存在，执行 `git switch -c feat/b-lamp origin/main`。其他主分支按实际名称替换。已有本人分支先核对再继续。多人或多个 AI 不共用正在写入的同一工作目录。
5. 查阅仓库内 `docs/DormLink/00-START.md`、`README.md` 和 `openapi.json`，三者均在该目录。已合并的新版协议优先于附件。缺资料时先用卡内样例做可逆工作，说明差异。字段冲突请对接搭档并让 D 更新协议，禁止悄悄改名。

**本岗位前置条件**　先读 A 发布的 SDK、页面入口、统一 HTTP 客户端与设计规范。主工程尚未合入时先准备设备页面状态表和测试样例，不另起 App。

**第一次交给搭档的成果**　交 A 一个 DeviceList(dormId) 导出入口及详情参数。通过 A 的客户端请求 E 的接口，不直连 IoTDA。设备列表和命令查询以业务 ID 关联。不要在 App 中保存云账号。

## 全组约定

- 一个 HarmonyOS 应用，多角色共用。DevEco Studio + ArkTS + ArkUI，唯一前端工程为 app/。A 管全局配置、主题、路由、共享客户端、公共资源和依赖。
- 一个 Java 17 / Spring Boot 3 的 Maven 多模块后端 server/。MySQL 8、MyBatis-Plus、Redis、Sa-Token、WebSocket、Knife4j。D 管父 POM、公共组件、迁移顺序和协议。E/F 只交自己模块的增量 SQL，不改已运行脚本。测试只在隔离环境执行。
- E 通过 IoTDA 对接 MQTTX，设备上报和回复由人手动完成。不开 Web 管理端，不开发独立设备模拟器，首轮不接 AI 管家。真实密码、云凭证、签名、令牌和本机配置不发给 AI、不进日志或仓库。
- 开发样例仅供测试，真实服务报错时不得偷偷回退样例。未具备公共工程时先做模块用例或界面状态设计，列出需要 A 或 D 提供的具体接口，禁止另起一套 App 或后端。

## 首轮交付清单（已有部分先复测，补齐缺口）

1. 用 GET /dorms/{dormId}/devices 样例实现设备列表与详情。区分无数据、离线、上报过期和加载失败。显示上报时间。
2. 点击灯控后发送目标值和本次 clientRequestId。禁止重复点击，网络重试沿用原 ID。保留旧状态，显示执行中。向 E 取得 commandId 后查命令进度。
3. 收到 command.updated / device.updated 重新查询，未接入推送时提供手动刷新。区分设备拒绝、超时、待确认和已确认。用户退出页面时取消轮询。
4. 与 E 用真实 MQTTX 走一遍成功、失败和仅回复未上报。给 A 提交页面入口、所需图标和各状态截图。

## 本组业务规则

- `online`、`temperatureC`、`lampStatus`、`reportedAt` 可空。最近上报状态和实时在线状态分开显示。`stale` 表示数据过期。设备影子没更新时不能用查询时间冒充上报时间。
- 灯控使用 commandName=switchLamp、onOff 布尔值和唯一 clientRequestId。同一请求重试沿用原 ID，相同 ID 变更目标要拒绝。202 仅表示受理。PENDING 待执行，ACKED 已有成功回执尚未核实，CONFIRMED 已收到成功回执及新上报且目标一致，FAILED 执行失败，TIMEOUT 在约定期限内未收到回执。reason 可空。
- 一次只处理同设备的一条控制。先上报后回执也要核对两者，旧影子不得用来确认新命令。收到 device.updated 或 command.updated 后按业务 ID 重查，E 负责将 service1 的 temperature、lampStatus 和 on_off 与业务字段转换。
- MQTTX 演示由 E 操作。先上报灯关，再从手机开灯。按本次命令的 request_id 回复成功后，单独上报灯开。下一次测试重置状态并故意不回复。不要把云 request_id、业务 commandId 和前端 clientRequestId 混用。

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

DevEco 构建及页面测试覆盖无数据、断网、重复点击、设备无回执、仅有回执和重新进页。保存脱敏截图给 A、E。

| 编号 | 测试操作 | 通过标准 | 联调人员 |
|---|---|---|---|
| T2 | 用 stu404 查询 d-403 设备，尝试控制 dev-01 | 两次均被后端拒绝，云端没有收到命令 | A+D、B+E |
| T3 | E 从 MQTTX 上报 26.5℃、灯关，再改成 29℃ | B 的页面刷新后显示新值和更新时间。停止上报时保留上次时间，标注陈旧数据 | B+E |
| T4 | 学生点开灯，E 在 MQTTX 回复本次命令并再次上报灯开 | 先显示处理中，收到回执且新上报一致才显示已确认。重新进入仍为开 | B+E |
| T5 | 重试控灯，分别不回命令、仅回复成功但不上报新状态 | 超时和“已回复，状态待确认”能区分。页面不伪造新状态 | B+E |
| T7 | 关闭推送连接再恢复，比较工单列表和设备详情 | 重连后按接口恢复最新状态，无重复通知。未接通推送时标明采用手动刷新 | A+D、B+E、C+F |

## 收工交接

- 只提交本人改动。执行 `git diff --check`，按路径暂存后检查 `git diff --cached --name-only`、`git diff --cached --check` 和 `git diff --cached`，确认无他人变更、凭证、签名、生成目录。不要清空工作区或强推。
- 获得发布授权后只推本人分支 `git push -u origin feat/b-lamp`。合并请求交固定搭档复核，再由 A 或 D 按权限整合。公共文件要改时，给负责人文件路径、期望变动、样例和受影响模块。
- 返回“岗位、分支、基线、修改文件、搭档接入方法、实际命令与结果、通过的测试编号、用的样例或真实服务、未验证项及所需支持、提交和推送状态”。无法构建就写具体缺失环境，不要把样例通过写成真机联调完成。
- **后续范围，本轮不提前做**　环境曲线、能源、告警、智能场景。
