# ops-harness
Linux 原生运维 Agent 控制面：五档控制权、八层门禁、总管/13 子 Agent、产物资产库、哈希链行为日志。纯 Python 标准库，无第三方运行时依赖。
[README.md](https://github.com/user-attachments/files/35573808/README.md)
# ops-harness

一个在 Linux 上原生运行的运维 Agent 控制面：**多模式控制权 + 总管/子 Agent 编排 + 八层门禁 + 产物资产库 + 可验证行为日志**。

只用 Python 标准库（3.11+），核心没有第三方运行时依赖；能跑在 WSL、容器和普通 systemd 主机上，能力不足时会**如实降级并在 UI 里标红**，不假装自己安全。桌面 GUI 使用 Tkinter，需要发行版的 `python3-tk`（见「桌面控制台」）。

设计文档（与本仓库同级的 `ops-agent-harness-structure.md` 等）定义了完整模型；本仓库是它的可运行实现。

## 30 秒跑起来

```bash
cd ops-harness
python3 -m harness doctor      # 实测内核能力 + 沙箱自检 + 事件链
python3 -m harness demo        # 端到端：诊断 -> 计划 -> 变更 -> 门禁 -> 审批 -> 发布 -> 复验
python3 -m harness serve       # http://127.0.0.1:8787
python3 -m harness gui         # Linux 桌面窗口（需要 python3-tk）
```

`demo` 的输出（节选）：

```text
task-01M8J...  succeeded
  工位 k8s-platform  环境 prod-a  预设 M2  风险 R2
阶段:
  S0  AUTO     done   契约已固化：4 条不变量，3 条验收
  S1  AUTO     done   4/4 路取证完成
  S2  ASSIST   done   处置建议 D2，置信度 0.88；根因：HPA 上限被下调至 8（基线 20）
  S3  CONFIRM  done   3 步，可逆性 A，回滚已定义
  S4  AUTO     done   生成最小变更：{'max_replicas': 20, 'replicas': 11}
  S5  AUTO     done   八层门禁与独立复核全部通过
  S6  CONFIRM  done   已批准：demo-approver
  S7  CONFIRM  done   发布完成，健康检查通过
  S8  AUTO     done   收敛校验 PASS
  S9  AUTO     done   归档完成，新增 4 个归并提案
门禁:
  contract / scope_and_static / unit_and_security / independent_review
  isolated_regression / preflight_dry_run / canary_observe / post_release_convergence  全部 PASS
```

## 它真的做了什么

不是模拟按钮。一次任务会：

1. **S0** 把自然语言目标固化成契约（不变量、可机器判定的验收、允许范围、回滚条件），并算摘要。
2. **S1** 四路并行取证（状态 / 指标 / 日志 / 变更），每路一个沙箱子进程，产出带哈希的证据产物。
3. **S2** 生成假设与**反证**，给出处置阶梯 D0–D4；置信度不足只能 D0，已收敛则走 NoOp，不生成变更。
4. **S3/S4** 生成 StepGraph 与最小 Patch，计算 `manifest` 摘要（覆盖目标、范围、契约、环境快照、工具版本）。
5. **S5** 跑确定性门禁：范围一致性、静态、单测/安全、隔离回归、独立复核、预检 Dry-run、灰度观察。全部写入带 HMAC 签名的 `gates` 表。
6. **S6** 按模式决定策略代批还是人工审批；审批与产物摘要、契约摘要绑定，渲染摘要不一致直接拒绝。
7. **S7** 校验控制权令牌与资源租约，在沙箱中执行写入，读回对账。
8. **S8** 做完健康检查之外的**收敛校验**（意图状态 == 实际状态），失败自动回滚。
9. **S9** 登记产物、去重、聚类、归并提案。

失败会进入回炉：全量复验、同指纹第二次即转人工、振荡检测、按类别分配的预算。`tests/test_e2e.py::test_rework_escalates` 用 5000 rps 的坏输入验证了这条路径最终落到 `human_required` 并产出接管包。

## 多模式控制权

模式作用在 **阶段 × 控制权** 上，而不是整个任务二选一。实现位于 [harness/modes.py](harness/modes.py)。

| 预设 | S0 | S1 | S2 | S3 | S4 | S5 | S6 | S7 | S8 | 适用 |
|---|---|---|---|---|---|---|---|---|---|---|
| M0 影子 | A | A | A | A | A | A | A | OFF | A | 上线前评估 |
| M1 全流程 | A | A | A | A | A | A | A | A | A | R0/R1 白名单 |
| M2 共驾 | A | A | A | C | A | A | C | C | A | 默认生产 |
| M3 人工主导 | M | A | AS | M | M | A | C | M | A | 高风险 / 新人 |
| M4 应急 | M | AS | M | M | M | OFF | M | M | A | 事故旁路 |

不变量（有测试覆盖）：

- 任何参与者可以**一键收紧**，零摩擦；
- 放宽需要 `relax grant`（理由 + TTL + 二次确认），且 S6/S7 不能被单阶段放宽；
- `policy_floor` 按风险固化：R2 的审批与发布至少 `CONFIRM`，R3/不可逆至少 `MANUAL`；
- 控制权令牌唯一持有，绑定 `change_digest` 与 `lease_id`，过期由控制面回收；
- 人执行不免除机器门禁，人工回执同样要证据。

高风险的 5000 rps 用例即便把预设调到 M1，也会被 floor 挡回 `human_required` ——这是设计，不是缺陷。

`CONFIRM` 会真正阻塞：M2 在 S3（计划）与 S6（审批）都会停下来等人；`harness demo` / `--approve` 会模拟审批人逐段签字。`M0 影子` 会完整跑契约、取证、诊断、计划、产物和门禁（全部在副本上），但 S7/S8 被抑制，状态落为 `shadowed`，**生产目标一个字节都不会改**。适合用来论证"如果放开自治会发生什么"。

**全局默认运行模式**：

- `自选`（`custom`，默认）：按工位预设与风险下限执行，S3/S6/S7 可能等待人工审批。
- `全托管`（`managed`）：新建任务由 Agents 独立完成，S3/S4/S6/S7 直接 AUTO，不等待人工审批；门禁、读回对账、收敛校验仍然执行。`M0` 影子任务仍不写生产。
- 切换只影响之后创建的任务；任务创建时会把 `custom/managed` 固化到 `tasks.autonomy`，审计里记录 `policy:managed` 代批。
- 入口：GUI「配置 → 运行模式」、`harness autonomy --mode managed`、`POST /api/autonomy`（均需 admin；CLI 为本地状态目录）。单任务可用 `harness run --autonomy custom|managed` 覆盖全局默认。

> 全托管只解决审批自动化，不替代 L5 的完整 HA、密钥托管与全量日志采集；R3/不可逆变更仍建议先用 `M0` 影子评估。

## 总管与 13 个子 Agent

`Supervisor` 只做解析、拆解、派单、聚合、升级，没有任何写工具。子 Agent 全部走同一份 `Receipt` 契约（结论 / 证据 / 落盘 / 还差什么）。

| Agent | 阶段 | 实现 |
|---|---|---|
| 契约官 | S0 | `agents.contract_officer` |
| 侦查员（4 路并行） | S1 | `agents.scout_shard` + ThreadPool |
| 诊断师 | S2 | `agents.diagnoser` |
| 规划师 | S3 | `agents.planner` |
| 工匠 | S4 | `agents.builder` |
| 门禁调度 | S5 | `agents.verifier` → `gates.GateRunner` |
| 复核官 | S5 | `agents.reviewer` |
| 发布官 | S7 | `agents.releaser` |
| 取证官 | S8 | `agents.forensics` |
| 档案官 | S9 | `agents.curator` |
| 评估官 | 离线 | `agents.evaluator` |
| 分诊官 | 入口 | `agents.triage` |
| 守夜人 | 全局 | `agents.watchdog` |

通信是**有界**的：派单 ≤3 条、回执必须带证据、未回执进台账、子 Agent 不网状对话。`harness dispatch` 的台账可以在工作台「台账」页看到；超时由守夜人标记。

想接 LLM：每个 Agent 是纯函数 `(ctx) -> Receipt`。当前**诊断师**已经接入真实 LLM（OpenAI 兼容接口），但它只产出解释与反证，最终 `recommended_action` 仍由确定性规则决定；任何 LLM 异常都会回退到规则并记录 `llm.fallback`。

**模型 Key 填写入口**：

1. **桌面 GUI**：`配置 → 模型 / LLM`，先选「服务商」（DeepSeek / 通义千问 / Kimi / 智谱 / 硅基流动 / OpenAI / Ollama / 自定义），选中后自动填接口地址与默认模型，仍可手改；再填 API Key 并点「保存到控制面」。配置写入 Linux 控制面的 `$HARNESS_HOME/llm.json`（权限 0600，保存需 admin），立即生效；界面只显示脱敏 Key，Win10 客户端同样写入其连接的控制面。
2. **命令行**：`harness llm --providers` 看预设表，`harness llm --provider qwen --key -` 应用（Key 从 stdin 读，不进 shell 历史）；`--base-url` / `--model` 可覆盖预设，`custom` 用于表里没有的厂商。
3. **服务端环境变量**：`HARNESS_LLM_*` 优先级高于配置文件，适合 systemd/容器在部署层锁定密钥。

```bash
export HARNESS_LLM_ENABLED=1
export HARNESS_LLM_BASE_URL=https://api.deepseek.com/v1
export HARNESS_LLM_API_KEY=sk-...
export HARNESS_LLM_MODEL=deepseek-chat
python3 -m harness demo
```

预设只是方便，不是白名单：任何 OpenAI 兼容端点都能用 `--provider custom --base-url ... --model ...` 接进来，
新增厂商不需要改代码。模型名随厂商更新变化较快，跑不通时先改 `--model`。

对应 API：`GET /api/llm/config` 查看（Key 脱敏），`POST /api/llm/config` 保存或 `{"clear_api_key": true}` 清除 Key（admin）。

也可以只验证客户端：

```bash
python3 -m harness llm "分析 checkout 错误率"
harness otel --limit 500               # 手动 flush 事件到 OTLP/HTTP
```

## 门禁自检（mutation testing）

设计里的红线是"验证器自身必须能被证明会失败"。现在它是一条命令：

```bash
python3 -m harness selfcheck
```

注入 8 个已知坏/好变更，逐个跑对应门禁：

```text
PASS G1  scope_violation     expect=FAIL actual=FAIL   Diff 越界必须拒绝
PASS G2  secret_in_patch     expect=FAIL actual=FAIL   变更里出现密钥必须拒绝
PASS G4  no_rollback         expect=FAIL actual=FAIL   没有回滚方案必须拒绝
PASS G4  irreversible        expect=FAIL actual=FAIL   不可逆变更必须走人工路径
PASS G6  canary_bad          expect=FAIL actual=FAIL   灰度指标恶化必须拦截
PASS G1  good_static         expect=PASS actual=PASS   正常变更应通过
PASS G2  good_unit           expect=PASS actual=PASS
PASS G3  good_regression     expect=PASS actual=PASS
```

任何一条"该失败却通过"都会让命令以非零退出，应该立刻暂停自动发布。

跨任务失败指纹聚合也已落地：同一指纹在 7 天内出现在 3 个以上任务时，门禁标记 `systemic`，回炉控制器直接转人工并停止该链路的自动发布。

## 产物库与行为日志

- **内容寻址**：`sha256` 路径，`O_TMPFILE` + `linkat` 原子落盘，文件 `0444`，同摘要只存一份。
- **三层分类**：受控 `kind` 枚举、业务标签、哈希向量语义聚类；聚类只产出提案，归并只建视图，**永不物理合并**。
- **检索**：FTS5（SQLite 自带）+ 向量余弦 + 结构化过滤，结果必须能一键打开原件。
- **行为日志**：追加式 JSONL + SQLite，事件带 `prev_hash` 组成哈希链；`harness chain` 可机器验证是否被篡改。
- **四元组**：写操作必须 `intent → invoke → result → readback` 齐全；只读操作不进四元组，避免把正常读查询算成缺口。

## Linux 原生能力

`python3 -m harness doctor` 会实测并打印；UI「系统」页同步展示。

| 能力 | 用法 | 缺失时 |
|---|---|---|
| user + network namespace | 每个工具子进程 `unshare -Urn`，只读工具无网络 | 退化为普通子进程并标红 |
| Landlock LSM | 文件系统读写白名单（内核 ≥5.13） | 只有 rlimit + no_new_privs，能力页标记 `landlock:off` |
| seccomp BPF | 拒绝 mount/ptrace/bpf/kexec/模块加载/IO_uring 等提权面 | 退化为 Landlock + rlimit，能力页标记 `seccomp:off` |
| `pidfd` | 无竞态地监管子进程、超时可整组 kill | 退化为 `poll()` |
| cgroup v2 | 可写委派层级下限制 memory/pids/cpu，并用 `cgroup.kill` 清树 | 只有 `setrlimit` |
| `flock(2)` | 资源级租约，进程退出自动释放 | — |
| `O_TMPFILE` / `renameat2` | 产物与状态文件的原子写 | 退化 temp + rename |
| SQLite WAL + FTS5 | 状态库与全文检索 | 检索退化为结构化过滤 |
| systemd | 服务单元、定时维护、journald 日志 | 前台运行 |

本机实测（WSL2，内核 5.10）：

```text
kernel Linux 5.10.16.3-microsoft-standard-WSL2
userns on · netns on · seccomp on · pidfd on · fts5 on · renameat2 on · landlock off · cgroup ro
```

Landlock 需要内核 ≥ 5.13；cgroup 需要可写委派；seccomp filter 在较老内核上也可用。缺失项都会在 `doctor` 和 UI 里显式列出，不会静默假装启用。

## 实时监控与可观测

`harness monitor` 每 15 秒采集三类数据，写入 SQLite 并保留 7 天：

| 采集面 | 内容 | 来源 |
|---|---|---|
| 目标服务 | 错误率、P99、副本、容量、可用性、SLO | 沙箱内 `svc.inspect` |
| Kubernetes | 期望副本、Ready 副本、ready_ratio、可用性 | 沙箱内 `kubectl get` |
| 主机 | load1/5/15、内存、CPU、磁盘、进程数 | `/proc`、`statvfs` |
| Harness 自身 | 活跃任务、事件速率、哈希链、四元组、告警数、事件单数、自动任务/小时 | SQLite / 事件链 |

- `/metrics` 输出 Prometheus 文本格式，可直接接 Prometheus / VictoriaMetrics。
- `/metrics` 之外，事件可以导出为 **OTLP/HTTP** span：`HARNESS_OTEL_ENABLED=1`、`HARNESS_OTEL_ENDPOINT=http://collector:4318`。监控每轮自动 flush，游标存 `otel.last_seq`；导出失败只记录 `otel_error`，不会阻塞监控。
- 工作台「监控」页有 4 条实时曲线（错误率、P99、副本、主机负载）、告警表、事件单、采集器健康、规则表与 SLO 燃烧率。
- `harness slo --window 3600 --target 0.995` 计算可用性、P95、剩余错误预算与**多窗口燃烧率**（5m/1h/6h）；svc 工位用错误率采样，k8s 工位用 `k8s.ready_ratio` 的达标采样比例。燃烧率 = 坏样本比例 / (1 - SLO)，>1 表示预算消耗快于承诺。
- monitor 每轮把每个工位的 `slo.availability / slo.burn_rate / slo.error_budget_remaining` 写入指标库，`/metrics` 与 `/api/slo` 都可查；`monitoring/monitor.json` 内置 `slo.burn_rate > 2` 告警规则。
- 采集失败会记录 `harness.collector_ok=0` 与错误文本；**数据年龄和缺口在 UI 上显式可见，不会显示成绿色**。

## 自动派单排查

规则就是一段声明：

```json
{
  "id": "checkout-error-prod",
  "metric": "svc.error_rate",
  "op": ">",
  "threshold": 0.005,
  "for_s": 10,
  "severity": "P2",
  "auto_dispatch": true,
  "station": "k8s-platform",
  "preset": "M2",
  "risk": "R2",
  "objective": "自动排查：{service} 错误率达到 {value}"
}
```

- 状态机：`PENDING`（持续中）→ `FIRING` → `RESOLVED`；去重键为 `rule + station`。
- `FIRING` 自动创建**事件单 + 任务**，交给同一个 Supervisor 走契约、取证、诊断、门禁、审批、发布、收敛。
- 限额：每小时最多 4 个自动任务、每工位 1 个并发、规则冷却期内不重复派单；超限会生成 `suppressed` 事件单，**不静默丢弃**。
- 风险决定自治程度：`checkout-staging` 用 R1/M1 全自动修复；`k8s-platform` 用 R2/M2，任务会停在 S3 计划与 S6 审批等人；R3 只创建事件单，不自动执行。
- 工位不存在或创建失败 → `unowned` 事件单 + 发件箱通知。
- 通知写入 `outbox` 表，并异步投递到已配置的通道：通用 webhook、PagerDuty Events v2、飞书机器人；失败保留错误，不阻塞采集。
- 通道通过 `monitoring/monitor.json` 或环境变量配置：`HARNESS_WEBHOOK_URL`、`HARNESS_PAGERDUTY_ROUTING_KEY`、`HARNESS_PAGERDUTY_URL`、`HARNESS_FEISHU_WEBHOOK`、`HARNESS_FEISHU_SECRET`。
- PagerDuty 使用 `incident/alert/task` 作为 `dedup_key`，`incident.resolved` 发 `resolve`；严重度映射 P0→critical、P1→error、P2→warning、P3/P4→info。飞书支持可选 HMAC-SHA256 签名。
- 值班升级：事件单按严重度老化（P0/P1 5 分钟、P2 15 分钟、P3 30 分钟、P4 60 分钟，可在 `escalation` 覆盖）后触发一次 `incident.escalated`，级别自动上调（P4→P3→P2→P1），写事件、发件箱与 webhook；升级记录在 `meta_json`，不重复轰炸。
- 单写者：SQLite 用 `flock`，PostgreSQL 用 session advisory lock；Web 内嵌 monitor、独立 monitor、controller 多副本都只有一个在采集/派单/对账，失去连接后自动尝试重新选主。

演示：先执行一次 `harness monitor --once`，再 `harness alerts` / `harness incidents` / `harness ls`，能看到「预发自动修复成功、生产等待审批」两条链路。`monitor` 持续运行时会自动把已恢复的告警与事件单关闭。

## Kubernetes 适配器

[k8s 适配器](harness/adapters/kubernetes.py) 已经可用，全部是 **argv 调用、无 shell**：

| 工具 | 能力 | 风险 |
|---|---|---|
| `k8s.get` | 读取 Deployment/StatefulSet/DaemonSet JSON | R0 |
| `k8s.describe` | describe 工作负载 | R0 |
| `k8s.rollout_status` | 等待 rollout 完成 | R0 |
| `k8s.scale` | 扩缩容，支持 `--dry-run=server` | R2 |
| `k8s.rollout_restart` | 滚动重启 | R2 |
| `k8s.rollout_undo` | 回滚上一版本 | R2 |

约束：

- 只允许 `deployment / statefulset / daemonset`，名称与命名空间走正则校验，拼接式注入直接拒绝。
- 写工具需要 `allow_write`（由门禁/令牌放行）；`dry_run` 只做服务端 dry-run，不需要写权限。
- 写后自动 `get` 读回 `replicas / image / readyReplicas` 做对账，不一致即失败。
- 所有调用都在沙箱里执行，`network=True`（kubectl 必须访问 API Server），并受超时与输出上限约束。

示例工位见 [examples/k8s-prod.station.json](examples/k8s-prod.station.json)。测试用假 kubectl 脚本覆盖了读、dry-run、写授权、读回对账与注入拒绝。

**自动处置链路已打通（scale）**：工位声明

```json
{
  "target_kind": "kubernetes",
  "kubernetes": { "kubectl": "/usr/bin/kubectl", "namespace": "shop", "context": "prod-a" },
  "workload": { "resource": "deployment", "name": "checkout", "min_replicas": 8, "max_replicas": 20 },
  "allowed_targets": ["deployment/shop/checkout"]
}
```

之后：Scout 用 `k8s.get` 取证 → Diagnoser 判定副本不足 → Planner/Builder 生成 `k8s.scale` → 门禁执行 server dry-run、命名空间/镜像/范围校验、rollout 稳定性检查 → Releaser 真实扩缩容并读回 → G7 校验 `replicas` 与 `readyReplicas`。端到端测试用假 kubectl 验证了从 4 副本扩到 8 的完整链路。

目标里包含"重启 / restart / rollout"且工作负载健康时，Diagnoser 走 D3，Planner/Builder 生成 `k8s.rollout_restart`，回滚为 `k8s.rollout_undo`；门禁同样执行 server dry-run 与收敛校验。

**灰度门禁（canary workload）**：工位声明

```json
{
  "canary": {
    "enabled": true,
    "deployment": "checkout-canary",
    "replicas": 1,
    "observation_s": 10
  },
  "allowed_targets": ["deployment/shop/checkout", "deployment/shop/checkout-canary"]
}
```

G6 会把独立 canary Deployment 拉到指定副本，在该观测窗内等待 `readyReplicas >= replicas`，然后**无论成功失败都缩回 0**；canary 目标必须在 `allowed_targets` 内，清理失败判定为 G6 FAIL。未配置 canary 时退回"变更前 rollout 稳定性检查"。

**流量级灰度（NGINX Ingress + Prometheus）**：在 canary 配置之外增加

```json
"traffic_canary": {
  "enabled": true,
  "ingress": "checkout",
  "canary_ingress": "checkout-canary",
  "steps": [10, 50],
  "observation_s": 10,
  "prometheus_url": "http://prometheus:9090",
  "query": "sum(rate(http_requests_total{service=\"checkout\",code=~\"5..\"}[1m])) / sum(rate(http_requests_total{service=\"checkout\"}[1m]))",
  "max_error_rate": 0.01
}
```

G6 按优先级执行：流量灰度 → 工作负载 canary → 变更前 rollout 检查。

Istio 用法（`provider` 默认 nginx）：

```json
"traffic_canary": {
  "enabled": true,
  "provider": "istio",
  "virtualservice": "checkout",
  "main_host": "checkout",
  "canary_host": "checkout-canary",
  "steps": [10, 50],
  "observation_s": 10,
  "prometheus_url": "http://prometheus:9090",
  "query": "...",
  "max_error_rate": 0.01
}
```

Istio 模式会读取 VirtualService，按 host 找到主/灰度两条 route，写入权重，并在 finally 恢复原始权重。

流量灰度的实际动作：

1. 把 canary Deployment 拉到 `canary.replicas` 并等待 Ready；
2. 按 `steps` 依次写 NGINX canary 注解权重（10% → 50%）；
3. 每一步等待 `observation_s`，用 Prometheus 查询错误率，超过 `max_error_rate` 立即失败；
4. finally 无论成败都把权重写回 0、canary 副本缩回 0；
5. 未配置 Prometheus / 查询失败按失败关闭处理。

**Argo Rollouts**：工位声明

```json
"release": { "strategy": "argo", "rollout": "checkout", "timeout_s": 120 }
```

之后重启类任务：

- 变更仍然生成 `k8s.rollout_restart`（门禁对其做 server dry-run）；
- 真正发布时改用 `kubectl argo rollouts restart`，由 Argo 控制渐进式推进与分析；
- G6 用 `kubectl argo rollouts status` 做发布前稳定性检查；
- G7 用 `argo status` + `readyReplicas` 做收敛；
- rollout 不健康时执行 `argo rollouts abort`。

**错误预算（G5）**：K8s 工位开启 `error_budget` 后，G5 在冻结窗口与租约之前先看错误率：

```json
"error_budget": {
  "enabled": true, "max_error_rate": 0.01, "window_s": 300,
  "prometheus_url": "http://prometheus.monitoring.svc:9090",
  "query": "sum(rate(http_requests_total{code=~\"5..\"}[5m])) / clamp_min(sum(rate(http_requests_total[5m])), 0.001)",
  "timeout_s": 5
}
```

取值优先级：`error_budget` 自带 Prometheus → `canary.traffic` 的 Prometheus 配置 → 本地 `metric_samples` 里 `window_s` 内最新的 `svc.error_rate`。启用后拿不到数据或查询失败即 **BLOCKED（失败关闭）**，不会因为监控坏了就放行。

**当前边界**：自动规划覆盖 `scale` 与 `rollout_restart`；`rollout_undo` 仍是可调用工具但未自动规划（避免"回滚再回滚"）。流量灰度支持 NGINX Ingress 注解与 Istio VirtualService 权重；Argo 仅接入 restart/status/abort，镜像晋级与 AnalysisRun 参数尚未由 Harness 驱动（交给 Argo 自身）。Istio 模式只处理第一个匹配的 HTTP route。K8s 指标已进入监控与 SLO；G5 错误预算优先 Prometheus，其次本地 `svc.error_rate` 时序。

## 运行日志（kubectl / journald / 文件）

工位可以声明只读日志源，桌面 GUI 的「运行日志」页和 HTTP API 直接按源读取：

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

- `kubectl`：`kubectl logs --tail=N --timestamps=true --all-containers=true`，支持 `pod` 或 `selector`；命名空间/容器名走正则校验。
- `journal`：`journalctl -u <unit> --no-pager -o short-iso`；**仅 admin 角色可见**，viewer 连来源列表都不返回。
- `file`：只读尾部，路径必须位于 `log_roots` 或 `HARNESS_LOG_ROOTS` 内，越界返回 403。
- 参数：`tail`、`grep`、`since`（`10m` / `2h` / `2026-11-29 10:00` 等）。
- 实际命令一律 argv 调用、无 shell；`HARNESS_JOURNALCTL` 可覆写 journalctl 路径。

**限制可配置**：`logs.limits` 按工位工作体量调整，字段如下（超出安全范围会被夹紧）：

| 字段 | 默认 | 范围 | 说明 |
|---|---|---|---|
| `min_tail` | `1` | 1–10000 | 条数下限 |
| `max_tail` | `2000` | 1–100000 | 条数上限 |
| `default_tail` | `200` | ≥ `min_tail` | GUI 默认条数 |
| `max_grep_chars` | `200` | 0–2000 | 关键字最大长度 |
| `timeout_s` | `10` | 1–120 | kubectl/journalctl 超时 |
| `max_output_mb` | `2` | 0.0625–64 | 命令输出上限 |
| `max_file_mb` | `2` | 0.0625–64 | 文件尾部读取上限 |

生效优先级：默认值 < 工位 `logs.limits` < `$HARNESS_HOME/log_limits.json` 本机覆盖。桌面 GUI「配置 → 日志限制」可直接修改并保存（需要 admin 角色；控制面需可写 `HARNESS_HOME`），「清除覆盖」恢复工位配置。`GET /api/logs/limits?station=<id>` 查看生效值，`POST /api/logs/limits` 保存或重置。

API：

```text
GET /api/logs/sources                     # 当前租户可见的日志源
GET /api/logs?source=<station>/<id>&tail=200&grep=ERROR&since=10m
```

返回包含 `command`（实际执行命令）、`lines[].text/level`、`total/matched/truncated/took_ms`。

**日志归档**：工位开启 `logs.collect` 后，Monitor 按间隔采集各源尾部并写入 `log_lines`：

```json
"logs": {
  "collect": {"enabled": true, "interval_s": 60, "tail": 500, "retention_days": 7},
  "sources": [ ... ]
}
```

- 有时间戳的日志按 `source + timestamp + text` 去重并持久化游标；无时间戳按 `source + text` 去重。
- 桌面 GUI「运行日志 → 查归档」；API：`GET /api/logs/archive`、`GET /api/logs/archive/stats`、`POST /api/logs/archive/collect`（admin）。
- 保留期：`harness gc --log-days 7`；默认 7 天，`--apply` 才删除。

**日志外送**：`$HARNESS_HOME/logship.json`（或 `HARNESS_LOGSHIP_*`）开启后，Monitor 每轮把新归档行推送到外部长期存储：

```json
{"enabled": true, "provider": "loki", "url": "http://loki:3100",
 "tenant": "ops", "batch": 200, "interval_s": 30}
```

- `provider` 支持 `loki`（`/loki/api/v1/push`）与 `elasticsearch`（`/_bulk`，默认索引 `ops-harness-logs`）。
- 游标 `meta.logship.last_id` 保证已成功的行不重发；失败保留游标并记录 `last_error`，下一轮从原位置重试，不阻塞监控。
- `harness logship --status|--force`；API：`GET /api/logs/ship/status`、`POST /api/logs/ship/run`（admin）。
- 本地归档仍是中间缓冲；外送负责长期留存与检索，删除仍由 `harness gc --log-days` 控制。

## 诊断适配器（网络 / 存储 / 数据库 / HTTP）

工位可声明只读诊断目标，S1 取证会额外生成一份诊断快照：

```json
"diagnostics": {
  "enabled": true,
  "network": {"interfaces": true, "neighbors": true, "listeners": true, "hosts": ["checkout.shop.svc:80"], "dns": ["checkout.shop.svc"]},
  "storage": {"paths": ["/var/lib/ops-harness", "/var/log/shop"], "discover": true},
  "database": [{"name": "main", "host": "postgres.monitoring.svc", "port": 5432, "dsn_env": "HARNESS_DB_URL"}],
  "http": [{"name": "checkout-health", "url": "http://checkout.shop.svc/healthz", "timeout_s": 2}]
}
```

- 全部只读：`ip`（地址/路由/邻居/监听端口）、TCP connect、DNS、`statvfs`、`lsblk`/`df`（可选存储发现）、HTTP GET、可选 `psycopg2 SELECT 1`；无 shell，只探测显式配置的目标。
- CLI：`harness diagnostics --station k8s-prod`。
- 诊断失败时 S2 会把 D2–D4 降为 D0（先定位外围依赖），并把失败项写入诊断结论；'外围依赖探测通过' 会作为反证记录。

**通用故障推理**：[harness/faults.py](harness/faults.py) 在 S2 对服务日志、归档日志和诊断结果做签名匹配，输出按置信度排序的根因候选：

- 覆盖 OOM、磁盘满/只读/I/O 错误、DNS、连接拒绝/超时、网络不可达、TLS 证书、时钟偏移、fd 耗尽、崩溃循环、镜像拉取、权限、数据库连接池/死锁、限流、CPU 限流、探针失败、配置错误、上游 5xx、节点驱逐等 22 类。
- 每个候选都带命中的日志片段、反证（例如外围探测全部通过）、处置建议和建议动作；没有命中时返回 `residual=true`，提示人工分诊。
- 只做建议，不改变确定性 S2 的最终 `recommended_action`；结果在 `harness show <task-id> --json` 的 `result.diagnosis.generic`，并产生 `diagnosis.ranked` 事件。
- 日志优先使用 `logs.sources` 的实时采集；开启 `logs.collect` 后还会合并本地归档，覆盖更长时间窗。

## 设备发现（SNMP v2c）

`harness discover` 用标准库实现的只读 SNMP v2c 读取交换机身份信息，并可写入 CMDB：

```bash
harness discover --snmp 10.0.0.2
harness discover --snmp 10.0.0.2 --neighbors --environment prod-a --import
```

- 读取 `sysDescr`、`sysName`、`sysUpTime`、`ifNumber`，识别 Cisco/Huawei/H3C/Juniper/Arista 等厂商。
- `--neighbors` 用 GETNEXT 走 LLDP 远端表（`lldpRemSysName/PortId/PortDesc`），没有 LLDP 时回退 CDP；输出对端名称、远端端口、本端 ifIndex/ifName。
- community 默认取 `HARNESS_SNMP_COMMUNITY`（缺省 `public`），不会写入资产或日志。
- `--import` 以 `kind=switch`、`source=snmp` 写入 CMDB；邻居不存在时建 `unknown` 占位资产，并写 `lldp` 关系（本端/远端端口在关系属性里），记录 `cmdb.discovered` 事件；重复发现幂等更新。
- 只做只读 GET/GETNEXT，不做 SNMP set。

## 存储阵列（NetApp / Pure / 通用 REST）

`harness storage` 直接读取存储阵列专用 REST API，把容量、卷和健康状态写入 CMDB：

```bash
harness storage --file examples/storage-arrays.json
harness storage --file examples/storage-arrays.json --import
harness storage --station k8s-prod --import
```

- `netapp`：ONTAP REST `/api/cluster`、`/api/storage/aggregates`、`/api/storage/volumes`。
- `pure`：FlashArray REST `/api/<version>/array`、`/api/<version>/volume`。
- `generic`：显式 `info_path` / `volumes_path` + 点号路径 `mapping`，适配其他 REST 存储。
- 归一化为 `kind=storage` 资产：容量/已用/使用率、卷列表、版本/型号、健康状态、endpoint；凭据只通过 `secret_env`（KMS 感知）读取，不写入资产或日志。
- 只做 GET；`--import` 幂等更新并记录 `cmdb.discovered`。配置示例：[examples/storage-arrays.json](examples/storage-arrays.json)；也可在工位写 `storage_arrays`。
- 工位声明 `storage_arrays` 后，S1 诊断会把这些阵列作为只读证据探测；失败项进入 S2 降级与通用故障推理的 `storage` 类别。

## KMS 托管密钥（Vault Transit / AWS KMS / GCP KMS / Azure Key Vault）

`$HARNESS_HOME/secrets.enc` 保存的是外部 KMS 密文，明文只在内存中按需解密。支持 Vault Transit、AWS KMS（SigV4）、GCP Cloud KMS（服务账号 JWT/RS256）与 Azure Key Vault（client credentials）：

```bash
harness kms --status
harness kms --set HARNESS_LLM_API_KEY        # 从 stdin 读值，避免 shell 历史
harness kms --list
harness kms --rewrap                          # 用最新 key 版本重加密
harness kms --rotate-key                      # 轮换 Transit key 后全部 rewrap
harness kms --rotate-if-due                   # 按 rotation_days 到期才轮换
```

- `$HARNESS_HOME/kms.json`（或 `HARNESS_KMS_*`）配置 `provider`：
  - `vault-transit`：`addr/mount/key/token`；token 支持 `HARNESS_KMS_TOKEN_FILE`。
  - `aws-kms`：`region/key/endpoint`；凭证 `AWS_ACCESS_KEY_ID/AWS_SECRET_ACCESS_KEY/AWS_SESSION_TOKEN`（后两者支持 `_FILE`），密文前缀 `aws-kms:`。
  - `gcp-kms`：`key` 为完整资源名 `projects/.../cryptoKeys/...`；用 `GOOGLE_APPLICATION_CREDENTIALS` 服务账号 JSON（纯标准库 RS256 签 JWT 换 OAuth token），或直接给 `HARNESS_KMS_GCP_TOKEN`；密文前缀 `gcp-kms:`。
  - `azure-kv`：`vault_url` + `key`（可选 `key_version`）；凭证 `AZURE_TENANT_ID/AZURE_CLIENT_ID/AZURE_CLIENT_SECRET`（secret 支持 `_FILE`），或直接给 `HARNESS_KMS_AZURE_TOKEN`；密文前缀 `azure-kv:`。
- AWS 需要 `Encrypt/Decrypt/ReEncrypt/DescribeKey/RotateKeyOnDemand/EnableKeyRotation`；GCP 需要 `cloudkms.cryptoKeyVersions.create/useToEncrypt/useToDecrypt` 与 `cryptoKeys.get/update`；Azure 需要 Key Vault Crypto 的 encrypt/decrypt/get/rotate 权限。
- Azure Key Vault 使用 `RSA-OAEP-256`，单条明文受 RSA 密钥长度限制（2048 位约 190 字节）；超长密钥请用 Vault/AWS/GCP 或做应用侧拆分。
- `secret_env` 优先级：`<NAME>_FILE` > 环境变量 > KMS 密文库 > 默认值。现有 LLM/BMC/通知/数据库等组件无需改代码即可读取 KMS 托管值。
- 密文库 0600；`--status/--list` 不打印值；`--get` 是显式的本地调试入口。
- 轮换：`--rewrap` 只更新密文；`--rotate-key` 对 Vault 调用 `keys/<key>/rotate`，对 AWS 调用 `RotateKeyOnDemand` 并启用自动轮换，对 GCP 创建新 CryptoKeyVersion 并设为 primary，对 Azure 调用 Key Vault `rotate`，然后重加密所有条目。
- 自动轮换：`kms.json` 设 `"rotation_days": N` 后，Monitor 每轮或 `harness maintain`（systemd timer）调用 `maybe_rotate`，到期自动 rotate + rewrap 并发出 `kms.rotated` 事件；首次只记录基线，不会立即轮换。也可手动 `harness kms --rotate-if-due`。
- Vault 不可用时 `secret_env` 回退到默认值/环境变量，不会阻塞启动；`--status` 显示 `reachable=false` 与错误。

## 外部队列（Redis）

默认是 SQLite/PostgreSQL 的 `task_jobs` 队列；设置 Redis 后，任务同时投递到外部队列，worker 可跨主机消费：

```json
// $HARNESS_HOME/queue.json
{"backend": "redis", "url": "redis://redis:6379/0",
 "prefix": "ops-harness:queue", "timeout_s": 2}
```

- 环境变量：`HARNESS_QUEUE_BACKEND=redis`、`HARNESS_REDIS_URL`、`HARNESS_REDIS_PREFIX`、`HARNESS_REDIS_TIMEOUT`；`rediss://` 支持 TLS。
- DB 仍是任务的持久事实来源：Redis 负责低延迟派发，worker 用 `BRPOPLPUSH` 领取并写回 `task_jobs`；入队时 Redis 失败只记事件，任务仍留在 DB。
- 外部队列异常时 worker 自动回退到 DB 轮询，任务不丢；Redis 侧租约过期会重新入队，并把 DB 行重置为 `queued`。
- 多 worker 可同时消费；`harness worker --interval --lease` 或 `harness serve` 内置 worker 均可。
- `GET /api/stats` 与 `/api/monitor` 的 `queue.backend` 显示 `db|redis`。

## 跨系统变更工作流

`harness workflow` 把多个工位上的普通任务按依赖顺序串起来，做跨层变更编排：

```json
{
  "name": "checkout-release",
  "steps": [
    {"id": "precheck", "station": "checkout-staging", "objective": "检查预发"},
    {"id": "prod", "station": "k8s-platform", "objective": "恢复生产",
     "depends_on": ["precheck"]}
  ],
  "on_failure": [
    {"id": "rollback-precheck", "station": "checkout-staging",
     "objective": "回滚预发"}
  ]
}
```

- 每一步仍是完整任务：契约、取证、诊断、门禁、审批、发布、收敛一个不少；编排器只负责顺序、持久状态和补偿。
- `max_parallel`（1–4，默认 1）使用滚动 DAG 调度：任一任务完成就立即启动新就绪的依赖步骤，不再等待整波结束。并发任务仍走各自的审批与门禁，失败后停止启动新任务并等待在途任务收尾。
- 就绪步骤按 `priority`（-100–100，默认 0）排队；`resources`/`resource_limits` 做跨任务配额（如 CPU/带宽槽位），装不下时等运行中的任务释放。
- 运行/等待中的工作流可用 `--add-step <run-id> --step-file step.json` 或 `POST /api/workflows/{id}/steps` 动态追加节点；新节点在下一次调度/恢复时生效。
- 默认只校验并打印计划；`--execute` 才建任务，`--approve` 自动替每个检查点签字（审计记 `workflow`），`--autonomy managed` 可无人值守跑完。
- 人工审批模式会在 S3/S4/S6/S7 停下，`harness approve` 后用 `--resume <run-id>` 继续；任务 ID 复用，不重复建单。并行波次可能同时产生多个待审批任务，状态里的 `pending_tasks` 会列全，逐个审批后一次 resume 即可。
- 失败停止后续步骤；声明了 `on_failure` 就按依赖顺序执行补偿任务（同样走门禁和审批），状态落为 `compensated` / `compensation_failed`。
- 中止：`harness workflow --cancel <run-id> --reason "..."` 会取消工作流创建的所有未终态任务并把队列作业置为 `cancelled`；也可 `POST /api/workflows/{id}/cancel`（approver）。取消令牌同时写运行时标记文件，跨进程也能让工具子进程在下一次轮询时被终止，阶段边界处停止。
- 状态存 `$HARNESS_HOME/workflows/<run-id>.json`（0600）；只读 API：`GET /api/workflows`、`GET /api/workflows/{id}`。示例见 [examples/workflow-release.json](examples/workflow-release.json)。

## GitOps / Argo CD

`harness argocd` 直接调用 Argo CD CLI，读应用状态、看 diff，并把 sync/rollback 做成显式两步：

```bash
harness argocd --app checkout                    # sync/health/revision
harness argocd --app checkout --diff             # 只读 diff，有差异退出 0 但 has_diff=true
harness argocd --app checkout --sync             # 打印计划，不执行
harness argocd --app checkout --sync --execute   # 真正 sync
harness argocd --app checkout --rollback 12 --execute
```

- 二进制从 `HARNESS_ARGOCD` 或 `PATH` 取；`--server` / `HARNESS_ARGOCD_SERVER` 指定 Argo CD，`HARNESS_ARGOCD_TOKEN` 走环境变量，不放进 argv。
- 应用名与 rollback revision 做正则校验；sync/rollback 默认 dry-run，`--execute` 才执行，`--prune` 可选。
- 全程 argv 调用、无 shell；`argocd app diff` 的退出码 1 视为“有差异”，>1 才是错误。
- 与既有 K8s 发布链路互补：Harness 负责门禁/审批/审计，Argo CD 负责从 Git 声明的期望状态收敛。

**边界**：没有 ApplicationSet、PR 创建、镜像晋级或多集群 promotion；不替代 Argo CD 自身的 RBAC/项目隔离，依赖本机 argocd CLI 与 kubeconfig。

## 策略门禁（内置 DSL + OPA）

策略在**两个位置**生效：

1. **执行点**（`ToolRegistry.invoke`）——每次真实写操作在进入沙箱之前，用**即将执行的参数**构造 change 上下文判定；拒绝时抛 `PermissionError` 并记 `policy.denied` 事件。这是拦截。
2. **G2 门禁**——发布前的独立复核，用已固化的 change 判定。这是复核。

只有第二个位置是"事后审查"：变更已经落地才发现越界，只能回滚。所以两者都要有。

默认规则在 [policies/policy.json](policies/policy.json)：

| 规则 | 作用 |
|---|---|
| `replicas-within-workload-cap` | k8s scale 不得超过 `workload.max_replicas` |
| `k8s-namespace` | 变更命名空间必须与工位一致 |
| `no-image-change` | 变更参数里不得出现镜像 |
| `paths-in-scope` | svc 变更路径必须是契约允许范围的子集 |

- 内置引擎**失败关闭**：字段缺失、未知操作符、类型错误都算违规。
- **规则文件缺失或为空 = 一律拒绝**，删掉 `policy.json` 不会退化成全放行。
- `svc.apply_config` 的 patch 会被摊平进 `change.args`，所以 `{"patch": {"image": ...}}` 同样命中 `no-image-change`。
- 工位可声明 `policy_file` 覆盖默认规则；但 `target_kind` 必须显式声明，否则以 `station.target_kind` 为条件的规则匹配不到。
- 需要 OPA 时：

```json
"opa": {
  "enabled": true,
  "binary": "/usr/local/bin/opa",
  "policy_dir": "/etc/ops-harness/policies",
  "query": "data.ops.decision"
}
```

OPA 返回 `{"allow": false, "violations": ["..."]}`；二进制缺失、超时、结果格式异常一律判定拒绝。仓库附带示例 [policies/ops.rego](policies/ops.rego)。

`harness policy` 可查看当前后端与规则。

## 熔断与急停

策略之外，执行点还有两道闸，都在 `ToolRegistry.invoke` 里、参数进沙箱之前：

| 闸 | 触发条件 | 结果 |
|---|---|---|
| 隔离要求 | 工位 `require_isolation: true`（默认）且宿主缺 Landlock / userns / seccomp | 拒绝写，记 `sandbox.refused` |
| 失败熔断 | 同一任务连续 4 次工具调用失败 | 拒绝写，记 `sandbox.circuit_open`；需要人看过才能继续 |
| 写入预算 | 同一任务累计 40 次写操作 | 同上，防重试循环 |
| 急停 | 状态目录下存在 `HALT` 文件 | 拒绝**所有**写，含回滚 |

熔断状态从 `tool_calls` 表读，不存内存，所以重启不会给卡住的 agent 换一份新预算。回滚类工具（`svc.rollback` / `k8s.rollout_undo` / `k8s.argo_abort`）不受失败熔断和预算限制——挡住回滚比多写一次更糟；但急停对它们同样生效。

```bash
harness halt --reason "prod 事故，先冻结"   # 立刻停止所有写
harness resume                              # 人工确认后恢复
```

两个动作都会写进事件链（`sandbox.halt_set` / `sandbox.halt_cleared`）。

## 多租户隔离

工位声明 `"tenant": "team-a"` 后：

- 任务写入 `tenant`，`harness ls` / `/api/tasks` 按租户过滤；
- 产物 ACL 自动记录租户，检索与原件读取按租户过滤；
- 事件流与 SSE 只返回该租户任务的事件；
- HTTP 使用 `X-Harness-Tenant` 头，缺失视为 `default`；
- 跨租户读取任务详情/产物返回 404，不能用已知 ID 越权；
- 工作台右上角可切换租户，存 localStorage。

**租户鉴权与 RBAC（可选）**：只配头是"自觉隔离"，任何人都能自称任意租户。开启鉴权后以令牌决定租户与角色：

```bash
# 旧格式：tenant -> token，等价于该租户的 admin
export HARNESS_TENANT_TOKENS='{"team-a":"<random-token>"}'

# 推荐：带角色的用户
export HARNESS_TENANT_TOKENS='{
  "users": {
    "alice": {"token": "tok-alice", "tenant": "team-a", "role": "operator"},
    "bob":   {"token": "tok-bob",   "tenant": "team-a", "role": "approver"},
    "root":  {"token": "tok-root",  "tenant": "default", "role": "admin"}
  }
}'
# 或写入 <home>/tenants.json（同样结构，权限建议 0600，改动后自动重载）
```

角色：`viewer < operator < approver < admin`。

| 操作 | 最低角色 |
|---|---|
| 所有 GET（任务/资产/指标/事件/SSE） | viewer |
| 建任务、CMDB 导入、训练同步、告警确认、事件单关闭、采集触发、`/api/lint` | operator |
| 审批、发布、接管/交回、取消、改模式 | approver |
| 节点自愈执行、集群归并确认/拆分、自动派单开关、未知写接口 | admin |

- 请求带 `X-Harness-Token: <token>` 或 `Authorization: Bearer <token>`；
- 令牌解析出唯一租户与角色；若同时带 `X-Harness-Tenant`，必须与令牌租户一致，否则 403；
- 未带/错误令牌返回 401；角色不足返回 403（`/api/auth` 公开，供工作台判断是否需要令牌；`/api/me` 返回当前身份）；
- 审计中的 `actor`/`approver`/`by` 在鉴权开启时强制取令牌身份，忽略请求体自报；
- 工作台右上角 token 输入框存 localStorage，并显示 `id · role`；SSE 用查询参数 `token=` 传递；
- 配置非法 JSON、未知角色、重复令牌时启动失败（失败关闭）；空配置且无 OIDC 密钥时表示未启用鉴权。

**OIDC（HS256 / RS256）**：设置 `HARNESS_OIDC_SECRET` 启用 HS256；或通过 `HARNESS_OIDC_JWKS`（内联 JSON）、`HARNESS_OIDC_JWKS_FILE`、`HARNESS_OIDC_JWKS_URL` 启用 RS256。两种模式都校验 `exp/nbf/iss/aud`，claims 取 `sub`、`tenant`、`role`（缺省 `viewer`）。

- RS256 按 JWT header 的 `kid` 选择 JWK，未知 `kid` 会强制刷新一次 JWKS 后失败关闭；JWKS 缓存 300 秒。
- 签名校验使用 PKCS#1 v1.5 + SHA-256（纯标准库实现），不信任 `alg` 以外的任何提示，拒绝 `none` 与非白名单算法。
- 支持多个 JWK，但无 `kid` 且存在多个密钥时拒绝，避免选错 key。

**边界**：当前是**共享数据库的逻辑隔离 + 可选令牌/RBAC**，不是硬隔离；告警、事件单、监控总览仍是平台级全局视图（任意有效令牌可见）；租户之间的数据库、工位凭证尚未物理分离。

## CMDB 与影响面

资产、关系、训练任务与 checkpoint 落在同一 SQLite（`cmdb_*` 表），和任务/产物/审计共用租户边界。示例清单见 [examples/cmdb-inventory.json](examples/cmdb-inventory.json)。

```bash
harness cmdb --file examples/cmdb-inventory.json   # 幂等导入
harness cmdb                                        # 汇总：资产/节点/GPU/任务/过期 checkpoint/故障
harness cmdb --assets --kind node --q a01
harness cmdb --asset node-a01-01
harness cmdb --topology node-a01-01 --depth 2
harness cmdb --impact gpu-a02-01-3                  # 硬件故障影响面
harness cmdb --impact-job job-llm-7b-pretrain      # 任务 checkpoint 新鲜度
harness cmdb --history gpu-a02-01-3                # 状态时序（最近 200 条）
harness cmdb --history gpu-a02-01-3 --since 2026-11-29T00:00:00Z
```

HTTP：`/api/cmdb/summary`、`/api/cmdb/assets`、`/api/cmdb/assets/<id>`（含最近 50 条状态历史）、`/api/cmdb/topology`、`/api/cmdb/impact`、`POST /api/cmdb/import`。工作台「资产」页展示汇总、资产树、关系、节点任务、状态历史与影响面。

影响面规则：GPU/NIC → 父节点；机柜/集群 → 后代节点；交换机/存储 → 通过关系连接的节点；再由节点反查训练任务与 checkpoint。默认 1 小时新鲜度阈值，过期即风险升级；硬件 `fault` 或任务失败为 high。

**状态历史**：资产创建与每次真实状态变化写入 `cmdb_asset_status_history`（`status / previous / reason / source / at`），相同状态重复上报不产生新记录；查询按租户隔离，`gc` 默认保留 30 天。这样 GPU 的 `ok → degraded → fault → maintenance` 可以按时间回看，而不是只剩事件链里的零散记录。

**边界**：目前是 JSON 清单 + K8s operator 导入，未做交换机/存储自动发现；关系图是单集群；状态历史是变更流水，不是按分钟采样的指标时序（趋势与聚合仍看 `metric_samples`）。

## 训练可观测（PyTorchJob / DCGM / NCCL / checkpoint）

一个 JSON 快照即可把训练栈数据并入 CMDB、指标库与事件链：

```bash
harness training --file examples/training-snapshot.json
harness training --file snapshot.json --tenant team-a
```

- `pytorchjobs`：兼容 PyTorchJob 原生 `status.conditions` 与 `pytorchReplicaSpecs`（按 `nvidia.com/gpu` limits 估算 GPU 数），也接受简化条目；同时支持 `ops-harness/nodes`、`last-step`、`checkpoint-at` 注解。
- `dcgm`：接受 Prometheus `data.result` 或简化 samples，映射为 `gpu.utilization / gpu.memory_used_mb / gpu.temperature_c / gpu.power_w / gpu.xid_errors / gpu.ecc_* / gpu.nvlink_crc_errors`。
- `nccl_logs`：识别 watchdog 超时、IB completion error、connection reset、NCCL WARN、CUDA error、XID，写入 `nccl.error_count` 并产生 `training.nccl_signal` 事件（样例证据前 20 条）。
- `checkpoints`：写入 `cmdb_checkpoints` 并回填任务的 `checkpoint_at`。

监控每轮额外采集 `training.jobs_running`、`training.stale_checkpoints`、`training.checkpoint_age_s`、`gpu.fault_assets`，`monitoring/monitor.json` 已带 checkpoint 过期、GPU 故障、XID、NCCL 规则。

**DCGM 直采**：`harness dcgm` 直接抓取 dcgm-exporter 的 Prometheus 文本端点，不需要先落快照：

```bash
harness dcgm --url http://dcgm-exporter:9400/metrics --tenant team-a
harness dcgm --url http://dcgm-exporter:9400/metrics --interval 15   # 常驻轮询
```

- 只解析 `DCGM_FI_*`；按 `UUID` → `节点名 + gpu index` → 全局 index 的顺序匹配 CMDB GPU 资产；
- `gpu.xid_errors > 0` 或 `gpu.ecc_dbe_total > 0` 会把对应 GPU 置为 `fault`，并写 `dcgm.gpu_escalated` 事件；
- 指标 `source=dcgm` 写入指标库；也可在 `monitoring/monitor.json` 设置 `dcgm_url`，由 monitor 每轮采集并记录 `dcgm.scrape_ok / dcgm.samples / dcgm.scrape_failed`；
- 采集失败只记事件与 `harness.collector_ok=0`，不影响其它采集面。

**边界**：DCGM 是拉模式、单端点，不做多 exporter 聚合与 Pushgateway；GPU 资产需先由 operator 或清单导入，否则样本只进指标库、不升级故障；PyTorchJob 与 NCCL 仍走快照/对账入口。

## 节点自愈（cordon / drain / uncordon）

```bash
harness heal --node node-a02-01                 # 只预检，输出阻塞项与步骤
harness heal --node node-a02-01 --execute --simulate
harness heal --node node-a02-01 --execute --station kube-demo
harness heal --node node-a02-01 --force --execute --simulate   # 明确覆盖
```

预检会：

- 校验节点存在且属于该租户；
- 汇总节点与 GPU 的健康、XID；
- 对节点上所有 running/pending 任务检查 checkpoint 新鲜度，**过期或缺失则阻塞**；
- 健康节点默认阻塞，需 `--force` 才允许演练/预防性维护；
- 生成固定步骤：cordon → drain → 确认隔离 → uncordon → 确认 Ready，并对节点/GPU/任务/checkpoint 做指纹。

执行时：重新生成计划并比对指纹（计划过期直接拒绝）→ 获取 `node:<id>` flock 租约 → 签发 S7 控制令牌 → 每步写事件 → 失败则停在隔离态，不自动恢复调度 → 成功后节点回到 `ok`，若仍有故障 GPU 则回到 `degraded`。kubectl 模式只调用 argv 白名单中的 `get node / cordon / drain / uncordon`；无 k8s 工位时默认模拟执行。

HTTP：`GET /api/heal/plan?node=...`、`POST /api/heal/execute`。工作台资产页对节点提供「自愈预检 / 模拟自愈」。

**边界**：自愈只做隔离与恢复调度；BMC 电源动作由独立的 `harness bmc` 手动路径处理，GPU reset、固件升级与备件更换仍不在本流程内。

## BMC / Redfish（带外）

`harness bmc` 通过 Redfish 读取服务器电源/健康，并可选执行一次受控电源动作：

```bash
export HARNESS_BMC_PASSWORD='...'
harness bmc --url https://bmc-a.example --system 1 --node node-a02-01
harness bmc --url ... --reset PowerCycle              # 只打印计划
harness bmc --url ... --reset PowerCycle --execute    # 真正提交
```

- `GET /redfish/v1/Systems/<id>` 读取 `PowerState / Status.Health / Model / SerialNumber`；Critical→`fault`、Warning→`degraded`、PowerState=Off→`maintenance`、其余→`ok`。
- 指定 `--node` 时写回 CMDB `attrs.bmc`、状态历史，并记录 `bmc.power_on`、`bmc.health_ok` 指标。
- 电源动作白名单：`On / ForceOff / GracefulShutdown / ForceRestart / PowerCycle`；默认 dry-run，只有 `--execute` 才 POST，成功后写 `bmc.reset` 事件。
- 密码优先取 `HARNESS_BMC_PASSWORD`，避免出现在进程参数里；TLS 校验默认开启，`--insecure` 仅用于实验环境。

**边界**：BMC 是手动/工单入口，不自动接入自愈流程；不做 BIOS/固件升级、GPU reset、SEL 日志聚合；没有多厂商型号适配测试。

## IB / RDMA fabric

`harness ib` 把节点上的 `ibstat` 与可选 `perfquery -x` 快照并入 CMDB 与指标：

```bash
harness ib --ibstat ibstat.txt
harness ib --ibstat ibstat.txt --perfquery perfquery.txt --tenant team-a
harness ib --ibstat ibstat.txt --no-create      # 只更新已有 NIC
```

- 解析 CA 名称、CA type、固件版本，以及每个端口的 `State / Physical state / Rate / Base lid / Link layer`。
- 按 `attrs.ib_dev + ib_port` 或 `name` 匹配 NIC；找不到且允许创建时生成 `nic-<digest>-<port>`。
- 状态映射：`Active + LinkUp`→`ok`，`Down/Disabled`→`fault`，其余→`degraded`；写状态历史。
- 指标：`ib.port_up`、`ib.rate_gbps`、`ib.PortRcvErrors`、`ib.PortXmitWait`、`ib.LinkDowned` 等，source 记为 `ib`。

**边界**：这是快照导入，不直连 U FM、交换机或线缆拓扑；不做计数器速率计算与跨节点 fabric 关联。

## K8s 资产对账（operator）

`harness operator` 以只读方式调用 kubectl，把 K8s 实际状态对账进 CMDB：

```bash
harness operator --station kube-prod --dry-run   # 只看会写什么
harness operator --station kube-prod             # 一次对账
harness operator --interval 60                   # 每 60s 对账所有 k8s 工位
```

- 节点：`get nodes -o json` → `node-<cluster>-<name>`，映射 Ready/Unschedulable/NotReady 到 `ok/maintenance/fault`；保留已有 parent（如手写机柜），新节点挂到 `cluster-<cluster>`。
- GPU：按 `status.allocatable["nvidia.com/gpu"]` 建/更新 `gpu` 子资产；不覆盖已有状态（DCGM 报的 fault 不会被对账刷成 unknown）。
- 训练任务：`get pods` 按 `training.kubeflow.org/job-name` 聚合节点/GPU/状态；若集群装了 PyTorchJob CRD，再用 `get pytorchjobs -o json` 补状态、GPU 数与 checkpoint 注解；CRD 不存在只记一条 error，不影响节点与 Pod 对账。
- 不删除 K8s 里已消失的资产（避免误删审计/历史）；不做集群写操作。
- HTTP：`POST /api/operator/reconcile`（operator 角色）；Helm 可开启 `inventory.enabled=true`，每 5 分钟跑一次 CronJob。

**边界**：资产对账仍是轮询式（`--interval`），不 watch、不回收已删资产；工位声明的 CRD 同步由独立 controller 负责（见下节），DCGM 直采见上节。

## HarnessStation CRD 与控制器

工位可以直接用 CR 声明，controller 把 CR 物化为 `stations/<name>.json`：

```bash
harness controller --station-dir /var/lib/ops-harness/stations --interval 30
harness controller --station-dir /var/lib/ops-harness/stations --force   # 覆盖手写工位
```

- CRD 为 `harnessstations.ops.harness.io/v1alpha1`（命名空间级资源），字段与工位 JSON 一一对应：`environment / targetKind / risk / preset / tenant / allowedTargets / kubernetes / workload / canary / monitor` 等；
- 只覆盖带 `managed_by: harnessstation` 的文件；同名手写工位默认报错并保留，`--force` 才覆盖；
- CR 删除后只清理自己管理的文件，手写工位不受影响；`list` 失败（CRD 未安装）时**不删除**任何文件；
- 每次变更回写 `.status`（`observedGeneration / stationFile / lastReconcile`）并写 `controller.reconciled` 事件；内容未变化不重写文件；
- 轮询而非 watch/informer，单副本运行；Helm 中 `controller.enabled=true` 会部署控制器、RBAC 和 CRD。

示例：[examples/harnessstation.yaml](examples/harnessstation.yaml)。

## 工作台

界面有两种入口：浏览器工作台（`harness serve`）和 Linux 桌面窗口（`harness gui`，见下一节），两者调用同一套 HTTP API。

`harness serve` 后打开 <http://127.0.0.1:8787>：

- **总览**：控制面状态、KPI（任务 / FIRING / 事件单 / CMDB / SLO 燃烧率）、待处理队列、任务流水、最近事件与基础设施概况。
- **任务**：可筛选任务列表 + 详情；阶段时间线与模式、门禁表、诊断/变更 JSON、产物、接管包。
- **控制权**：S0–S9 模式栅格、派生依据（preset / floor / override）、令牌、切换记录；收紧一键，放宽需理由。
- **资产**：CMDB KPI、类型/状态/关键词筛选，资产详情分「概览 / 状态历史 / 关系 / 影响面」，节点可预检与模拟自愈。
- **监控**：6 条指标趋势、SLO 可用性/预算/燃烧率、告警、事件单、采集器、规则与通知发件箱。
- **产物**：关键词/语义检索、类型过滤、原件查看、主题簇与确认归并。
- **行为**：事件流、哈希链状态、四元组完整率与缺口。
- **台账**：派单/回执状态、未回执、flock 租约。
- **系统**：Linux 能力（含 seccomp）、降级项、工具注册表、工位、路径。

前端是零依赖原生 JS，深色控制台布局、响应式侧栏，`Ctrl K` 打开命令面板（跳转页面 / 选择任务 / 新建 / 刷新 / 自动派单 / 采集）。SSE `/api/stream` 实时刷新，操作对话框替代浏览器 `prompt`。

## 桌面控制台（Linux GUI）

不想开浏览器时，用 Tkinter 原生窗口：

```bash
# Debian / Ubuntu 首次安装（RHEL/CentOS 用 sudo dnf install python3-tkinter）
sudo apt install python3-tk fonts-wqy-microhei

python3 -m harness gui
```

`harness gui` 会在本进程内启动控制面（绑定 `127.0.0.1` 的随机端口），退出窗口时一并关闭，不需要额外服务。也可以连接已有的 systemd 控制面：

```bash
harness gui --url http://127.0.0.1:8787 --tenant default --token "$HARNESS_TOKEN"
```

启动后直接进入运维控制台，不再有登录或岗位验证弹窗。若远程控制面暂不可用，会直接打开「配置」页，修好地址后应用即可。

窗口包含总览、任务、资产、监控、日志、运行日志、产物、行为、台账、配置、系统 11 个页面：

- **总览**：8 个 KPI（可点击跳到对应页面）、错误率/P99/副本/主机负载 4 张趋势图、任务状态分布、最近任务；
- **任务**：筛选与动作（批准 / 人工放行 / 接管 / 交还 / 取消 / 阶段模式）；详情窗口分「概览 / 阶段 / 门禁 / 时间线 / 产物 / 原始 JSON」6 个标签，概览含 S0–S9 阶段时间线与流程摘要；
- **资产**：资产/故障/降级/作业/过期 checkpoint KPI、状态与类型分布图；详情窗口含概览、子资产/关系、作业、状态历史、原始 JSON，以及影响分析、自愈计划与执行；
- **监控**：指标与 SLO（多窗口燃烧率）、告警、事件单、采集器、通知发件箱 4 个标签；支持立即采集、自动调度开关、确认告警、关闭事件；
- **日志**：真实事件链实时尾随（1.6s 轮询），支持任务/关键字/级别过滤、暂停跟随、清屏、事件详情、跳转任务、打开关联产物、导出 JSON Lines；「日志产物」可查看真实工具输出（evidence/log）；
- **运行日志**：按工位 `logs.sources` 读取真实容器/节点/文件日志（`kubectl logs` / `journalctl` / 本地文件尾读）；支持来源切换、行数、起始时间、关键字过滤、5s 自动刷新、复制与导出；只读、无 shell、路径限定在 `log_roots`；
- **配置**：控制面地址 / 租户 / 令牌 / 岗位 / 操作员；运行模式（全托管 / 自选，影响新任务是否等待审批）；BMC、ArgoCD、DCGM、Prometheus、IB、K8s 连接参数与命令生成；模型 / LLM（地址、Key、模型名、超时、重试，保存到控制面且 Key 脱敏）；运行日志限制；CMDB 设备清单导入/导出；本机环境与连通性自检；Linux 桌面启动器和 Win10 快捷方式安装；
- **全局定位**：顶栏搜索框或 `Ctrl K` 打开定位面板，按任务 ID、工位、资产、产物关键词检索，回车直接跳转详情；`Ctrl R`/`F5` 刷新，`Ctrl L` 打开日志；
- 顶栏可切换租户与令牌；时间按本地时区显示；后台请求通过主线程队列回传，关闭窗口不会留下悬挂线程。

`.deb` 安装后会注册 `/usr/share/applications/ops-harness-gui.desktop`，也可以从应用菜单打开。若界面中文显示为方块，安装 `fonts-wqy-microhei` 或 `fonts-noto-cjk` 即可（左下角会给出提示）。

### Win10 客户端

`dist/OpsHarnessConsole-0.1.0-win64.zip` 内置 Python/Tk 运行时，不需要在 Win10 上安装 Python：

- 解压后双击 `OpsHarnessConsole.exe` 直接进入控制台；
- 首次启动或连接失败时自动打开「配置」页，填写 Linux 控制面地址、租户、令牌、岗位，点击「应用并重连」；
- 双击 `install.bat` 安装到 `%LOCALAPPDATA%\OpsHarness`，并创建桌面和开始菜单快捷方式；
- Win10 只做远程客户端，不在本机运行控制面；配置保存在 `%APPDATA%\ops-harness\console.json`。

构建 Win10 包（在 Windows 上执行，需要 Python 3.9+ 和 PyInstaller）：

```powershell
powershell -ExecutionPolicy Bypass -File deploy/package-windows.ps1
```

完整的 AI 修改清单、配置字段、环境变量、工位/监控配置和验证记录见 [docs/AI修改与配置索引.md](docs/AI修改与配置索引.md)；Linux 便携包、安装、全部子命令、配置文件、API、备份升级与排障指令见 [docs/Linux便携指令与配置指令表.md](docs/Linux便携指令与配置指令表.md)；新接手人员从 [docs/接手与交付说明.md](docs/接手与交付说明.md) 开始。

## 命令行

```text
harness init | doctor
harness run   --station k8s-platform --objective "..." --preset M2 [--approve] [--autonomy custom|managed]
harness demo  [--preset M0|M1|M2|M3|M4] [--autonomy custom|managed]
harness autonomy [--mode custom|managed]   # 全局默认：自选 / 全托管（新任务生效）
harness ls | show <task> | events | chain | search <q> | artifacts
harness approve <task> --as alice
harness takeover <task> --as alice          # 在检查点接管控制权
harness handback <task> --as alice          # 交回并重新校验环境（漂移则转人工）
harness release <task> --as alice        # S7=MANUAL 时的人工执行
harness mode <task> --stage S7 --action tighten
harness mode <task> --stage S3 --mode CONFIRM --reason "..."
harness clusters [--propose|--confirm ID|--split CLUSTER ARTIFACT]
harness selfcheck                        # 门禁 mutation 自检
harness shadow <task> --preset M1        # 在改动前副本上做模式反事实回放
harness gc [--apply] [--log-days 7]      # 保留期清理（默认 dry-run）
harness diagnostics --station k8s-prod    # 网络/存储/数据库/HTTP 只读诊断
harness vault [--refresh]                 # Vault KV 状态（不打印值）
harness worker [--interval 0.5] [--lease 300]  # 持久任务队列 worker
harness replay <task>                    # 只读时间线回放
harness triage | watchdog | eval | maintain
harness monitor [--once] [--interval 15] [--no-auto]
harness alerts [--state FIRING] [--ack ID]
harness incidents [--status open]
harness metrics svc.error_rate --window 3600
harness slo --window 3600 [--target 0.995]
harness cmdb [--file inventory.json | --assets | --asset ID | --history ID | --topology ID | --impact ID | --impact-job ID]
harness training --file snapshot.json [--tenant team-a]
harness heal --node NODE [--execute] [--simulate] [--station ID] [--force]
harness bmc --url URL [--system 1] [--node ID] [--reset PowerCycle --execute]
harness argocd --app NAME [--diff | --sync [--prune] | --rollback N] [--execute]
harness ib --ibstat FILE [--perfquery FILE] [--tenant T] [--no-create]
harness operator [--station ID] [--dry-run] [--interval 60]
harness dcgm --url http://dcgm-exporter:9400/metrics [--tenant T] [--interval 15]
harness controller [--station-dir DIR] [--interval 30] [--force]
harness migrate --sqlite FILE --to POSTGRES_URL [--dry-run] [--replace] [--batch 500]
harness export --kind events|metrics|cmdb --out FILE [--since ISO] [--tenant T]
harness bench --url URL [--requests 200] [--concurrency 8] [--token T]
harness serve [--host 127.0.0.1 --port 8787 --unix /run/ops-harness/harness.sock]
harness gui [--url http://127.0.0.1:8787] [--tenant T] [--token T]
            [--profile FILE] [--station ID] [--operator NAME] [--embedded] [--no-monitor]
```

示例：

```bash
python3 -m harness demo --preset M1     # R1 全自动，无人工审批
python3 -m harness demo --preset M2     # R2 共驾，需要审批
python3 -m harness run --objective "恢复 checkout" --approve
```

## 部署（systemd）

> 外部环境（Linux 内核要求、LLM 端点、OPA、Redis、OTLP、目标集群/数据库）的逐项配置与验收，
> 见 [docs/外部环境配置指南.md](docs/外部环境配置指南.md)。那份文档是写给 AI 执行的，含硬规则与回执模板。

```bash
sudo bash deploy/install.sh
# 已启用 ops-harness.service、ops-harness-monitor.service 与每 15 分钟的 ops-harness-maintain.timer
journalctl -u ops-harness -u ops-harness-monitor -f
```

Web 服务以 `--no-monitor` 启动，采集与派单由独立的 `ops-harness-monitor.service` 负责；两者共享同一 SQLite 与 flock 锁，不会重复派单。

安装脚本会：

- 校验 Python ≥3.11；
- 创建系统用户 `ops`；
- 安装到 `/opt/ops-harness`，状态在 `/var/lib/ops-harness`，运行时在 `/run/ops-harness`；
- 写入 `/usr/local/bin/harness`；
- 启用 hardened unit：`NoNewPrivileges`、`ProtectSystem=strict`、`ProtectHome=read-only`、`PrivateTmp`、`MemoryMax=1G`。

`ProtectControlGroups=yes` 会阻止 cgroup 写入；如果主机已经委派 cgroup v2 并希望启用硬限额，改成 `no` 并给 `ops` 用户委派子树。

只监听 `127.0.0.1`；远程访问用 SSH 隧道或 `--unix` + 反向代理。不要直接暴露到公网。

### 传输安全、高可用与密钥文件

**内置 TLS**：控制面可以直接终止 HTTPS，不再强制依赖反向代理：

```bash
harness serve --host 0.0.0.0 --port 8787 \
  --tls-cert /etc/ops-harness/tls/tls.crt \
  --tls-key  /etc/ops-harness/tls/tls.key
# 或环境变量：HARNESS_TLS_CERT / HARNESS_TLS_KEY
```

- 最低 TLS 1.2；Unix socket 不支持 TLS。
- 客户端连接自签证书时：`harness gui --url https://... --tls-ca ca.pem`，或在「配置 → 连接与岗位 → CA 文件」填写；也可用 `HARNESS_TLS_CA`。
- Helm：`tls.enabled=true`、`tls.existingSecret=<含 tls.crt/tls.key 的 Secret>`；就绪/存活探针自动切到 HTTPS。

**高可用（active/passive）**：控制面用 `LeaderLease` 选主。SQLite 用 flock（只适合单机多进程），PostgreSQL 用 session advisory lock（可跨节点）：

```bash
# 每个副本都带 --ha；只有 leader 提供服务，standby 返回 503
harness serve --host 0.0.0.0 --tls-cert ... --tls-key ... --ha
# 或 HARNESS_HA=1
```

- 入口：`GET /healthz`（存活，始终 200）、`GET /readyz`（就绪，仅 leader 200）。
- 监控随 leader 迁移：leader 持有控制面租约时启动采集，失去租约时停止。
- Helm：`ha.enabled=true` + `database.url=postgresql://...` + `replicaCount>=2`，Service 只路由 ready 的 leader。

**持久任务队列**：API 创建/审批后的任务先写入 `task_jobs`，由 worker 原子领取执行；进程重启或 leader 切换后，过期 `running` 租约会自动回到队列。

```bash
# serve 默认启动 worker；--no-worker 可关闭
harness serve --host 0.0.0.0 --ha
# 独立 worker（可多实例，队列领取是原子的）
harness worker --interval 0.5 --lease 300
```

- 队列状态在 `/api/stats.queue` 与 `/api/monitor.queue`；任务事件 `queue.enqueued/claimed/retry/failed/finished` 进入审计链。
- `--ha` 时只有 leader 启动 worker；失去领导权会停止领取。
- 这是持久队列 + 多 worker 领取，不是外部队列系统；高吞吐场景仍建议接入 Redis/RabbitMQ/Kafka。

**Vault KV（可选）**：控制面启动时从 Vault 读取密钥，并只注入尚未显式配置的变量：

```bash
HARNESS_VAULT_ADDR=https://vault.example.com
HARNESS_VAULT_TOKEN_FILE=/run/secrets/vault-token
HARNESS_VAULT_KV_PATH=secret/data/ops-harness
HARNESS_VAULT_NAMESPACE=ops-team
harness vault --refresh          # 只看状态和 key 名，不打印值
```

- 支持 KV v1/v2；已知键包括租户令牌、OIDC secret、DB URL、LLM Key、ArgoCD Token、BMC 密码、通知密钥。
- 显式环境变量或 `*_FILE` 优先，Vault 只做兜底；结果缓存 60 秒。
- Vault 不可用时不影响启动，`/api/capabilities` 与 `harness vault` 会显示错误。

**密钥文件**：敏感环境变量支持 `*_FILE`，适配 systemd `LoadCredential`、Docker/K8s Secret 挂载：

```bash
HARNESS_TENANT_TOKENS_FILE=/run/secrets/tenants.json
HARNESS_LLM_API_KEY_FILE=/run/secrets/llm-key
HARNESS_ARGOCD_TOKEN_FILE=/run/secrets/argocd-token
HARNESS_BMC_PASSWORD_FILE=/run/secrets/bmc-password
HARNESS_DB_URL_FILE=/run/secrets/db-url
```

`_FILE` 有内容时优先于同名环境变量；文件不可读或为空时回退到环境变量。支持范围：租户令牌、OIDC secret、DB URL、LLM Key、ArgoCD Token、BMC 密码、Webhook/PagerDuty/飞书密钥。

## 规模化、压测与 Helm

**压测**

```bash
harness bench --url http://127.0.0.1:8787/api/cmdb/assets \
  --requests 500 --concurrency 16 --token "$HARNESS_TOKEN"
harness bench --url http://127.0.0.1:8787/api/heal/plan?node=node-1 --requests 100
```

输出 requests、rps、p50/p95/p99、status 分布与 error_rate；非 2xx/3xx 计为错误，有错误时退出码非零。

**外部化导出**

```bash
harness export --kind events  --out /data/events.jsonl  --since 2026-11-29T00:00:00Z
harness export --kind metrics --out /data/metrics.jsonl --tenant team-a
harness export --kind cmdb    --out /data/cmdb.jsonl
```

JSONL 可直接灌入 ClickHouse/TSDB/对象存储；`cmdb` 导出包含 `asset / job / checkpoint / asset_status` 四类记录，其中 `asset_status` 是状态变更流水。这是替换 SQLite 之前的规模化接缝，不改变当前运行库。

**镜像与 CI**

```bash
docker build -t registry.example.com/ops-harness:0.1.0 .
docker run --rm -p 8787:8787 -v ops-data:/var/lib/ops-harness ops-harness:0.1.0
```

- [Dockerfile](Dockerfile) 基于 `python:3.12-slim`，以 UID 1000 非 root 运行，内置 kubectl，状态目录 `/var/lib/ops-harness`，运行目录 `/tmp/ops-harness`。
- [CI](.github/workflows/ci.yml) 跑 SQLite + PostgreSQL 16 全量测试、`helm lint/template` 与镜像构建；PostgreSQL 用 service container。
- 真实集群冒烟：[deploy/e2e-kind.sh](deploy/e2e-kind.sh) 会创建 kind、构建并加载镜像、安装 Helm Chart、创建 `HarnessStation` CR，并验证控制器写出 `.status.stationFile` 与工位文件。需要本机有 docker/kind/kubectl/helm。

**Helm**

[deploy/helm/ops-harness](deploy/helm/ops-harness) 包含 Deployment、Service、PVC、ServiceAccount、ClusterRole/Binding、维护 CronJob 与可选 Secret：

```bash
helm install ops deploy/helm/ops-harness -n ops --create-namespace \
  --set image.repository=registry.example.com/ops-harness \
  --set auth.tenantTokens='{"users":{"root":{"token":"...","tenant":"default","role":"admin"}}}'
kubectl -n ops port-forward svc/ops-ops-harness 8787:8787
```

- 探针使用公开的 `/api/auth`；
- `auth.existingSecret` 优先，否则由 values 渲染 Secret；
- ClusterRole 覆盖 node/pod/deployment/statefulset/daemonset/ingress/virtualservice/rollout 与 `harnessstations(.status)`，生产应按工位收窄；
- `maintain` CronJob 每 15 分钟跑一次巡检、归并与评估；`inventory` CronJob 每 5 分钟做一次 K8s 资产对账；
- `controller.enabled=true` 会额外部署 `HarnessStation` 控制器，CRD 位于 [crds/harnessstation.yaml](deploy/helm/ops-harness/crds/harnessstation.yaml)；`stations.dir` 可指定工位目录，默认 `/var/lib/ops-harness/stations`；
- `notify.*` 通过 Secret 注入 `HARNESS_WEBHOOK_URL / HARNESS_PAGERDUTY_ROUTING_KEY / HARNESS_FEISHU_WEBHOOK / HARNESS_FEISHU_SECRET`。

```bash
helm upgrade --install ops deploy/helm/ops-harness -n ops \
  --set controller.enabled=true --set inventory.enabled=true
```

Chart 已用 Helm 3.16 通过 `helm lint` 与 `helm template`（含 `--include-crds`）。**边界**：K8s 写路径仍是 argv-only kubectl 适配器 + 门禁/租约/令牌；控制器是轮询实现，不是 client-go informer，也没有 CRD 版本迁移。

## 数据库后端（SQLite / PostgreSQL）

默认 SQLite（WAL，单文件）。设置 `HARNESS_DB_URL` 切换到 PostgreSQL：

```bash
export HARNESS_DB_URL='postgresql://ops:password@postgres:5432/harness'
harness doctor
```

- PostgreSQL 依赖 `psycopg2`（可选依赖，未安装时 SQLite 照常工作）；
- 启动时自动建表；运行期把 SQLite 方言翻译为 PG：`?`→`%s`、`json_extract`→`jsonb ->>`、`INSERT OR IGNORE`→`ON CONFLICT DO NOTHING`、`BLOB`→`BYTEA`、`INTEGER`→`BIGINT`、FTS5 虚拟表→普通表 + `tsvector`/`ILIKE`；
- 事件哈希链在 PG 上用 `pg_advisory_xact_lock` 串行化，跨进程写事件仍保持单链；
- 产物检索：SQLite 用 FTS5 `bm25`；PG 用 `to_tsvector('simple')` + `ILIKE` 兜底（中文召回依赖 ILIKE）；
- 已在真实 PostgreSQL 16 上跑通：完整 10 阶段任务、8 个门禁全 PASS、CMDB/指标/产物检索/JSONL 导出；测试见 [test_postgres.py](tests/test_postgres.py)：

```bash
HARNESS_TEST_POSTGRES='postgresql://postgres@127.0.0.1:5432/postgres' \
  python3 -m unittest tests.test_postgres -v
```

**迁移**：`harness migrate` 把现有 SQLite 全量复制到 PostgreSQL（含事件哈希链与自增序列）：

```bash
harness migrate --sqlite "$HOME/.local/share/ops-harness/harness.db" \
  --to 'postgresql://ops:password@postgres:5432/harness' --dry-run
harness migrate --sqlite ... --to ...              # 目标非空则拒绝
harness migrate --sqlite ... --to ... --replace    # 显式清空目标后重建
```

- 显式表清单、分批写入（`--batch`），SQLite 主键 `NULL` 归一为空串，`meta` 按 key upsert；
- 复制完成后对 `events.seq` 与 `metric_samples.id` 执行 `setval`，新事件可以继续追加，`harness chain` 在 PG 上仍可验证；
- 逐表比对行数，任何不一致都以非零退出；`--dry-run` 只统计不写入。

**边界**：迁移是停机窗口内的单向全量复制，不做增量、双写或在线切换；没有连接池、读写分离、分布式队列或多写入节点协调；PG 版 FTS 不是完整中文分词。

## 目录

```text
harness/
  core.py          # 路径、配置、能力探测、装配
  cli.py           # 命令行
  supervisor.py    # 状态机、阶段执行、回炉、审批、恢复
  agents.py        # 13 个 Agent（纯函数）
  modes.py         # 模式栅格、floor、override、控制权令牌
  gates.py         # 八层门禁 + HMAC 签名
  tools.py         # 工具注册表、幂等、读回、四元组
  sandbox.py       # userns/netns、Landlock、seccomp、rlimit、cgroup、pidfd
  sandbox_exec.py  # 子进程侧落地
  artifacts.py     # 内容寻址、FTS5、分类、聚类、案件
  events.py        # 哈希链事件、四元组
  cmdb.py          # 资产/关系/训练任务/checkpoint/拓扑/影响面
  training.py      # PyTorchJob、DCGM、NCCL、checkpoint 快照
  dcgm.py          # dcgm-exporter Prometheus 文本直采与 GPU 故障升级
  healing.py       # 节点自愈预检与执行
  bmc.py           # Redfish BMC 状态读取与受控电源动作
  argocd.py        # Argo CD GitOps status/diff/sync/rollback
  ib.py            # ibstat/perfquery 快照 -> CMDB NIC 与指标
  operator.py      # K8s 节点/GPU/训练任务对账进 CMDB
  controller.py    # HarnessStation CR -> 工位 JSON 的轮询控制器
  migrate.py       # SQLite -> PostgreSQL 全量迁移
  auth.py          # 租户令牌、角色主体、OIDC HS256 / RS256 JWKS
  rbac.py          # 角色到接口的授权矩阵
  bench.py         # stdlib HTTP 压测
  export.py        # events/metrics/CMDB JSONL 导出
  metrics.py       # 时序指标 + Prometheus 输出
  alerts.py        # 阈值规则、PENDING→FIRING→RESOLVED
  monitor.py       # 实时采集、告警、派单、值班升级、SLO 指标
  notify.py        # webhook / PagerDuty / 飞书通知通道
  slo.py           # 可用性、错误预算、多窗口燃烧率
  leader.py        # flock / PG advisory lock 单写者租约
  llm.py           # 可选 OpenAI 兼容客户端（诊断建议，规则决策）
  otel.py          # 事件 → OTLP/HTTP spans
  policy.py        # 内置策略 DSL + 可选 OPA/Rego 后端
  prometheus.py    # 流量灰度用的 Prometheus 查询客户端
  selfcheck.py     # 门禁 mutation 自检
  gc.py            # 保留期清理
  adapters/        # kubernetes 等真实基础设施适配器
  leases.py        # flock 租约
  dispatch.py      # 派单/回执台账
  contracts.py     # 契约固化与校验
  server.py        # HTTP + SSE + /metrics
  gui.py           # Linux 桌面控制台（Tkinter）
  ui/              # Web 工作台
  toolbox/svc.py   # 演示目标工具（沙箱内执行）
stations/          # 工位配置
monitoring/        # 采集间隔、规则、自动派单限额
policies/          # 内置策略规则与 OPA 示例
demo/target/       # 只读模板，运行时复制到 work/
Dockerfile         # python:3.12-slim，非 root，内置 kubectl
.github/           # CI：SQLite/PostgreSQL 测试、Helm lint、镜像构建
deploy/            # systemd + Helm Chart + kind e2e
schemas/           # 契约与信封 JSON Schema
tests/             # 274 个用例（单元 + 沙箱 + 监控 + 自检 + k8s + RBAC + PostgreSQL + 迁移 + CRD + SLO + 选主 + 安全 + BMC + 通知 + GitOps + IB + 运行日志 + 日志归档 + 日志外送 + 诊断适配器 + 故障推理 + SNMP 发现/邻居 + 存储阵列(S1) + KMS(Vault/AWS/GCP/Azure) + 外部队列 + 跨系统工作流 + Vault + 任务队列 + 模型配置 + 全托管 + TLS/HA + 端到端）
```

## 测试

```bash
python3 -m unittest discover -s tests -v
```

当前结果：未设置 PostgreSQL 时 **274 tests, OK (skipped=8)**（Landlock 与 PostgreSQL/迁移/选主用例跳过）。覆盖：

- 模式的 floor / 收紧 / 放宽 / 令牌互斥 / 影子不写生产 / 阶段级确认；
- 人工接管、交回、环境漂移拦截；
- flock 租约互斥与过期；
- 哈希链篡改检测、四元组缺口；
- 产物去重、检索、视图归并；
- 指标时序、Prometheus 输出、告警 PENDING→FIRING→RESOLVED、持续时长；空指标表下 `/api/metrics` 必须返回空序列而不是 500；
- 监控自动派单、任务跑通、告警与事件单自动收敛、冷却抑制、人工派单、派单超时/任务停滞指标；
- 门禁 mutation 自检（已知坏变更必须拦截）；
- LLM 客户端 JSON 解析与错误回退；
- Kubernetes 适配器（结构化读、dry-run、写授权、读回对账、注入拒绝）；
- Kubernetes 自动 scale 链路端到端（4 → 8 副本，门禁全 PASS）；
- Kubernetes 滚动重启链路端到端（诊断 D3、门禁全 PASS）；
- Kubernetes canary 门禁（拉起、等待就绪、缩回 0）；
- Kubernetes 监控指标（ready_ratio）与告警触发；
- 策略门禁（内置规则拒绝、OPA 后端失败关闭）；
- 流量级灰度（Ingress 权重 steps、Prometheus 错误率、失败归零清理）；
- Istio VirtualService 权重写入与原始权重恢复；
- Argo Rollouts 重启/状态/中止链路；
- K8s G5 错误预算门禁（Prometheus/本地指标，缺数据失败关闭）；
- 多租户任务/产物/事件隔离与跨租户拒绝；
- 租户令牌鉴权（401/403、头令牌一致性、文件热重载）；
- CMDB 导入、拓扑、资产详情、影响面、checkpoint 新鲜度、状态历史与租户隔离；
- PyTorchJob/DCGM/NCCL 解析与训练快照同步；
- 节点自愈预检、checkpoint 保护、计划指纹、租约互斥、模拟与 fake kubectl 执行；
- K8s 资产对账（节点/GPU/Pod/PyTorchJob → CMDB，dry-run 与租户隔离）；
- HarnessStation CR → 工位文件（幂等、手写文件保护、--force、删除清理、CRD 缺失不误删、状态回写）；
- DCGM Prometheus 文本直采、GPU XID/ECC 故障升级；
- SQLite → PostgreSQL 全量迁移（dry-run、非空拒绝、--replace、序列续写与行数校验）；
- SLO 可用性、错误预算、多窗口燃烧率、无数据降级；
- 事件单按严重度老化升级（P3→P2、事件/发件箱/webhook、只升级一次）；
- 单写者租约：SQLite flock、PostgreSQL advisory lock、monitor 互斥；
- Redfish BMC 状态映射、CMDB 回写与状态历史、电源动作 dry-run/execute 白名单；
- 通知通道：webhook、PagerDuty trigger/resolve、飞书签名、部分通道失败隔离；
- Argo CD status/diff/sync/rollback、dry-run 默认、应用名/revision 校验；
- IB ibstat/perfquery 解析、NIC 匹配/创建、端口状态与计数器指标；
- RBAC 矩阵、令牌主体、OIDC HS256 与 RS256/JWKS 校验、篡改/未知 key/issuer/audience 拒绝、actor 取令牌身份；
- JSONL 导出、stdlib 压测；
- PostgreSQL 16 后端（方言翻译、事件链 advisory lock、端到端任务与产物检索）；
- OTLP/HTTP span 导出与游标去重；
- 保留期清理（审计资产不自动删除）；
- 沙箱执行、写白名单、超时、seccomp filter 生效（`/proc/self/status` 为 mode 2）；
- 端到端成功、R1 全自动、M0 影子、阶段审批、坏输入回炉升级、模式反事实回放。

## 边界（诚实清单）

- **不是**通用 K8s 运维产品：演示目标是 `demo/target` 的小服务，用来证明流程。接真实 K8s 需要写 `adapters/kubernetes` 和对应工具，门禁契约也要替换。
- 默认不调用 LLM：诊断师可选接 OpenAI 兼容接口，其余 Agent 仍是确定性规则实现；模型接入点、输出 schema 和门禁约束已经固定。
- 内置策略引擎是 JSON 规则 DSL；OPA/Rego 为可选后端（`policies/ops.rego`），OPA 不可用时失败关闭，但没有 OPA sidecar 的生产编排。
- Landlock 与 cgroup 是**运行期探测 + 尽力启用**。工位默认 `require_isolation: true`：缺少 Landlock / userns / seccomp 任一层时，**写操作直接拒绝**（`sandbox.refused`），不会静默降级成普通子进程；只有演示与 CI 工位显式设 `false`。注意 Windows 没有这三层，所以本机只能跑演示与测试，不能当作生产执行环境。
- 多租户是共享库的逻辑隔离（租户列 + ACL + 请求头/令牌/RBAC），不是物理隔离；没有独立租户数据库与独立工位凭证库。
- 运行库默认 SQLite，可选 PostgreSQL 16；迁移工具是停机窗口内的单向全量复制，没有在线双写、增量同步、连接池、读写分离或分布式队列。
- 控制面支持 `--ha` active/passive：SQLite 用 flock、PostgreSQL 用 advisory lock，standby 返回 503，`/readyz` 只让 leader 就绪；任务通过 `task_jobs` 持久队列由 worker 原子领取，可多 worker，但监视器的自动派单仍走 monitor 进程内执行器；没有外部队列系统。
- OIDC 支持 HS256 与 RS256/JWKS；敏感环境变量支持 `*_FILE` 挂载，但没有 JWKS key rotation 通知、mTLS、Vault/KMS 托管与自动密钥轮换审计。
- 提供了 Dockerfile、GitHub Actions 与 [deploy/e2e-kind.sh](deploy/e2e-kind.sh)，但当前环境没有运行中的 Docker daemon，真实 kind 安装回归尚未在本机执行；Helm 已通过 `helm lint` / `helm template`。CRD 控制器是轮询实现，不是 watch/informer，也没有被删资产回收。
- SLO 燃烧率基于本地采样计算，不是 Prometheus recording rules + 长期存储的多窗口多燃烧率告警体系。
- CMDB 由 JSON 清单、K8s operator 与 DCGM 直采共同填充，但没有交换机/存储自动发现；状态历史是变更流水（30 天保留），不是按分钟采样的指标时序。
- 日志归档是控制面本地 `log_lines` + 外部 Loki/Elasticsearch 外送；外送是单批游标重试，不替代专业日志平台的索引/分片/告警治理。通用故障推理是确定性签名排序，不是因果推断。跨系统工作流支持并行分支与滚动 DAG，但不做独立的人工任务节点（审批仍是步骤内的阶段）、子工作流嵌套或任意脚本 DAG；补偿是显式 `on_failure` 任务，不是自动事务回滚。设备发现覆盖 SNMP v2c 交换机身份、LLDP/CDP 邻居与 NetApp/Pure/通用 REST 存储阵列；存储字段映射是尽力而为，不覆盖全部厂商型号。工作流支持滚动 DAG、动态加节点、优先级排队与跨任务资源配额；优先级只在就绪队列中排序，不会强制终止正在执行的变更。取消会终止工具子进程并在阶段边界停止，但不会回滚已完成步骤；仍不支持动态删除节点/优先级反转保护。KMS 已适配 Vault Transit、AWS KMS、GCP KMS、Azure Key Vault；GCP/Azure 的密钥、IAM 与 OAuth 应用需在云上预配置，Azure RSA-OAEP 单条明文受密钥长度限制。自动轮换依赖 Monitor 进程或 `harness maintain` 定时器运行，不是独立调度服务。Redis 外部队列是派发层，DB 仍是事实来源，不提供跨队列的事务一致性。
- 节点自愈只做 cordon/drain/uncordon；BMC 提供独立的 Redfish 状态/电源适配器（手动、dry-run 默认），但不自动接入自愈流程，也不做 GPU reset、固件升级与备件更换。
- 通知支持 webhook/PagerDuty/飞书，但没有本地排班表、升级链编排与双向确认；这些仍由 PagerDuty/飞书侧配置。
- Argo CD 只覆盖单应用 status/diff/sync/rollback，没有 ApplicationSet、多集群 promotion、PR 创建或 Argo CD 项目级 RBAC。
- IB 是 `ibstat/perfquery` 快照导入，不直连 U FM/交换机，无 fabric 拓扑与计数器速率计算。
- 没有实现分布式状态存储；seccomp 是 deny-list（拒绝提权面），不是逐 syscall 的完整白名单，也没有按工具定制 profile。

## 与设计文档的对应

| 设计章节 | 实现 |
|---|---|
| 多模式控制权 | `modes.py`、工作台「控制权」 |
| 总管 + 并行子 Agent | `supervisor.py`、`agents.py` |
| 八层门禁 / 回炉 | `gates.py`、`supervisor._rework` |
| 产物登记/分类/归并/检索 | `artifacts.py` |
| 行为日志与四元组 | `events.py`、工作台「行为」 |
| 资产状态时序 | `cmdb_asset_status_history`、`harness cmdb --history`、工作台「资产」 |
| 带外 BMC | `bmc.py`、`harness bmc` |
| 工位与派单台账 | `stations/`、`dispatch.py`、工作台「台账」 |
| Linux 沙箱 | `sandbox.py`、`sandbox_exec.py` |
