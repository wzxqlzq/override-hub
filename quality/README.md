# OpenClash OpenAi 节点筛选

本目录记录家庭软路由的部署代码。基础策略来自 [ACL4SSR_custom.yaml](../yaml/ACL4SSR_custom.yaml)。名单在内网生成，Git 中不保存节点、地址、签名私钥或订阅数据。Sub-Store 使用原版程序。通用 VPN、HomeSync、重命名脚本与本功能分离。

## 选取条件

- 只取美国、狮城地区组中的真实节点，排除备用。用名称、协议、服务器和端口的组合摘要与订阅匹配。端点变化时重新累计样本。地区组不会随入选名单缩小。
- 每 5 分钟各探测一次 ChatGPT trace、ChatGPT 会话和 Google 204。trace 用于统计短请求成功率。Google 只作对照。短探测无法证明长连接稳定。
- 24 小时至少 274 条有效记录，成功率至少 98%，最长连续失败不超过 2 次。72 小时至少 821 条，成功率至少 96.5%。一个时间段内每个节点只计一次。缺测不计成功，覆盖不足不入选。
- 最近 10 次会话检查至少 9 次成功且最后一次可用。新监测积累首批会话样本期间使用控制器相同 URL 的近期记录。其余时间优先使用最新 12 个采样时段内的 10 次独立探测。
- 少于 4 个达标、全量清单匹配率不足 80%、签名不正确、数据过期或发布校验失败时保留上一版。没有固定国家配额。Smart 在入选名单中选择出口。
- 同一端点近期被排除，不影响继续采样。如果上游变更节点，先由原有整份订阅更新机制引入，重新达标才会入选。整份订阅的更新频率保持原样。

## 运行顺序与检验

每天本地时间 00、06、12、18 点各运行一轮。两机时钟要同步。

1. CT 的 `openai-quality.timer` 在第 11 分钟唤起 `openai-quality.service`。接收子进程无特权，只在指定内网地址等待最多 140 秒，接收一个指定来源的签名统计包后退出。未配置公网转发。OpenSSL 验证签名后才处理统计值。
2. 软路由第 12 分钟运行 `sh collect.sh send`，收集最近数据，生成端点摘要和计数并签名。私钥仅保存在软路由。无参数运行只计算，不发送。
3. `quality.py` 只重写 VPN-Smart 的 OpenAi 精确名称过滤表达式。与原同步任务共用发布锁，执行离线生成校验、原子切换和在线检查。常规 Git 同步从上一个版本的 source.json 继承名单。手工更新本目录代码后须验证再部署，定时拉取不会自动执行新代码。
4. 软路由第 17 分钟运行 `sh apply.sh apply`，只替换源配置和运行配置中同一组的 filter。校验端点、语法、规则和其他组，内容相同则跳过。热加载后检查 Smart 实际成员、其余各组的类型、成员、手动选择和 ChatGPT 会话 HTTP 200。失败时回退本机配置。手工预检可用 `sh apply.sh check`。
5. 检查 CT 的 `journalctl -u openai-quality.service`、定时器和软路由工作目录下的 collect.log、updates.log。遇到 pending 文件，先比较原始、临时和在用配置，核实是否在热加载期间意外退出。

## 部署文件

- CT 上的 `quality/` 在原同步目录下。将 `sync.patch` 应用于原始同步脚本（SHA-256 为 `33666bedb305366cdf46934ff453611894ecf4cca879cbb6abe48dcfd74e906a`）。需要 Python 3.9+、PyYAML、OpenSSL 和原有的离线验证容器。现场文件包括 `site.json`（bind、source、port、profile）和 `verify.pem`。在仓库使用 `python3 quality/test_quality.py` 测试。
- 软路由工作目录独立。将原始 openclash-openai-node-monitor.lua（SHA-256 为 `c315ba9d959542c9143d63cb8287d18251b821db4cedce71901d0e8aae65f824`）复制为 monitor.lua 后应用 monitor.patch。保留原始日志，原有每 5 分钟任务改为调用 `sh monitor.sh`。需要 Lua、luci.jsonc、nixio、Ruby YAML、OpenSSL、flock 和 curl。
- 本地 site.env 定义 DEST、PORT、SAMPLES、SOURCE、ACTIVE、SUB、PROXY。签名使用单独的 EC P-256 密钥对，路由器端为 signer.pem，接收端只放对应公钥。运行目录仅管理员可读。
- 代码以外的状态和私有配置不要复制到仓库。Git 里的模板和脚本单独使用不会启用定时任务。

## 回退

先停 CT 筛选定时器和路由器的两条筛选任务，恢复原来的监测命令。保留现有节点与其他规则，只将 OpenAi 的过滤表达式恢复为基础模板的地区条件。恢复 CT 原同步脚本并以当前模板重建版本，检查 VPN-Smart 的 OpenAi 已恢复地区候选，确认通用 VPN 和 HomeSync 未变化。最后重新校验运行配置与实际连接。初次部署快照仅供比对，避免用旧快照整体覆盖后来的订阅更新。
