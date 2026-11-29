# OPS HARNESS — AI 修改与配置索引

- 版本：0.1.0
- 更新时间：2026-11-29
- 适用范围：当前仓库 `ops-harness`
- 交付入口：Linux 桌面 GUI、Web 工作台、Win10 远程客户端
- 姊妹文档：[外部环境配置指南.md](外部环境配置指南.md)（Linux 主机 / LLM / OPA / Redis / OTLP / 目标环境的配置与验收，写给 AI 执行）

---

## 1. 交付物与启动方式

| 平台 | 交付物 | 启动方式 |
|---|---|---|
| Linux | `dist/ops-harness_0.1.0_amd64.deb` | 安装后执行 `harness gui`，或从应用菜单打开 |
| Linux | `dist/ops-harness-0.1.0-linux-x86_64.tar.gz` | 解压后 `./run.sh gui` |
| Win10 | `dist/OpsHarnessConsole-0.1.0-win64.zip` | 解压后双击 `OpsHarnessConsole.exe` |
| Win10 | `dist/windows/OpsHarnessConsole/install.bat` | 安装到 `%LOCALAPPDATA%\OpsHarness` 并创建快捷方式 |

Linux 全量指令表见 [Linux便携指令与配置指令表.md](Linux便携指令与配置指令表.md)：便携包/deb/Docker/Helm、47 个子命令、全部配置文件、HTTP API、备份升级与排障。

启动行为：

- Linux 首次启动（或未保存远程地址）时启动本机内嵌控制面（随机回环端口），无需额外运行 `harness serve`；保存了 `--url` 或 profile 远程地址后直接连接该地址。
- Win10 只作为远程客户端，连接 Linux 控制面。
- 不再有「进入岗位」弹窗或岗位验证；启动直接进入运维控制台。
- 远程控制面暂不可用时，不退出程序，直接打开「配置」页。
- 配置页修改连接后点击「应用并重连」即可在当前窗口生效。

---

## 2. AI 修改清单

### 2.1 本轮核心修改

| 序号 | 模块 / 能力 | 主要文件 | 修改内容 | 验证 |
|---|---|---|---|---|
| 1 | Linux 桌面 GUI | `harness/gui.py`、`harness/cli.py` | 新增 Tkinter/ttk 原生控制台，11 个页面；任务、资产、监控、日志、运行日志、配置等操作直接调用 HTTP API | Xvfb 逐页启动截图；Win10 exe 实际启动 |
| 2 | 可视化 | `harness/gui.py` | Canvas 折线图、状态分布条形图、S0–S9 阶段时间线；总览 4 张指标图、监控 SLO 多窗口、资产状态/类型分布 | 注入指标样本后实际绘制 |
| 3 | 实时日志 | `harness/gui.py` | 新增「日志」页，1.6s 尾随真实事件链；任务/关键字/级别过滤、暂停跟随、清屏、事件详情、导出 JSONL、日志产物入口 | 启动后实际出现事件行；过滤与详情可用 |
| 4 | 全局定位跳转 | `harness/gui.py` | `Ctrl K` 定位面板检索任务/资产/产物；KPI 点击跳页；任务、资产、事件、派单、告警、事件单交叉跳转 | 输入任务 ID / asset ID 实际检索并跳转 |
| 5 | 任务详情 | `harness/gui.py` | 6 个标签：概览、阶段、门禁、时间线、产物、原始 JSON；概览含阶段时间线与流程摘要；底部审批/放行/接管/交还/模式/取消 | 打开真实任务详情验证 |
| 6 | 资产详情 | `harness/gui.py` | 5 个标签：概览、子资产/关系、作业、状态历史、原始 JSON；保留影响分析、自愈计划与执行 | 打开真实资产详情验证 |
| 7 | 监控重构 | `harness/gui.py` | 4 个标签：指标与 SLO、告警、事件单、采集器；新增 SLO 可用性/燃烧率/预算、采集器健康、发件箱 | 逐页截图；空数据与有数据均验证 |
| 8 | 配置页 | `harness/gui.py` | 连接与岗位、设备参数、设备清单、本机自检、启动项 5 个标签；保存本机 profile；生成 BMC/ArgoCD/DCGM/IB 命令 | 配置页构建、保存、自检实际执行 |
| 9 | 去除岗位入口 | `harness/gui.py`、`harness/cli.py` | 删除 EntryDialog 与启动连接验证；启动直接进控制台，离线时落到配置页 | Linux 直启截图；Win10 离线启动窗口验证 |
| 10 | Win10 客户端 | `deploy/windows/console_main.py`、`deploy/windows/*.bat`、`deploy/package-windows.ps1` | PyInstaller 单文件 exe；便携 zip；`install.bat` 脚本安装；内置 Python/Tk 运行时 | 实际启动窗口标题 `OPS HARNESS · 运维控制台` |
| 11 | Linux 打包 | `deploy/package-linux.sh`、`deploy/install.sh`、`deploy/ops-harness-gui.desktop` | 便携 tar.gz、`.deb`、桌面启动器、systemd 单元；`.deb` 推荐 `python3-tk` 与中文字体 | 解包检查、`doctor`、桌面文件检查 |
| 12 | 指标接口缺陷 | `harness/server.py`、`harness/cli.py` | 空指标表时 `MAX(ts_ms)` 为 NULL 导致 `/api/metrics` 500；改为 `or 0` | `tests/test_metrics.py` 新增端点回归测试 |
| 13 | 文档与测试 | `README.md`、`tests/test_metrics.py` | 更新桌面 GUI、配置页、Win10 客户端、CLI、测试数量；测试从 176 增至 177 | `177 tests, OK (skipped=8)` |
| 14 | 运行日志 | `harness/logs.py`、`harness/server.py`、`harness/gui.py`、`tests/test_logs.py`、`examples/k8s-prod.station.json` | 工位 `logs.sources` 声明 kubectl / journal / file 日志源；新增「运行日志」页与 `/api/logs/sources`、`/api/logs`；支持 tail/since/grep、5s 自动刷新、复制、导出 | 6 个新测试；Xvfb 实际读取 fake kubectl 并截图 |
| 15 | 运行日志限制可配置 | `harness/logs.py`、`harness/server.py`、`harness/gui.py`、`tests/test_logs.py` | tail 上下限、默认条数、关键字长度、命令超时、输出/文件上限改为工位 `logs.limits`；`$HARNESS_HOME/log_limits.json` 本机覆盖优先；GUI「配置 → 日志限制」读取/保存/清除；新增 `GET/POST /api/logs/limits`（保存需 admin） | 日志测试增至 9 个；限制夹紧、覆盖优先级、HTTP 保存验证 |
| 16 | 模型 Key 填写入口 | `harness/llm.py`、`harness/core.py`、`harness/server.py`、`harness/gui.py`、`harness/rbac.py`、`tests/test_llm_config.py` | `$HARNESS_HOME/llm.json`（0600）保存模型配置；环境变量优先；GUI「配置 → 模型 / LLM」读取/保存/清除 Key；新增 `GET/POST /api/llm/config`（admin，Key 脱敏） | 5 个新测试；Xvfb 实测保存后立即生效、Key 不回显、可清除 |
| 17 | 全局默认运行模式 | `harness/autonomy.py`、`harness/modes.py`、`harness/supervisor.py`、`harness/server.py`、`harness/gui.py`、`harness/cli.py`、`tests/test_autonomy.py` | 新增 `custom`（自选）/`managed`（全托管）全局默认；全托管对新任务跳过 S3/S4/S6/S7 人工审批并绕过风险下限，门禁/读回/收敛仍执行；任务固化 `autonomy` 字段，审批记录 `policy:managed`；GUI「配置 → 运行模式」、`harness autonomy`、`GET/POST /api/autonomy`（admin） | 6 个新测试，含 R2 全托管 E2E 无审批跑通；Xvfb 实测切换与标题标识 |
| 18 | 内置 TLS | `harness/server.py`、`harness/cli.py`、`harness/gui.py`、`deploy/helm`、`tests/test_tls_ha.py` | `serve --tls-cert/--tls-key`（或 `HARNESS_TLS_CERT/KEY`）直接 HTTPS，最低 TLS 1.2；GUI `--tls-ca`/CA 文件字段；Helm `tls.enabled` + Secret 挂载，探针 HTTPS | 自签证书验证连接；Xvfb 验证 CA 字段 |
| 19 | 控制面高可用 | `harness/server.py`、`harness/leader.py`、`harness/cli.py`、`deploy/helm`、`tests/test_tls_ha.py` | `serve --ha` 使用 LeaderLease（SQLite flock / PG advisory lock）active/passive；standby 返回 503，`/healthz` 存活、`/readyz` 仅 leader 就绪；监控随 leader 启动/停止；GUI 连接不受影响 | 健康/就绪与 standby 503 测试；Helm `ha.enabled` |
| 20 | 密钥文件支持 | `harness/secrets.py`、`harness/auth.py`、`harness/llm.py`、`harness/argocd.py`、`harness/db.py`、`harness/monitor.py`、`harness/cli.py`、`tests/test_secrets.py` | 敏感环境变量支持 `*_FILE`（租户令牌、OIDC secret、DB URL、LLM Key、ArgoCD Token、BMC 密码、通知密钥）；文件优先、不可读回退 | 3 个新测试 + LLM Key 文件测试 |
| 21 | 日志归档/长期存储 | `harness/logarchive.py`、`harness/db.py`、`harness/monitor.py`、`harness/server.py`、`harness/gui.py`、`harness/gc.py`、`harness/cli.py`、`tests/test_logarchive.py` | 工位 `logs.collect` 开启后按间隔采集，写入 `log_lines`；时间戳去重+持久游标；API `/api/logs/archive`、stats、手动 collect；GUI「查归档」；`gc --log-days` 清理 | 3 个测试：去重/游标、查询/租户、清理与 HTTP；Xvfb 实测归档查询 |
| 22 | 网络/存储/数据库诊断适配器 | `harness/diagnostics.py`、`harness/supervisor.py`、`harness/agents.py`、`harness/cli.py`、`tests/test_diagnostics.py`、`examples/k8s-prod.station.json` | 工位 `diagnostics` 声明 TCP/DNS/网卡/路由/邻居/监听端口、`statvfs`、`lsblk`/`df` 存储发现、HTTP、可选 PostgreSQL `SELECT 1`；S1 额外取证并登记产物；依赖失败时诊断降级 D0；新增 `harness diagnostics` | 4 个测试：探测/失败、禁用、非法 URL、S1 降级 D0 |
| 23 | Vault KV 集成 | `harness/vault.py`、`harness/core.py`、`harness/cli.py`、`tests/test_vault.py` | 启动时读取 Vault KV v1/v2，只注入未显式配置的密钥；缓存 60s；`harness vault` 查看状态/key 名（不打印值）；Vault 不可用不阻塞启动 | 4 个测试：v2/状态脱敏、v1 回退、不覆盖显式值、Core 启动注入 |
| 24 | 持久任务队列 | `harness/taskqueue.py`、`harness/taskworker.py`、`harness/db.py`、`harness/server.py`、`harness/cli.py`、`tests/test_taskqueue.py` | API 建任务/审批后写入 `task_jobs`；worker 原子领取，租约过期自动回收；`serve` 默认启动 worker，`--ha` 仅 leader 启动；独立 `harness worker`；队列事件进审计链 | 5 个测试：领取/完成、过期回收、managed 执行、auto-approve、API 入队 |
| 25 | 通用故障推理 | `harness/faults.py`、`harness/agents.py`、`harness/supervisor.py`、`tests/test_faults.py` | 22 类故障签名（OOM/磁盘/DNS/连接/TLS/时钟/fd/崩溃/镜像/权限/数据库/限流/探针/配置/5xx/驱逐等）；联合服务日志、归档日志、诊断探测打分；每条候选带命中片段、反证、处置建议；无命中返回 `residual`；只作建议，不改变确定性 S2 动作；S2 合并归档并产生 `diagnosis.ranked` 事件 | 5 个测试：磁盘满排序、仅诊断失败、反证降分、未知残留、任务诊断集成 |
| 26 | 日志外送 | `harness/logship.py`、`harness/monitor.py`、`harness/server.py`、`harness/cli.py`、`tests/test_logship.py` | Loki `/loki/api/v1/push` 与 Elasticsearch `/_bulk`；`$HARNESS_HOME/logship.json` + `HARNESS_LOGSHIP_*`；游标去重、失败保留游标、间隔节流；Monitor 自动外送；`harness logship --status/--force`；`GET /api/logs/ship/status`、`POST /api/logs/ship/run` | 4 个测试：Loki 批次/游标、失败重试、ES bulk 格式、禁用/间隔 |
| 27 | 交换机自动发现 | `harness/snmp.py`、`harness/cli.py`、`tests/test_snmp.py` | 标准库 BER + UDP 的 SNMP v2c 只读 GET/GETNEXT；读取 sysDescr/sysName/sysUpTime/ifNumber；`--neighbors` walk LLDP（回退 CDP）得到对端名称/端口/本端 ifIndex；识别厂商；`--import` 写入 CMDB（`kind=switch`, `source=snmp`）、邻居占位资产与 `lldp` 关系并记 `cmdb.discovered`；community 不落盘 | 7 个测试：OID 往返、发现字段、CMDB 导入、walk/LLDP、CDP 回退、邻居关系、超时 |
| 28 | 跨系统变更工作流 | `harness/workflow.py`、`harness/cli.py`、`harness/server.py`、`examples/workflow-release.json`、`examples/workflow-step.json`、`tests/test_workflow.py` | 多工位依赖编排：校验/环检测/租户校验；`max_parallel`（1–4）滚动 DAG 调度（完成即启动新就绪步骤）；`priority` 就绪队列排序、`resources`/`resource_limits` 跨任务资源配额；运行/等待审批时可 `--add-step` 动态追加节点；每一步仍是完整 Supervisor 任务；状态落 `$HARNESS_HOME/workflows/<run-id>.json`（0600）；等待审批后 `--resume` 复用任务；并波次多待审批写入 `pending_tasks`；失败执行 `on_failure` 补偿；`harness workflow --file/--execute/--resume/--status/--cancel/--list/--add-step`；取消会撤销未终态任务并把队列作业置 `cancelled`；API `GET /api/workflows`、`GET /api/workflows/{id}`、`POST /api/workflows/{id}/cancel`、`POST /api/workflows/{id}/steps` | 14 个测试：环/未知依赖、两工位顺序、补偿、审批暂停与恢复、HTTP、并行、滚动 DAG（非波次屏障）、并行真实任务、max_parallel 校验、等待审批时加步骤、优先级顺序、资源配额、CLI/模块取消、HTTP 取消 |
| 29 | KMS 托管密钥 | `harness/kms.py`、`harness/secrets.py`、`harness/monitor.py`、`harness/cli.py`、`tests/test_kms.py`、`tests/test_kms_cloud.py` | Vault Transit / AWS KMS（SigV4）/ GCP Cloud KMS（服务账号 JWT+RS256）/ Azure Key Vault（client credentials）加密的 `$HARNESS_HOME/secrets.enc`（0600）；`secret_env` 在 `_FILE`/环境变量之后回退 KMS；`harness kms --status/--set/--get/--list/--delete/--rewrap/--rotate-key/--rotate-if-due`；`rotation_days` 到期由 Monitor 或 `harness maintain` 自动 rotate + rewrap；密文前缀 `aws-kms:`/`gcp-kms:`/`azure-kv:`；凭据支持 `_FILE`；状态/list 不打印值 | 12 个测试：Vault 增删查/优先级/轮换/自动轮换/maintain 轮换/status/未配置；AWS 加密取回+轮换+status、SigV4 头；GCP JWT/RS256 验签+加解密+轮换+status；Azure OAuth+加解密+轮换+status |
| 30 | 存储阵列 API | `harness/storage.py`、`harness/cli.py`、`examples/storage-arrays.json`、`tests/test_storage.py` | NetApp ONTAP / Pure FlashArray / 通用 REST 只读适配；归一化容量/已用/卷/版本/健康；`harness storage --file/--station/--import`；工位 `storage_arrays` 接入 S1 诊断；Token/密码经 `secret_env`（KMS 感知）；CMDB `kind=storage` 幂等导入 | 5 个测试：NetApp+CMDB、Pure、通用映射、HTTP 失败、S1 诊断探测 |
| 31 | 外部队列 Redis | `harness/redisq.py`、`harness/taskqueue.py`、`harness/taskworker.py`、`examples/queue.redis.json`、`tests/test_redisq.py` | 标准库 RESP 客户端；LPUSH/BRPOPLPUSH/租约 hash；入队写 DB 后投递 Redis，失败回退 DB；worker 优先 Redis、异常回退 DB；过期重新入队并重置 DB；`queue.backend` 状态 | 4 个测试：push/claim/ack/recover、配置、worker 消费、Redis 宕机回退 |
| 32 | 执行点策略拦截 | `harness/tools.py`、`harness/agents.py`、`harness/supervisor.py`、`harness/policy.py`、`stations/*.json`、`tests/test_policy_enforcement.py` | `ToolRegistry.invoke` 对真实写在进沙箱前判定：`change_for()` 用**即将执行的参数**构造 change（`svc.apply_config` 的 patch 摊平进 args，堵住 `{"patch":{"image":…}}` 绕过 `no-image-change`）；`policy_violations()` 按 policy_file mtime 缓存引擎；拒绝记 `policy.denied` 并抛 `PermissionError`；`ToolContext` 新增 `contract`；`PolicyEngine` 空规则 = deny（不再 fail-open）；演示工位补 `target_kind` | 12 个测试：超限/跨命名空间/越界路径/镜像藏 patch/空规则 deny/接口 403 |
| 33 | 审批自动化按楼层 | `harness/taskworker.py`、`harness/supervisor.py`、`harness/server.py`、`tests/test_approval_guard.py` | `auto_approve` 只在阶段解析为 AUTO 时放行，M2 的 S3/S6/S7（CONFIRM）与 R3（MANUAL）会停下来等人并发 `approval.auto_refused`；`POST /api/tasks` 带 `approve:true` 要求 approver 角色（原为 operator，提权）；`approver_kind()` 让 `queue:`/`workflow`/`agent:`/`auto:` 记为 `system`，不再伪装 human | 12 个测试：楼层拦截、managed 旁路、override 收紧、operator 403、approver 202 |
| 34 | 自愈与驱逐的数据保护 | `harness/healing.py`、`harness/adapters/kubernetes.py`、`harness/cli.py`、`tests/test_healing_plan.py`、`tests/test_drain_safety.py` | 阻断分 `hard`（checkpoint 过期，`--force` 不可覆盖）/ `soft`（节点健康，可覆盖），plan 输出 `blocked_hard`；`--delete-emptydir-data` 仅在 `allow_data_loss` 时加，新增 `harness heal --allow-data-loss`，plan 记录该标志并计入 digest | 8 个测试：stale 不可覆盖、健康可覆盖、force 进 digest、drain argv 四种组合 |
| 35 | 读回不一致补偿 | `harness/agents.py`、`harness/supervisor.py`、`tests/test_compensation.py` | `_compensate()` 按 change 里审过的 rollback 调逆操作并发 `release.compensated`；releaser 的 k8s/svc 失败分支与 `human_release` 在 `readback is not None`（写已落地）时补偿，`exit_code!=0`（未落地）不补偿；change 无 rollback 时显式记录 `attempted=false` | 3 个测试：不一致触发回滚、硬失败不回滚、无 rollback 上报 |
| 36 | 熔断与急停 | `harness/tools.py`、`harness/cli.py`、`harness/sandbox.py`、`tests/test_breaker.py` | 执行点三道闸：`require_isolation`（默认 true，缺 Landlock/userns/seccomp 拒绝写，记 `sandbox.refused`）、连续 4 次失败熔断、单任务 40 次写预算（后两者从 `tool_calls` 读，重启不重置）；回滚类工具免熔断但急停照样拦；`HALT` 文件 = 全停，`harness halt/resume` 写入事件链；`doctor` 输出 `isolated`/`missing layers` | 5 个测试：连续失败、回滚豁免、HALT 绝对生效、写预算、任务间隔离 |
| 37 | Windows 执行链 | `harness/filelock.py`、`harness/leases.py`、`harness/leader.py`、`harness/sandbox.py`、`harness/sandbox_exec.py`、`harness/util.py`、`harness/diagnostics.py`、`harness/server.py`、`harness/cli.py`、`tests/helpers.py` | 新增 `filelock`（POSIX flock / Windows msvcrt.locking）；`sandbox_exec` 去掉硬 `import resource`、nt 下用 `subprocess.call` 代替 `os.execvpe`（否则 stdout 全丢）；`_spec_env` 补 SYSTEMROOT 等 5 个变量（缺则 0xC0000409）；`run()` 先 `proc.wait()` 再删临时文件（WinError 32）；`statvfs` 回退 `disk_usage`；0444 产物先 chmod 再删；`UnixStreamServer` 条件定义；`fake_bin()` 夹具 POSIX/Windows 双实现 | 全量 314 测试在 Windows 上跑通（原先 69 个里 53 个 import 即失败）；`harness demo` S0–S9 全通；`harness selfcheck` 8/8 |
| 38 | 模型服务商预设 | `harness/llm.py`、`harness/cli.py`、`harness/gui.py`、`harness/server.py`、`tests/test_llm_providers.py` | `PROVIDERS` 表 8 项（deepseek / qwen / kimi / zhipu / siliconflow / openai / ollama / custom），`provider_list()` / `provider_by_id()` / `apply_provider()`；`LLMConfig.provider` 字段 + `HARNESS_LLM_PROVIDER` + `public()` 返回 `provider_label`；`save_config` 白名单加 `provider` 并校验；CLI `harness llm --providers/--provider/--base-url/--model/--key(- 读 stdin)/--no-enable`，无 prompt 时打印配置；GUI 配置页加服务商下拉（`provider_choices()` 纯函数，选中回填 base_url+model，仍可手改），payload 带 `provider` | 17 个测试：表结构/唯一性、预设填充、显式覆盖、custom 必填校验、未知 provider 拒绝、空 Key 不清旧 Key、环境变量覆盖、CLI 三条路径、GUI 下拉映射 |

### 2.2 此前已完成能力

| 能力 | 主要位置 | 说明 |
|---|---|---|
| Argo CD GitOps | `harness/argocd.py`、`harness/cli.py`、`tests/test_argocd.py` | status / diff / sync / rollback，默认 dry-run，应用名与 revision 校验 |
| IB / RDMA | `harness/ib.py`、`harness/cli.py`、`tests/test_ib.py` | `ibstat` / `perfquery` 解析，NIC 资产匹配/创建，端口状态与计数器指标 |
| Web 工作台 | `harness/ui/index.html`、`style.css`、`app.js` | 零依赖原生 JS；总览、任务、资产、监控、控制权、产物、行为、台账、系统；`Ctrl K` 命令面板 |
| CMDB / 自愈 / 监控 / 审计链 | `harness/cmdb.py`、`healing.py`、`monitor.py`、`events.py` | 资产关系、影响面、自愈计划、告警、事件单、哈希链与四元组 |

---

## 3. 配置索引

### 3.1 GUI 启动参数

| 参数 | 默认值 | 说明 |
|---|---|---|
| `--url URL` | 无 | 连接远程控制面；提供后不再启动内嵌服务 |
| `--embedded` | 关闭 | 强制启动本机内嵌控制面（Linux 有 Core 时可用） |
| `--profile FILE` | 用户配置目录 | 指定岗位/连接 profile JSON |
| `--station ID` | profile 中的值 | 岗位/工位 ID，仅作为界面上下文 |
| `--operator NAME` | profile 中的值或系统用户 | 操作员名称 |
| `--tenant T` | profile / `HARNESS_TENANT` / `default` | 租户 |
| `--token T` | profile / `HARNESS_TOKEN` | 租户令牌 |
| `--host HOST` | `127.0.0.1` | 内嵌服务监听地址 |
| `--port PORT` | `0`（随机） | 内嵌服务端口；0 表示自动选择 |
| `--no-monitor` | 关闭 | 内嵌模式不启动监控线程 |
| `--interval N` | `5` | 界面自动刷新秒数 |
| `--home DIR` | `~/.local/share/ops-harness` | 内嵌模式状态目录 |
| `--runtime DIR` | `/tmp/ops-harness-<uid>` | 内嵌模式运行目录 |

示例：

```bash
# Linux 本机模式，直接进入
harness gui

# 连接已有控制面
harness gui --url http://10.0.0.12:8787 --tenant default --token "$HARNESS_TOKEN"

# 指定岗位和操作员
harness gui --url http://10.0.0.12:8787 --station k8s-platform --operator alice
```

### 3.2 配置页字段

| 标签 | 字段 | 保存位置 | 说明 |
|---|---|---|---|
| 连接与岗位 | 控制面地址 | profile `url` | 远程控制面，例如 `https://10.0.0.12:8787` |
| 连接与岗位 | CA 文件 | profile `tls_ca` | 自签 HTTPS 控制面的 CA；也可用 `HARNESS_TLS_CA` |
| 连接与岗位 | 租户 | profile `tenant` | 多租户隔离；默认 `default` |
| 连接与岗位 | 令牌 | profile `token` | 认证令牌；本机 0600 文件 |
| 连接与岗位 | 岗位 / 工位 | profile `station` | 可选，界面上下文；不校验 |
| 连接与岗位 | 操作员 | profile `operator` | 显示在标题和页脚 |
| 运行模式 | 全局默认 自选 / 全托管 | 控制面 `$HARNESS_HOME/autonomy.json` | 只影响新任务；全托管跳过人工审批；保存需 admin |
| 设备参数 | BMC 地址/用户/密码/System | profile `devices.*` | 生成 `harness bmc` 命令 |
| 设备参数 | ArgoCD 地址/Token/应用 | profile `devices.*` | 生成 `harness argocd` 命令 |
| 设备参数 | DCGM 地址 | profile `devices.dcgm_url` | 生成 `harness dcgm` 命令 |
| 设备参数 | Prometheus 地址 | profile `devices.prometheus_url` | 监控/指标接入 |
| 设备参数 | IB 快照路径 | profile `devices.ib_snapshot` | 生成 `harness ib` 命令 |
| 设备参数 | K8s Context | profile `devices.k8s_context` | 工位 Kubernetes 上下文提示 |
| 模型 / LLM | 启用 / 接口地址 / API Key / 模型名 / 超时 / 重试 | 控制面 `$HARNESS_HOME/llm.json` | Key 脱敏显示；保存需 admin；环境变量 `HARNESS_LLM_*` 优先 |
| 日志限制 | 工位 + 7 个限制字段 | 控制面 `$HARNESS_HOME/log_limits.json` | 覆盖工位 `logs.limits`；保存需 admin |
| 设备清单 | JSON 文本 | 导入到控制面 CMDB | `POST /api/cmdb/import` |
| 本机自检 | 无 | 只读 | 平台、Python/Tk、图形、字体、延迟、CMDB |
| 启动项 | 启动命令 / 配置目录 | 本机桌面 | Linux `.desktop` / Win10 `.lnk` |

### 3.3 本机 profile 文件

| 平台 | 默认路径 | 覆写方式 |
|---|---|---|
| Linux | `$XDG_CONFIG_HOME/ops-harness/console.json`，默认 `~/.config/ops-harness/console.json` | `--profile` 或 `HARNESS_GUI_PROFILE` |
| Win10 | `%APPDATA%\ops-harness\console.json` | `--profile` 或 `HARNESS_GUI_PROFILE` |

结构示例：

```json
{
  "url": "http://10.0.0.12:8787",
  "tenant": "default",
  "token": "REPLACE_WITH_TOKEN",
  "station": "k8s-platform",
  "operator": "alice",
  "embedded": false,
  "devices": {
    "bmc_url": "https://bmc-01.example.com",
    "bmc_user": "root",
    "bmc_password": "",
    "bmc_system": "1",
    "argocd_server": "https://argo.example.com",
    "argocd_token": "",
    "argocd_app": "checkout",
    "dcgm_url": "http://dcgm-exporter:9400/metrics",
    "prometheus_url": "http://prometheus:9090",
    "ib_snapshot": "/var/tmp/ibstat.txt",
    "k8s_context": "prod-a"
  }
}
```

安全说明：

- Linux 写入后权限为 `0600`；Windows 依赖用户目录权限。
- 令牌和设备密码是明文 JSON；不要把 profile 放到共享目录或提交到仓库。
- 生成的命令包含密码时，不要粘贴到聊天或工单。

### 3.4 服务端环境变量

| 变量 | 默认值 | 作用 |
|---|---|---|
| `HARNESS_HOME` | `~/.local/share/ops-harness` | 状态目录（SQLite、产物、事件） |
| `HARNESS_RUNTIME` | `/tmp/ops-harness-<uid>` | 运行时目录（锁、Unix socket） |
| `HARNESS_STATIONS` | `<repo>/stations` | 工位 JSON 目录 |
| `HARNESS_DB_URL` | 空 | PostgreSQL URL；为空使用 SQLite |
| `HARNESS_TENANT_TOKENS` | 空 | JSON：`{"tenant":"token"}` 启用租户令牌 |
| `HARNESS_OIDC_SECRET` | 空 | OIDC 客户端密钥 |
| `HARNESS_OIDC_ISSUER` | 空 | OIDC issuer |
| `HARNESS_OIDC_AUDIENCE` | 空 | OIDC audience |
| `HARNESS_OIDC_JWKS` | 空 | OIDC JWKS JSON 字符串 |
| `HARNESS_OIDC_JWKS_FILE` | 空 | OIDC JWKS 文件 |
| `HARNESS_OIDC_JWKS_URL` | 空 | OIDC JWKS URL |
| `HARNESS_HTTP_LOG` | 空 | 非空时打印 HTTP 访问日志 |
| `HARNESS_TLS_CERT` | 空 | 控制面 TLS 证书（PEM）；与 KEY 同时设置才启用 HTTPS |
| `HARNESS_TLS_KEY` | 空 | 控制面 TLS 私钥（PEM） |
| `HARNESS_TLS_CA` | 空 | GUI 连接自签 HTTPS 时使用的 CA |
| `HARNESS_HA` | 空 | `1/true/yes` 时启用控制面选主（等价 `--ha`） |
| `HARNESS_VAULT_ADDR` | 空 | Vault 地址；设置后启用 KV 读取 |
| `HARNESS_VAULT_TOKEN` | 空 | Vault Token；支持 `HARNESS_VAULT_TOKEN_FILE` |
| `HARNESS_VAULT_KV_PATH` | `secret/data/ops-harness` | KV v1/v2 路径 |
| `HARNESS_VAULT_NAMESPACE` | 空 | Vault Enterprise namespace |
| `HARNESS_VAULT_INSECURE` | 空 | 实验环境跳过 TLS 校验 |
| `HARNESS_VAULT_TIMEOUT` | `3` | 读取超时（秒） |
| `HARNESS_KMS_ENABLED` | `0` | 启用 Vault Transit 密钥库（优先于 `kms.json`） |
| `HARNESS_KMS_ADDR` / `HARNESS_KMS_MOUNT` / `HARNESS_KMS_KEY` | 空 / `transit` / `ops-harness` | Transit 地址、挂载点、密钥名 |
| `HARNESS_KMS_TOKEN` / `HARNESS_KMS_TOKEN_FILE` | 空 | Vault Token（文件优先） |
| `HARNESS_KMS_REGION` / `HARNESS_KMS_ENDPOINT` | 空 | AWS/GCP 区域或自定义 endpoint |
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` / `AWS_SESSION_TOKEN` | 空 | AWS 凭证；后两者支持 `_FILE` |
| `GOOGLE_APPLICATION_CREDENTIALS` / `HARNESS_KMS_GCP_TOKEN` / `HARNESS_KMS_GCP_TOKEN_URI` | 空 | GCP 服务账号 JSON 或现成 access token/token 端点 |
| `HARNESS_KMS_VAULT_URL` / `HARNESS_KMS_KEY_VERSION` / `HARNESS_KMS_AZURE_API_VERSION` | 空 / 空 / `7.4` | Azure Key Vault 地址、固定版本、API 版本 |
| `AZURE_TENANT_ID` / `AZURE_CLIENT_ID` / `AZURE_CLIENT_SECRET` | 空 | Azure client credentials；secret 支持 `_FILE` |
| `HARNESS_KMS_AZURE_TOKEN` / `HARNESS_KMS_AZURE_AUTH_URL` / `HARNESS_KMS_AZURE_SCOPE` | 空 | 现成 token、token 端点、scope |
| `HARNESS_KMS_NAMESPACE` / `HARNESS_KMS_INSECURE` / `HARNESS_KMS_TIMEOUT` | 空 / `0` / `5` | 企业 namespace、TLS、超时 |
| `HARNESS_KMS_ROTATION_DAYS` | `0` | 自动轮换周期（天），`0` 关闭 |
| `HARNESS_QUEUE_BACKEND` | `db` | `db` / `redis` |
| `HARNESS_REDIS_URL` / `HARNESS_REDIS_PREFIX` | 空 / `ops-harness:queue` | 外部队列地址与 key 前缀 |
| `HARNESS_REDIS_TIMEOUT` / `HARNESS_REDIS_INSECURE` | `2` / `0` | 连接超时、`rediss://` 跳过校验 |
| `HARNESS_STORAGE_TOKEN` / `HARNESS_STORAGE_PASSWORD` | 空 | 存储阵列默认凭据（数组可改 `token_env` / `password_env`） |
| `HARNESS_MONITOR_CONFIG` | `<repo>/monitoring/monitor.json` | 监控配置路径 |
| `HARNESS_DCGM_URL` | 空 | DCGM exporter 地址 |
| `HARNESS_BMC_USER` | `root` | BMC 默认用户 |
| `HARNESS_BMC_PASSWORD` | 空 | BMC 密码（优先于命令行） |
| `HARNESS_ARGOCD` | `argocd` | Argo CD 二进制 |
| `HARNESS_ARGOCD_SERVER` | 空 | Argo CD 服务地址 |
| `HARNESS_ARGOCD_TOKEN` | 空 | Argo CD Token |
| `HARNESS_KUBECTL` | `kubectl` | kubectl 路径 |
| `HARNESS_JOURNALCTL` | `journalctl` | journalctl 路径（运行日志 journal 源） |
| `HARNESS_LOG_ROOTS` | 空 | 追加允许读取的日志根目录，逗号分隔 |
| `HARNESS_LLM_ENABLED` | `0` | 是否启用 LLM（优先于 `llm.json`） |
| `HARNESS_LLM_BASE_URL` | 空 | OpenAI 兼容端点 |
| `HARNESS_LLM_API_KEY` | 空 | LLM Key |
| `HARNESS_LLM_MODEL` | `deepseek-chat` | 模型名 |
| `HARNESS_LLM_TIMEOUT` | `30` | 秒 |
| `HARNESS_LLM_RETRIES` | `2` | 重试次数 |
| `HARNESS_LOGSHIP_ENABLED` | `0` | 是否外送归档日志（优先于 `logship.json`） |
| `HARNESS_LOGSHIP_PROVIDER` | `loki` | `loki` / `elasticsearch` |
| `HARNESS_LOGSHIP_URL` | 空 | 外部日志平台地址 |
| `HARNESS_LOGSHIP_TENANT` | 空 | Loki `X-Scope-OrgID` |
| `HARNESS_LOGSHIP_INDEX` | `ops-harness-logs` | Elasticsearch 索引 |
| `HARNESS_LOGSHIP_BATCH` | `200` | 单批行数 |
| `HARNESS_LOGSHIP_INTERVAL` | `30` | 外送间隔（秒） |
| `HARNESS_LOGSHIP_TIMEOUT` | `10` | HTTP 超时（秒） |
| `HARNESS_LOGSHIP_USERNAME` / `HARNESS_LOGSHIP_PASSWORD` | 空 | Basic Auth；密码支持 `_FILE` |
| `HARNESS_LOGSHIP_INSECURE` / `HARNESS_LOGSHIP_CA` | `0` / 空 | HTTPS 校验控制 |
| `HARNESS_SNMP_COMMUNITY` | `public` | `harness discover` 默认 community |
| `HARNESS_OTEL_ENABLED` | `0` | 是否启用 OTLP |
| `HARNESS_OTEL_ENDPOINT` | 空 | OTLP/HTTP 端点 |
| `HARNESS_OTEL_HEADERS` | 空 | `k=v,k2=v2` |
| `HARNESS_OTEL_SERVICE` | `ops-harness` | 服务名 |
| `HARNESS_OTEL_TIMEOUT` | `3` | 秒 |
| `HARNESS_WEBHOOK_URL` | 空 | 通用 webhook |
| `HARNESS_PAGERDUTY_ROUTING_KEY` | 空 | PagerDuty 路由键 |
| `HARNESS_PAGERDUTY_URL` | PagerDuty Events API | 覆写地址 |
| `HARNESS_FEISHU_WEBHOOK` | 空 | 飞书机器人 webhook |
| `HARNESS_FEISHU_SECRET` | 空 | 飞书签名密钥 |
| `HARNESS_GUI_URL` | 空 | Win10 无 profile 时的默认控制面 |
| `HARNESS_TENANT` | `default` | GUI / HTTP 默认租户 |
| `HARNESS_TOKEN` | 空 | GUI / CLI 默认令牌 |
| `HARNESS_GUI_PROFILE` | 空 | GUI profile 路径 |
| `HARNESS_TEST_POSTGRES` | 空 | 仅测试用 PostgreSQL URL |

模型配置优先级：内置默认 < `$HARNESS_HOME/llm.json`（GUI 保存）< `HARNESS_LLM_*` 环境变量。环境变量存在时对应字段在 GUI 状态栏标注「环境变量覆盖」。

敏感变量支持 `*_FILE`（systemd LoadCredential / Docker / K8s Secret 挂载），文件优先，不可读时回退环境变量：`HARNESS_TENANT_TOKENS_FILE`、`HARNESS_OIDC_SECRET_FILE`、`HARNESS_DB_URL_FILE`、`HARNESS_LLM_API_KEY_FILE`、`HARNESS_ARGOCD_TOKEN_FILE`、`HARNESS_BMC_PASSWORD_FILE`、`HARNESS_WEBHOOK_URL_FILE`、`HARNESS_PAGERDUTY_ROUTING_KEY_FILE`、`HARNESS_FEISHU_WEBHOOK_FILE`、`HARNESS_FEISHU_SECRET_FILE`、`HARNESS_LOGSHIP_PASSWORD_FILE`、`HARNESS_VAULT_TOKEN_FILE`。

修改 systemd 环境变量后：

```bash
sudo systemctl daemon-reload
sudo systemctl restart ops-harness ops-harness-monitor
```

### 3.5 监控配置 `monitoring/monitor.json`

| 字段 | 当前值/默认 | 说明 |
|---|---|---|
| `interval_s` | `15` | 采集间隔 |
| `retention_days` | `7` | 指标保留天数 |
| `auto_dispatch` | `true` | 是否自动派单 |
| `max_auto_tasks_per_hour` | `4` | 每小时自动任务上限 |
| `cooldown_s` | `300` | 冷却时间 |
| `stall_s` | `900` | 任务停滞阈值 |
| `host_metrics` | `true` | 主机指标采集 |
| `webhook_url` | 空 | 通用通知 |
| `pagerduty_routing_key` | 空 | PagerDuty |
| `pagerduty_url` | `https://events.pagerduty.com/v2/enqueue` | PagerDuty 地址 |
| `feishu_webhook` | 空 | 飞书通知 |
| `feishu_secret` | 空 | 飞书签名 |
| `dcgm_url` | 空 | GPU 指标 |
| `escalation` | `P0/P1 300s` 等 | 告警升级时间 |
| `targets` | 工位列表 | 监控目标 |
| `rules[]` | 见文件 | 规则：`id/name/metric/op/threshold/for_s/severity/auto_dispatch/station/preset/risk/objective/cooldown_s` |

修改后重启监控：

```bash
sudo systemctl restart ops-harness-monitor
```

### 3.6 工位配置 `stations/*.json`

| 字段 | 示例 | 说明 |
|---|---|---|
| `id` | `k8s-platform` | 工位 ID |
| `name` / `description` / `owner` | 见文件 | 展示信息 |
| `environment` | `prod-a` | 环境 |
| `risk` | `R2` | 风险等级 |
| `preset` | `M2` | 自主性预设 |
| `target_root` | `demo/target` | 目标目录 |
| `seed` | `true` | 是否复制演示目标 |
| `monitor` | `{"enabled":true,"interval_s":15}` | 监控开关 |
| `allowed_scope` | `["state.json"]` | 允许修改的文件 |
| `invariants` | 文本数组 | 契约不变量 |
| `rollback_condition` | 文本 | 回滚条件 |
| `error_budget` | `{"enabled":true,...}` | 错误预算 |
| `freeze_windows` | 数组 | 变更冻结窗口 |
| `tenant` | `default` | 租户 |
| `policy_file` | `policies/policy.json` | 策略文件；**文件缺失或规则为空 = 一律拒绝**，不会退回全放行 |
| `require_isolation` | `true` | 写操作是否要求隔离沙箱（Landlock + userns + seccomp）。默认 `true`；缺层时写操作直接拒绝并发 `sandbox.refused`。仅演示/CI 工位可设 `false` |
| `target_kind` | `kubernetes` | 目标类型；**不声明则 `station.target_kind` 相关策略规则匹配不到**，等于该工位不受这些规则约束 |
| `kubernetes` | `{"kubectl":...,"namespace":...,"context":...}` | K8s 连接 |
| `workload` | `{"resource":"deployment","name":"checkout","min_replicas":8,"max_replicas":20}` | 工作负载范围 |
| `allowed_targets` | `["deployment/shop/checkout"]` | 允许目标白名单 |
| `canary` | `{"enabled":true,...}` | 灰度门禁 |
| `log_roots` | `["/var/log/shop"]` | 允许读取的日志文件根目录（file 源必须在其内） |
| `logs.collect` | `{"enabled":true,"interval_s":60,"tail":500,"retention_days":7}` | 日志归档采集开关与保留期 |
| `logs.limits.min_tail` | `1` | 条数下限（1–10000） |
| `logs.limits.max_tail` | `2000` | 条数上限（1–100000） |
| `logs.limits.default_tail` | `200` | GUI 默认条数 |
| `logs.limits.max_grep_chars` | `200` | 关键字最大长度（0–2000） |
| `logs.limits.timeout_s` | `10` | kubectl/journalctl 超时（1–120 秒） |
| `logs.limits.max_output_mb` | `2` | 命令输出上限（0.0625–64MB） |
| `logs.limits.max_file_mb` | `2` | 文件尾部读取上限（0.0625–64MB） |
| `logs.sources[].kind` | `kubectl` / `journal` / `file` | 日志源类型；journal 仅 admin 可见 |
| `kubectl` 源字段 | `namespace` + `selector` 或 `pod`，可选 `container` | `kubectl logs --tail --timestamps --all-containers` |
| `journal` 源字段 | `unit` | `journalctl -u <unit> --no-pager -o short-iso` |
| `file` 源字段 | `path` | 只读尾部；越界 403 |
| `diagnostics.network` | `{"interfaces":true,"hosts":["db:5432"],"dns":["api"]}` | TCP/DNS/网卡/路由只读探测 |
| `diagnostics.storage.paths` | `["/var/lib/ops-harness"]` | `statvfs` 容量/inode |
| `diagnostics.database[]` | `{"name":"main","host":"db","port":5432,"dsn_env":"HARNESS_DB_URL"}` | TCP + 可选 psycopg2 `SELECT 1` |
| `diagnostics.http[]` | `{"name":"api","url":"https://.../healthz","timeout_s":2}` | HTTP 状态/延迟 |

限制生效优先级：内置默认 < 工位 `logs.limits` < `$HARNESS_HOME/log_limits.json`（GUI/API 写入）。除该覆盖文件外，station JSON 是唯一其他配置位置。

示例：

```json
{
  "log_roots": ["/var/log/shop"],
  "logs": {
    "limits": {
      "min_tail": 1,
      "max_tail": 5000,
      "default_tail": 300,
      "max_grep_chars": 200,
      "timeout_s": 15,
      "max_output_mb": 4,
      "max_file_mb": 4
    },
    "sources": [
      { "id": "checkout", "kind": "kubectl", "namespace": "shop", "selector": "app=checkout", "container": "checkout" },
      { "id": "checkout-file", "kind": "file", "path": "/var/log/shop/checkout.log" },
      { "id": "kubelet", "kind": "journal", "unit": "kubelet" }
    ]
  }
}
```

工位文件变更对新任务生效；已有任务不会重新读取。

### 3.7 systemd 与安装路径

| 项目 | 路径 / 值 |
|---|---|
| 程序目录 | `/opt/ops-harness` |
| 命令包装 | `/usr/local/bin/harness` |
| 控制面服务 | `/etc/systemd/system/ops-harness.service` |
| 监控服务 | `/etc/systemd/system/ops-harness-monitor.service` |
| 巡检 timer | `ops-harness-maintain.timer` |
| 服务用户 | `ops` |
| 状态目录 | `/var/lib/ops-harness` |
| 运行目录 | `/run/ops-harness` |
| 默认 HTTP | `127.0.0.1:8787` |
| 可选 Unix socket | `/run/ops-harness/harness.sock` |
| Win10 安装目录 | `%LOCALAPPDATA%\OpsHarness` |

### 3.8 常用命令

```bash
harness doctor
harness demo
harness serve --host 127.0.0.1 --port 8787 --no-monitor
harness monitor --once
harness gui --url http://127.0.0.1:8787 --station k8s-platform --operator alice
harness cmdb --assets
harness heal --node NODE_ID
harness argocd --app checkout --diff
harness ib --ibstat ibstat.txt
```

打包：

```bash
# Linux
bash deploy/package-linux.sh

# Win10（Windows PowerShell）
powershell -ExecutionPolicy Bypass -File deploy/package-windows.ps1
```

### 3.9 常用 API 索引

| 路径 | 用途 |
|---|---|
| `GET /healthz` | 存活探针（公开，始终 200） |
| `GET /readyz` | 就绪探针（公开，仅 leader 200） |
| `GET /api/auth` | 认证是否启用（公开） |
| `GET /api/me` | 当前身份 |
| `GET /api/site` | 工位、工具、路径 |
| `GET /api/stats` | 总览统计 |
| `GET /api/tasks` | 任务列表 |
| `GET /api/tasks/{id}` | 任务详情（阶段/门禁/结果） |
| `GET /api/events` | 事件日志 |
| `GET /api/chain` | 哈希链校验 |
| `GET /api/quartet` | 四元组完整率 |
| `GET /api/artifacts` | 产物检索 |
| `GET /api/cmdb/summary` | CMDB 汇总 |
| `GET /api/cmdb/assets` | 资产列表 |
| `POST /api/cmdb/import` | 导入资产清单 |
| `GET /api/monitor` | 告警/事件单/采集器/发件箱 |
| `GET /api/metrics` | 指标时序 |
| `GET /api/slo` | SLO 多窗口 |
| `GET /api/heal/plan` | 自愈计划 |
| `POST /api/heal/execute` | 执行/模拟自愈 |
| `GET /api/autonomy` | 全局默认运行模式（admin） |
| `POST /api/autonomy` | 设置 `custom` / `managed`（admin） |
| `GET /api/llm/config` | 模型配置（Key 脱敏，admin） |
| `POST /api/llm/config` | 保存模型配置或 `{"clear_api_key":true}`（admin） |
| `GET /api/logs/sources` | 当前租户可见的运行日志源（含各工位生效限制） |
| `GET /api/logs?source=<station>/<id>&tail=&grep=&since=` | 读取日志尾部（只读、无 shell） |
| `GET /api/logs/limits?station=<id>` | 查看工位生效限制、工位基线、本机覆盖 |
| `POST /api/logs/limits` | 保存/清除限制覆盖；admin，body `{station, limits}` 或 `{station, reset:true}` |
| `GET /api/logs/archive?source=&grep=&level=&since=&limit=` | 查询本地日志归档 |
| `GET /api/logs/archive/stats` | 归档总量/来源/时间范围 |
| `POST /api/logs/archive/collect` | 手动触发采集（admin；body `{force:true}`） |
| `GET /api/logs/ship/status` | 日志外送状态/游标/滞后条数 |
| `POST /api/logs/ship/run` | 手动外送一批（admin；body `{force:true}`） |
| `GET /api/workflows` | 工作流运行列表 |
| `GET /api/workflows/{id}` | 工作流状态/步骤/待审批任务 |
| `POST /api/workflows/{id}/cancel` | 中止工作流并取消未终态任务（approver） |
| `POST /api/workflows/{id}/steps` | 向运行/等待审批的工作流追加一步（approver） |
| `GET /metrics` | Prometheus 输出 |

### 3.10 运行模式 `$HARNESS_HOME/autonomy.json`

```json
{"mode": "managed", "updated_at": "2026-11-29T09:00:00Z"}
```

| 值 | 含义 |
|---|---|
| `custom` | 自选（默认）：按工位预设 + 风险下限，S3/S6/S7 可能等待审批 |
| `managed` | 全托管：新任务跳过人工审批，门禁/读回/收敛仍执行；`M0` 仍不写生产 |

- 切换方式：GUI「配置 → 运行模式」、`harness autonomy --mode custom|managed`、`POST /api/autonomy`。
- 只影响新任务；任务创建时固化到 `tasks.autonomy`，审批人记录为 `policy:managed`。
- 单任务覆盖：`harness run ... --autonomy custom|managed`；HTTP `POST /api/tasks` 可带 `autonomy`。
- 文件权限 0600；修改/切换需要 admin（CLI 为本地管理员）。

### 3.11 KMS `$HARNESS_HOME/kms.json` 与密钥库

| 字段 | 默认 | 说明 |
|---|---|---|
| `enabled` | `false` | 开关，`HARNESS_KMS_ENABLED` 优先 |
| `provider` | `vault-transit` | `vault-transit` / `aws-kms` / `gcp-kms` / `azure-kv` |
| `addr` / `mount` / `key` | 空 / `transit` / `ops-harness` | Vault 地址、挂载点、密钥名（AWS 用 KeyId/ARN，GCP 用资源名，Azure 用 key 名） |
| `region` / `endpoint` | 空 | AWS/GCP 区域与可选自定义 endpoint |
| `vault_url` / `key_version` / `api_version` | 空 / 空 / `7.4` | Azure Key Vault 地址、固定版本、API 版本 |
| `namespace` / `insecure` / `timeout_s` | 空 / `false` / `5` | 企业 namespace、TLS 校验、超时 |
| `rotation_days` | `0` | 自动轮换周期；到期由 Monitor 执行 rotate + rewrap |

- Vault Token：`HARNESS_KMS_TOKEN` 或 `HARNESS_KMS_TOKEN_FILE`（不写入 `kms.json`）。
- AWS 凭证：`AWS_ACCESS_KEY_ID`、`AWS_SECRET_ACCESS_KEY`、`AWS_SESSION_TOKEN`（后两者支持 `_FILE`）。
- GCP 凭证：`GOOGLE_APPLICATION_CREDENTIALS` 服务账号 JSON（标准库 RS256 签 JWT）或 `HARNESS_KMS_GCP_TOKEN`。
- Azure 凭证：`AZURE_TENANT_ID/CLIENT_ID/CLIENT_SECRET`（secret 支持 `_FILE`）或 `HARNESS_KMS_AZURE_TOKEN`。
- 密文库：`$HARNESS_HOME/secrets.enc`（0600），条目只含 `ciphertext/updated_at/rotated_at`；前缀区分 `aws-kms:`/`gcp-kms:`/`azure-kv:`。
- 读取优先级：`<NAME>_FILE` > 环境变量 > KMS > 默认值。
- 轮换：`harness kms --rewrap`；Vault 调 `keys/<key>/rotate`，AWS 调 `RotateKeyOnDemand` + `EnableKeyRotation`，GCP 创建新 CryptoKeyVersion 并设 primary，Azure 调 Key Vault `rotate`，然后 rewrap 全部条目。
- Azure `RSA-OAEP-256` 单条明文受 RSA 密钥长度限制（2048 位约 190 字节）。

### 3.12 存储阵列 `examples/storage-arrays.json` / 工位 `storage_arrays`

```json
{"arrays": [{"name": "netapp-01", "vendor": "netapp",
             "url": "https://netapp01.example.com",
             "token_env": "HARNESS_STORAGE_TOKEN",
             "environment": "prod-a", "tenant": "default"}]}
```

- `vendor`：`netapp` / `pure` / `generic`；`generic` 需要 `info_path`、`volumes_path`、`mapping`。
- Token 通过 `token_env` 指定的环境变量读取（可来自 KMS）；Basic Auth 用 `username` + `password_env`。
- 归一化后写入 CMDB `kind=storage`，属性含 `capacity_bytes/used_bytes/used_pct/volumes/endpoint/status`。
- 只发 GET，不写阵列；单个失败不影响其它阵列。

### 3.13 外部队列 `$HARNESS_HOME/queue.json`

```json
{"backend": "redis", "url": "redis://redis:6379/0",
 "prefix": "ops-harness:queue", "timeout_s": 2, "lease_s": 300}
```

- 默认 `backend=db`；`redis` 时入队写 DB 后 `LPUSH`，worker `BRPOPLPUSH` 领取并写回 DB。
- Redis 失败只记 `queue.external_error`，worker 回退 DB `claim`，任务不丢。
- 处理租约存 Redis hash，过期重新入队并重置 DB 行为 `queued`；多 worker 可并行。
- `stats.queue.backend` 返回 `db|redis`；示例见 `examples/queue.redis.json`。

---

## 4. 配置优先级

GUI：

1. 命令行参数（`--url`、`--tenant`、`--token`、`--station`、`--operator`）
2. profile JSON
3. 环境变量（`HARNESS_TENANT`、`HARNESS_TOKEN`、`HARNESS_GUI_URL`）
4. 内置默认值

其它规则：

- `--embedded` 优先级最高：强制本机内嵌控制面，忽略 `--url`。
- 配置页「应用并重连」只更新当前进程和 profile，不重启服务。
- 修改 systemd 环境变量或 `monitor.json` 需要重启对应服务。
- 修改工位 JSON 对新任务生效。
- 修改 `monitoring/monitor.json` 后重启 `ops-harness-monitor`。

---

## 5. 验证记录

- 单元测试：`274 tests, OK (skipped=8)`（未设置 PostgreSQL）。
- 运行日志：9 个测试覆盖来源过滤、kubectl tail/grep、journal admin 限制、文件根目录越界、参数校验、HTTP 端点、工位限制夹紧、覆盖保存/重置与 GUI 同款 API；Xvfb 实际读取 fake kubectl 输出并截图。
- TLS/HA/密钥：自签证书 HTTPS 连接、`/healthz` 与 `/readyz`、standby 503、`*_FILE` 优先级与回退、LLM Key 文件均已测试；GUI CA 字段在 Xvfb 下验证。
- 日志归档：去重/游标、租户查询、清理、HTTP 采集/查询均通过；Xvfb 实际打开「查归档」并读到归档行。
- 诊断适配器：TCP/DNS/存储/HTTP/数据库探测、失败归类、S1 降级与禁用配置均通过。
- Vault：KV v2/v1 读取、状态脱敏、显式环境变量优先、Core 启动注入均通过。
- 任务队列：入队/领取/完成、过期 running 回收、managed 执行、auto-approve、API 建任务入队均通过。
- 通用故障推理：磁盘满排序与建议动作、仅诊断失败、反证扣分、未知残留、S2 诊断集成均通过。
- 日志外送：Loki 请求格式/标签/游标、失败保留游标并重试、Elasticsearch `_bulk`、禁用与间隔节流均通过。
- SNMP 发现：OID 编解码、sysDescr/sysName/接口数/uptime、厂商识别、CMDB 幂等导入、GETNEXT walk、LLDP 邻居、CDP 回退、lldp 关系、超时均通过。
- 跨系统工作流：依赖环/未知依赖拒绝、两工位顺序执行、失败补偿、人工审批暂停与恢复、HTTP 列表/详情、并行（barrier 验证并发）、滚动 DAG（C 在 B 仍运行时启动）、并行真实任务、`max_parallel` 校验、等待审批时追加步骤、`priority` 就绪排序、`resource_limits` 阻塞超限步骤、CLI/模块取消、HTTP 取消与队列作业取消均通过。
- 取消令牌：同进程取消 0.3s 内终止 sleep 工具；仅写跨进程标记文件也能终止工具子进程。
- KMS：Vault 加密写入/读取/删除、`secret_env` 优先级、rewrap、key rotate、自动轮换、status 脱敏、未配置回退；AWS KMS 加密/取回、ReEncrypt、轮换、DescribeKey/status 与 SigV4 头；GCP 服务账号 JWT/RS256 验签、加解密、版本轮换、status；Azure client credentials、RSA-OAEP 加解密、rotate、status 均通过。
- 存储阵列：NetApp/Pure/通用映射、Token 头、CMDB `storage` 导入、HTTP 失败隔离、S1 诊断探测与故障推理归类均通过。
- 外部队列：Redis push/claim/ack/recover、配置解析、worker 消费、Redis 宕机回退 DB 均通过。
- Linux GUI：Xvfb 下逐页启动，总览、任务、资产、监控、日志、运行日志、产物、行为、台账、配置、系统均正常。
- 任务详情、资产详情、`Ctrl K` 定位面板、日志过滤与跳转均实际打开验证。
- Win10：PyInstaller 单文件客户端实际启动，窗口标题 `OPS HARNESS · 运维控制台`；离线时直接进入配置页。
- 安装包：Linux `.deb`/tar.gz、Win10 zip 均已重建；`.deb` 内含桌面启动器与最新 GUI。

---

## 6. 已知边界

1. **日志范围**：日志页展示控制面真实事件链和工具输出产物（evidence/log）；运行日志页支持 kubectl Pod stdout、journald unit、受控文件尾读。但**不做全量日志采集、索引与长期存储**，每次按需读取尾部；上限/超时可按工位 `logs.limits` 调整，并可在 GUI 覆盖，但仍在安全范围内（tail ≤ 100000、超时 ≤ 120s、输出/文件 ≤ 64MB）；journal 仅 admin，file 必须位于 `log_roots`。
2. **Win10 安装包**：当前是便携 zip + `install.bat` 脚本安装，不是签名的 Setup.exe；首次运行可能触发 SmartScreen。
3. **Win10 运行模式**：只连接远程 Linux 控制面，不在本机运行控制面；需要 Windows 能访问控制面端口。
4. **令牌与 Key 存储**：profile 中的控制面令牌/设备密码、控制面的 `llm.json` API Key 均为明文 JSON；Linux 权限 0600，仍需保护用户目录与 `HARNESS_HOME`。界面与 API 只返回脱敏 Key。
5. **设备参数执行**：配置页保存参数并生成命令；BMC/ArgoCD/DCGM/IB 的实际执行仍通过 Linux 控制面的 `harness` 命令完成。
6. **Python 依赖**：Linux GUI 需要 `python3-tk`；中文字体建议 `fonts-wqy-microhei` 或 `fonts-noto-cjk`。
7. **全托管的边界**：`managed` 会绕过 S3/S4/S6/S7 的人工审批与风险下限，但门禁、读回对账、收敛校验和失败回炉仍执行；它是审批自动化，不是 L5 本身。
8. **L5 进展与剩余**：已落地内置 TLS（最低 1.2）、控制面 active/passive 选主（flock/PG advisory lock、`/readyz`）、`*_FILE` 密钥挂载、Vault KV 读取、Vault Transit / AWS / GCP / Azure KMS 密钥库（加密/rewrap/rotate/自动轮换、`secret_env` 回退）、本地日志归档 + Loki/Elasticsearch 外送、`task_jobs` 持久队列 + Redis 外部队列 + 多 worker；自动轮换依赖 Monitor 进程或 `harness maintain` 定时器，Redis 不是跨队列事务源，GCP/Azure 的密钥与权限需云上预配置，Azure RSA-OAEP 有单条明文长度限制。
9. **L4 进展与剩余**：已增加网络/存储/数据库/HTTP 只读诊断适配器（含邻居/监听端口/lsblk）、22 类通用故障假设排序、SNMP v2c 交换机发现/LLDP/CDP 邻居与 CMDB 拓扑关系、NetApp/Pure/通用 REST 存储阵列发现，以及跨工位依赖编排与显式补偿工作流；存储字段映射是尽力而为；工作流使用滚动 DAG 调度（`max_parallel` 1–4），支持运行中动态加节点、`priority` 就绪排序、`resources`/`resource_limits` 跨任务资源配额与取消；取消会通过事件/标记文件终止工具子进程并在阶段边界停止，但不会回滚已完成步骤。仍不是通用 DAG 引擎：优先级不抢占运行中步骤、不支持动态删除节点，资源配额只在单个工作流内生效，不做跨工作流全局配额。
