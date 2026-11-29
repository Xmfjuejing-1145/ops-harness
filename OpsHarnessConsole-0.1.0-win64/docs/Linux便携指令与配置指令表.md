# OPS HARNESS — Linux 便携指令与配置指令表

- 版本：0.1.0
- 更新时间：2026-11-29
- 适用平台：Linux x86_64 / arm64（Python 3.11+）
- 覆盖范围：56 个 CLI 子命令、全部配置文件、HTTP API、systemd、Docker、Helm、备份/升级/排障
- 指令来源：`harness/cli.py`、`harness/server.py`、`deploy/`、`monitoring/`、`policies/`

约定：

- `<...>` 为需要替换的占位符，例如 `<task-id>`、`<station>`、`<token>`。
- 标注 **高风险** 的命令会修改生产或触发真实执行，执行前先读输出中的 `dry-run` / `plan`。
- 便携包命令统一写 `./run.sh <子命令>`；安装包命令统一写 `harness <子命令>`，两者参数完全一致。

---

## 0. 一分钟速查

| 目的 | 命令 |
|---|---|
| 环境自检 | `harness doctor` |
| 端到端演示 | `harness demo --preset M1` |
| 启动 Web/API | `harness serve --host 127.0.0.1 --port 8787` |
| 启动桌面 GUI | `harness gui` |
| 新建任务 | `harness run --station k8s-platform --objective "恢复 checkout 成功率" --preset M2` |
| 查看任务 | `harness ls` / `harness show <task-id>` |
| 审批 | `harness approve <task-id> --as alice --stage S6` |
| 接管 | `harness takeover <task-id> --as alice --reason "人工排查"` |
| 实时事件 | `harness events --task <task-id> --limit 200` |
| 审计链校验 | `harness chain` |
| 告警 | `harness alerts --state FIRING` |
| 资产 | `harness cmdb --assets` |
| 监控采集一次 | `harness monitor --once` |
| 服务状态 | `systemctl status ops-harness ops-harness-monitor ops-harness-maintain.timer` |
| 服务日志 | `journalctl -u ops-harness -u ops-harness-monitor -f` |
| 诊断适配器 | `harness diagnostics --station k8s-prod` |
| Vault 状态 | `harness vault --refresh` |
| 清理日志归档 | `harness gc --log-days 7 --apply` |
| 切换全托管 | `harness autonomy --mode managed`（新任务免审批） |
| 切回自选 | `harness autonomy --mode custom` |

---

## 1. 部署形态与进入方式

### 1.1 便携包（免安装，推荐现场排障）

```bash
# 解压到用户目录
mkdir -p ~/opt
tar -xzf dist/ops-harness-0.1.0-linux-x86_64.tar.gz -C ~/opt
cd ~/opt/ops-harness-0.1.0-linux-x86_64

# 依赖（GUI 需要 python3-tk 和中文字体）
sudo apt install python3 python3-tk fonts-wqy-microhei

# 自检
./run.sh doctor

# 桌面控制台（本机内嵌控制面，随机回环端口）
./run.sh gui

# Web/API 服务
./run.sh serve --host 127.0.0.1 --port 8787
```

便携模式默认把状态写到 `~/.local/share/ops-harness`。希望状态跟包放在一起时：

```bash
export HARNESS_HOME="$PWD/state"
export HARNESS_RUNTIME="/tmp/ops-harness-$UID"
export HARNESS_STATIONS="$PWD/stations"
./run.sh doctor
```

也可以给当前 shell 加别名：

```bash
alias harness="$HOME/opt/ops-harness-0.1.0-linux-x86_64/run.sh"
harness doctor
```

> 不要给 `run.sh` 建 `/usr/local/bin` 软链接：脚本按自身所在目录计算 `PYTHONPATH`，软链接会导致找不到模块。需要全局命令请用 `.deb` 或 `deploy/install.sh`。

### 1.2 Debian/Ubuntu 安装包

```bash
# 推荐用 apt 安装本地 deb，自动满足 python3-tk / 字体推荐依赖
sudo apt install ./dist/ops-harness_0.1.0_amd64.deb

# 验证
harness doctor
systemctl status ops-harness ops-harness-monitor ops-harness-maintain.timer
```

卸载（保留状态目录）：

```bash
sudo apt remove ops-harness
# 彻底清理（不可恢复）：
sudo rm -rf /var/lib/ops-harness
```

### 1.3 源码 + systemd 安装

```bash
sudo bash deploy/install.sh
```

可覆写变量：

```bash
sudo APP_DIR=/opt/ops-harness SERVICE_USER=ops PYTHON_BIN=/usr/bin/python3 \
  bash deploy/install.sh
```

脚本会做：创建服务用户、复制程序、生成 `/usr/local/bin/harness`、安装并启动 4 个 systemd 单元、安装桌面启动器。

### 1.4 Docker

```bash
docker build -t ops-harness:0.1.0 .
docker run -d --name ops-harness \
  -p 127.0.0.1:8787:8787 \
  -v ops-harness-state:/var/lib/ops-harness \
  -v "$PWD/stations:/app/stations:ro" \
  -e HARNESS_TENANT_TOKENS='{"default":"change-me"}' \
  ops-harness:0.1.0

docker logs -f ops-harness
```

镜像内已包含 kubectl；入口是 `python3 -m harness serve`。

### 1.5 Helm / Kubernetes

```bash
# 静态检查
helm lint deploy/helm/ops-harness
helm template harness deploy/helm/ops-harness -n ops-harness > /tmp/ops-harness.yaml

# 安装（release 名为 harness，Service 为 harness-ops-harness）
helm install harness deploy/helm/ops-harness -n ops-harness --create-namespace \
  --set auth.tenantTokens='{"default":"change-me"}'

# 本地访问
kubectl -n ops-harness port-forward svc/harness-ops-harness 8787:8787

# 升级 / 卸载
helm upgrade harness deploy/helm/ops-harness -n ops-harness
helm uninstall harness -n ops-harness
```

主要 values：

| 键 | 默认 | 说明 |
|---|---|---|
| `image.repository` / `image.tag` | `ops-harness` / `0.1.0` | 镜像 |
| `replicaCount` | `1` | 副本数；HA 时 ≥2 且必须用 PostgreSQL |
| `ha.enabled` | `false` | active/passive 选主；standby 返回 503 |
| `tls.enabled` | `false` | 控制面内置 HTTPS |
| `tls.existingSecret` | 空 | 含 `tls.crt` / `tls.key` 的 Secret |
| `tls.certKey` / `tls.keyKey` | `tls.crt` / `tls.key` | Secret 内键名 |
| `service.type` / `service.port` | `ClusterIP` / `8787` | 服务 |
| `persistence.enabled` / `size` | `true` / `10Gi` | PVC |
| `database.url` | 空 | 空 = PVC 内 SQLite；可填 PostgreSQL URL |
| `auth.existingSecret` | 空 | 引用已有 Secret |
| `auth.tenantTokens` | 空 | JSON：`{"tenant":"token"}` |
| `auth.oidcSecret` / `oidcJwks` / `oidcJwksUrl` | 空 | OIDC 认证 |
| `notify.webhookUrl` / `pagerdutyRoutingKey` / `feishuWebhook` | 空 | 通知 |
| `controller.enabled` | `false` | 监听 HarnessStation CRD |
| `monitor.enabled` / `interval` | `true` / `15` | 监控 |
| `maintain.enabled` / `schedule` | `true` / `*/15 * * * *` | 巡检 CronJob |
| `inventory.enabled` / `schedule` | `false` / `*/5 * * * *` | CMDB 对账 CronJob |
| `stations.dir` | 空 | 工位 JSON 目录 |
| `rbac.create` | `true` | 创建 ServiceAccount/RBAC |

TLS + HA：

```bash
kubectl -n ops-harness create secret tls harness-tls \
  --cert=tls.crt --key=tls.key

helm upgrade harness deploy/helm/ops-harness -n ops-harness \
  --set replicaCount=2 \
  --set database.url='postgresql://harness:pass@db:5432/harness' \
  --set ha.enabled=true \
  --set tls.enabled=true \
  --set tls.existingSecret=harness-tls
```

CRD 模式：

```bash
helm upgrade harness deploy/helm/ops-harness -n ops-harness --set controller.enabled=true
kubectl apply -f examples/harnessstation.yaml
kubectl get harnessstations -A
```

### 1.6 路径对照表

| 项目 | 路径 / 值 |
|---|---|
| 程序目录 | `/opt/ops-harness` |
| 命令 | `/usr/local/bin/harness` |
| 状态目录 | `/var/lib/ops-harness` |
| 运行目录 | `/run/ops-harness` |
| 数据库 | `/var/lib/ops-harness/harness.db` |
| 产物 | `/var/lib/ops-harness/artifacts` |
| 事件 JSONL | `/var/lib/ops-harness/events/events.jsonl` |
| 租户令牌文件 | `/var/lib/ops-harness/tenants.json` |
| 模型配置 | `/var/lib/ops-harness/llm.json` |
| 日志限制覆盖 | `/var/lib/ops-harness/log_limits.json` |
| 全局运行模式 | `/var/lib/ops-harness/autonomy.json` |
| 工位目录 | `/opt/ops-harness/stations` |
| 控制面服务 | `ops-harness.service` |
| 监控服务 | `ops-harness-monitor.service` |
| 巡检服务/定时器 | `ops-harness-maintain.service` / `.timer` |
| 默认 HTTP | `127.0.0.1:8787` |
| 可选 Unix socket | `/run/ops-harness/harness.sock` |
| GUI profile | `~/.config/ops-harness/console.json` |

---

## 2. 全局约定

### 2.1 公共参数

每个子命令都支持（放在子命令之后）：

| 参数 | 环境变量 | 默认 | 说明 |
|---|---|---|---|
| `--home DIR` | `HARNESS_HOME` | `~/.local/share/ops-harness` | 状态目录（DB/产物/事件/work） |
| `--runtime DIR` | `HARNESS_RUNTIME` | `/tmp/ops-harness-<uid>` | 锁/Unix socket 等运行时目录 |

示例：

```bash
harness run --home /srv/ops-harness/state --runtime /run/ops-harness \
  --station k8s-platform --objective "排查错误率" --preset M2
```

工位目录只由 `HARNESS_STATIONS` 控制，没有对应的 CLI 参数。

### 2.2 退出码

| 退出码 | 含义 |
|---|---|
| `0` | 成功；或 `gc` / `heal` 的 dry-run 计划可执行；`bench` 无错误 |
| `1` | 业务未达成：任务未成功、门禁/自检失败、计划未就绪、告警等 |
| `2` | 参数、配置、连接、依赖或权限错误（stderr 有具体原因） |

### 2.3 预设、风险、阶段、角色

预设（`--preset`，S0–S9 阶段的控制权）：

| 预设 | S0 | S1 | S2 | S3 | S4 | S5 | S6 | S7 | S8 | 适用 |
|---|---|---|---|---|---|---|---|---|---|---|
| `M0` 影子 | A | A | A | A | A | A | A | OFF | A | 上线前评估，不写生产 |
| `M1` 全流程 | A | A | A | A | A | A | A | A | A | R0/R1 白名单 |
| `M2` 共驾 | A | A | A | C | A | A | C | C | A | 默认生产 |
| `M3` 人工主导 | M | A | AS | M | M | A | C | M | A | 高风险 / 新人 |
| `M4` 应急 | M | AS | M | M | M | OFF | M | M | A | 事故旁路 |

`A`=AUTO，`C`=CONFIRM，`M`=MANUAL，`AS`=ASSIST，`OFF`=抑制执行。

全局默认运行模式（`$HARNESS_HOME/autonomy.json`）：

| 模式 | 行为 | 适用 |
|---|---|---|
| `custom` 自选（默认） | 按预设 + 风险下限；S3/S6/S7 可能等待审批 | 生产默认 |
| `managed` 全托管 | 新任务全部非 OFF 阶段 AUTO，跳过人工审批；门禁/读回/收敛仍执行；`M0` 仍不写生产 | 受控环境、预发、明确授权 |

```bash
harness autonomy                          # 查看当前默认
harness autonomy --mode managed           # 切换全托管（只影响新任务）
harness autonomy --mode custom            # 切回自选
harness run --station k8s-platform --objective "..." --autonomy custom  # 单任务覆盖
```

风险（`--risk`）：

| 等级 | 含义 |
|---|---|
| `R0` | 只读、无副作用 |
| `R1` | 低风险、可自动（预发/白名单） |
| `R2` | 生产变更，审批/发布至少 `CONFIRM` |
| `R3` | 高风险/不可逆，至少 `MANUAL`；只创建事件单，不自动执行 |

阶段：

| 阶段 | 职责 |
|---|---|
| S0 | 契约固化（目标、范围、不变量、验收、回滚） |
| S1 | 四路并行取证（状态/指标/日志/变更） |
| S2 | 假设、反证、处置阶梯 D0–D4 |
| S3 | StepGraph 计划 |
| S4 | 最小变更 Patch 与摘要 |
| S5 | 八层门禁与独立复核 |
| S6 | 审批/策略代批 |
| S7 | 令牌+租约校验、执行、读回对账 |
| S8 | 收敛校验，失败自动回滚 |
| S9 | 归档、去重、聚类、归并提案 |

角色（HTTP/令牌）：

| 角色 | 能力 |
|---|---|
| `viewer` | 只读 API、日志源列表（不含 journal） |
| `operator` | 建任务、CMDB/训练导入、告警确认、事件单关闭、采集 |
| `approver` | 审批、放行、接管、交还、取消、改阶段模式 |
| `admin` | 自愈执行、自动派单开关、聚类确认/拆分、模型配置、日志限制、未知写操作 |

### 2.4 环境变量总表

| 变量 | 默认 | 作用 |
|---|---|---|
| `HARNESS_HOME` | `~/.local/share/ops-harness` | 状态目录 |
| `HARNESS_RUNTIME` | `/tmp/ops-harness-<uid>` | 运行时目录 |
| `HARNESS_STATIONS` | `<repo>/stations` | 工位 JSON 目录 |
| `HARNESS_DB_URL` | 空 | PostgreSQL URL；空 = SQLite |
| `HARNESS_TENANT_TOKENS` | 空 | 租户令牌 JSON；优先于 `tenants.json` |
| `HARNESS_OIDC_SECRET` | 空 | OIDC HS256 共享密钥 |
| `HARNESS_OIDC_ISSUER` | 空 | OIDC issuer |
| `HARNESS_OIDC_AUDIENCE` | 空 | OIDC audience |
| `HARNESS_OIDC_JWKS` | 空 | 内联 JWKS（RS256） |
| `HARNESS_OIDC_JWKS_FILE` | 空 | JWKS 文件 |
| `HARNESS_OIDC_JWKS_URL` | 空 | JWKS URL |
| `HARNESS_HTTP_LOG` | 空 | 非空时打印 HTTP 访问日志 |
| `HARNESS_TLS_CERT` | 空 | 控制面 TLS 证书（PEM） |
| `HARNESS_TLS_KEY` | 空 | 控制面 TLS 私钥（PEM） |
| `HARNESS_TLS_CA` | 空 | GUI 连接自签 HTTPS 的 CA |
| `HARNESS_HA` | 空 | `1/true/yes` 启用控制面选主 |
| `HARNESS_VAULT_ADDR` | 空 | Vault 地址；设置后启用 KV 读取 |
| `HARNESS_VAULT_TOKEN` | 空 | Vault Token；支持 `HARNESS_VAULT_TOKEN_FILE` |
| `HARNESS_VAULT_KV_PATH` | `secret/data/ops-harness` | KV v1/v2 路径 |
| `HARNESS_VAULT_NAMESPACE` | 空 | Vault Enterprise namespace |
| `HARNESS_VAULT_INSECURE` | 空 | 实验环境跳过 TLS 校验 |
| `HARNESS_VAULT_TIMEOUT` | `3` | 读取超时（秒） |
| `HARNESS_MONITOR_CONFIG` | `<repo>/monitoring/monitor.json` | 监控配置 |
| `HARNESS_DCGM_URL` | 空 | DCGM exporter 地址 |
| `HARNESS_BMC_USER` | `root` | BMC 默认用户 |
| `HARNESS_BMC_PASSWORD` | 空 | BMC 密码（优先于命令行） |
| `HARNESS_ARGOCD` | `argocd` | Argo CD CLI 路径 |
| `HARNESS_ARGOCD_SERVER` | 空 | Argo CD 服务地址 |
| `HARNESS_ARGOCD_TOKEN` | 空 | Argo CD Token |
| `HARNESS_KUBECTL` | `kubectl` | kubectl 路径 |
| `HARNESS_JOURNALCTL` | `journalctl` | journalctl 路径 |
| `HARNESS_LOG_ROOTS` | 空 | 追加允许读取的日志根目录（`:` 分隔） |
| `HARNESS_LLM_ENABLED` | `0` | 启用模型诊断（优先于 `llm.json`） |
| `HARNESS_LLM_BASE_URL` | 空 | OpenAI 兼容端点 |
| `HARNESS_LLM_API_KEY` | 空 | 模型 Key |
| `HARNESS_LLM_MODEL` | `deepseek-chat` | 模型名 |
| `HARNESS_LLM_TIMEOUT` | `30` | 秒 |
| `HARNESS_LLM_RETRIES` | `2` | 重试次数 |
| `HARNESS_OTEL_ENABLED` | `0` | 启用 OTLP |
| `HARNESS_OTEL_ENDPOINT` | 空 | OTLP/HTTP 端点 |
| `HARNESS_OTEL_HEADERS` | 空 | `k=v,k2=v2` |
| `HARNESS_OTEL_SERVICE` | `ops-harness` | 服务名 |
| `HARNESS_OTEL_TIMEOUT` | `3` | 秒 |
| `HARNESS_WEBHOOK_URL` | 空 | 通用 webhook |
| `HARNESS_PAGERDUTY_ROUTING_KEY` | 空 | PagerDuty 路由键 |
| `HARNESS_PAGERDUTY_URL` | PagerDuty Events API | 覆写地址 |
| `HARNESS_FEISHU_WEBHOOK` | 空 | 飞书机器人 |
| `HARNESS_FEISHU_SECRET` | 空 | 飞书签名 |
| `HARNESS_GUI_URL` | 空 | Win10/GUI 无 profile 时的默认控制面 |
| `HARNESS_TENANT` | `default` | GUI/HTTP 默认租户 |
| `HARNESS_TOKEN` | 空 | GUI/CLI 默认令牌 |
| `HARNESS_GUI_PROFILE` | 空 | GUI profile 路径 |
| `HARNESS_TEST_POSTGRES` | 空 | 仅测试用 PostgreSQL URL |

> `HARNESS_BMC_URL` / `HARNESS_PROMETHEUS_URL` 只出现在 GUI 生成的示例脚本里，服务端不读取；BMC 用 `--url`，Prometheus 写在工位 JSON 的 `error_budget` / `traffic_canary` 中。

### 2.5 配置优先级

- 目录：CLI `--home/--runtime` > 环境变量 > 默认值。
- GUI 连接：命令行 > profile > 环境变量 > 默认值。
- 模型：内置默认 < `$HARNESS_HOME/llm.json` < `HARNESS_LLM_*` 环境变量。
- 日志限制：内置默认 < 工位 `logs.limits` < `$HARNESS_HOME/log_limits.json`。
- 认证：`HARNESS_TENANT_TOKENS`（设置后完全替代）> `$HARNESS_HOME/tenants.json`。
- 通知：`monitor.json` 中的显式值 > 同名 `HARNESS_*` 环境变量。
- 运行模式：全局默认只在新任务创建时读取并固化到 `tasks.autonomy`；之后切换不影响已有任务。

---

## 3. 指令表（全部 56 个子命令）

### 3.1 初始化与自检

| 命令 | 关键参数 | 说明 |
|---|---|---|
| `harness init` | 公共参数 | 创建状态目录，输出内核能力与 `home` |
| `harness doctor` | 公共参数 | 能力、降级项、沙箱自检、事件链校验 |
| `harness selfcheck` | `--station <id>`、`--json` | 注入已知坏变更，验证门禁必须拦截 |
| `harness autonomy` | `--mode custom\|managed` | 查看/设置全局默认运行模式；只影响新任务 |
| `harness diagnostics` | `--station <id>` | 运行工位 `diagnostics` 的网络/存储/数据库/HTTP 只读探测 |
| `harness vault` | `--refresh` | 查看 Vault KV 状态与 key 名（不打印值） |
| `harness kms` | `--status`、`--set NAME`、`--value`、`--get NAME`、`--list`、`--delete NAME`、`--rewrap`、`--rotate-key`、`--rotate-if-due` | Vault Transit / AWS / GCP / Azure KMS 加密密钥库与定时轮换；`secret_env` 自动回退读取，见 4.14 |
| `harness policy` | `--file policies/policy.json` | 显示生效的策略后端与规则 |
| `harness gc` | `--apply`、`--metrics-days 7`、`--log-days 7` | 按保留期清理（含日志归档）；默认 dry-run |

```bash
harness doctor
harness selfcheck --station k8s-platform
harness policy --file policies/policy.json
harness gc                      # 先看计划
harness gc --apply              # 真正清理
```

### 3.2 任务执行与查看

| 命令 | 关键参数 | 说明 |
|---|---|---|
| `harness run` | `--station`、`--objective`、`--preset`、`--risk`、`--target`、`--approve`、`--approver`、`--autonomy custom\|managed`、`--json` | 新建并执行任务；`--target` 覆写目标目录（谨慎） |
| `harness demo` | `--preset`、`--approver`、`--autonomy custom\|managed`、`--json` | 内置 checkout 演示，自动完成审批链 |
| `harness ls` | `--limit 20` | 最近任务 |
| `harness show` | `<task-id>`、`--json` | 任务详情（阶段/门禁/变更/诊断/收敛） |
| `harness events` | `--task`、`--after`、`--limit 200` | 事件链（seq/时间/动作/摘要哈希） |
| `harness replay` | `<task-id>`、`--limit 500` | 只读时间线回放 |
| `harness chain` | `--task` | 校验哈希链与四元组完整率 |
| `harness search` | `<query>`、`--kind`、`--task`、`--limit 30` | 产物全文检索 |
| `harness artifacts` | `--limit 30` | 产物列表与统计 |
| `harness clusters` | `--propose`、`--confirm <id>`、`--split <cluster> <artifact>`、`--threshold 0.9`、`--as`、`--no-case` | 归并提案/确认/拆分 |
| `harness shadow` | `<task-id>`、`--preset`、`--risk`、`--json` | 在变更前副本上做模式反事实回放 |
| `harness workflow` | `--file`、`--execute`、`--resume <run-id>`、`--status <run-id>`、`--cancel <run-id> --reason`、`--add-step <run-id> --step-file`、`--list`、`--approve`、`--autonomy custom\|managed`、`--limit` | 跨工位依赖编排；默认只校验并打印计划，`--execute` 才建任务；失败执行 `on_failure` 补偿；运行/等待审批时可追加步骤 |
| `harness triage` | 公共参数 | 分诊：未回执/停滞/优先级 |
| `harness watchdog` | 公共参数 | 守夜人：停滞、异常、过期令牌 |
| `harness eval` | 公共参数 | 评估：产物质量/归并效果 |
| `harness maintain` | `--threshold 0.9` | watchdog + triage + 聚类 + eval，产出巡检报告 |

```bash
harness run --station k8s-platform --objective "恢复 checkout 成功率至 99.5% 以上" --preset M2
harness run --station checkout-staging --objective "自动修复预发错误率" --preset M1 --approve
harness show <task-id>
harness events --task <task-id> --limit 200
harness replay <task-id>
harness shadow <task-id> --preset M0
harness workflow --file examples/workflow-release.json
harness workflow --file examples/workflow-release.json --execute --approve
harness workflow --resume wf-01M8... --approve
harness workflow --cancel wf-01M8... --reason "变更窗口关闭"
harness workflow --add-step wf-01M8... --step-file examples/workflow-step.json
harness workflow --list
harness clusters --propose
harness clusters --confirm <cluster-id> --as alice
harness maintain
```

### 3.3 控制权与审批

| 命令 | 关键参数 | 说明 |
|---|---|---|
| `harness approve` | `<task-id>`、`--as`、`--stage S3\|S4\|S6`、`--decision approved\|rejected`、`--no-run` | 记录审批；默认继续推进 |
| `harness release` | `<task-id>`、`--as` | S7 为 MANUAL 时人工执行发布 |
| `harness cancel` | `<task-id>`、`--as` | 取消任务 |
| `harness takeover` | `<task-id>`、`--as`、`--reason` | 在检查点接管控制权 |
| `harness handback` | `<task-id>`、`--as`、`--note` | 交回；环境漂移会转人工 |
| `harness mode` | `<task-id>`、`--stage`、`--mode`、`--action set\|tighten\|relax`、`--reason`、`--ttl 30m`、`--as` | 改阶段模式；`tighten` 零摩擦，`relax` 需授权 |

```bash
harness approve <task-id> --as alice --stage S6
harness approve <task-id> --as alice --decision rejected --no-run
harness takeover <task-id> --as alice --reason "怀疑上游限流"
harness handback <task-id> --as alice --note "已确认指标恢复"
harness mode <task-id> --stage S7 --action tighten --as alice
harness mode <task-id> --stage S3 --action relax --mode AUTO --reason "低风险预发" --ttl 30m --as alice
```

> S6/S7 不允许单阶段放宽；R2 的审批/发布至少 CONFIRM，R3 至少 MANUAL。

### 3.4 服务、界面与监控

| 命令 | 关键参数 | 说明 |
|---|---|---|
| `harness serve` | `--host`、`--port 8787`、`--unix <path>`、`--no-monitor`、`--monitor-interval`、`--tls-cert`、`--tls-key`、`--ha`、`--no-worker` | 启动 Web/API；TLS 最低 1.2；`--ha` 启用 active/passive 选主；默认内置任务 worker，`--no-worker` 关闭 |
| `harness worker` | `--interval 0.5`、`--lease 300` | 独立任务 worker：从 `task_jobs` 取任务执行；多副本可共享 PostgreSQL |
| `harness gui` | `--url`、`--embedded`、`--profile`、`--station`、`--operator`、`--tenant`、`--token`、`--tls-ca`、`--interval 5`、`--host`、`--port`、`--no-monitor` | 桌面控制台；HTTPS 自签证书用 `--tls-ca` 或配置页 CA 文件 |
| `harness monitor` | `--once`、`--interval`、`--config`、`--no-auto` | 采集/告警/自动派单循环；`--once` 单轮 |
| `harness logship` | `--status`、`--force` | 查看/执行日志外送（Loki 或 Elasticsearch），见 4.12 |
| `harness alerts` | `--state OK\|PENDING\|FIRING\|RESOLVED`、`--ack <id>`、`--as`、`--limit`、`--json` | 告警列表/确认 |
| `harness incidents` | `--status`、`--limit`、`--json` | 事件单列表 |
| `harness metrics` | `[name]`、`--limit 120`、`--window 3600` | 指标名称/时序/聚合 |
| `harness slo` | `--window 3600`、`--target 0.995` | SLO 可用性、燃烧率、错误预算 |
| `harness bench` | `--url`、`--requests 200`、`--concurrency 8`、`--method GET`、`--tenant`、`--token`、`--timeout` | HTTP 压测冒烟，非 2xx 计入错误率 |

```bash
harness serve --host 127.0.0.1 --port 8787
harness serve --unix /run/ops-harness/harness.sock --no-monitor
harness serve --host 0.0.0.0 --tls-cert /etc/ops-harness/tls/tls.crt \
  --tls-key /etc/ops-harness/tls/tls.key
harness serve --host 0.0.0.0 --ha --tls-cert ... --tls-key ...
harness gui --url https://10.0.0.12:8787 --tenant default \
  --token "$HARNESS_TOKEN" --tls-ca /etc/ops-harness/ca.pem
harness monitor --once
harness monitor --interval 15 --no-auto
harness alerts --state FIRING
harness alerts --ack <alert-id> --as alice
harness metrics svc.error_rate --window 3600
harness slo --window 3600 --target 0.995
harness bench --url http://127.0.0.1:8787/api/auth --requests 100
```

### 3.5 资产、设备与外部系统

| 命令 | 关键参数 | 说明 |
|---|---|---|
| `harness cmdb` | `--file`、`--assets`、`--kind`、`--status`、`--q`、`--limit`、`--asset`、`--history`、`--since`、`--topology`、`--depth`、`--impact`、`--impact-job`、`--max-age`、`--tenant` | CMDB 导入/查询/拓扑/影响面/checkpoint 新鲜度 |
| `harness training` | `--file <snapshot.json>`、`--tenant` | 同步 PyTorchJob/DCGM 训练快照 |
| `harness heal` | `--node`、`--tenant`、`--max-age 3600`、`--force`、`--station`、`--execute`、`--simulate`、`--actor`、`--reason` | 自愈计划；默认只输出计划 |
| `harness controller` | `--station-dir`、`--interval`、`--force` | 监听 HarnessStation CRD 并生成工位 JSON |
| `harness operator` | `--station`、`--tenant`、`--dry-run`、`--interval` | K8s 节点/GPU/训练作业对账进 CMDB |
| `harness dcgm` | `--url`、`--interval`、`--timeout`、`--tenant` | 抓取 DCGM exporter 指标 |
| `harness bmc` | `--url`、`--system`、`--node`、`--tenant`、`--user`、`--password`、`--insecure`、`--timeout`、`--reset On\|ForceOff\|GracefulShutdown\|ForceRestart\|PowerCycle`、`--execute` | Redfish 扫描；`--reset` 需 `--execute` 才真执行 |
| `harness argocd` | `--app`、`--diff`、`--sync`、`--rollback <rev>`、`--prune`、`--execute`、`--server`、`--insecure`、`--timeout` | status/diff/sync/rollback；默认 dry-run |
| `harness ib` | `--ibstat <file>`、`--perfquery <file>`、`--tenant`、`--no-create` | 解析 IB/RDMA 输出并更新 CMDB/指标 |
| `harness discover` | `--snmp <host>`、`--community`、`--port 161`、`--timeout 2`、`--retries 1`、`--tenant`、`--environment`、`--neighbors`、`--import` | SNMP v2c 只读发现交换机（sysDescr/sysName/接口数/uptime）；`--neighbors` 走 LLDP/CDP；`--import` 写入 CMDB 与 `lldp` 关系 |
| `harness storage` | `--file`、`--station`、`--name`、`--tenant`、`--import` | 读取 NetApp/Pure/通用 REST 存储阵列，归一化为 CMDB `storage` 资产，见 4.15 |

```bash
harness cmdb --file examples/cmdb-inventory.json
harness cmdb --assets --kind node
harness cmdb --asset node-a01-01
harness cmdb --topology cluster-gpu-prod --depth 3
harness cmdb --impact node-a01-01
harness cmdb --impact-job job-llm-7b-pretrain --max-age 3600
harness training --file examples/training-snapshot.json

harness heal --node node-a01-01
harness heal --node node-a01-01 --execute --station k8s-platform --reason "GPU 掉卡"
harness heal --node node-a01-01 --execute --simulate

harness controller --station-dir stations --interval 30
harness operator --dry-run
harness operator --station k8s-platform --interval 60

harness dcgm --url http://dcgm-exporter:9400/metrics --interval 15
harness bmc --url https://bmc-01.example.com --node node-a01-01
harness bmc --url https://bmc-01.example.com --node node-a01-01 --reset GracefulShutdown --execute
harness argocd --app checkout
harness argocd --app checkout --diff
harness argocd --app checkout --sync --execute
harness argocd --app checkout --rollback 12 --execute
harness ib --ibstat /var/tmp/ibstat.txt

harness discover --snmp 10.0.0.2
harness discover --snmp 10.0.0.2 --neighbors
harness discover --snmp 10.0.0.2 --community "$HARNESS_SNMP_COMMUNITY" \
  --neighbors --environment prod-a --import

harness storage --file examples/storage-arrays.json
harness storage --file examples/storage-arrays.json --import
harness storage --station k8s-prod --name netapp-prod-01 --import
```

### 3.6 数据、导出与迁移

| 命令 | 关键参数 | 说明 |
|---|---|---|
| `harness export` | `--kind events\|metrics\|cmdb`、`--out <file>`、`--since`、`--tenant`、`--limit 100000` | 导出 JSONL |
| `harness migrate` | `--sqlite <db>`、`--to postgresql://...`、`--replace`、`--dry-run`、`--batch 500` | SQLite → PostgreSQL |
| `harness llm` | `"<prompt>"` | 探测模型端点并返回 JSON |
| `harness otel` | `--limit 500` | 手动 flush 事件到 OTLP/HTTP |

```bash
harness export --kind events --out /var/backups/events.jsonl --since 2026-11-01
harness export --kind metrics --out /var/backups/metrics.jsonl --limit 50000
harness export --kind cmdb --out /var/backups/cmdb.jsonl

harness migrate --sqlite /var/lib/ops-harness/harness.db \
  --to postgresql://harness:pass@db:5432/harness --dry-run
harness migrate --sqlite /var/lib/ops-harness/harness.db \
  --to postgresql://harness:pass@db:5432/harness

harness llm "分析 checkout 错误率"
harness otel --limit 500
```

---

## 4. 配置文件与配置指令

### 4.1 工位 `stations/<id>.json`

常用字段：

| 字段 | 示例 | 说明 |
|---|---|---|
| `id` | `k8s-platform` | 工位 ID，文件名通常一致 |
| `name` / `description` / `owner` | 文本 | 展示信息 |
| `environment` | `prod-a` | 环境 |
| `tenant` | `default` | 租户 |
| `preset` / `risk` | `M2` / `R2` | 默认自治与风险 |
| `target_root` | `/var/lib/ops-harness/work/k8s-platform` | 目标目录 |
| `seed` | `false` | 是否复制演示模板到 work |
| `target_kind` | `kubernetes` / `svc` | 目标类型 |
| `kubernetes` | `{"kubectl":"/usr/bin/kubectl","context":"prod-a","namespace":"shop","kubeconfig":"/etc/ops-harness/kubeconfig","timeout_s":30}` | K8s 连接 |
| `workload` | `{"resource":"deployment","name":"checkout","min_replicas":8,"max_replicas":20}` | 工作负载范围 |
| `allowed_scope` | `["state.json"]` | 允许修改的范围（文件类目标） |
| `allowed_targets` | `["deployment/prod-a/shop/checkout"]` | 目标白名单 |
| `canary` | `{"enabled":true,"deployment":"checkout-canary","replicas":1,"observation_s":10}` | 工作负载灰度 |
| `traffic_canary` | `{"enabled":true,"provider":"nginx","ingress":"checkout","steps":[10,50],...}` | 流量灰度（NGINX/Istio） |
| `release` | `{"strategy":"argo","rollout":"checkout","timeout_s":120}` | Argo Rollouts |
| `error_budget` | `{"enabled":true,"max_error_rate":0.01,"window_s":300,...}` | G5 错误预算 |
| `invariants` / `rollback_condition` | 文本/数组 | 契约与回滚条件 |
| `freeze_windows` | 数组 | 变更冻结窗口 |
| `monitor` | `{"enabled":true,"interval_s":15}` | 该工位监控开关 |
| `policy_file` | `policies/policy.json` | 策略文件 |
| `log_roots` | `["/var/log/shop"]` | 文件日志允许根目录 |
| `logs.limits` | 见 4.5 | 运行日志上下限/超时 |
| `logs.collect` | `{"enabled":true,"interval_s":60,"tail":500,"retention_days":7}` | 本地日志归档采集 |
| `logs.sources` | 见下 | kubectl/journal/file 日志源 |
| `diagnostics` | `{"network":...,"storage":...,"database":...,"http":...}` | S1 只读诊断适配器，见 4.5 |
| `storage_arrays` | `[{"name":"netapp-01","vendor":"netapp","url":"https://...","token_env":"HARNESS_STORAGE_TOKEN"}]` | 存储阵列 REST 发现配置，见 4.15 |

最小示例：

```json
{
  "id": "k8s-platform",
  "name": "Kubernetes 生产工位",
  "tenant": "default",
  "environment": "prod-a",
  "preset": "M2",
  "risk": "R2",
  "target_kind": "kubernetes",
  "kubernetes": {
    "kubectl": "/usr/bin/kubectl",
    "context": "prod-a",
    "namespace": "shop"
  },
  "workload": { "resource": "deployment", "name": "checkout",
                "min_replicas": 8, "max_replicas": 20 },
  "allowed_targets": ["deployment/prod-a/shop/checkout"],
  "log_roots": ["/var/log/shop"],
  "logs": {
    "limits": { "max_tail": 5000, "default_tail": 300, "timeout_s": 15 },
    "sources": [
      { "id": "checkout", "kind": "kubectl", "namespace": "shop",
        "selector": "app=checkout", "container": "checkout" },
      { "id": "checkout-file", "kind": "file",
        "path": "/var/log/shop/checkout.log" },
      { "id": "kubelet", "kind": "journal", "unit": "kubelet" }
    ]
  }
}
```

配置指令：

```bash
# 从示例复制并编辑
sudo install -m 0644 examples/k8s-prod.station.json /opt/ops-harness/stations/k8s-prod.json
sudoedit /opt/ops-harness/stations/k8s-prod.json

# JSON 语法校验
python3 -m json.tool /opt/ops-harness/stations/k8s-prod.json > /dev/null && echo OK

# 查看控制面识别到的工位
curl -fsS http://127.0.0.1:8787/api/site | python3 -m json.tool

# 用新工位跑任务
harness run --station k8s-prod --objective "检查副本数" --preset M2
```

> 工位文件按需读取，对新任务/下一次采集生效；无需重启控制面。CRD 模式由 `harness controller` 生成工位 JSON。

### 4.2 监控 `monitoring/monitor.json`

| 字段 | 默认 | 说明 |
|---|---|---|
| `interval_s` | `15` | 采集间隔 |
| `retention_days` | `7` | 指标保留 |
| `auto_dispatch` | `true` | 自动派单 |
| `max_auto_tasks_per_hour` | `4` | 每小时自动任务上限 |
| `cooldown_s` | `300` | 冷却 |
| `stall_s` | `900` | 任务停滞阈值 |
| `host_metrics` | `true` | 主机指标 |
| `webhook_url` | 空 | 通用通知 |
| `pagerduty_routing_key` / `pagerduty_url` | 空 / Events API | PagerDuty |
| `feishu_webhook` / `feishu_secret` | 空 | 飞书 |
| `dcgm_url` | 空 | GPU 指标 |
| `escalation` | `{"P0":300,...}` | 升级时间 |
| `targets` | 工位列表 | 监控目标 |
| `rules[]` | 见文件 | `id/name/metric/op/threshold/for_s/severity/auto_dispatch/station/preset/risk/objective/cooldown_s` |

```bash
sudoedit /opt/ops-harness/monitoring/monitor.json
harness monitor --once --config /opt/ops-harness/monitoring/monitor.json
sudo systemctl restart ops-harness-monitor
```

### 4.3 策略 `policies/policy.json`

规则结构：

```json
{
  "id": "replicas-within-workload-cap",
  "when": { "station.target_kind": "kubernetes", "change.change_kind": "scale" },
  "assert": { "path": "change.args.replicas", "op": "<=",
              "value_from": "station.workload.max_replicas" },
  "message": "replicas exceeds workload max_replicas"
}
```

支持的 `op`：`absent`、`present`、`==`、`!=`、`<=`、`>=`、`<`、`>`、`in`、`subset_of`、`matches`。`value_from` 可引用 `station.*`、`contract.*` 等上下文。

```bash
harness policy --file policies/policy.json
# 修改后无需重启：门禁每次按工位 policy_file 读取
```

### 4.4 模型 `$HARNESS_HOME/llm.json`

GUI：`配置 → 模型 / LLM`，填写后保存（admin）。文件权限 0600，API/界面只显示脱敏 Key。

```json
{
  "enabled": true,
  "base_url": "https://api.deepseek.com/v1",
  "api_key": "sk-REPLACE_ME",
  "model": "deepseek-chat",
  "timeout_s": 30,
  "max_retries": 2
}
```

```bash
# GUI 方式：打开控制台 → 配置 → 模型 / LLM → 保存到控制面
harness gui

# API 方式（admin）
TOKEN=change-me
curl -fsS -X POST http://127.0.0.1:8787/api/llm/config \
  -H "X-Harness-Token: $TOKEN" -H "Content-Type: application/json" \
  -d '{"enabled":true,"base_url":"https://api.deepseek.com/v1",
       "api_key":"sk-REPLACE_ME","model":"deepseek-chat"}'

# 查看（Key 脱敏）
curl -fsS -H "X-Harness-Token: $TOKEN" http://127.0.0.1:8787/api/llm/config

# 探测
harness llm "输出 {\"ok\": true}"
```

环境变量优先于文件；被环境变量覆盖的字段会在 GUI 状态栏标注。

### 4.5 运行日志：限制、归档与诊断

**限制**：工位 `logs.limits` 是基线，`$HARNESS_HOME/log_limits.json` 是控制面本机覆盖（GUI/API 写入）。

```json
{
  "version": 1,
  "stations": {
    "k8s-prod": {
      "min_tail": 1,
      "max_tail": 5000,
      "default_tail": 300,
      "max_grep_chars": 200,
      "timeout_s": 15,
      "max_output_mb": 4,
      "max_file_mb": 4
    }
  }
}
```

| 字段 | 默认 | 安全范围 |
|---|---|---|
| `min_tail` | `1` | 1–10000 |
| `max_tail` | `2000` | 1–100000 |
| `default_tail` | `200` | ≥ `min_tail` |
| `max_grep_chars` | `200` | 0–2000 |
| `timeout_s` | `10` | 1–120 |
| `max_output_mb` | `2` | 0.0625–64 |
| `max_file_mb` | `2` | 0.0625–64 |

```bash
# GUI：配置 → 日志限制 → 读取 / 保存覆盖 / 清除覆盖
# API：
curl -fsS "http://127.0.0.1:8787/api/logs/limits?station=k8s-prod" \
  -H "X-Harness-Token: $TOKEN"

curl -fsS -X POST http://127.0.0.1:8787/api/logs/limits \
  -H "X-Harness-Token: $TOKEN" -H "Content-Type: application/json" \
  -d '{"station":"k8s-prod","limits":{"max_tail":5000,"timeout_s":15}}'

# 清除覆盖
curl -fsS -X POST http://127.0.0.1:8787/api/logs/limits \
  -H "X-Harness-Token: $TOKEN" -H "Content-Type: application/json" \
  -d '{"station":"k8s-prod","reset":true}'
```

**日志归档**：工位开启 `logs.collect` 后，Monitor 按间隔采集到 `log_lines`（SQLite/PostgreSQL）。

```json
"logs": {
  "collect": {"enabled": true, "interval_s": 60, "tail": 500, "retention_days": 7},
  "sources": [ ... ]
}
```

```bash
# GUI：运行日志 → 查归档
curl -fsS -H "X-Harness-Token: $TOKEN" \
  "http://127.0.0.1:8787/api/logs/archive?source=k8s-prod/checkout&grep=ERROR&limit=200"
curl -fsS -H "X-Harness-Token: $TOKEN" \
  http://127.0.0.1:8787/api/logs/archive/stats

# 手动触发采集
curl -fsS -X POST -H "X-Harness-Token: $TOKEN" -H "Content-Type: application/json" \
  -d '{"force":true}' http://127.0.0.1:8787/api/logs/archive/collect

# 保留期清理（默认 dry-run）
harness gc --log-days 7
harness gc --log-days 7 --apply
```

> 时间戳日志按 `source + timestamp + text` 去重并持久化游标；无时间戳按 `source + text` 去重。归档是控制面本地存储，不是 ELK/Loki。

**诊断适配器**：S1 会额外采集网络/存储/数据库/HTTP 只读快照；工位声明 `storage_arrays` 时还会读取存储阵列 REST 证据。依赖失败时 S2 把 D2–D4 降为 D0，并进入通用故障推理的对应类别。

```json
"diagnostics": {
  "enabled": true,
  "network": {"interfaces": true, "neighbors": true, "listeners": true,
               "hosts": ["db:5432"], "dns": ["api.internal"]},
  "storage": {"paths": ["/var/lib/ops-harness"], "discover": true},
  "database": [{"name": "main", "host": "db", "port": 5432, "dsn_env": "HARNESS_DB_URL"}],
  "http": [{"name": "api", "url": "https://api.internal/healthz"}]
}
```

```bash
harness diagnostics --station k8s-prod
```

S2 还会运行**通用故障推理**（`harness/faults.py`）：对服务日志、归档日志与诊断结果做签名匹配，输出按置信度排序的根因候选、支撑片段、反证和处置建议（OOM、磁盘满、DNS、连接拒绝/超时、TLS、时钟偏移、fd 耗尽、崩溃循环、镜像拉取、权限、连接池、死锁、限流、探针失败、配置错误、上游 5xx、驱逐等）。它只做建议，不改变确定性规则的最终动作；结果在 `harness show <task-id> --json` 的 `result.diagnosis.generic`。

### 4.6 认证 `$HARNESS_HOME/tenants.json`

三种写法（互斥使用一种）：

```json
{"team-a": "token-a"}
```

```json
{"users": {"alice": {"token": "token-a", "tenant": "team-a", "role": "operator"}}}
```

```json
{"principals": [{"id": "alice", "token": "token-a", "tenant": "team-a", "role": "admin"}]}
```

```bash
sudo install -d -m 0755 /var/lib/ops-harness
sudo install -m 0600 /dev/null /var/lib/ops-harness/tenants.json
sudoedit /var/lib/ops-harness/tenants.json
# 文件修改自动热加载；用环境变量时需重启服务
```

请求头：

```bash
curl -H "X-Harness-Token: token-a" -H "X-Harness-Tenant: team-a" \
  http://127.0.0.1:8787/api/me
```

### 4.7 GUI profile `~/.config/ops-harness/console.json`

```json
{
  "url": "http://10.0.0.12:8787",
  "tenant": "default",
  "token": "REPLACE_ME",
  "station": "k8s-platform",
  "operator": "alice",
  "embedded": false,
  "devices": {
    "bmc_url": "https://bmc-01.example.com",
    "bmc_user": "root",
    "bmc_password": "",
    "dcgm_url": "http://dcgm-exporter:9400/metrics",
    "prometheus_url": "http://prometheus:9090",
    "k8s_context": "prod-a"
  }
}
```

文件权限 0600。Win10 路径为 `%APPDATA%\ops-harness\console.json`。

### 4.8 CMDB 清单与训练快照

CMDB 清单：

```json
{
  "assets": [
    {"id": "node-a01-01", "kind": "node", "name": "node-a01-01",
     "parent_id": "rack-a01", "environment": "prod-a", "status": "ok",
     "labels": {"pool": "train"}, "attrs": {"ip": "10.20.1.11", "gpu_count": 4}}
  ],
  "relations": [
    {"src": "node-a01-01", "relation": "runs", "dst": "job-llm-7b-pretrain"}
  ],
  "jobs": [
    {"id": "job-llm-7b-pretrain", "name": "llm-7b-pretrain", "gpus": 8,
     "nodes": ["node-a01-01"], "state": "running"}
  ],
  "checkpoints": [
    {"job": "job-llm-7b-pretrain", "at": "2026-11-29T03:05:00Z",
     "uri": "s3://ckpt/llm-7b/step-48300"}
  ]
}
```

`kind` 支持：`cluster`、`rack`、`node`、`gpu`、`nic`、`switch`、`storage`。

```bash
harness cmdb --file examples/cmdb-inventory.json
harness training --file examples/training-snapshot.json
curl -X POST http://127.0.0.1:8787/api/cmdb/import -d @examples/cmdb-inventory.json -H "Content-Type: application/json"
```

### 4.9 HTTP API 索引

认证：`X-Harness-Token` 或 `Authorization: Bearer <token>`；租户：`X-Harness-Tenant`。认证关闭时无需头。

| 方法 | 路径 | 权限 | 用途 |
|---|---|---|---|
| GET | `/healthz` | 公开 | 存活探针，始终 200 |
| GET | `/readyz` | 公开 | 就绪探针，仅 leader 200 |
| GET | `/api/auth` | 公开 | 认证是否启用 |
| GET | `/api/me` | viewer | 当前身份 |
| GET | `/api/capabilities` | viewer | 内核能力 |
| GET | `/api/site` | viewer | 工位/工具/路径 |
| GET | `/api/stats` | viewer | 总览统计 |
| GET | `/api/tasks?limit=` | viewer | 任务列表 |
| GET | `/api/tasks/{id}` | viewer | 任务详情 |
| GET | `/api/tasks/{id}/modes` | viewer | 阶段模式/令牌/变更 |
| GET | `/api/events?task=&after=&limit=` | viewer | 事件 |
| GET | `/api/chain` | viewer | 哈希链 |
| GET | `/api/quartet?task=` | viewer | 四元组 |
| GET | `/api/artifacts?q=&kind=&task=&service=&limit=` | viewer | 产物检索 |
| GET | `/api/artifacts/{id}` | viewer | 产物详情 |
| GET | `/api/artifacts/{id}/raw` | viewer | 原始内容 |
| GET | `/api/cmdb/summary?max_age=` | viewer | CMDB 汇总 |
| GET | `/api/cmdb/assets?kind=&q=&status=&limit=` | viewer | 资产 |
| GET | `/api/cmdb/assets/{id}` | viewer | 资产详情+历史 |
| GET | `/api/cmdb/topology?root=&depth=` | viewer | 拓扑 |
| GET | `/api/cmdb/impact?asset=&job=&max_age=` | viewer | 影响面 |
| GET | `/api/heal/plan?node=&force=&station=&max_age=` | viewer | 自愈计划 |
| GET | `/api/logs/sources` | viewer | 日志源（journal 仅 admin） |
| GET | `/api/logs?source=&tail=&grep=&since=` | viewer | 读取日志尾部 |
| GET | `/api/logs/limits?station=` | viewer | 工位日志限制 |
| GET | `/api/logs/archive?source=&grep=&level=&since=&limit=` | viewer | 查询日志归档 |
| GET | `/api/logs/archive/stats` | viewer | 归档统计 |
| POST | `/api/logs/archive/collect` | admin | 手动触发归档采集 |
| GET | `/api/logs/ship/status` | viewer | 日志外送状态/游标/滞后条数 |
| POST | `/api/logs/ship/run` | admin | 手动外送一批（`{"force":true}`） |
| GET | `/api/workflows?limit=` | viewer | 工作流运行列表 |
| GET | `/api/workflows/{id}` | viewer | 工作流状态/步骤/待审批任务 |
| POST | `/api/workflows/{id}/cancel` | approver | 中止工作流并取消未终态任务 |
| POST | `/api/workflows/{id}/steps` | approver | 向运行/等待审批的工作流追加一步；body 为步骤对象 |
| GET | `/api/autonomy` | admin | 全局默认运行模式 |
| POST | `/api/autonomy` | admin | 设置 `custom` / `managed` |
| GET | `/api/llm/config` | admin | 模型配置（Key 脱敏） |
| GET | `/api/monitor` | viewer | 监控/告警/事件单/采集器 |
| GET | `/api/metrics?name=&window=&limit=&station=` | viewer | 指标 |
| GET | `/api/alerts?state=&limit=` | viewer | 告警 |
| GET | `/api/slo?window=&target=` | viewer | SLO |
| GET | `/api/incidents?status=&limit=` | viewer | 事件单 |
| GET | `/api/outbox` | viewer | 通知发件箱 |
| GET | `/api/ledger` / `/api/ledger/all` | viewer | 派单台账 |
| GET | `/api/leases` | viewer | 租约 |
| GET | `/api/clusters` | viewer | 聚类 |
| GET | `/api/stream?after=` | viewer | SSE 事件流 |
| GET | `/metrics` | viewer | Prometheus 文本 |
| POST | `/api/tasks` | operator | 建任务 |
| POST | `/api/tasks/{id}/approve` | approver | 审批 |
| POST | `/api/tasks/{id}/release` | approver | 人工发布 |
| POST | `/api/tasks/{id}/takeover` | approver | 接管 |
| POST | `/api/tasks/{id}/handback` | approver | 交回 |
| POST | `/api/tasks/{id}/cancel` | approver | 取消 |
| POST | `/api/tasks/{id}/mode` | approver | 改模式 |
| POST | `/api/clusters/{id}/confirm` | admin | 确认聚类 |
| POST | `/api/clusters/{id}/split` | admin | 拆分聚类 |
| POST | `/api/monitor/tick` | operator | 立即采集 |
| POST | `/api/monitor/auto` | admin | 自动派单开关 |
| POST | `/api/alerts/{id}/ack` | operator | 确认告警 |
| POST | `/api/incidents/{id}/resolve` | operator | 关闭事件单 |
| POST | `/api/cmdb/import` | operator | 导入资产 |
| POST | `/api/training/sync` | operator | 同步训练快照 |
| POST | `/api/operator/reconcile` | operator | K8s 对账 |
| POST | `/api/heal/execute` | admin | 执行自愈 |
| POST | `/api/logs/limits` | admin | 保存/清除日志限制 |
| POST | `/api/llm/config` | admin | 保存/清除模型配置 |
| POST | `/api/lint` | operator | 分诊+守夜人 |

```bash
# 常用检查
curl -fsS http://127.0.0.1:8787/api/auth
curl -fsS -H "X-Harness-Token: $TOKEN" -H "X-Harness-Tenant: default" \
  http://127.0.0.1:8787/api/stats | python3 -m json.tool
curl -fsS -H "X-Harness-Token: $TOKEN" \
  "http://127.0.0.1:8787/api/logs?source=k8s-prod/checkout&tail=200&grep=ERROR"
```

### 4.10 全局运行模式 `$HARNESS_HOME/autonomy.json`

```json
{"mode": "managed", "updated_at": "2026-11-29T09:00:00Z"}
```

| 值 | 行为 |
|---|---|
| `custom` | 自选（默认）：按预设 + 风险下限，S3/S6/S7 可能等待审批 |
| `managed` | 全托管：新任务跳过人工审批，门禁/读回/收敛仍执行；`M0` 仍不写生产 |

```bash
harness autonomy                          # 查看
harness autonomy --mode managed           # 切换（仅新任务）
harness autonomy --mode custom            # 切回

curl -fsS -H "X-Harness-Token: $TOKEN" http://127.0.0.1:8787/api/autonomy
curl -fsS -X POST -H "X-Harness-Token: $TOKEN" -H "Content-Type: application/json" \
  -d '{"mode":"managed"}' http://127.0.0.1:8787/api/autonomy
```

- 保存需 admin；文件权限 0600。
- 任务创建时固化 `autonomy`；审批记录 `policy:managed`。
- 单任务覆盖：`harness run ... --autonomy custom|managed`。
- 全托管不代表 L5 完成：HA、TLS、密钥管理、全量日志采集仍需单独建设。

### 4.11 持久任务队列 `task_jobs`

任务是**先入队再执行**：`POST /api/tasks`、`harness run` 和自动派单都会写 `task_jobs`，由 worker 认领执行；进程重启后队列不丢。

| 字段 | 说明 |
|---|---|
| `task_id` | 主键，对应 `tasks.id` |
| `state` | `queued` / `running` / `done` / `failed` |
| `worker` | 认领者 ID（`serve-<pid>` 或 `worker-<pid>`） |
| `attempts` | 已尝试次数；失败 <3 次会延迟重排，达到上限置 `failed` |
| `options_json` | `{"auto_approve": true}` 等执行选项 |
| `available_at` / `claimed_at` / `finished_at` | 调度时间 |
| `error` | 最近一次失败原因 |

```bash
# 控制面内置 worker（默认）
harness serve
harness serve --no-worker          # 只提供 API，执行交给独立 worker

# 独立 worker（可多开；SQLite 用 flock，PostgreSQL 用 SKIP LOCKED 语义的事务）
harness worker --interval 0.5 --lease 300

# 查看队列（也在 /api/stats 与 /api/monitor 的 queue 字段）
curl -fsS -H "X-Harness-Token: $TOKEN" http://127.0.0.1:8787/api/stats | python3 -m json.tool
```

- 租约默认 300s；worker 崩溃后，超过租约的 `running` 任务会被 `recover_stale` 重新排队。
- HA 模式（`serve --ha`）下只有 leader 启动 worker 与 monitor；失去领导权立即停止。
- 全托管任务由 worker 自动走完 S3/S4/S6/S7 审批点；`custom` 任务在审批点停下等人。
- 自动派单（monitor 规则）当前仍在 monitor 进程内执行；API/CLI 建任务与人工审批走持久队列。
- 可选 Redis 外部队列：DB 仍是事实来源，Redis 负责跨主机低延迟派发；见 4.16。

### 4.12 日志外送 `$HARNESS_HOME/logship.json`

把本地 `log_lines` 持续送到外部长期存储（Loki / Elasticsearch/OpenSearch），实现 L5 的全量日志留存与检索。

```json
{
  "enabled": true,
  "provider": "loki",
  "url": "http://loki:3100",
  "tenant": "ops",
  "batch": 200,
  "interval_s": 30,
  "timeout_s": 10,
  "insecure": false,
  "ca_file": "",
  "username": "",
  "labels": {"cluster": "prod-a"}
}
```

| 字段 | 默认 | 说明 |
|---|---|---|
| `enabled` | `false` | 开关；环境变量 `HARNESS_LOGSHIP_ENABLED=1` 优先 |
| `provider` | `loki` | `loki` 或 `elasticsearch` |
| `url` | 空 | Loki 基址或 Elasticsearch 基址；也可直接写完整 push 地址 |
| `tenant` | 空 | Loki `X-Scope-OrgID` |
| `index` | `ops-harness-logs` | Elasticsearch 索引名 |
| `batch` | `200` | 单批行数（1–1000） |
| `interval_s` | `30` | 外送间隔（5–3600） |
| `timeout_s` | `10` | HTTP 超时（1–60） |
| `insecure` / `ca_file` | `false` / 空 | HTTPS 校验控制 |
| `username` / `password` | 空 | Basic Auth；密码建议用 `HARNESS_LOGSHIP_PASSWORD` 或 `_FILE` |
| `labels` | `{}` | Loki 额外标签（`job=ops-harness` 自动补齐） |

```bash
harness logship --status
harness logship --force          # 忽略间隔，立即外送一批

curl -fsS -H "X-Harness-Token: $TOKEN" http://127.0.0.1:8787/api/logs/ship/status
curl -fsS -X POST -H "X-Harness-Token: $TOKEN" -H "Content-Type: application/json" \
  -d '{"force":true}' http://127.0.0.1:8787/api/logs/ship/run
```

- Monitor 每轮采集后自动外送；失败只记录 `last_error`，不阻塞监控。
- 游标 `meta.logship.last_id` 保证已成功的行不重复发送；失败保留游标，下轮从原位置重试。
- `status.pending` 是尚未外送的行数；长时间大于 0 说明远端不可用或消费滞后。
- 外送的是本地归档内容；未开启 `logs.collect` 的工位不会有新行进入归档。

### 4.13 跨系统变更工作流 `$HARNESS_HOME/workflows/<run-id>.json`

工作流把多个工位上的普通任务按依赖顺序串起来，每一步仍然走契约、取证、门禁、审批、发布与收敛；编排器只负责顺序、状态和补偿。

```json
{
  "name": "checkout-release",
  "tenant": "default",
  "autonomy": "custom",
  "max_parallel": 2,
  "resource_limits": { "batch_slots": 2 },
  "steps": [
    { "id": "precheck", "station": "checkout-staging",
      "objective": "检查预发 checkout", "preset": "M1", "risk": "R1",
      "priority": 10, "resources": { "batch_slots": 1 } },
    { "id": "prod", "station": "k8s-platform",
      "objective": "恢复生产 checkout", "preset": "M2", "risk": "R2",
      "priority": 0, "resources": { "batch_slots": 1 },
      "depends_on": ["precheck"] }
  ],
  "on_failure": [
    { "id": "rollback-precheck", "station": "checkout-staging",
      "objective": "回滚预发 checkout", "preset": "M1", "risk": "R1" }
  ]
}
```

| 字段 | 说明 |
|---|---|
| `name` / `description` | 运行名称与说明 |
| `tenant` | 可选；设置后所有工位必须属于该租户 |
| `autonomy` | `custom` / `managed`；可被 `--autonomy` 覆盖 |
| `max_parallel` | 1–4，默认 1；滚动 DAG：任一完成即启动新就绪步骤 |
| `resource_limits` | 可选；资源名 → 上限（0–10000），限制同时在跑的步骤资源总和 |
| `steps[]` | 正常步骤；最多 20 个 |
| `steps[].id` | 步骤 ID，`[A-Za-z0-9_.-]`，全局唯一 |
| `steps[].station` / `objective` | 必填；工位必须存在 |
| `steps[].preset` / `risk` / `autonomy` | 可选，缺省用工位值 |
| `steps[].priority` | -100–100，默认 0；就绪步骤按高优先级先启动 |
| `steps[].resources` | 可选；资源名 → 占用值（0–10000），受 `resource_limits` 约束 |
| `steps[].depends_on` | 依赖步骤 ID；必须无环 |
| `on_failure[]` | 可选补偿步骤；最多 10 个，失败后按依赖顺序执行 |

```bash
# 只校验并打印计划（不创建任务）
harness workflow --file examples/workflow-release.json

# 执行；--approve 会自动替每个检查点签字（审计中记 workflow）
harness workflow --file examples/workflow-release.json --execute --approve

# 人工审批模式：先执行到等待点，再用普通 approve 审批后恢复
harness workflow --file examples/workflow-release.json --execute
harness workflow --status wf-01M8...
harness workflow --resume wf-01M8...
harness workflow --cancel wf-01M8... --reason "变更窗口关闭"
harness workflow --list

# 运行中/等待审批时追加步骤（JSON 对象，字段同 steps[]）
harness workflow --add-step wf-01M8... --step-file examples/workflow-step.json
```

`examples/workflow-step.json` 示例：

```json
{
  "id": "verify",
  "station": "k8s-platform",
  "objective": "复核发布结果",
  "preset": "M1",
  "risk": "R1",
  "priority": 5,
  "resources": { "batch_slots": 1 },
  "depends_on": ["prod"]
}
```

运行状态：

| 状态 | 含义 |
|---|---|
| `running` | 正在执行 |
| `waiting_approval` | 某一步或并行波次中的多步停在 S3/S4/S6/S7，等人工审批（`pending_tasks` 列全） |
| `succeeded` | 所有正常步骤成功（`succeeded/noop/shadowed`） |
| `failed` | 步骤失败且没有补偿步骤 |
| `compensating` | 正在执行 `on_failure` |
| `compensated` | 主链失败，补偿步骤全部成功 |
| `compensation_failed` | 补偿步骤失败 |
| `cancelled` | 人工中止；未终态任务已取消，队列作业置为 `cancelled` |

- 状态文件权限 0600；`--resume` 会复用已创建的任务，不会重复建单。
- `max_parallel > 1` 时使用滚动 DAG：任一任务完成就启动新就绪步骤；失败后停止启动新任务，等待在途任务收尾后进入失败/补偿。
- 就绪步骤按 `priority` 从高到低启动；同优先级按定义顺序。优先级只影响排队，不会抢占/终止已经运行的步骤。
- `resource_limits` 按“当前 running 步骤的资源占用之和 + 新步骤占用”判断；超限的步骤暂不启动，等有步骤完成后自然让出。配额只限制新启动，不中断在途任务。
- 动态加节点仅允许 `running` / `waiting_approval` 状态；步骤 ID 不能重复，`depends_on` 必须指向已存在步骤，工位需存在且属于同一租户；写入后在下一次 `--resume`/调度循环生效，并记 `workflow.step.added` 事件。
- 审批仍走 `harness approve` / API；并行波次可能有多个待审批任务，逐个审批后一次 `--resume` 继续。
- 失败只停止后续正常步骤；已完成的变更不会自动回退，需在 `on_failure` 中显式声明补偿任务。
- `--cancel` 会取消工作流创建的所有未终态任务并清理队列作业；取消令牌同时写运行时标记文件，跨进程可让正在执行的工具子进程在下次轮询时被终止，阶段边界处停止。
- API：`GET /api/workflows`、`GET /api/workflows/{id}`、`POST /api/workflows/{id}/cancel`、`POST /api/workflows/{id}/steps`（后两者需 approver）；执行由 CLI/运维进程负责，避免 HTTP 请求长时间阻塞。

### 4.14 KMS 密钥库 `$HARNESS_HOME/kms.json`

用 Vault Transit、AWS KMS、GCP Cloud KMS 或 Azure Key Vault 托管敏感值的加密密钥；密文保存在 `$HARNESS_HOME/secrets.enc`（0600）。

```json
// Vault Transit
{
  "enabled": true,
  "provider": "vault-transit",
  "addr": "https://vault.example.com:8200",
  "mount": "transit",
  "key": "ops-harness",
  "namespace": "",
  "insecure": false,
  "timeout_s": 5,
  "rotation_days": 90
}
```

```json
// AWS KMS
{
  "enabled": true,
  "provider": "aws-kms",
  "region": "us-east-1",
  "key": "arn:aws:kms:us-east-1:123456789012:key/xxxx",
  "endpoint": "",
  "timeout_s": 5,
  "rotation_days": 90
}
```

```json
// GCP Cloud KMS
{
  "enabled": true,
  "provider": "gcp-kms",
  "key": "projects/p/locations/global/keyRings/ops/cryptoKeys/secrets",
  "endpoint": "",
  "timeout_s": 5,
  "rotation_days": 90
}
```

```json
// Azure Key Vault
{
  "enabled": true,
  "provider": "azure-kv",
  "vault_url": "https://myvault.vault.azure.net",
  "key": "ops-harness",
  "key_version": "",
  "api_version": "7.4",
  "timeout_s": 5,
  "rotation_days": 90
}
```

| 字段 | 默认 | 说明 |
|---|---|---|
| `enabled` | `false` | 开关；`HARNESS_KMS_ENABLED` 优先 |
| `provider` | `vault-transit` | `vault-transit` / `aws-kms` / `gcp-kms` / `azure-kv` |
| `addr` / `mount` / `key` | 空 / `transit` / `ops-harness` | Vault 地址、Transit 挂载点、密钥名 |
| `namespace` | 空 | Vault Enterprise namespace |
| `region` / `endpoint` | 空 | AWS 区域与可选自定义 endpoint（LocalStack/测试） |
| `key` | `ops-harness` | Vault 密钥名、AWS KeyId/ARN、GCP CryptoKey 资源名或 Azure key 名 |
| `vault_url` / `key_version` | 空 | Azure Key Vault 地址与可选固定版本 |
| `api_version` | `7.4` | Azure Key Vault API 版本 |
| `insecure` / `timeout_s` | `false` / `5` | TLS 校验与超时 |
| `rotation_days` | `0` | 自动轮换周期（天）；`0` 关闭；首次只记录基线 |

```bash
# Vault：token 从环境变量或文件读取，不写进 kms.json
export HARNESS_KMS_TOKEN_FILE=/etc/ops-harness/kms.token

# AWS：使用标准凭证链环境变量（均支持 _FILE）
export AWS_ACCESS_KEY_ID=AKIA...
export AWS_SECRET_ACCESS_KEY_FILE=/etc/ops-harness/aws.secret
export AWS_SESSION_TOKEN_FILE=/etc/ops-harness/aws.token   # 临时凭证时可选
export HARNESS_KMS_PROVIDER=aws-kms
export HARNESS_KMS_REGION=us-east-1
export HARNESS_KMS_KEY=arn:aws:kms:us-east-1:123456789012:key/xxxx

# GCP：服务账号 JSON 或直接提供 access token
export HARNESS_KMS_PROVIDER=gcp-kms
export GOOGLE_APPLICATION_CREDENTIALS=/etc/ops-harness/gcp-sa.json
export HARNESS_KMS_KEY=projects/p/locations/global/keyRings/ops/cryptoKeys/secrets
# export HARNESS_KMS_GCP_TOKEN_FILE=/etc/ops-harness/gcp.token

# Azure：client credentials 或直接提供 access token
export HARNESS_KMS_PROVIDER=azure-kv
export HARNESS_KMS_VAULT_URL=https://myvault.vault.azure.net
export HARNESS_KMS_KEY=ops-harness
export AZURE_TENANT_ID=...
export AZURE_CLIENT_ID=...
export AZURE_CLIENT_SECRET_FILE=/etc/ops-harness/azure.secret
# export HARNESS_KMS_AZURE_TOKEN_FILE=/etc/ops-harness/azure.token

harness kms --status
printf '%s' "$NEW_API_KEY" | harness kms --set HARNESS_LLM_API_KEY
harness kms --list
harness kms --rewrap
harness kms --rotate-key
harness kms --rotate-if-due
harness kms --delete HARNESS_LLM_API_KEY
```

- `secret_env` 优先级：`<NAME>_FILE` > 环境变量 > KMS 密文库 > 默认值。因此 LLM Key、BMC 密码、通知密钥、DB URL 等现有组件无需改代码。
- 密文按条目保存 `ciphertext`、`updated_at`、`rotated_at`；`--list` 不返回值。
- `--rewrap` 重新加密全部条目：Vault 调 `rewrap`，AWS 调 `ReEncrypt`，GCP/Azure 用 decrypt + encrypt；`--rotate-key` 对 Vault 调 `keys/<key>/rotate`，AWS 调 `RotateKeyOnDemand` 并启用自动轮换，GCP 创建新 CryptoKeyVersion 并设为 primary，Azure 调 Key Vault `rotate`，然后 rewrap。
- `rotation_days > 0` 时 Monitor 每轮或 `harness maintain`（systemd timer）调用 `maybe_rotate`：到期自动 rotate + rewrap 并发出 `kms.rotated`；首次运行只写基线，不会立即轮换。也可手动 `--rotate-if-due`。
- 密文前缀：AWS `aws-kms:`、GCP `gcp-kms:`、Azure `azure-kv:`。
- 权限：AWS `Encrypt/Decrypt/ReEncrypt/DescribeKey/RotateKeyOnDemand/EnableKeyRotation`；GCP `cryptoKeyVersions.create/useToEncrypt/useToDecrypt` + `cryptoKeys.get/update`；Azure Key Vault Crypto `encrypt/decrypt/get/rotate`。
- Azure 使用 `RSA-OAEP-256`，单条明文受 RSA 密钥长度限制（2048 位约 190 字节）；超长密钥请用 Vault/AWS/GCP。
- KMS 不可用时读取回退到环境变量/默认值，不会阻塞控制面启动；`--status` 显示 `reachable=false`。
- `--get` 会打印明文，只建议在本机排障时使用；生产请通过 `secret_env` 使用。

### 4.15 存储阵列 `examples/storage-arrays.json`

```json
{
  "arrays": [
    {
      "name": "netapp-prod-01",
      "vendor": "netapp",
      "url": "https://netapp01.example.com",
      "token_env": "HARNESS_STORAGE_TOKEN",
      "environment": "prod-a",
      "tenant": "default",
      "insecure": false,
      "timeout_s": 10
    }
  ]
}
```

| 字段 | 说明 |
|---|---|
| `vendor` | `netapp` / `pure` / `generic` |
| `url` | 阵列管理地址 |
| `token_env` | 存放 API Token 的环境变量名（经 `secret_env`，可来自 KMS） |
| `username` / `password_env` | 可选 Basic Auth；密码变量名 |
| `api_version` | Pure 使用，默认 `1.19` |
| `info_path` / `volumes_path` / `mapping` | 仅 `generic`：显式路径与点号字段映射 |
| `insecure` / `ca_file` / `timeout_s` | TLS 与超时 |
| `tenant` / `environment` | 写入 CMDB 的归属 |

```bash
harness storage --file examples/storage-arrays.json
harness storage --file examples/storage-arrays.json --import
harness storage --station k8s-prod --import
```

- 归一化字段：`capacity_bytes`、`used_bytes`、`used_pct`、`volume_count`、`volumes[]`、`vendor/model/version`、`endpoint`、`status`。
- 只发 GET；Token/密码不会出现在资产、日志或输出中。
- `--import` 以 `kind=storage`、`source=storage-api` 幂等写入，并记录 `cmdb.discovered`。
- 单个阵列失败不会中断其它阵列；CLI 返回非零并列出 `errors`。
- 工位声明 `storage_arrays` 后，S1 诊断会以只读方式探测这些阵列并写入证据；失败项进入 S2 降级和故障推理的 `storage` 类别。

### 4.16 外部队列 `$HARNESS_HOME/queue.json`

默认使用 DB `task_jobs`。设置 Redis 后，任务同时投递到外部队列，供多主机 worker 消费。

```json
{
  "backend": "redis",
  "url": "redis://redis:6379/0",
  "prefix": "ops-harness:queue",
  "timeout_s": 2
}
```

| 字段 / 环境变量 | 默认 | 说明 |
|---|---|---|
| `backend` / `HARNESS_QUEUE_BACKEND` | `db` | `db` 或 `redis` |
| `url` / `HARNESS_REDIS_URL` | 空 | `redis://[:pass@]host:port/db` 或 `rediss://` |
| `prefix` / `HARNESS_REDIS_PREFIX` | `ops-harness:queue` | 列表/租约 key 前缀 |
| `timeout_s` / `HARNESS_REDIS_TIMEOUT` | `2` | 连接/命令超时 |
| `HARNESS_REDIS_INSECURE` | 空 | `rediss://` 实验环境跳过校验 |

```bash
# 用环境变量启用
export HARNESS_QUEUE_BACKEND=redis
export HARNESS_REDIS_URL=redis://:password@redis:6379/0
harness serve            # 内置 worker 直接从 Redis 领取
harness worker --interval 0.5 --lease 300
```

- 入队先写 DB `task_jobs`，再 `LPUSH` 到 Redis；Redis 失败只记 `queue.external_error`，任务仍可由 DB 轮询执行。
- worker 用 `BRPOPLPUSH` 领取，成功写回 DB；处理租约存 Redis hash，过期自动重新入队并把 DB 行重置为 `queued`。
- Redis 不可用时 worker 自动回退 DB `claim`，任务不丢。
- 多 worker 可同时运行；`/api/stats` 与 `/api/monitor` 的 `queue.backend` 显示 `db|redis`。
- 这是派发层，不是跨队列事务：DB 是事实来源，Redis 丢消息不会丢任务，但可能造成短暂重复派发（DB 原子 claim 会拒绝第二次）。

---

## 5. 日常操作级指令

### 5.1 服务管理

```bash
sudo systemctl status ops-harness ops-harness-monitor ops-harness-maintain.timer
sudo systemctl restart ops-harness ops-harness-monitor
sudo systemctl stop ops-harness ops-harness-monitor
sudo systemctl disable --now ops-harness ops-harness-monitor ops-harness-maintain.timer
sudo systemctl enable --now ops-harness ops-harness-monitor ops-harness-maintain.timer
```

查看/触发巡检：

```bash
systemctl list-timers ops-harness-maintain.timer
sudo systemctl start ops-harness-maintain.service
journalctl -u ops-harness-maintain -n 100 --no-pager
```

### 5.2 配置 systemd 环境变量

推荐用 EnvironmentFile，避免 JSON 引号被 systemd 解析：

```bash
sudo install -m 0600 /dev/null /etc/ops-harness.env
sudoedit /etc/ops-harness.env
# 内容示例：
# HARNESS_TENANT_TOKENS={"default":"change-me"}
# HARNESS_DB_URL=postgresql://harness:pass@db:5432/harness
# HARNESS_LLM_ENABLED=0

sudo systemctl edit ops-harness
# [Service]
# EnvironmentFile=-/etc/ops-harness.env

sudo systemctl daemon-reload
sudo systemctl restart ops-harness
```

监控服务也要同样处理通知类变量（或用 `monitor.json`）。

### 5.3 日志排查

```bash
journalctl -u ops-harness -f
journalctl -u ops-harness-monitor -n 200 --no-pager
journalctl -u ops-harness-maintain --since today
journalctl -u ops-harness -p err --since "1 hour ago"

# 打开 HTTP 访问日志（重启后生效）
sudo systemctl edit ops-harness
# [Service]
# Environment=HARNESS_HTTP_LOG=1
```

### 5.4 备份与恢复

```bash
# 全量备份（推荐，包含 DB/产物/事件）
sudo systemctl stop ops-harness ops-harness-monitor ops-harness-maintain.timer
sudo tar -C /var/lib -czf /var/backups/ops-harness-$(date +%F).tar.gz ops-harness
sudo systemctl start ops-harness ops-harness-monitor ops-harness-maintain.timer

# 运行中只备份 SQLite（不含 artifacts/events）
sqlite3 /var/lib/ops-harness/harness.db \
  ".backup '/var/backups/harness-$(date +%F).db'"

# 用命令行导出事件/指标/CMDB
harness export --kind events --out /var/backups/events.jsonl
harness export --kind cmdb --out /var/backups/cmdb.jsonl
```

恢复：

```bash
sudo systemctl stop ops-harness ops-harness-monitor ops-harness-maintain.timer
sudo mv /var/lib/ops-harness /var/lib/ops-harness.bak.$(date +%F)
sudo tar -C /var/lib -xzf /var/backups/ops-harness-2026-11-29.tar.gz
sudo chown -R ops:ops /var/lib/ops-harness
sudo systemctl start ops-harness ops-harness-monitor ops-harness-maintain.timer
harness doctor
```

### 5.5 升级与回滚

Deb 升级：

```bash
sudo apt install ./ops-harness_0.1.0_amd64.deb
sudo systemctl restart ops-harness ops-harness-monitor
harness doctor
```

便携升级：

```bash
# 停止旧的便携 serve/gui 进程后，保留 HARNESS_HOME，替换程序目录
tar -xzf ops-harness-<new>-linux-x86_64.tar.gz -C ~/opt
cd ~/opt/ops-harness-<new>-linux-x86_64
HARNESS_HOME=~/opt/ops-harness-state ./run.sh doctor
```

回滚：重新安装上一个 `.deb` 或解压上一版 tar 包；数据库 schema 随程序升级，回滚前先备份。

### 5.6 权限与安全

```bash
# 状态与配置权限
sudo chown -R ops:ops /var/lib/ops-harness /run/ops-harness
sudo chmod 700 /var/lib/ops-harness
sudo chmod 600 /var/lib/ops-harness/tenants.json /var/lib/ops-harness/llm.json \
  /var/lib/ops-harness/log_limits.json
sudo chmod 600 ~/.config/ops-harness/console.json

# 默认只监听回环；对外必须加认证和 TLS
ss -ltnp | grep 8787

# 内置 TLS：生成自签证书（生产建议用企业 CA 签发）
sudo install -d -m 0750 /etc/ops-harness/tls
sudo openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
  -subj "/CN=ops-harness" -addext "subjectAltName=IP:10.0.0.12" \
  -keyout /etc/ops-harness/tls/tls.key \
  -out /etc/ops-harness/tls/tls.crt
sudo chown -R root:ops /etc/ops-harness/tls
sudo chmod 640 /etc/ops-harness/tls/tls.key

# systemd drop-in
sudo systemctl edit ops-harness
# [Service]
# Environment=HARNESS_TLS_CERT=/etc/ops-harness/tls/tls.crt
# Environment=HARNESS_TLS_KEY=/etc/ops-harness/tls/tls.key
# Environment=HARNESS_HA=1   # 需要 PostgreSQL + 多实例；单机可不加
sudo systemctl daemon-reload
sudo systemctl restart ops-harness

# 验证（自签时带 --cacert；客户端 GUI 用 --tls-ca）
curl --cacert /etc/ops-harness/tls/tls.crt https://127.0.0.1:8787/healthz
curl --cacert /etc/ops-harness/tls/tls.crt https://127.0.0.1:8787/readyz
```

密钥文件（优先于同名环境变量）：

```bash
# systemd 可用 LoadCredential= 或 EnvironmentFile 指向 root:ops 0600 文件
HARNESS_TENANT_TOKENS_FILE=/run/secrets/tenants.json
HARNESS_LLM_API_KEY_FILE=/run/secrets/llm-key
HARNESS_ARGOCD_TOKEN_FILE=/run/secrets/argocd-token
HARNESS_BMC_PASSWORD_FILE=/run/secrets/bmc-password
HARNESS_DB_URL_FILE=/run/secrets/db-url

# Vault KV（可选）：启动时读取，显式环境变量/文件优先
HARNESS_VAULT_ADDR=https://vault.example.com
HARNESS_VAULT_TOKEN_FILE=/run/secrets/vault-token
HARNESS_VAULT_KV_PATH=secret/data/ops-harness
harness vault --refresh
```

建议：

- 优先用内置 TLS；反向代理仍可用于限流、WAF 和统一入口。
- 必须开启 `HARNESS_TENANT_TOKENS` 或 OIDC 后再监听 `0.0.0.0`。
- 敏感值优先用 `*_FILE` 挂载，避免出现在 `Environment=` 和进程列表；仍应保护主机与文件权限。
- 定期跑 `harness chain` 验证审计链，`harness selfcheck` 验证门禁。

### 5.7 常见故障

| 现象 | 排查/处理 |
|---|---|
| `harness gui` 报无图形会话 | 服务器无 DISPLAY：改用 `harness serve` + SSH 端口转发；或 `ssh -X` |
| GUI 中文显示方块 | `sudo apt install fonts-wqy-microhei` |
| GUI 报缺 Tkinter | `sudo apt install python3-tk` |
| API 401 | 加 `X-Harness-Token` 或 `Authorization: Bearer`；确认租户一致 |
| API 403 | 角色不足；审批需 approver，自愈/配置需 admin |
| `command not found: kubectl` | 安装 kubectl 或设置 `HARNESS_KUBECTL` |
| 日志源 403（file） | 把目录加入工位 `log_roots` 或 `HARNESS_LOG_ROOTS` |
| journal 源看不到 | 需要 admin 角色 |
| LLM 显示未启用 | GUI 模型页保存，或设置 `HARNESS_LLM_ENABLED=1` + Base URL；注意环境变量优先 |
| `monitor: another instance holds the lock` | 已有 `ops-harness-monitor` 在跑；不要重复启动 |
| `database is locked` | 确认只有一个控制面写同一 SQLite；必要时停服后备份/重启 |
| 端口占用 | `ss -ltnp \| grep 8787`，改 `--port` 或停占用进程 |
| deb 安装缺 Python 3.11 | Ubuntu 22.04+ / Debian 12+；或使用便携包配新 Python |

---

## 6. 安装后验证清单

```bash
# 1. 能力与沙箱
harness doctor

# 2. 端到端（影子模式，不动生产）
harness demo --preset M0

# 3. 门禁自检
harness selfcheck

# 4. 策略
harness policy

# 5. 服务与接口
systemctl --no-pager --type=service --state=running | grep ops-harness
curl -fsS http://127.0.0.1:8787/api/auth
curl -fsS -H "X-Harness-Token: $TOKEN" http://127.0.0.1:8787/api/stats

# 6. 数据库与审计链
harness chain
harness gc            # dry-run 查看保留期计划

# 7. 监控与告警（如启用）
harness monitor --once
harness alerts --limit 20
harness slo --window 3600
```

---

## 7. 相关文档

- [README.md](../README.md)：项目能力、架构、演示输出
- [AI修改与配置索引.md](AI修改与配置索引.md)：本轮 AI 修改清单、配置字段、验证记录、已知边界
- [examples/k8s-prod.station.json](../examples/k8s-prod.station.json)：K8s 工位完整示例
- [examples/cmdb-inventory.json](../examples/cmdb-inventory.json)：CMDB 清单示例
- [examples/training-snapshot.json](../examples/training-snapshot.json)：训练快照示例
- [monitoring/monitor.json](../monitoring/monitor.json)：监控规则
- [policies/policy.json](../policies/policy.json)：内置策略规则

> 维护约定：新增/修改 CLI 子命令、环境变量或配置文件字段时，同步更新本文档；指令以 `harness/cli.py` 的 argparse 定义为准。
