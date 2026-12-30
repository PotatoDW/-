# DormLink 仓库开发约定

- 先确认用户指定的 A–F 岗位。只收到一张任务卡即可根据字母确认。未分岗且任务明确时按已指定范围处理，收到整包且不知道接哪岗时才询问。读根 README、docs/DormLink/对应字母.md、相关的 openapi.json 及子工程 README。
- 基础工程已经建立。先看 git status、当前分支及仓库文件，保留用户和其他人的在途修改。只在个人分支完成业务功能，公共变更交给负责人合并。不要重新初始化、整仓覆盖、强推或擅自发布。
- 当前阶段只做账号身份、设备与灯控、报修与通知。不新增 Web 管理端、硬件模拟器或大模型。IoTDA 只经后端访问，设备端使用 MQTTX。模拟数据只能在隔离测试中使用，禁止业务请求失败后悄悄切换。
- A 维护 app/ 的工程配置、主题、路由、入口、账号、统一客户端。B 维护 ets/devices 与 smart，C 维护 ets/service、life、inbox。统一使用现有 Api 实例，禁止第二套 Token、路由或 HTTP 封装。资源冲突交 A。
- D 维护 server/ 根 POM、boot/common/system/framework/dormitory、公共协议和迁移顺序。E 负责 iot、smart 和 docs/iot。F 负责 life、service、message。Java 包根为 com.dormlink。业务鉴权从 AuthContext 和 DormAccess 开始，不能用前端传入的身份代替。
- HTTP 结构以 docs/DormLink/openapi.json 为准，接口前缀 /api/v1。修改约定时给出请求、响应、受影响人、测试和兼容性并由 D 统一更新版本。V001 至 V003 已建立，增量迁移向 D 领取下一版本。不要清空共享库。
- 真实令牌、密码、个人路径、云密钥和签名不进 Git。不要提交 build、target 或 IDE 缓存。不要把签名写入跟踪中的配置推送到仓库。
- 后端在 server/ 用 JDK 17 运行 mvn test，打包用 mvn package。前端在 app/ 按 README 用 DevEco 构建 HAP。交付前检查 git diff --check、暂存差异和跟踪文件，报告实际命令、通过的验收、未验证项与联调人。区分本地测试、打包、真机及云端联调。
