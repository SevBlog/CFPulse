# CFPulse

**一个 Worker，搞定你的订阅管理。**

CFPulse 是为 Cloudflare 打造的订阅管理面板：不用买服务器，不用维护容器，不用准备源站。部署到 Workers 或 Pages 后，打开面板就能生成、管理和分发自己的节点订阅，配置保存在 KV，改完保存即生效。

它把优选节点汇聚、地区配额、多协议下发和多客户端订阅格式装进同一个面板。标准模式只留常用设置，新手打开就能用；进阶模式展开 ECH、ProxyIP、路径、出站签名等完整控制，想细调的人也有足够的空间。

- **零服务器部署**：Workers / Pages 双形态，共用同一份源码，免费额度即可起步
- **自动部署**：打开云端工具，填入 Cloudflare API Token，自动创建项目、UUID、KV、Secret 和域名
- **优选节点汇聚**：多来源优选 IP / 域名自动抓取、合并去重，按地区配额生成节点池
- **多协议下发**：VLESS、Trojan、xhttp 可同时启用，一份订阅覆盖多种连接方式
- **多客户端格式**：Clash / Mihomo、Surge、Sing-Box、Loon、Quantumult X、V2Ray 通用格式一键复制
- **隐藏订阅入口**：订阅地址默认使用 `/<UUID>/sub`，公开路径默认关闭
- **独立管理口令**：管理入口可与 UUID 解耦，开启严格模式后，订阅泄露也不等于面板失守
- **全息 HUD 面板**：中文界面、左侧导航、标准 / 进阶双模式，手机端自适应，特效可一键关闭

当前版本：**v1.1.0**

## 部署方式怎么选

| 方式 | 适合谁 | Cron 预热 | 说明 |
| --- | --- | --- | --- |
| CFPulse Deployer 自动部署 | 想最快部署 | Workers 版有 | Web 页面填写 Cloudflare API Token，自动创建项目、UUID、KV、Secret 和域名 |
| Workers | 正式长期使用 | 有 | 仓库根目录就是 Workers 项目，推荐 |
| Pages | 想用 Pages 自定义域名 | 无 | 下载 `cfpulse-pages.zip`，直接拖到 Cloudflare Pages 上传 |
| 命令行 | 熟悉 Wrangler | Workers 版有 | Workers、Pages 都可命令行部署和更新 |

Workers 与 Pages 共用同一份 CFPulse 源码，KV 绑定名均为 `KV`，Secret 均为 `UUID` 与 `ADMIN_SECRET`。Pages 没有 Cron，默认订阅会在请求时同步抓取优选源；Workers 版每 20 分钟预热优选池。

## 方式一：CFPulse Deployer 自动部署

自动部署云端工具：[cfpulse-deployer.pages.dev](https://cfpulse-deployer.pages.dev/)

### 先创建 Cloudflare API Token

登录 [Cloudflare 控制台](https://dash.cloudflare.com/)，点击右上角头像，进入 **My Profile → API Tokens → Create Token → Create Custom Token**，按下面添加权限：

| 类型 | 权限 | 用途 |
| --- | --- | --- |
| Account | Workers Scripts Edit | 创建、更新 Workers，写入 Secret，设置 Cron 和 Custom Domain |
| Account | Workers KV Storage Edit | 创建或复用 KV，并绑定到项目 |
| Account | Cloudflare Pages Edit | 创建、更新 Pages 项目，上传 `_worker.js`，写入 Secret 和绑定 |
| Account | Account Settings Read | 读取账户信息和 `workers.dev` 子域 |
| Zone | Workers Routes Edit | 绑定 Workers 自定义域名，迁移旧 Route |
| Zone | DNS Edit | 创建 Pages 自定义域名所需的 DNS 记录，清理旧占位记录 |
| Zone | Zone Read | 读取可绑定的 Zone |

资源范围这样选：

- **Account Resources**：选择要部署 CFPulse 的 Cloudflare 账号。
- **Zone Resources**：选择要绑定自定义域名的 Zone；只使用 `workers.dev` / `pages.dev`、不绑自定义域名时，可以不添加 Zone 权限。
- **TTL**：建议设置较短的有效期；部署完成后不再使用时，可在 Cloudflare 后台删除该 Token。

创建完成后立即复制 Token。Token 只显示一次，不要发到聊天、截图、Issue 或公开仓库。

### 使用云端工具部署

1. 打开 [自动部署云端工具](https://cfpulse-deployer.pages.dev/)。
2. 填入刚创建的 Cloudflare API Token，点击 **验证并加载账户**。
3. 选择账户；需要自定义域名时再选择 Zone，不选 Zone 则使用 `workers.dev` 或 `pages.dev`。
4. 选择 **Workers** 或 **Pages**，再选择新建项目或更新已有项目。更新已有项目时，UUID、ADMIN_SECRET、KV 留空表示保留原值。
5. 点击 **开始部署**，等待日志显示部署完成。
6. 保存页面生成的 UUID 和管理口令，不要公开。
7. 打开部署完成后的域名，进入管理面板复制订阅地址。

Deployer 会自动处理：

- 随机项目名和 UUID
- KV 创建或复用，绑定名固定为 `KV`
- `UUID`、`ADMIN_SECRET` 使用 Secret 保存
- Workers 的 `workers.dev`、Cron 和 Custom Domain 绑定
- Pages 的 `_worker.js` 上传和自定义域名绑定
- 部署日志与结果验证

API Token 只在本次部署请求中使用。部署完成后，如不再需要自动部署，建议在 Cloudflare 后台删除该 Token；不要把 Token 发到聊天、截图、Issue 或公开仓库。

## 方式二：Cloudflare 页面部署 Workers

仓库根目录就是 Workers 项目，不需要进入子目录。

1. 登录 [Cloudflare 控制台](https://dash.cloudflare.com/)。
2. 进入 **Workers & Pages → Create → Workers → Create Worker**。
3. 输入 Worker 名称，点击 **Deploy**。
4. 进入该 Worker，点击 **Edit code**。
5. 删除默认代码，把本仓库根目录 [`worker.js`](worker.js) 全文粘贴进去，点击 **Deploy**。
6. 进入 **Settings → Variables and Secrets**，添加：
   - Secret `UUID`：必填，自己生成一个随机 UUID。
   - Secret `ADMIN_SECRET`：可选，独立管理口令，至少 8 位，不能与 UUID 相同。
7. 创建 KV：进入 **Storage & Databases → KV → Create namespace**。
8. 回到 Worker，进入 **Settings → Bindings → Add → KV namespace**：
   - Variable name：`KV`
   - KV namespace：选择刚创建的命名空间
9. 重新部署 Worker。
10. 可选：进入 **Settings → Domains & Routes → Add → Custom Domain**，绑定自己的域名。Workers 自定义域名应直接绑定到 Worker，不要用 Worker Route 代替。
11. 可选但推荐：进入 **Settings → Triggers → Cron Triggers**，添加 `*/20 * * * *`，定时预热优选池。
12. 打开 Worker 域名或自定义域名，输入 UUID 或独立管理口令进入面板。

## 方式三：Cloudflare 页面部署 Pages

Pages 不需要单独源码目录，直接使用仓库根目录的 [`cfpulse-pages.zip`](cfpulse-pages.zip)。压缩包根目录只有一个 `_worker.js`，不要解压后重新打包，也不要把 `_worker.js` 放进子目录。

1. 下载本仓库根目录的 `cfpulse-pages.zip`。
2. 登录 [Cloudflare 控制台](https://dash.cloudflare.com/)。
3. 进入 **Workers & Pages → Create → Pages → Upload assets**。
4. 输入 Pages 项目名称。
5. 把 `cfpulse-pages.zip` 直接拖到上传区域，等待上传和部署完成。
6. 创建 KV：进入 **Storage & Databases → KV → Create namespace**。
7. 回到 Pages 项目，进入 **Settings → Bindings → Add → KV namespace**：
   - Variable name：`KV`
   - KV namespace：选择刚创建的命名空间
   - Production 和 Preview 如都使用，分别绑定；正式部署不需要为了部署专门创建 Preview KV。
8. 进入 **Settings → Variables and Secrets**，添加：
   - Secret `UUID`：必填。
   - Secret `ADMIN_SECRET`：可选，独立管理口令。
9. 重新部署 Pages 项目，使 KV 和 Secret 生效。
10. 可选：进入 **Custom domains → Set up a domain**，绑定自己的域名。
11. 打开 Pages 域名或自定义域名，输入 UUID 或独立管理口令进入面板。

Pages 没有 Cron。默认订阅请求时会同步抓取优选源，因此首次更新可能比 Workers 版稍慢。

## 方式四：命令行部署 Workers

需要 Node.js 和 Wrangler。仓库根目录已经包含 `worker.js` 与 Workers 版 `wrangler.toml`。

```bash
git clone https://github.com/lucas8864/CFPulse.git
cd CFPulse
npx wrangler login
npx wrangler kv namespace create cfpulse-kv
```

把上一条命令返回的 KV `id` 填入根目录 `wrangler.toml`：

```toml
[[kv_namespaces]]
binding = "KV"
id = "你的 KV Namespace ID"
```

然后设置 Secret 并部署：

```bash
npx wrangler secret put UUID
npx wrangler secret put ADMIN_SECRET
npx wrangler deploy
```

`ADMIN_SECRET` 可选；不需要时可以跳过。Workers 版 `wrangler.toml` 已包含每 20 分钟 Cron。

绑定自定义域名时，在 Cloudflare 控制台进入 Worker 的 **Settings → Domains & Routes → Add → Custom Domain**，把域名直接绑定到该 Worker。

更新 Workers 版：

```bash
git pull
npx wrangler deploy
```

更新代码不会自动删除 KV 配置和 Secret。

## 方式五：命令行部署 Pages

Pages 命令行部署使用单独的临时目录，避免与根目录 Workers 配置混在一起。以下以 Windows `cmd` 为例，项目名和 KV ID 换成自己的。

```bat
git clone https://github.com/lucas8864/CFPulse.git
cd CFPulse
mkdir cfpulse-pages\dist
copy worker.js cfpulse-pages\dist\_worker.js
cd cfpulse-pages
```

在 `cfpulse-pages` 目录新建 `wrangler.toml`：

```toml
name = "cfpulse-pages"
pages_build_output_dir = "./dist"
compatibility_date = "2026-12-27"
compatibility_flags = ["nodejs_compat"]

[[kv_namespaces]]
binding = "KV"
id = "你的 KV Namespace ID"
```

正式部署不需要 `preview_id`。然后执行：

```bat
npx wrangler login
npx wrangler pages project create cfpulse-pages --production-branch main
npx wrangler pages secret put UUID --project-name cfpulse-pages
npx wrangler pages secret put ADMIN_SECRET --project-name cfpulse-pages
npx wrangler pages deploy dist --project-name cfpulse-pages --branch main
```

如果 Pages 项目已经存在，不要重复执行 `pages project create`，直接更新 Secret 和部署。`ADMIN_SECRET` 可选。

更新 Pages 版时，把最新 `worker.js` 重新复制为 `cfpulse-pages\dist\_worker.js`，再执行：

```bat
npx wrangler pages deploy dist --project-name cfpulse-pages --branch main
```

也可以直接下载仓库根目录最新的 `cfpulse-pages.zip`，在 Cloudflare Pages 页面重新上传。

## 首次使用

1. 打开部署域名。
2. 输入 UUID，或输入独立管理口令进入 `/admin`。
3. 在面板选择客户端、地区和协议。
4. 保存配置。
5. 在“选择客户端”区域复制订阅地址，导入对应客户端。
6. 先测试原生域名节点，再测试优选节点，区分订阅问题和优选 IP 问题。

订阅地址默认隐藏为 `/<UUID>/sub`。不要公开订阅地址、管理地址和 UUID。

## 功能

- Workers / Pages 双部署形态，共用同一份源码
- VLESS、Trojan、xhttp 多协议
- Clash / Mihomo、Surge、Sing-Box、Loon、Quantumult X、V2Ray 通用订阅
- 多来源优选 IP / 域名汇聚、去重和地区配额
- 标准模式与进阶模式
- ECH、TLS 分片、ProxyIP、SOCKS5 兜底
- 独立管理口令与严格模式
- 网络测试、延迟测试和系统状态
- 配置保存在 KV，面板保存后生效

## 可选环境变量

| 变量 | 说明 |
| --- | --- |
| `UUID` | 必填，登录口令与节点凭据，请用 Secret 保存 |
| `ADMIN_SECRET` | 可选，独立管理口令，也可在面板设置 |
| `TROJAN_PASSWORD` | 可选，Trojan 密码，不填使用 UUID |
| `DOMAIN` | 可选，指定域名，不填自动使用访问域名 |
| `SNI_DOMAIN` | 可选，节点 SNI / Host 域名，须已绑定当前项目 |
| `BACKUP_DOMAIN` | 可选，备用域名 |
| `WSPATH` | 可选，WebSocket 路径；不填使用固定根路径 |
| `SUB_PATH` | 可选，公开订阅别名路径 |
| `SUB_TOKEN` | 可选，开启后订阅需要 token 参数 |
| `CFIP_COUNT` | 可选，优选节点上限，默认 999 |
| `CFIP_URL` | 可选，汇聚模式 IP 列表 URL |
| `GENERATOR_URL` / `SUB` | 可选，生成器模式域名 |
| `PROXYIP` | 可选，预填 ProxyIP 列表 |
| `SOCKS5` | 可选，SOCKS5 兜底地址 |

## 安全提示

- UUID 同时出现在订阅地址中，拿到订阅的人可能进入面板。建议设置独立管理口令，确认能登录后开启严格模式。
- UUID、管理地址、订阅地址、API Token 不要发到公开聊天、Issue 或仓库。
- 怀疑 UUID 泄露时，立即更换 `UUID` Secret，重新部署并重新导入订阅。
- 忘记独立管理口令时，可在 Cloudflare 后台重设 `ADMIN_SECRET`，或把 KV `config` 中的 `adminStrict` 改为 `false` 恢复旧入口。
- 默认优选源、生成器和预置 ProxyIP 为第三方服务；不需要时可在面板关闭或替换。

## 说明

- Workers 不支持出站 UDP；DNS 53 端口经 DoH 兜底，其他纯 UDP 应用可能失败。
- xhttp 需要自定义域名，并需要在 Cloudflare 开启 gRPC（HTTP/2）。
- Pages 没有 Cron；需要定时预热时优先使用 Workers 版或 CFPulse Deployer 的 Workers 部署。

## 相关链接

- CFPulse：[github.com/lucas8864/CFPulse](https://github.com/lucas8864/CFPulse)
- 自动部署云端工具：[cfpulse-deployer.pages.dev](https://cfpulse-deployer.pages.dev/)
- 博客：[www.sevblog.xyz](https://www.sevblog.xyz/)

## 参考与致谢

CFPulse 的设计和迭代参考了 Cloudflare 生态中多个优秀项目的处理思路，包括 **cfnew、CFBox、[edgetunnel](https://github.com/cmliu/edgetunnel)、[CFPilot](https://github.com/xmwengxing/CFPilot)、CFNext** 等。感谢这些项目在订阅生成、优选节点、ECH、WebSocket 数据转发和管理面板方面提供的经验与启发。

CFPulse 并非上述项目的简单复制，而是在对照其处理过程的基础上，结合自己的订阅管理、地区配额、双模式面板和 Workers / Pages 双部署形态重新实现。

## 免责声明

本项目仅供学习与技术研究使用。请遵守你所在国家或地区的法律法规，以及 Cloudflare 的服务条款；因使用本项目产生的任何后果由使用者自行承担。
