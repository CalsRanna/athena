# 协议移植说明

`athena_core` 是 Kettu `src/shared` 的 Dart 移植。线格式保持与 Kettu 一致：
JSON 字段为 camelCase，联合类型用 `type` / `kind` / `op` 区分；解码时忽略未建模的额外
字段，编码时省略为 null 的可选字段（对应 TypeScript 的 `undefined`）。

## 已移植

| Dart 文件 | Kettu 来源 | 覆盖 |
|---|---|---|
| `packages/core/lib/src/protocol/port_rpc.dart` | `src/shared/port-rpc.ts` | 完整：`PortErrorCode`、`PortError`、`ToPortMessage`（request/notify）、`FromPortMessage`（response/error/event）、`PortConnectionState`、`PortRequestError`、`formatPortErrorMessage` |
| `packages/core/lib/src/protocol/agent_protocol.dart` | `src/shared/agent-protocol.ts` | 完整：`AgentProtocol` 11 种协议 |
| `packages/core/lib/src/protocol/json.dart` | —（Dart 辅助） | JSON 读写与字段校验，`FormatException` 带字段路径 |
| `packages/core/lib/src/thread/user_content.dart` | `src/shared/thread.ts` | `UserContent`（text/ref）、`CommandRun`、`CommandOrigin`、`ContentRef`（image/audio/video/link/attachment/terminal/page/device/unsupported）、`Attachment` |
| `packages/core/lib/src/thread/tool_types.dart` | `src/shared/thread.ts` | `ToolKind`、`ToolStatus`、`PermissionKind`、`ToolContent`（markdown/diff/ref）、`DiffHunk`、`PendingPermission`、`PermissionOption`、`PendingQuestion`、`PermissionResult`（option/cancelled/withdrawn） |
| `packages/core/lib/src/thread/thread_entry.dart` | `src/shared/thread.ts` | `ThreadEntry` 核心 9 种 kind：user、agent、thought、tool、subagent、plan、notice、compaction、turn_end；`TurnUsage`、`PlanItem` |
| `packages/core/lib/src/thread/thread_patch.dart` | `src/shared/thread.ts` | `Patch` 全部 7 种 op、`PatchBatch` |
| `packages/core/lib/src/session/session.dart` | `src/shared/agent-host.ts`、`thread.ts` | `SessionStatus`、`SessionAttention`、`SessionOrigin`、`SessionSummary`（核心字段）、`SessionView`（核心字段）、`SessionSnapshot`、`OlderPage`、`PageWindow` |
| `packages/core/lib/src/protocol/daemon_endpoint.dart` | —（本地 daemon 发现） | `DaemonEndpoint`：`host` / `port` / `token` / `pid` 与 `wsUri` |
| `packages/core/lib/src/protocol/host_contract.dart` | `src/shared/agent-host.ts` | `AgentInfo`；`HostMethods` 86 个方法（`agents.list`、`sessions.*`、`files.*`、`git.*`、`terminal.run`、`routines.*`、`workflows.*`、`usage.summary`）及 `workspace_contract.dart`、`routine_contract.dart`、`workflow_contract.dart`、`usage_contract.dart`、`artifact_contract.dart`、`extension_contract.dart`、`tools_contract.dart`、`remote_contract.dart` 中对应的参数/结果类型；事件 `session.patches` / `session.summary` / `session.removed`；`SessionsListParams`、`SessionsCreateParams`、`SessionsForkParams`、`SessionsHandoffParams`、`SessionIdParams`、`SessionsSnapshotParams`、`SessionsPromptParams`、`SessionListDelta` |

## 本地 daemon 传输

- 地址：`ws://<host>:<port>/ws`（默认 `127.0.0.1:4567`），请求头 `Authorization: Bearer <token>`。
- 发现文件：`~/.athena/daemon.json`（`ATHENA_HOME` 可覆盖目录），内容为
  `DaemonEndpoint`（`host`、`port`、`token`、`pid`，模型在
  `packages/core/lib/src/protocol/daemon_endpoint.dart`）。
- 帧格式：WebSocket 文本帧承载 `ToPortMessage` / `FromPortMessage` 的 JSON；事件经
  `PortEvent` 广播。
- daemon 已实现的 Host 方法：`agents.list`（返回 `AgentInfo[]`，含 PATH 可执行文件检测）、
  `sessions.list`、`sessions.create`、`sessions.fork`、`sessions.handoff`、`sessions.open`、
  `sessions.snapshot`、`sessions.watch`、`sessions.unwatch`、`sessions.prompt`、
  `sessions.cancel`、`permissions.respond`、`sessions.sideQuestion`、`files.list`、`files.read`、
  `files.write`、`files.search`、`git.status`、`git.diff`、`git.pr`、`terminal.run`；
  `routines.list/create/update/delete/run`、`workflows.list/create/update/delete`、
  `workflows.runs.list`、`workflows.run`、`workflows.approve`、`usage.summary`；
  `artifacts.list/create/get/update/revert/delete`、`artifacts.export/publish/unpublish`、
  `artifacts.comments.list/add/resolve`；`plugins.list/install/setEnabled/uninstall`、
  `skills.list/create/update/delete`、`mcp.list/create/update/delete`、
  `bots.list/create/update/delete`、`marketplace.list/install`；`tools.list`、
  `browser.navigate/click/back/snapshot`、`devices.list`、`computer.screenshot`；
  `remote.status`、`remote.createPairing`、`remote.cancelPairing`、`remote.configure`；
  `ssh.targets.list/create/delete/test`、`ssh.tunnel.open/close`、`ssh.deploy`、
  `reports.create`、`update.check`、`update.download`、`update.apply`；事件：`session.patches`、`session.summary`、`session.removed`。
- 当前由 `packages/agent_host` 的 M0 假驱动产出会话与流式补丁，真实 Agent 驱动在 M1 接入。

## Agent 驱动

驱动位于 `packages/agent_host/lib/src/driver/`，每个会话绑定一个 `AgentDriver`，
驱动输出统一的 `DriverEvent`（文本/思考增量、工具开始与更新、计划、错误、回合结束），
由 agent host 映射为线程条目与补丁。

| Agent | agentId | CLI | 协议与要点 |
|---|---|---|---|
| Fake Agent | `fake` | 内置 | 脚本化事件（`tools/fake_agent`） |
| Claude Code | `claude-code` | `claude` | 双向 stream-json：`-p --input-format stream-json --output-format stream-json --verbose --include-partial-messages --permission-prompt-tool stdio`；`control_request`（`can_use_tool`）等待用户批准，允许时回 `behavior: allow` 与原始 `updatedInput`，拒绝时回 `behavior: deny`；`AskUserQuestion` 转成结构化提问，用户答案写入 `updatedInput.answers` 后允许；取消时结束进程，下回合用 `--resume <sessionId>` 续接 |
| Codex | `codex` | `codex app-server` | JSON-RPC NDJSON：`initialize → thread/start（ephemeral, approvalPolicy=on-request, sandbox=workspace-write）→ turn/start`；`item/commandExecution/requestApproval` / `item/fileChange/requestApproval` 等待用户选择 `accept/acceptForSession/decline/cancel`；`item/tool/requestUserInput` 转成结构化提问并回 `{answers: {<questionId>: {answers: [...]}}}`；取消发 `turn/interrupt` |
| Pi | `pi` | `pi --mode rpc` | NDJSON RPC：`get_state` / `prompt` / `abort`；监听 `message_update`、`tool_execution_start/end`，`agent_settled` 结束回合（支持 1.11） |
| Antigravity | `antigravity` | `agy acp` | ACP stdio NDJSON：`initialize → session/new → session/prompt`；`session/update` 驱动条目，`session/request_permission` 显示审批卡片并等待用户选择，取消发 `session/cancel` |
| OpenCode | `opencode` | `opencode acp` | 同 ACP 驱动 |

可用性通过 PATH 检查可执行文件（`agents.list` 的 `available`）；`fake` 始终可用。

### 审批流程

1. 驱动收到 Agent 的权限请求（Claude `control_request/can_use_tool`、Codex
   `requestApproval`、ACP `session/request_permission`）后发出
   `DriverPermissionRequested`，并挂起等待回答。
2. agent host 把 `PendingPermission`（请求 id、选项、原因）写入对应的 `ToolEntry.permission`，
   经 `session.patches` 推给客户端；会话摘要的 `permissionCount` / `attention` 变为待授权。
3. 客户端调用 `permissions.respond`（`sessionId`、`requestId`、`optionId`、可选 `note`/`answers`），
   host 将结果写入 `ToolEntry.permissionResult` 并通知驱动回应 Agent。
   - 结构化提问（Claude `AskUserQuestion`、Codex `item/tool/requestUserInput`）时
     `PendingPermission.questions` 携带问题列表，客户端提交 `answers: QuestionAnswer[]`
     （`question` 为题号、`choices` 为选项下标、`text` 为补充文字），host 把每题结果写入
     `PermissionOptionResult.questions`，驱动再把答案映射回各 Agent 的原生格式。
4. 回合结束或被取消时，仍在等待的权限请求自动记为 `cancelled`。

审批卡片显示工具内容（`DiffToolContent` 以增删底色渲染，Codex 的 unified diff 也按行着色）、
高风险命令标记（`rm -rf`、`sudo`、`chmod 7xx`、`curl | sh`、`git push --force` 等）
与每个选项的一键按钮。Pi 与 Fake Agent 当前没有权限门控。

`HostMethods.permissionsRespond = 'permissions.respond'`，参数 `PermissionsRespondParams`。

### 工作台面板方法

- `files.list`（`FilesListParams`：`sessionId`、可选相对路径 `path`）返回目录下的
  `WorkspaceFile[]`（目录优先排序，隐藏 `.git` 等常见构建目录）。
- `files.read` / `files.write` 读写会话工作区（有 worktree 时是 worktree）内的文本文件，
  路径不允许越出工作区；读取上限 512 KB，二进制文件拒绝预览。
- `files.search` 按行搜索文本文件（默认不区分大小写，最多 200 条命中）。
- `git.status` 返回分支、porcelain 改动与最近 10 条提交；`git.diff` 返回 unified diff
  （未跟踪文件合成新增 diff）；`git.pr` 通过 `gh pr view` 查询当前分支 PR，没有则返回 null。
- `terminal.run` 在会话工作目录用非登录 shell 执行一条命令并返回退出码与合并输出（60 秒超时）。
- `sessions.sideQuestion` 用当前会话的 Agent 在一次性独立会话中作答，不写入主线程。

### 自动化与用量方法

- `routines.*`：daemon 的 `RoutineScheduler` 把 Routines 持久化到 `<athenaHome>/routines.json`，
  支持 `once`（本地 `athena` 时间 `YYYY-MM-DDTHH:mm`）、`every`（5–720 分钟）与
  `weekly`（星期 + `HH:mm`）；到期由 daemon 用任务名作为会话标题创建会话并发送提示词。
  `routines.update` 可改名称/提示词/计划/Agent/启停；`routines.run` 立即运行一次
  （`enabled` 为 false 的也可运行）。一次性任务触发后自动停用。运行失败记录在 `lastError`。
- `workflows.*`：daemon 的 `WorkflowEngine` 将工作流定义持久化到
  `<athenaHome>/workflows.json`（运行记录保存在内存中）。一个工作流由有序步骤组成，步骤可设
  `review: true` 作为人工审核节点。`workflows.run` 启动运行后按步骤创建会话并 `sessions.prompt`；
  通过监听宿主 `TurnEndEntry` 补丁判断步骤回合结束：普通步骤自动进入下一步，审核步骤进入
  `waiting_review` 并等待 `workflows.approve`（`approved: false` 驳回并取消运行）。
  每次运行变化广播 `workflow.run` 事件（`WorkflowRunEvent`），`workflows.runs.list` 可拉取全量。
- `usage.summary`：聚合全部会话 `TurnEndEntry.usage` 的 token、缓存、费用与工具调用数；
  驱动通过 `DriverUsage` 事件上报用量（Claude Code 解析 `result` 的 `modelUsage` 与
  `total_cost_usd`，Fake Agent 上报固定模型用量），未上报费用的会话不计入 `costUsd`。

### Artifacts 方法

- 制品与评论持久化在 `<athenaHome>/artifacts.json`，支持四种类型：`document`（内容
  `{markdown}`）、`web`（`{html}`）、`slides`（`{slides: [{title, bullets, notes?}]}`）、
  `canvas`（`{svg}`）。
- `artifacts.create` 创建版本 1；`artifacts.update` 每次追加新版本；`artifacts.revert`
  把指定历史版本内容复制为新的当前版本（不改写历史）；`artifacts.delete` 同时删除评论。
- 评论带 `anchor`（如 `slide-2`、`overall`）与 `version`；`artifacts.comments.resolve` 标记已解决。
- `artifacts.export`（`format`: `pptx` / `docx` / `html`）把结果写到 `<athenaHome>/exports/`，
  返回文件名、路径与字节数。PPTX/DOCX 为不压缩 ZIP 封装的最小 Open XML 文档
  （幻灯片含标题与要点文本框，文档把 Markdown 标题/列表/段落转为 WordprocessingML）；
  `html` 导出与发布共用同一套独立 HTML 渲染。
- `artifacts.publish` 将指定版本渲染为静态 HTML 写入 `<athenaHome>/published/<id>.html`，
  返回 `http://<host>:<port>/p/<id>`；daemon 的 `GET /p/<id>` 无需 token 直接返回页面；
  取消发布删除该文件并清除发布标记。发布不会随 `artifacts.update` 自动更新，
  需重新发布（`Artifact.published` 仅在发布版本等于当前版本时为 true）。

### 扩展生态方法

- 数据持久化在 `<athenaHome>/extensions.json`；本地安装的插件目录复制到
  `<athenaHome>/extensions/plugins/<id>/`（`plugins.install` 读取 `plugin.json` 并校验）。
- `plugin.json`（`PluginManifest`）：`id`（小写字母/数字/-/_）、`name`、`version`、
  `description`、`instructions`、`env`（字符串键值）、可选 `main`。启用的插件把
  `instructions` 附加到每次 `sessions.prompt` 发给驱动的文本前（不污染用户可见消息），
  并把 `env` 传入所有驱动子进程的 `Process.start(environment: ...)`；
  `sessions.sideQuestion` 同样生效。当前 `main` 脚本只随插件目录保存，尚未由插件宿主执行。
- Skills：内置两个默认停用的 Skill，也支持 `skills.create/update/delete` 自定义；
  启用的 Skill 以 `## Skill: <名称>` 小节注入所有 Agent 回合。内置 Skill 不能删除。
- MCP：`mcp.*` 管理服务器配置（名称、命令、参数、环境变量、启用状态）；当前仅做配置
  管理，尚未把配置下发给真实 Agent CLI。
- Bots：`bots.*` 管理 Bot 角色（名称、职责、启用状态）；当前为注册表，尚未接入会话调度。
- Marketplace：`marketplace.list` 返回内置离线目录（两个插件、两个 Skill）；
  `marketplace.install` 安装插件（写沙箱目录并默认启用）或 Skill（默认启用）。

### 远程访问（LAN 配对 + E2EE）

- `packages/remote_host` 实现 `RemoteHost`：`remote.createPairing` 按需启动（默认绑定
  `0.0.0.0` 的随机端口）并生成一次性配对邀请：`id`、6 位 `code`、`expiresAt`（默认 5 分钟）
  与 `url`（`http://<LAN IP>:<port>/?pair=<id>#key=<64 位十六进制密钥>`，密钥只放在 URL 片段中）。
- Web 客户端内嵌在 `remote_host` 中，由 `GET /` 提供；WebSocket 入口为 `/remote`。握手：
  客户端发送 `hello {pairingId, clientNonce}`，服务端返回 `challenge {serverNonce}`；
  双方用 `HMAC-SHA256(secret, "athena-remote-v1:<clientNonce>:<serverNonce>")` 派生会话密钥。
  之后每帧为 `{seq, c, t}`：`c` 是 HMAC-CTR（`HMAC(key, "ks|<seq>|<counter>")`）异或后的
  base64 密文，`t = HMAC(key, "tag|<seq>|" || cipher)` 认证标签；两个方向各自递增 `seq`。
  客户端首帧加密 `{"type":"auth"}` 验证密钥，成功后服务端回复加密 `{"type":"ready"}`；
  配对二维码一次性使用（认证成功后从待配对表移除）。Web 客户端 JS 使用纯 JS SHA-256/HMAC，
  与 Dart 端密文互通（已在开发时交叉校验）。
- 认证后的请求为 `{type:"request", id, method, params}`，仅允许白名单方法：
  `sessions.list/open/snapshot/prompt/cancel` 与 `permissions.respond`；其余返回错误。
  宿主事件经 `publishEvent` 以 `{type:"event", event}` 加密广播。
- Web 客户端页面：展示等待授权会话（调用 `sessions.open` 读取 `ToolEntry.permission`）与
  每个权限选项按钮，点击后调用 `permissions.respond`；同时列出全部会话状态。
  页面带 PWA 资源：`GET /manifest.webmanifest`、`GET /sw.js`、`GET /icon.svg`（直连由
  `RemoteHost` 提供，经 relay 时由 `RelayServer` 提供），可添加到手机主屏幕离线打开壳页面。
- 桌面「远程」面板：显示服务状态、地址、已配对连接数，生成/取消二维码，用 `qr` 包渲染
  QR（`CustomPaint` 使用设计 token 绘制）。
- 自建 relay：`packages/remote_host/lib/src/relay_server.dart` 与 `bin/athena_relay.dart`
  提供 `RelayServer`（`GET /client` 提供同一 Web 客户端，`/relay` WebSocket 转发）：
  主机以 `?channel=<id>&role=host&token=<token>` 注册（token 校验失败返回 403），
  客户端以 `?channel=<id>&role=client` 接入；relay 只转发已加密帧，无法读取密钥。
  `RemoteHost` 传入 `relay`（`RemoteRelayConfig.fromUrl(baseUrl, token: ...)`）后，
  `remote.createPairing` 不暴露本机端口，而是为本次配对创建独立 channel，主机连出 relay，
  二维码 URL 指向 `<relay>/client?channel=<id>&pair=<pairingId>#key=<secret>`；
  Web 客户端检测到 `channel` 参数时连接 `/relay?channel=...&role=client`，否则直连 `/remote`。
  daemon CLI 增加 `--relay <http://relay-host:4570>` 与 `--relay-token <token>`；
  运行中也可通过 `remote.configure {relayUrl?, relayToken?}` 切换（空地址切回局域网直连，
  切换会关闭现有远程连接并清理待配对）；`RemoteStatus.relayUrl` 指示当前中继客户端地址；
  `athena_relay serve --host --port --token` 可独立启动中继服务器。
- SSH 隧道：`packages/remote_host/lib/src/ssh_deploy.dart` 提供 `SshTarget`、
  `buildSshTunnelArgs` 与 `startSshTunnel`，生成 `ssh -N -L <local>:127.0.0.1:<remote>`
  本地端口转发参数/进程，用于访问远端 `athena_daemon serve --host 127.0.0.1` 的 daemon。
  `SshTargetManager` 把远程主机目标持久化到 `<athenaHome>/ssh_targets.json`（名称、host、
  user、SSH 端口、本地/远端端口），管理受管 `ssh -N -L` 子进程：
  `ssh.targets.list/create/delete/test` 与 `ssh.tunnel.open/close`；`ssh.targets.test` 以
  `ssh -o BatchMode=yes -o ConnectTimeout=5 ... echo athena-ok` 探测连通性。
  `ssh.deploy` 在远端仓库路径（目标可选字段 `remoteRepoPath`，默认 `~/.athena/athena`）执行
  `cd <repo> && nohup dart run packages/daemon/bin/athena_daemon.dart serve --host 127.0.0.1
  --port <remotePort> --token <随机 token> ... &`，返回输出与 token；前提是远端已安装 Dart
  且仓库代码位于该路径（不会自动上传代码）。
  桌面「远程」面板的「SSH 远程主机」区可添加/删除目标、测试 SSH、打开/关闭隧道，
  「部署并连接」一键部署并开启隧道。
- 桌面「远程」面板包含中继设置输入框与「应用中继设置」按钮，可运行时切换直连/中继。
- 移动端以响应式 Web + PWA 形式提供（未做原生 App）；`ssh.deploy` 目前要求远端已有
  Dart 与仓库代码，不会自动上传代码或安装依赖。

### 内置工具与 MCP 服务器

- `browser.*`：daemon 持有一个 `BrowserSession`（位于 `packages/daemon/lib/src/native/
  browser.dart`），通过 HTTP 抓取 http/https 页面，提取 `<title>`、正文（去标签、最多
  4000 字）与 `<a href>` 链接（最多 100 个，相对地址按最终重定向 URL 解析）。
  `browser.click` 的 `target` 可以是链接序号（从 0 开始）、链接文本或 URL；
  `browser.back` 后退；`browser.snapshot` 读取当前页。不执行 JavaScript。
- `athena_mcp.dart`（`packages/daemon/bin/`）：以 MCP stdio（JSON-RPC 换行分隔）暴露
  `browser_navigate`、`browser_click`、`browser_back`、`browser_snapshot` 四个工具，
  支持 `initialize`、`tools/list`、`tools/call`。daemon 默认启动 AgentHost 时会在仓库内
  查找该脚本，并用 `ClaudeDriver(mcpToolScript: ...)` 为 Claude Code 生成临时
  `--mcp-config`（命令为当前 Dart 可执行文件 + `run <脚本>`），Agent 调用 MCP 工具时
  沿用既有 `can_use_tool` 审批流程。Codex / Pi / ACP 尚未自动接入该 MCP 服务器。
- `devices.list`：调用 `adb devices` 与 macOS `xcrun simctl list devices booted --json`
  列出设备；`DeviceTools.tap`（Android `adb shell input tap`）已实现但暂未暴露 RPC。
- `computer.screenshot`：macOS 调用 `screencapture -x` 保存 PNG 并返回路径；其他平台报错。
- `tools.list`：列出 browser / devices / computer / remote-desktop 四项工具及可用状态；
  Remote Desktop 暂未实现（计划随 M8 远程通道提供）。

### 问题报告、更新检查与桌面偏好

- `reports.create`（`ProblemReportCreateParams`：`title`、`details`、可选 `context` map）
  把报告写成 Markdown 保存到 `<athenaHome>/reports/<id>.md`，返回 `ProblemReportResult {id, path, createdAt}`；
  不自动上传。桌面端命令面板「报告问题…」打开对话框，提交后显示保存路径。
- `update.check`：读取更新源（`ATHENA_UPDATE_FEED` 环境变量、daemon `updateFeedPath`
  或 `<athenaHome>/update_feed.json`，或 `http(s)://` URL），解析
  `{version, notes?, url?}` 并与 `athenaVersion` 做分段数字比较，返回 `UpdateStatus`
  （`currentVersion`、`latestVersion`、`available`、`notes`、`url`、`error`）。
  桌面端命令面板「检查更新」打开更新对话框；下载与打开更新文件见下。
- `update.download`（`UpdateDownloadParams {url, fileName?}`）：仅允许 http/https URL，下载到
  `<athenaHome>/updates/<文件名>`（可由 daemon `updatesDir` 覆盖），返回路径与字节数；
  桌面更新对话框的「下载更新」调用该 RPC。
- `update.apply`（`UpdateApplyParams {path}`）：只允许打开位于 updates 目录内的已下载文件，
  按平台调用系统默认打开方式（macOS `open`、Linux `xdg-open`、Windows `cmd /c start`），
  返回是否启动成功与输出；桌面更新对话框下载后提供「打开更新文件」按钮。静默安装与
  自动重启尚未实现。
- 桌面主题偏好保存在 `<athenaHome>/desktop_prefs.json` 的 `themeMode`
  （`system` / `light` / `dark`），由 `ThemePreferenceController` 管理；命令面板
  「切换主题：…」在跟随系统 / 浅色 / 深色间循环。
- 界面语言偏好保存在同一文件的 `language`（`zh` / `en`），由
  `LocalePreferenceController` 与 `LocalePreferenceScope` 管理，`l10n(context, zh, en)`
  提供字符串选择；命令面板「语言：中文 / Language: English」切换并持久化。当前已本地化
  侧栏、命令面板主要动作、右侧面板标签/标题、更新/问题报告对话框、通知与输入框，以及文件 / Git /
  搜索 / 终端 / 旁路问答 / Routines / 工作流 / 用量 / Artifacts / 扩展 / 工具 / 远程面板的主要界面
  文案；少部分运行时操作提示与错误信息仍为中文（默认中文）。

### 插话、分叉与子会话

- 回合进行中调用 `sessions.prompt` 时消息不报 `busy`，而是作为插话立即加入线程
  （`UserEntry.steered = true`），当前回合结束后自动作为下一回合发送。
- `sessions.fork`（`SessionsForkParams`：`sessionId`、可选 `title`、`prompt`）从已有会话
  复制线程记录并启动一个绑定新驱动会话的分叉会话，`parentId` 指向原会话；
  原会话不受影响。
- `sessions.handoff`（`SessionsHandoffParams`：`sessionId`、`agentId`、可选 `prompt`）
  把会话交接给另一个 Agent：新会话使用目标 Agent 并复制线程记录，`parentId` 指向原会话；
  目标 Agent 与原会话相同会返回 `invalidParams`。
- 当前 Fork / 交接只复制线程记录并启动新的驱动会话，尚不会把原 Agent 的内部上下文
  迁移给真实 CLI（后续在驱动层补续接/摘要）。
- `sessions.create` 带 `parentId` 时，父会话线程追加一条 `SubagentEntry` 指向子会话，
  客户端可点击打开；Fork 只记录 `parentId`，不会添加子会话条目。

## 暂未移植

- `ThreadEntry` 的 Kettu 专有条目：`git`、`artifact`、`browser_origin`、各类权限/确认卡片、
  各类 Bot 条目等（约 40 种）。
- `ContentRef` 的 `PluginItemRef` 分支。
- `ToolEntry` 的 `elicitation`、`structured`、`autoReview`、`subtask`、`drawing`、`mcpTool` 等字段。
- `SessionSummary` / `SessionView` 的其余字段：`routine`、`task`、`bot`、`side`、`pr`、
  `worktree`、`swarm`、`config`、`commands`、`usage`、`queue`、`background` 等。
- `HostEvent` 的其余事件（目前仅 3 个；未知事件解码为 `UnknownHostEvent`，客户端可安全忽略）。
- `HostContract` 的其余方法（`agents.*`、`git.*`、`files.*`、`market.*`、`workflows.*` 等）。
- `agents.ts` 的 `HarnessId` 完整目录（目前 `agentId` 以字符串表示）。
- 远程加密通道（`src/shared/remote`）、插件协议、设置目录等。

## 约定

- **新增类型**：在对应文件加模型、`fromJson` / `toJson`，并在
  `packages/core/test/protocol/` 补 JSON 往返测试。
- **未知事件**：`HostEvent.fromJson` 对未移植的事件返回 `UnknownHostEvent` 并保留原始 JSON；
  新增事件时在 `switch` 中接入。
- **未知线程条目**：`ThreadEntry.fromJson` 对未支持的 `kind` 抛 `FormatException`，
  移植对应功能时一并补入。
- 联动更新 `docs/parity.md` 中的进度。

## 测试

```bash
cd packages/core && dart test
```

当前 39 个用例覆盖信封往返、错误消息提取、各类条目/补丁/快照往返、参数编解码与 `DaemonEndpoint`。
