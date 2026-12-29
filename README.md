## Mihomo Party 常用覆写脚本/示例

### 使用方法

1. 复制对应文件 raw 直连，如 `https://raw.githubusercontent.com/mihomo-party-org/override-hub/main/javascript/%E5%B8%83%E4%B8%81%E7%8B%97%E7%9A%84%E8%AE%A2%E9%98%85%E8%BD%AC%E6%8D%A2.js`。
2. 打开 Mihomo Party，左侧导航栏打开“覆写”页面，粘贴链接后导入，即可看到对应的覆写脚本/配置。
3. 左侧导航栏打开“订阅管理”，点击需要覆写的订阅右上角的三个点，选择“编辑信息”。
4. 在打开的对话框中最后一项“覆写”，选择刚刚导入的覆写脚本/配置，保存即可。

### YAML

#### [ACL4SSR 自定义覆写](yaml/ACL4SSR_custom.yaml)

`💬 OpenAi` 直接包含订阅中的美国和狮城节点，排除名称中含“备用”的节点。两个地区共用一个候选列表，其他业务的地区组保留原来的测速方式。

此模板需要支持 Smart 的 OpenClash 内核。`💬 OpenAi` 使用 `type: smart` 和 `strategy: sticky-sessions`，由 OpenClash 的 Smart 设置控制 LightGBM 和数据采集。每 120 秒按需检查 `https://chatgpt.com/api/auth/session`，预期 HTTP 200，超时 5 秒。

家庭 Sub-Store 为软路由发布 `VPN-Smart`。同步服务为通用 `VPN` 单独生成兼容版本，仅将此组还原为 `fallback` 并移除 `strategy`。`HomeSync` 继续使用下方独立模板。

家庭软路由通过[节点质量筛选脚本](quality/README.md)每 6 小时更新一次 `VPN-Smart` 中的 `💬 OpenAi` 候选名单。基础模板保留完整地区筛选，运行名单只在内网生成。

这项检查只能验证 ChatGPT 会话接口的可达性。登录、API 调用和 Codex 长连接仍需按实际请求单独验证。

#### [FlClash 家庭模式（Sub-Store）](yaml/FlClash-Home-Sync.yaml)

在 Sub-Store 中新建独立的 Mihomo 配置文件，选择已有的节点集合，在生成节点后使用这份 YAML 覆写。部署时在私有副本中将 `server: home-router.invalid` 替换为家庭 SOCKS5 地址，确认端口和 UDP 支持。客户端订阅该文件的生成地址。仓库模板不含节点或订阅凭据，不能直接作为客户端订阅。

`+proxies` 保留集合节点并加入家庭软路由。局域网优先直连，macOS 的 FTNN、辅助进程和富途应用包内进程使用海外券商组。其他公网连接交给家庭软路由。券商候选组排除软路由，候选为空时拒绝连接。请在 FlClash 使用规则模式并开启进程识别与 TUN。离家前切回常规订阅。

#### 其他示例

[布丁狗的订阅转换.yaml](https://raw.githubusercontent.com/mihomo-party-org/override-hub/main/yaml/%E5%B8%83%E4%B8%81%E7%8B%97%E7%9A%84%E8%AE%A2%E9%98%85%E8%BD%AC%E6%8D%A2.yaml)

[ACL4SSR_Online_Full.yaml](https://raw.githubusercontent.com/mihomo-party-org/override-hub/main/yaml/ACL4SSR_Online_Full.yaml)

[ACL4SSR_Online_Full_WithIcon.yaml](https://raw.githubusercontent.com/mihomo-party-org/override-hub/main/yaml/ACL4SSR_Online_Full_WithIcon.yaml)

[添加直连规则.yaml](https://raw.githubusercontent.com/mihomo-party-org/override-hub/main/yaml/%E6%B7%BB%E5%8A%A0%E7%9B%B4%E8%BF%9E%E8%A7%84%E5%88%99.yaml)

### JavaScript

[布丁狗的订阅转换.js](https://raw.githubusercontent.com/mihomo-party-org/override-hub/main/javascript/%E5%B8%83%E4%B8%81%E7%8B%97%E7%9A%84%E8%AE%A2%E9%98%85%E8%BD%AC%E6%8D%A2.js)

[防止dns泄露(雾).js](https://raw.githubusercontent.com/mihomo-party-org/override-hub/main/javascript/%E9%98%B2%E6%AD%A2dns%E6%B3%84%E9%9C%B2(%E9%9B%BE).js)

### Sub-Store 脚本

[Keywos 节点重命名脚本](https://raw.githubusercontent.com/wzxqlzq/override-hub/main/third_party/Keywos-rule/rename.js)

完整来源快照位于 [`third_party/Keywos-rule/`](third_party/Keywos-rule/)，来源、版本和授权记录见 [`SOURCE.md`](third_party/Keywos-rule/SOURCE.md)。这是 Sub-Store 脚本操作，不能作为 Mihomo Party 的 `main(config)` 覆写脚本使用。
