# 基础版本验收记录

| 已完成检查 | 结果 |
|---|---|
| DevEco SDK 26.0.1，ohpm install，Hvigor assembleHap | 编译、资源及打包通过，生成 entry-default-unsigned.hap，未配置签名 |
| Java 17、Maven 多模块 package | 父工程与十个子模块构建通过，生成可运行 Spring Boot JAR |
| H2 MySQL 模式下的 Flyway | V001、V002、V003 均在临时库执行 |
| MockMvc 集成测试 | 5 项通过。六个演示身份、空参数及错误密码、无效令牌、房间与楼栋权限、文档页面与 JSON |
| 打包后进程的 HTTP 测试 | 仅监听本机临时端口。登录及 /me 实测 stu403 返回 d-403，manager 返回 MANAGER 和空宿舍，stu404 返回 d-404。测试进程已关闭 |
| 已发布的业务路径 | 运行时 OpenAPI 只列出 /api/v1/auth/login、/api/v1/me |

不计入整体验收的项目包括 App 真机或模拟器交互、真实 MySQL 和 Redis、服务端注销、WebSocket、云端设备控制、工单及通知流程。MockMvc 中的权限探针不属于对外业务接口。按[团队清单](../DormLink/README.md)补做 T1–T7，不将权限单测视为已完成设备联调。
