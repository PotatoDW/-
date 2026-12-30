# DormLink Java 工程

Maven 多模块单体。JDK 17、Maven 3.9、Spring Boot 3.5.11。根工程打包一个可运行的 dormlink-boot JAR。所有命令在 server/ 执行。用 IDEA 时导入此处的 pom.xml，项目与 Maven 运行器都选择 JDK 17。

## 首次在本机运行

```sh
java -version
mvn -version
mvn package
```

本地使用默认 sandbox。通过终端临时设置环境变量 DORMLINK_DEMO_PASSWORD，或在 IDE 本地运行配置中设置，值为自己选择的临时测试密码。下面的 Bash 示例不在命令历史中保存密码。zsh 可用 `read -s "DORMLINK_DEMO_PASSWORD?Demo password: "` 替代第一行。

```bash
read -rs -p 'Demo password: ' DORMLINK_DEMO_PASSWORD
export DORMLINK_DEMO_PASSWORD
java -jar dormlink-boot/target/dormlink-boot-0.1.0-SNAPSHOT.jar
```

Windows PowerShell 7 也可用 `$env:DORMLINK_DEMO_PASSWORD = Read-Host -MaskInput` 后执行同一 java 命令。演示密码建议使用 12–40 个 ASCII 字符。未设置变量则不写入演示数据。退出测试后清除该环境变量。

- 默认仅监听 127.0.0.1:8080，H2 内存库使用 MySQL 兼容模式，进程重启后数据重建。默认模式无需 Redis、IoTDA 或独立 MySQL 实例。不要把演示模式部署到公网。
- 演示账号为 stu403、lead403、manager、repair、admin、stu404。仅限本机 sandbox，共用本次设置的临时密码。d-403 属于一号楼，d-404 用于跨楼栋反向测试。dev-01 尚未绑定云设备。账号 ID 见[总手册](../docs/DormLink/README.md)。
- 查看 [Knife4j 页面](http://127.0.0.1:8080/doc.html) 或 [运行时接口结构](http://127.0.0.1:8080/v3/api-docs)。先 POST /api/v1/auth/login，取 data.token，在 GET /api/v1/me 中发送 Authorization: Bearer 加一个空格和令牌。可通过 App 的服务设置填写可达的源地址。仅在隔离调试环境调整 SERVER_ADDRESS 和 SERVER_PORT。
- 身份接口采用 Sa-Token，当前会话保存在服务进程中，超时 7200 秒。App 退出会移除本机令牌。服务端主动注销和多实例会话不在基础版本内。

## 共享环境

需要 D 准备独立 MySQL 8 空库、应用账号及 Redis 实例。手动设置环境变量，参考 [.env.example](.env.example)。Spring Boot 不会自动导入该示例文件。激活 team 后由 Flyway 在启动时迁移，请先检查数据库地址和备份。team 禁止灌入 sandbox 身份。真实用户和楼栋关系由 D 按授权导入。当前包含 Redis 连接配置，后续按业务需要接入，基础版未读写缓存。

| 迁移 | 归属 | 表 |
|---|---|---|
| V001 | D | dorm、app_user、user_role、building_manager |
| V002 | E | device、device_report、device_command |
| V003 | F | ticket、ticket_history、notification |

脚本在 dormlink-boot/src/main/resources/db/migration/。时间统一按 UTC 存储，JSON 返回有时区的时间。已运行文件不可重写，后续迁移由 D 按合并顺序从 V004 分配；E/F 可在各自模块的 src/main/resources/db/migration/ 提交已分配的增量脚本。数据库记录的 ID 由应用生成。device_command 中的用户和 client_request_id 联合唯一；E 还需在写入前验证用户是否能访问设备所属房间。工单使用带前置状态条件的更新，历史和通知同事务写入。

## 业务模块接入

- 应用入口为 com.dormlink.DormLinkApplication，各模块放在 com.dormlink 下。D 维护 common、framework、system、dormitory、boot。E 负责 iot、smart。F 负责 life、service、message。基础认证使用 Spring JdbcClient。业务模块已引入 MyBatis-Plus，添加 Mapper 时使用 @Mapper。
- 通用返回用 ApiResult.ok(data)，业务异常用 ApiException(status, code, message)。所有 /api/v1 路径除登录外默认拦截未登录请求。控制器从 AuthContext.current() 取当前身份。DormAccess.requireResident(dormId) 限本宿舍学生/宿舍长，requireManager(dormId) 限本楼宿管。设备归属和工单指派关系必须查库，不信任客户端传入的用户身份。
- UserEventPublisher.publish(recipientId, type, resourceId) 当前发出进程内 UserEvent。事务业务由 D/F 在提交成功后投递，WebSocket /ws/v1 客户端与服务端仍待接入。现阶段保留 HTTP 刷新。推送数据不要广播给其他宿舍。
- E 只编译本人模块时可执行 `mvn -pl dormlink-iot,dormlink-smart -am test`。F 使用 `mvn -pl dormlink-life,dormlink-service,dormlink-message -am test`。合并前在 server/ 运行完整 mvn test，集成测试在 dormlink-boot。MockMvc 的 /probe 路径只存在于测试。
