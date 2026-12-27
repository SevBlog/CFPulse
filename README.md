# CFPulse

**把订阅管理搬进 Cloudflare Worker。** CFPulse 是一个可直接部署在 Cloudflare Workers 上的订阅管理面板：不用服务器、不用容器、不用源站，部署一个 Worker，就能生成、管理和分发自己的节点订阅。

当前版本：**v1.1.0**

## 为什么用 CFPulse

- **零服务器部署**：全部运行在 Cloudflare Workers，免费额度即可起步；配置保存在 KV，面板里改完保存即生效。
- **优选节点自动汇聚**：多来源优选 IP / 域名自动抓取、合并去重（保留延迟/速度指标）、按地区配额分配；官方段 IPv4:443 排在第三方中转之前：入选时先按上限 18% 预留跨地区最佳官方 IP，前排按平滑加权约 46% 为官方节点（不形成整段同类块），已验证/有测速指标的中转次之，无指标中转与优选域名降为后备，避免未验证配对打头；地区配额覆盖港、日、新等近地区（面板可选指定地区）；国内移动/电信/联通三网实测源（WeTest/CFYes/vvHan/麒麟等）作为普通优选源汇聚，节点别名统一为「随机优选（固定源）/官方优选（官方段随机，靠近进入地）/其他优选（兜底）|中文地区|机房|IP:端口」，地区/机房按真实落地标记（如香港|HKG、新加坡|SIN，无机房备注为其他|OTH）——这些源落地为境外机房，没有大陆落地，故不设「中国优选」分类（大陆境内落地是 Cloudflare China Network（京东云），需 Enterprise 订阅 + 每域名 ICP 备案 + 内容审核，优选 IP 不能替代）；也可以关闭优选，只用自己的域名节点。假中转清洗：已知证书错误/系统性失败 IP 直接拉黑；Cron 每轮用本站 SNI 对排名靠前的未验证中转做 TLS 证书实测，证书不覆盖本站域名或报 unrecognized_name 的中转会被剔出优选池并阻止再次入池，验证通过的中转排名加分；超时/无响应不误杀。订阅更新本身不做探测、不变慢。
- **多协议一键下发**：VLESS、Trojan、xhttp 可同时启用，一份订阅同时生成多种节点，客户端按需选择。
- **客户端格式**：Clash / Mihomo、Surge、Sing-Box、Loon、Quantumult X、V2Ray 通用（v2rayNG / NekoRay / Shadowrocket 等共用），面板点选客户端即可复制对应订阅地址。
- **订阅默认隐藏**：订阅地址为 `/<UUID>/sub`，公开路径默认关闭，避免节点信息被随意抓取。
- **全息 HUD 面板**：深空黑底、青色发光边框、左侧导航、粒子星网与光标拖尾特效（可一键关闭），中文界面，手机端自适应。

## 功能一览

| 模块 | 说明 |
| --- | --- |
| 选择客户端 | 点选客户端，下方即显示该格式的订阅地址，一键复制 |
| 系统状态 | Worker 地区、ProxyIP 可用数、ECH 状态、港 / 日 / 新节点实测数量、运行状态（变量总览在配置管理顶部） |
| 延迟测试 | 在浏览器本地对下发节点逐个计时，按地区汇总最快 / 中位，帮你挑本地最快的节点 |
| 配置管理 | 地区、协议、Trojan 密码、订阅名与刷新间隔 |
| 优选订阅生成 | 汇聚（IP 列表 URL + 多源）/ 生成器（填生成器域名，调用 WorkerVless2sub 订阅器）/ 随机官方 / 关闭四种模式，切换即预览节点变化 |
| 优选设置 | 原生地址 / 优选域名 / 优选 IP / 自定义优选开关，IPv4 / IPv6、移动 / 联通 / 电信、端口筛选 |
| 高级控制 | API 管理、地区匹配、降级、仅 TLS 节点、优选开关（进阶模式显示） |
| ProxyIP 中转 | 直连失败自动重试中转，地区就近匹配，SOCKS5 兜底，面板一键测可用性 |
| ECH | 加密客户端握手唯一入口：ALPN（xhttp 固定 h2）与唯一 DoH（客户端 ECH / 服务端 ECH / UDP DNS 共用，默认 223.5.5.5）；动态模式客户端查询、静态模式 Worker 预取注入（仅 443），默认关闭 |
| 网络测试 | Google、YouTube、Netflix、ChatGPT、Claude 等可达性与延迟一键检测 |
| 路径配置 | 首页伪装、订阅 / WS 路径、公开别名开关 |

面板分**标准模式**与**进阶模式**：标准只留客户端、系统状态、地区、运营商、节点上限与网络测试（编号 01–04），危险与高级项（Trojan 密码、xhttp、SNI/备用域名、家宽、管理口令严格模式、优选源、排除端口、重置、ECH、ProxyIP、高级控制、自定义、路径、出站签名）只在进阶模式显示（编号 01–12）；标准下若有高级项在运行，状态卡会短句提示。模式以服务端保存值为准，切换即单独保存，保存全部不会顺带改模式。`Ctrl+S` 随时保存。

- 订阅地址默认掩码显示，一键复制订阅；点客户端只是预览，不改默认订阅格式。
- `/api/nodes` 只返回统计（总数、地区分布含其他、池状态），不下发完整节点 URL；预览也只给地址/端口/名称。
- 面板与登录页带 CSP 等安全头；独立管理口令只能经专用接口设置，通用保存不能改严格模式/口令哈希；签名订阅关→开会轮换密钥，旧链接失效。
- 请求统一超时与错误提示（401 跳登录、403/429/5xx/断网/超时分开报），测试按钮可取消，旧响应不会覆盖新结果。

## 快速部署

## 版本选择

- **Workers 版**：[`workers/`](workers/) 目录，含 `worker.js`、Workers `wrangler.toml` 和部署说明，带每 20 分钟 Cron 预热，推荐正式使用。
- **Pages 版**：[`pages/`](pages/) 目录，含 `dist/_worker.js`、Pages `wrangler.toml` 和部署说明，无 Cron，默认订阅请求内同步抓源；正式部署不需要 `preview_id`。
- **自动部署**：使用 CFPulse Deployer Web 页面，输入 Cloudflare API Token 后自动创建项目、UUID、KV、Secret、Cron 和自定义域名。

两个版本共用同一份 CFPulse 源码，KV 绑定名均为 `KV`，Secret 均为 `UUID` 与 `ADMIN_SECRET`。


### 方式一：Cloudflare 控制台（推荐新手）

1. 登录 [Cloudflare 控制台](https://dash.cloudflare.com/) → **Workers & Pages** → **Create Worker**，起个名字后点 **Deploy**。
2. 进入该 Worker → **Edit code**，删掉默认代码，把本仓库 `worker.js` 全文粘贴进去 → **Deploy**。
3. **Settings → Variables and Secrets** 添加：
   - Secret `UUID`（必填）：自己生成一个随机 UUID，它就是你的登录口令，不要泄露。
   - Secret `TROJAN_PASSWORD`（可选）：不填则使用 UUID。
4. 绑定 KV（保存面板配置必需）：**Storage & Databases → KV → Create namespace** 建一个命名空间；回到 Worker → **Settings → Bindings → Add → KV namespace**，变量名填 **`KV`**，选择刚建的命名空间 → 重新 **Deploy**。
5. （推荐）**Settings → Domains & Routes** 绑定自己的自定义域名。
6. 打开 `https://<你的域名>/`，在登录卡输入 UUID 口令回车，进入管理面板；选好地区与协议、保存，再到「选择客户端」复制订阅地址导入客户端即可。
7. **独立管理口令（推荐）**：订阅正文含 UUID，拿到订阅的人理论上能进面板。在「配置管理」设独立管理口令（至少 8 位）后，首页输口令进入 `/admin`；未开严格模式前旧 UUID 入口照常可用，确认新口令能进后勾「严格模式」关闭旧入口，泄露的 UUID 就进不了面板。也可用 Secret `ADMIN_SECRET` 设置口令。忘了口令时在 Cloudflare 后台重设 `ADMIN_SECRET`，或把 KV `config` 里的 `adminStrict` 改为 `false` 恢复旧入口。

### 方式二：Wrangler 命令行

```bash
git clone https://github.com/lucas8864/CFPulse.git
cd CFPulse
npx wrangler kv namespace create KV
# 把返回的 id 填进 wrangler.toml 的 [[kv_namespaces]] 并取消注释
npx wrangler secret put UUID
npx wrangler deploy
```

## 可选环境变量

| 变量 | 说明 |
| --- | --- |
| `UUID` | 必填，登录口令与节点凭据，请用 Secret 保存 |
| `TROJAN_PASSWORD` | 可选，Trojan 密码，不填用 UUID |
| `ADMIN_SECRET` | 可选，独立管理口令（与 UUID 解耦），首页输口令进 `/admin`；也可在面板设置 |
| `WSPATH` | 可选，WebSocket 路径；不设默认固定根路径 `/`（带 `?ed=2048`），设置则固定为该值 |
| `SUB_PATH` | 可选，公开订阅别名路径（需在面板开启公开别名） |
| `DOMAIN` | 可选，指定域名，不填自动用访问域名 |
| `SNI_DOMAIN` | 可选，节点 SNI/Host 与原生节点域名（须已绑定本 Worker 的新域名）；设置后订阅全部非备用节点统一切到该域名，管理/订阅入口域名不变；留空用 `DOMAIN`/访问域名；面板字段「节点 SNI / Host 域名」，KV 优先于 env |
| `BACKUP_DOMAIN` | 可选，备用域名（如 workers.dev 主机名）；备用节点组降级在前排（原生+官方 ECH+明文对照）之后，订阅也可经备用域名抓取；面板可改 |
| `INCLUDE_BACKUP_DOMAIN` | 可选，`0`/`false`/`no`/`off` 时订阅完全不含备用域名节点组（备用域名仍可抓订阅）；面板可开关，默认开（降级） |
| `PROXYIP` | 可选，预填 ProxyIP 列表 |
| `SOCKS5` | 可选，SOCKS5 兜底地址 |
| `SUB_TOKEN` | 可选，开启后订阅需带 token 参数 |
| `ALPN` | 可选，分享链接 ALPN，默认留空 |
| `XHTTPPATH` | 可选，xhttp 路径，默认 `/xhttp` |
| `CFIP_COUNT` | 可选，优选节点上限，默认 999 |
| `CFIP_URL` | 可选，汇聚模式的 IP 列表 URL |
| `GENERATOR_URL` / `SUB` | 可选，生成器模式的生成器域名 |
| `DOH_URL` / `CUSTOM_DNS` / `CUSTOMDNS` | 可选，UDP DNS 兜底 DoH |
| `CONFIG_KV` | 可选，KV 绑定别名（与 `KV` 二选一） |

## 使用提示

- **先测原生域名节点，再测优选 IP**：原生节点是保底，优选 IP 的快慢取决于你的运营商和时段，在客户端测速后挑低延迟的用。
- **ECH 默认开启、全节点注入**：ECH 是独立开关（无注入范围选项），开时每个 TLS 节点都带 ECH，不分端口与地址类型；动态模式写入编码形态 `ech=cloudflare-ech.com%2Bhttps%3A%2F%2F223.5.5.5%2Fdns-query`（与 cfnew 一致，字面量形态会被 v2rayN 导入时丢弃），静态模式由 Worker 预取注入，Clash/Surge/Sing-Box 写静态 ECHConfigList，Loon/Quantumult X 无 ECH 字段不注入。TLS 分享链接显式写 `insecure=0`、`fp=chrome` 且 ALPN 默认留空。chrome 指纹的 ClientHello 约 1.9KB 会切成 1440B 头段+尾段，明文形态下头段曾被路径扣下导致合包完不成；与全节点真 ECH 组合后头段放行（抓包验证）。ECH 与 safari 指纹组合有问题，不要这样配。非 443 端口 ECH 兼容性待实测。
- **xhttp 需要自定义域名**，并在 Cloudflare 开启 gRPC（HTTP/2）；不确定的话先用 VLESS / Trojan over WebSocket。
- **UDP 说明**：Workers 不支持出站 UDP，只有 DNS（53 端口）经 DoH 自动兜底；Clash/Mihomo 订阅如实写 `udp: false`，非 DNS 的 UDP 会被明确拒绝（客户端可立即回退 TCP），不会静默黑洞。游戏、语音通话等纯 UDP 应用不适用。
- **TLS 分片默认开启**（进阶模式「出站签名」可关）：分享链接写 `fragment=100-200,10-20,tlshello`（长度,间隔,对象），Sing-Box 写 `tls.fragment`，Clash 格式写 `fragment-opts`。注意上游 Mihomo 本身不支持 ClientHello 分片、会忽略该字段，ClashFest/SlothClash 等分支才生效；Surge/Loon/Quantumult X 无分片概念。电脑端若用上游 Mihomo 且连接失败，改用 V2Ray/Sing-Box 格式订阅或在客户端本地开分片。
- **WS 早数据（ed）默认开启**：节点路径固定为 `/?ed=2048`（CFBox 形态），首包随握手同批到达；面板可关闭。
- **部署方式差异**：Wrangler 部署带每 20 分钟 Cron 预热优选池；控制台粘贴部署没有 Cron，可在 Worker 设置里手动添加 Cron Trigger `*/20 * * * *`。无 Cron 也不怕冷启动：订阅永不阻塞等优选源，池子冷/空/源全挂时先用内置优选域名 + 随机官方 IP 零子请求补满节点预算（响应头 `x-cfpulse-cold-fallback` 显示补了多少），同时后台刷新优选池，下一次更新即用真实池；KV 里的 last-good 池也会跨源列表变更救援。
- **默认数据源与隐私**：默认优选源、默认生成器与预置 ProxyIP 均为第三方服务。汇聚模式会向优选源请求列表；生成器模式用占位域名与全零 UUID 请求生成器，不发送你的真实 UUID/域名；ProxyIP 只在直连失败重试时承载 TLS SNI 中转。不需要可在面板关闭优选、清空 ProxyIP 或改用自己的源。
- **订阅更新失败先查**：订阅地址是否为面板复制的 `/<UUID>/sub`（公开 `/sub` 默认关闭）；设了 `SUB_TOKEN` 时地址需手动追加 token；客户端格式与所选客户端是否一致；先测原生域名节点区分订阅问题与优选 IP 问题。
- **换 UUID**：在 Variables and Secrets 改 `UUID` Secret → 重新部署 → 用新口令进面板 → 重新复制订阅导入客户端；KV 中的面板配置保留。
- **保管好 UUID**：订阅地址含 UUID，不要发给别人；设独立管理口令并开严格模式后，UUID 泄露也进不了面板，但仍可拉订阅用节点，怀疑泄露就换 UUID 并重新导入订阅。

## 相关链接

- 项目地址：[github.com/lucas8864/CFPulse](https://github.com/lucas8864/CFPulse)
- 博客：[www.sevblog.xyz](https://www.sevblog.xyz/)

## 免责声明

本项目仅供学习与技术研究使用。请遵守你所在国家或地区的法律法规，以及 Cloudflare 的服务条款；因使用本项目产生的任何后果由使用者自行承担。
