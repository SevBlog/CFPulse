# CFPulse

![Version](https://img.shields.io/badge/version-v1.3.11-blue)
![License](https://img.shields.io/badge/license-MIT-green)
![Cloudflare Workers](https://img.shields.io/badge/Cloudflare-Workers%20%2F%20Pages-orange)
[![GitHub stars](https://img.shields.io/github/stars/SevBlog/CFPulse?style=social)](https://github.com/SevBlog/CFPulse)

**快速开始：** [云端一键部署](https://cfpanel.sevelin.dpdns.org/) · [AI 智能部署](#方式二ai-智能部署muse--codex-等) · [Windows 11 脚本部署](#windows-11-脚本部署powershell) · [部署方式怎么选](#部署方式怎么选) · [常见问题](#常见问题)

<details>
<summary>目录</summary>

- [为什么选择 CFPulse](#为什么选择-cfpulse)
- [使用场景](#使用场景)
- [部署方式怎么选](#部署方式怎么选)
- [方式一：云端一键部署工具](#方式一云端一键部署工具)
- [方式二：AI 智能部署](#方式二ai-智能部署muse--codex-等)
- [Windows 11 脚本部署](#windows-11-脚本部署powershell)
- [首次使用](#首次使用)
- [面板功能一览](#面板功能一览)
- [部署后检查](#部署后检查)
- [更新与回滚](#更新与回滚)
- [常见问题](#常见问题)
- [环境变量](#环境变量)
- [安全提示](#安全提示)
- [项目热度](#-项目热度)

</details>

**CFPulse，目前 Cloudflare 订阅项目中的最优解。**

一次部署，坐拥 Cloudflare 全球边缘网络；节点池、订阅中心、管理面板，全部归你。不买服务器，不租节点，不再受制于人。

很多同类项目只解决“生成一条订阅”：节点从哪里来、地区怎么配、配置怎么改、订阅泄露怎么办、更新时要不要重装，往往还要靠用户自己拼。CFPulse 把这些环节一次做完——优选节点自动汇聚、地区配额智能编排、多协议统一输出、多客户端一键适配、配置云端保存、面板独立保护。Workers / Pages 双形态共用同一份源码，不用维护容器，不用准备源站；新手打开标准模式就能用，进阶用户展开完整控制，ECH、ProxyIP、路径、出站签名、优选源和地区策略全部可调。部署后就是一套能长期使用的系统，而不是一个临时脚本。

## 使用场景

- **手机 + 电脑多设备**：一套订阅同时喂给 v2rayNG、v2rayN、Clash / Mihomo、Surge、Sing-Box、Loon、Quantumult X，换设备不用重新找节点。
- **节点失效不失联**：优选池自动汇聚、去重和补位，单个 IP 或域名失效时订阅里始终有备用节点。
- **地区自己说了算**：亚太优先、北美欧洲次之、其他地区兜底，配额可调，不被默认节点列表绑死。
- **长期免维护**：配置存 KV、UUID 文本变量后台可见，更新代码不丢配置；云端一键部署和 AI 智能部署都能替你完成更新与验证。
- **订阅与面板分离**：隐藏订阅入口加独立管理口令，订阅泄露不等于面板失守。

```mermaid
flowchart LR
    A[优选源汇聚] --> B[CFPulse 节点池<br/>地区配额 · 去重补位]
    B --> C[多客户端订阅]
    C --> D[手机 / 电脑 / 路由器]
    E[管理面板<br/>标准 / 进阶双模式] --> B
    F[云端一键部署 / AI 智能部署] --> E
```

## 为什么选择 CFPulse

| 能力 | CFPulse 的优势 |
| --- | --- |
| 部署 | Workers / Pages 双形态，云端一键部署、AI 智能部署、页面部署、命令行部署全覆盖 |
| 节点池 | 多来源优选 IP / 域名汇聚去重，亚太优先、北美欧洲次之、其他地区兜底，地区配额不靠堆数量 |
| 订阅 | 统一订阅固定 VLESS+WS+TLS（VLESS 锁定开启；Trojan/xhttp 仅旧构建器下发），Clash / Mihomo、Surge、Sing-Box、Loon、Quantumult X、V2Ray 一键复制 |
| 面板 | 中文 HUD 界面，标准 / 进阶双模式，左侧导航、手机自适应、配置保存即生效 |
| 安全 | 隐藏订阅入口、独立管理口令、严格模式，订阅泄露不等于面板失守 |
| 更新 | 云端一键部署工具每次部署自动读取 CFPulse GitHub 最新源码，更新项目不丢 KV 配置和变量 |
| 可控性 | 优选源、兜底源、ECH、ProxyIP、SOCKS5、路径、签名和高级控制都在面板内，不被默认参数绑死 |

**一句话：别人给你一条订阅，CFPulse 给你一整套订阅系统。**

当前版本：**v1.3.11**

## 部署方式怎么选

| 方式 | 适合谁 | Cron 预热 | 说明 |
| --- | --- | --- | --- |
| 方式一：云端一键部署工具 | 想最快部署 | Workers 版有 | Web 页面填写 Cloudflare API Token，自动创建项目、UUID、KV 和域名 |
| 方式二：AI 智能部署 | 想让 AI 全程代劳 | Workers 版有 | 把仓库交给 Muse、Codex 等 AI 智能体，一句话完成部署、验证和故障排查 |
| Windows 11 脚本部署 | Windows 用户想一条命令装好 | Workers 版有 | PowerShell 在线执行或本地运行 `scripts/cfpulse-deploy.ps1`，网页授权或 API Token 二选一 |
| 方式三：页面部署 Workers | 正式长期使用 | 有 | 在 Cloudflare 控制台粘贴 `worker.js`，仓库根目录就是 Workers 项目，推荐 |
| 方式四：页面部署 Pages | 想用 Pages 自定义域名 | 无 | 下载 `cfpulse-pages.zip`，直接拖到 Cloudflare Pages 上传 |
| 方式五：命令行部署 Workers | 熟悉 Wrangler | 有 | 克隆仓库后用 Wrangler 部署和更新 |
| 方式六：命令行部署 Pages | 熟悉 Wrangler 且要用 Pages | 无 | 单独目录放 `_worker.js`，用 Wrangler 部署和更新 |

Workers 与 Pages 共用同一份 CFPulse 源码，KV 绑定名均为 `KV`，`UUID` 为文本变量（后台可见，忘记可查），`ADMIN_SECRET` 为 Secret。Pages 没有 Cron，默认订阅会在请求时同步抓取优选源；Workers 版每 20 分钟预热优选池。

## 方式一：云端一键部署工具

云端一键部署工具：[cfpanel.sevelin.dpdns.org](https://cfpanel.sevelin.dpdns.org/)

### 先创建 Cloudflare API Token

登录 [Cloudflare 控制台](https://dash.cloudflare.com/)，点击右上角头像，进入 **My Profile → API Tokens → Create Token → Create Custom Token**，按下面添加权限：

| 类型 | 权限 | 用途 |
| --- | --- | --- |
| Account | Workers Scripts Edit | 创建、更新 Workers，写入变量，设置 Cron 和 Custom Domain |
| Account | Workers KV Storage Edit | 创建或复用 KV，并绑定到项目 |
| Account | Cloudflare Pages Edit | 创建、更新 Pages 项目，上传 `_worker.js`，写入变量和绑定 |
| Account | Account Settings Read | 读取账户信息和 `workers.dev` 子域 |
| Zone | Workers Routes Edit | 绑定 Workers 自定义域名，迁移旧 Route |
| Zone | DNS Edit | 创建 Pages 自定义域名所需的 DNS 记录，清理旧占位记录 |
| Zone | Zone Read | 读取可绑定的 Zone |

资源范围这样选：

- **Account Resources**：选择要部署 CFPulse 的 Cloudflare 账号。
- **Zone Resources**：选择要绑定自定义域名的 Zone；只使用 `workers.dev` / `pages.dev`、不绑自定义域名时，可以不添加 Zone 权限。
- **TTL**：建议设置较短的有效期；部署完成后不再使用时，可在 Cloudflare 后台删除该 Token。

创建完成后立即复制 Token。Token 只显示一次，不要发到聊天、截图、Issue 或公开仓库。

### 使用一键部署工具

1. 打开 [云端一键部署工具](https://cfpanel.sevelin.dpdns.org/)。
2. 填入刚创建的 Cloudflare API Token，点击 **验证并加载账户**。
3. 选择账户；需要自定义域名时再选择 Zone，不选 Zone 则使用 `workers.dev` 或 `pages.dev`。
4. 选择 **Workers** 或 **Pages**，再选择新建项目或更新已有项目。更新已有项目时，UUID、ADMIN_SECRET、KV 留空表示保留原值。
5. 点击 **开始部署**，等待日志显示部署完成。
6. 保存页面生成的 UUID 和管理口令，不要公开。
7. 打开部署完成后的域名，进入管理面板复制订阅地址。

一键部署工具会自动处理：

- 随机项目名和 UUID
- KV 创建或复用，绑定名固定为 `KV`
- `UUID` 使用文本变量保存（后台可见），`ADMIN_SECRET` 使用 Secret 保存
- Workers 的 `workers.dev`、Cron 和 Custom Domain 绑定
- Pages 的 `_worker.js` 上传和自定义域名绑定
- 部署日志与结果验证

API Token 只在本次部署请求中使用。部署完成后，如不再需要自动部署，建议在 Cloudflare 后台删除该 Token；不要把 Token 发到聊天、截图、Issue 或公开仓库。

## 方式二：AI 智能部署（Muse / Codex 等）

云端一键部署工具是网页里填 Token 点按钮；AI 智能部署是同一套自动化交给 AI 执行：仓库内置部署脚本 [`scripts/ai-deploy.mjs`](scripts/ai-deploy.mjs)，AI 只需要运行一条命令，脚本自动完成创建 KV、写入变量、设置 Cron、绑定域名和部署验证。Muse、Codex、Muse、Cursor 等能执行命令的 AI 都可以。

### Muse 用户（新的 Muse 环境）

在 Muse 里不用装任何东西，也不用设置环境变量。用户只做三步：

1. 对 Muse 说一句话：

   > 按 https://github.com/SevBlog/CFPulse 的 README，用 AI 智能部署把 CFPulse 部署到我的 Cloudflare 账号，Workers 版，绑定随机子域到我的域名，部署完验证并把访问地址和凭据给我。

2. 按[方式一的权限表](#先创建-cloudflare-api-token)在 Cloudflare 控制台创建一个 API Token（右上角头像 → My Profile → API Tokens → Create Token → Create Custom Token），复制备用，只显示一次。
3. Muse 弹出安全连接卡时，把 Token 粘进去提交。Token 进入 Muse 安全存储，不进聊天记录，Muse 本身看不到它的值。

之后 Muse 自动完成验证 Token、识别账号、拉最新源码、创建 KV、生成 UUID 和管理口令、以文本变量/Secret 写入、设置 Cron、绑定 Custom Domain、验证根路径和订阅节点数，最后交付访问地址和凭据。中间弹出的授权确认点批准即可。以后更新直接说“更新 CFPulse 到最新版，保留原配置”，不用再建 Token。

### Codex / Cursor 等本地 AI 用户

按[方式一的权限表](#先创建-cloudflare-api-token)创建一个 Cloudflare API Token，注入 AI 运行环境（环境变量或工具的安全入口），不要发到聊天：

```bash
export CLOUDFLARE_API_TOKEN="你的 Token"
```

Account ID 不用填，脚本自动识别；Token 下有多个账号时，再补 `CLOUDFLARE_ACCOUNT_ID` 指定。没有 Token，任何 AI 都部署不了。

### 把这段话发给 AI

```text
请部署 CFPulse：克隆 https://github.com/SevBlog/CFPulse 后，在仓库根目录运行 node scripts/ai-deploy.mjs 。
Token 已通过环境变量 CLOUDFLARE_API_TOKEN 提供，不要让我把 Token 发到聊天，也不要用 wrangler login。
脚本输出的凭据文件位置和访问地址告诉我，UUID 和管理口令不要打印到聊天。
脚本失败时，把原始报错和停在哪一步告诉我，不要反复重试。
```

### 脚本自动完成什么

- 验证 Token，自动识别 Cloudflare 账号
- 随机生成项目名、UUID 和管理口令，凭据写入本地 `.cfpulse-credentials.txt`（权限 600）
- 创建 KV 并绑定为 `KV`，UUID 以文本变量保存（后台可见）、ADMIN_SECRET 以 Secret 保存
- Workers 版：上传源码、设置每 20 分钟 Cron、启用 workers.dev
- Pages 版：创建项目、配置 Production/Preview 的变量与 KV、Direct Upload 部署
- 绑定自定义域名（Workers 用 Custom Domain 直接绑定，不用 Route）
- 验证根路径 200、订阅可生成并报告节点数

### 可选参数

| 参数 | 说明 |
| --- | --- |
| `--type pages` | 部署 Pages 版，默认 Workers 版 |
| `--name my-cfpulse` | 指定项目名，默认随机生成 |
| `--zone example.com` | 在该 Zone 下绑定随机子域 `项目名.example.com` |
| `--domain node.example.com` | 绑定指定自定义域名 |
| `--update --name 已有项目名` | 更新已有项目，保留原 KV、UUID 和变量 |
| `--latest` | 忽略仓库内源码，拉取 GitHub main 最新 `worker.js` |
| `--check` | 只验证 Token 和账号，不部署 |

例如部署 Workers 版并绑定域名：

```bash
node scripts/ai-deploy.mjs --zone example.com
```

需要 Node.js 18 或更新版本。脚本失败会停在出错步骤并打印原始报错；常见原因：Token 权限不足、域名 Zone 不在同一账号、Node 版本太旧。

安全边界：

- API Token 只通过环境变量或 AI 工具的安全入口提供，不要粘贴到聊天、截图或公开仓库；部署完成后删除或缩短 Token 有效期。
- UUID 和管理口令只在本地凭据文件里，保存后删除该文件；完整订阅地址从面板复制，不要转发。
- AI 说“部署成功”后，自己打开访问地址确认面板和订阅可用。

**云端工具点按钮，AI 一条命令。别人给你脚本让你自己装，CFPulse 让 AI 替你装好、验好、维护好。这就是高度不同。**

## Windows 11 脚本部署（PowerShell）

Windows 11 用户不用克隆仓库、不用装 Wrangler，一条命令完成部署。脚本 [`scripts/cfpulse-deploy.ps1`](scripts/cfpulse-deploy.ps1) 已实机测试通过。

### 在线执行（不下载到本地）

打开 PowerShell，粘贴运行：

```powershell
irm https://raw.githubusercontent.com/SevBlog/CFPulse/main/scripts/cfpulse-deploy.ps1 | iex
```

### 本地安装执行

先下载脚本到当前目录，再运行：

```powershell
irm https://raw.githubusercontent.com/SevBlog/CFPulse/main/scripts/cfpulse-deploy.ps1 -OutFile cfpulse-deploy.ps1
powershell -ExecutionPolicy Bypass -File .\cfpulse-deploy.ps1
```

也可以在 GitHub 仓库 `scripts/` 目录直接下载 `cfpulse-deploy.ps1` 后，用上面第二条命令本地运行。

### 脚本流程

1. 选择授权方式：`1` 网页授权（默认，浏览器登录 Cloudflare，需 Node.js，脚本会调用 Wrangler 登录）；`2` API Token（脚本自动打开预填权限的 Token 创建页，创建后粘贴回来，权限含 Workers Scripts / KV / Pages 编辑、账户设置读取、Workers 路由编辑、DNS 编辑、Zone 读取）。
2. 选择部署类型：`1` Workers（默认，含 Cron 每 20 分钟预热）；`2` Pages。
3. 输入部署名，或回车使用随机名。
4. 选择自定义域名：回车跳过（只用 workers.dev / pages.dev）；`1` 自动用 `部署名.根域名`；`2` 自定义输入 `name.根域名` 格式（根域名单独绑定会被拦截）。
5. 脚本自动完成：识别账号 → 创建 KV → 生成 UUID（文本变量，后台可见）与 ADMIN_SECRET → 下载最新源码并校验 → 部署 → 绑定 workers.dev / pages.dev 与自定义域名 → `/healthz` 验证。
6. 输出管理地址和订阅地址，凭据保存到本地 `cfpulse-credentials-<名称>.txt`，保存后请删除该文件，不要转发完整订阅地址。

注意：Pages 版绑定自定义域名时脚本会通过 cf 命令自动创建 CNAME（网页授权会再弹一次授权）；自动创建失败时脚本会明确提示手动添加的记录类型、名称、目标和代理开关。Workers 版自定义域名由 Cloudflare 自动建 DNS 和证书，网页授权即可完成。

## 方式三：Cloudflare 页面部署 Workers

仓库根目录就是 Workers 项目，不需要进入子目录。按下面顺序做，避免代码先上线但 KV、变量还没绑定的中间状态。

1. 登录 [Cloudflare 控制台](https://dash.cloudflare.com/)。
2. 创建 KV：进入 **Storage & Databases → KV → Create namespace**，名称可填 `cfpulse-kv`。
3. 进入 **Workers & Pages → Create → Workers → Create Worker**，输入 Worker 名称并点击 **Deploy**。
4. 进入该 Worker 的 **Settings → Bindings → Add → KV namespace**：
   - Variable name：`KV`
   - KV namespace：选择刚创建的命名空间
5. 进入 **Settings → Variables and Secrets**，添加：
   - 文本变量 `UUID`：必填，自己生成一个随机 UUID（文本保存，后台可见）。
   - Secret `ADMIN_SECRET`：可选，独立管理口令，至少 8 位，不能与 UUID 相同。
6. 点击 **Edit code**，删除默认代码，把本仓库根目录 [`worker.js`](worker.js) 全文粘贴进去，点击 **Deploy**。
7. 可选：进入 **Settings → Domains & Routes → Add → Custom Domain**，把域名直接绑定到 Worker。不要用 Worker Route 代替 Custom Domain。
8. 可选但推荐：进入 **Settings → Triggers → Cron Triggers**，添加 `*/20 * * * *`，定时预热优选池。
9. 打开 Worker 域名或自定义域名，输入 UUID 或独立管理口令进入面板。

## 方式四：Cloudflare 页面部署 Pages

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
   - 文本变量 `UUID`：必填（文本保存，后台可见）。
   - Secret `ADMIN_SECRET`：可选，独立管理口令。
9. 进入 **Settings → Runtime**，确认：
   - Compatibility date：`2026-12-23` 或更新日期
   - Compatibility flags：包含 `nodejs_compat`
10. 重新部署 Pages 项目，使 KV、变量和 Runtime 设置生效。Direct Upload 项目在 **Deployments** 中重新上传 `cfpulse-pages.zip`，或使用最新部署的 **Retry deployment**；只改设置不重新部署不会生效。
11. 可选：进入 **Custom domains → Set up a domain**，绑定自己的域名。
12. 打开 Pages 域名或自定义域名，输入 UUID 或独立管理口令进入面板。

Pages 没有 Cron。默认订阅请求时会同步抓取优选源，因此首次更新可能比 Workers 版稍慢。

## 方式五：命令行部署 Workers

需要 Node.js 和 Wrangler。仓库根目录已经包含 `worker.js` 与 Workers 版 `wrangler.toml`。

```bash
git clone https://github.com/SevBlog/CFPulse.git
cd CFPulse
npx wrangler login
npx wrangler whoami
npx wrangler kv namespace create cfpulse-kv
```

根目录 `wrangler.toml` 已包含可用的兼容日期、`nodejs_compat`、Cron 和 KV 绑定段。把上一条命令返回的 KV `id` 替换到 `wrangler.toml` 中：

```toml
[[kv_namespaces]]
binding = "KV"
id = "你的 KV Namespace ID"

[vars]
UUID = "你的 UUID（必填，文本变量，后台可见；可用在线 UUID 生成器生成）"
```

先部署一次创建 Worker，再设置变量，最后重新部署使变量生效（UUID 用文本变量、后台可见；ADMIN_SECRET 用 Secret）：

```bash
npx wrangler deploy
npx wrangler secret put ADMIN_SECRET
# UUID 请在后台 Settings → Variables 添加为文本变量（后台可见）
npx wrangler deploy
```

如果提示 Worker 名称已被占用，修改 `wrangler.toml` 顶部的 `name` 后重新部署。

`ADMIN_SECRET` 可选；不需要时可以跳过。Workers 版 `wrangler.toml` 已包含每 20 分钟 Cron。

绑定自定义域名时，在 Cloudflare 控制台进入 Worker 的 **Settings → Domains & Routes → Add → Custom Domain**，把域名直接绑定到该 Worker。

更新 Workers 版：

```bash
git pull
npx wrangler deploy
```

更新代码不会自动删除 KV 配置和变量。

## 方式六：命令行部署 Pages

Pages 命令行部署使用单独目录，避免与根目录 Workers 配置混在一起。正式部署不需要 `preview_id`，也不需要为 Preview 专门创建 KV。

### Windows

```bat
git clone https://github.com/SevBlog/CFPulse.git
cd CFPulse
if not exist cfpulse-pages\dist mkdir cfpulse-pages\dist
copy /Y worker.js cfpulse-pages\dist\_worker.js
cd cfpulse-pages
```

### Linux / macOS

```bash
git clone https://github.com/SevBlog/CFPulse.git
cd CFPulse
mkdir -p cfpulse-pages/dist
cp worker.js cfpulse-pages/dist/_worker.js
cd cfpulse-pages
```

在 `cfpulse-pages` 目录新建 `wrangler.toml`。KV ID 换成自己的；没有 KV 时先执行 `npx wrangler kv namespace create cfpulse-kv` 创建。

```toml
name = "cfpulse-pages"
pages_build_output_dir = "./dist"
compatibility_date = "2026-12-23"
compatibility_flags = ["nodejs_compat"]

[[kv_namespaces]]
binding = "KV"
id = "你的 KV Namespace ID"

[vars]
UUID = "你的 UUID（必填，文本变量，后台可见；可用在线 UUID 生成器生成）"
```

首次部署：

```bash
npx wrangler login
npx wrangler whoami
npx wrangler pages project create cfpulse-pages --production-branch main
npx wrangler pages secret put ADMIN_SECRET --project-name cfpulse-pages
npx wrangler pages deploy dist --project-name cfpulse-pages --branch main
```

如果 Pages 项目已经存在，不要重复执行 `pages project create`。`ADMIN_SECRET` 可选；不需要时跳过对应命令。`UUID` 必填，写在上面 `wrangler.toml` 的 `[vars]` 里（文本变量，后台可见，忘记可查），缺了部署后会报 UUID 未设置。

更新 Pages 版：把最新 `worker.js` 重新复制为 `cfpulse-pages/dist/_worker.js`，然后执行：

```bash
npx wrangler pages deploy dist --project-name cfpulse-pages --branch main
```

也可以直接下载仓库根目录最新的 `cfpulse-pages.zip`，在 Cloudflare Pages 页面重新上传。

## 首次使用

1. 打开部署域名。
2. 登录面板，二选一：
   - 未设置独立管理口令时：在登录页输入部署时设置的 `UUID`。
   - 已设置独立管理口令时：输入管理口令进入 `/admin`；确认可用后建议开启严格模式，关闭 UUID 登录入口。
3. 在面板选择客户端、地区和协议。
4. 保存配置。
5. 在“选择客户端”区域复制订阅地址，导入对应客户端。
6. 先测试原生域名节点，再测试优选节点，区分订阅问题和优选 IP 问题。

订阅地址默认隐藏为 `/<UUID>/sub`。不要公开订阅地址、管理地址和 UUID。

## 面板功能一览

**标准模式**适合日常使用，只保留常用设置：

- 选择客户端并复制订阅
- 地区、协议和节点数量
- 优选订阅与自定义节点
- 独立管理口令

**进阶模式**展开完整控制：

- 节点池：上限留空为全量不限（也可填正整数封顶、填 0 同样全量不限），亚太优先填满、北美欧洲中转不超过 25%、其他地区不超过 10%，空位由官方随机优选补满；汇聚源是主力，兜底源只在池子不够时才抓。
- 连接形态：ECH 默认开启并注入全部 TLS 节点，统一订阅形态固定 path=/?ed=2048、fp=chrome、无 TLS 分片；ProxyIP 就近匹配，SOCKS5 兜底可选。
- 优选源、兜底源、自定义优选域名和地区配额全部可调，保存即生效。
- 路径配置、出站签名、高级控制、网络测试和系统状态一应俱全。

## Clash Verge 链式家宽

CFPulse 内置链式家宽订阅，面向 Clash Verge Rev（Mihomo 内核）：先经 CF 前置节点，再经家宽节点出站，落地为住宅 IP。家宽是**独立订阅**，普通订阅不受影响，两条订阅在 Verge 里分开导入、按需切换。

使用步骤：

1. 打开面板，开启家宽订阅开关并保存。
2. 复制面板中的 CLASH 家宽订阅地址。
3. 在 Clash Verge Rev 中新建订阅（Profiles → New → URL），粘贴地址导入。
4. 启用该订阅，在代理组中选择「🏠 家宽自动」或手动挑家宽节点，前置组「⚡ CF前置」自动测速选优。
5. 先测延迟，再打开真实网站和视频验证落地效果。

说明：

- 前置节点带 ECH 与 Chrome 指纹，家宽节点通过 `dialer-proxy` 链式拨号，配置由订阅自动生成，不用手改 YAML。
- 家宽节点来自公开源，存活率约一半属正常，掉线节点靠自动组切换；全灭时先更新订阅再测。
- 家宽出站需要较新的 Mihomo 内核，Verge 节点全失败时先升级 Clash Verge Rev 到最新版。

## 部署后检查

部署完成后按顺序检查，不要只看页面能不能打开：

1. 打开部署域名，能看到登录入口。
2. 输入 UUID 或独立管理口令，能进入面板。
3. 保存一次配置，刷新后配置仍在，说明 KV 绑定正确。
4. 复制订阅地址，在手机和电脑客户端中不连接节点直接更新订阅。
5. 连接原生域名节点，打开网页和视频。
6. 连接优选节点，再打开网页和视频。
7. Workers 版在 **Settings → Triggers** 确认 Cron 为 `*/20 * * * *`。

## 更新与回滚

- **Workers**：拉取最新代码后执行 `npx wrangler deploy`。更新不会自动删除 KV 配置和 Secret。
- **Pages 页面部署**：重新上传最新 `cfpulse-pages.zip`。
- **Pages 命令行部署**：更新 `dist/_worker.js` 后重新执行 `pages deploy`。
- **云端一键部署工具**：选择“更新已有项目”，UUID、ADMIN_SECRET、KV 留空表示保留原值。
- 更新前建议备份当前 `worker.js`、`wrangler.toml` 和 KV 中的 `config`。

回滚到上一版：

1. Workers：把备份的旧版 `worker.js` 重新部署（`npx wrangler deploy` 或在控制台粘贴旧代码部署）；Pages：重新上传备份的旧版 `cfpulse-pages.zip` 或旧版 `_worker.js`。
2. 如更新时改过面板配置，把备份的 KV `config` 写回；只回滚代码时不要动 KV 和变量。
3. UUID 未更换时，旧订阅、旧节点和旧管理入口继续可用，不需要重新导入。
4. 回滚后按“部署后检查”重新验证面板登录、订阅更新和节点连接。
- 更换 UUID 后，旧订阅、旧节点和旧管理入口会失效，必须重新导入订阅。

## 常见问题

### 打开域名显示 1101

请求已经到达 Worker，但脚本执行异常。先检查 Compatibility date、`nodejs_compat`、KV 绑定名是否为 `KV`、`UUID` 变量是否存在，再到 Worker 的 **Logs** 查看最新异常。

### 打开域名显示 522

请求没有正确落到 Worker。检查自定义域名是否直接绑定到目标 Worker / Pages 项目，DNS 是否指向正确项目；Workers 不要用 Route 代替 Custom Domain。

### 能打开面板，但配置保存失败

优先检查 KV 是否绑定、绑定名是否严格为 `KV`。Pages 修改绑定或变量后必须重新部署才会生效。

### UUID 无效

确认输入的是部署时设置的 `UUID`，不是项目名、KV ID 或管理口令。更换过 UUID 时，旧订阅和旧管理入口都会失效。

### Pages 上传后打开是空白或 404

确认上传的是仓库根目录 `cfpulse-pages.zip`，且压缩包根目录只有 `_worker.js`。不要把 `_worker.js` 放进子目录，也不要把整个仓库重新打包上传。

### 订阅更新失败

先分段判断：浏览器打开部署域名是否正常、客户端日志停在 DNS / TLS / HTTP 哪一段、连接节点后更新是否正常。浏览器正常但客户端在 TLS 握手阶段失败时，问题通常不在订阅内容本身，应换一个随机子域或 Pages / Workers 入口对照测试。

### 订阅能更新，但节点不能连接

先连接原生域名节点，再连接优选节点。原生正常、优选失败时检查优选 IP / 域名；两者都失败时检查 UUID、域名绑定、协议开关和客户端导入的订阅是否为最新版本。

## 环境变量

正常部署只配 `UUID`、`KV`，建议再配 `ADMIN_SECRET`；其余都是可选初始值，基本不用动，面板里保存的配置优先于环境变量。

### 必填 / 推荐

| 变量 / 绑定 | 说明 |
| --- | --- |
| `UUID` | 必填，登录口令与节点凭据，用文本变量保存（后台可见） |
| `KV` | 必填，KV 命名空间绑定，绑定名固定为 `KV`，保存面板配置（代码也认别名 `CONFIG_KV`） |
| `ADMIN_SECRET` | 推荐，独立管理口令，用 Secret 保存（代码也认别名 `ADMIN_PASSCODE`） |

### 可选（一般不用动）

| 变量 | 说明 |
| --- | --- |
| `DOMAIN` | 主域名；不填自动用访问域名 |
| `BACKUP_DOMAIN` | 备用域名（如 workers.dev 地址）；别名 `ALT_DOMAIN` |
| `INCLUDE_BACKUP_DOMAIN` | 是否下发备用域名节点，默认开，填 `0/false/no/off` 关闭；别名 `BACKUP_DOMAIN_ENABLED` |
| `SNI_DOMAIN` | 节点 SNI/Host 域名；别名 `NODE_DOMAIN` |
| `WSPATH` | WebSocket 路径；不填用 `/` |
| `SUB_PATH` | 公开订阅别名路径 |
| `SUB_TOKEN` | 订阅访问令牌 |
| `SUB_SIGN_SECRET` | 签名订阅密钥 |
| `CFIP_URL` | 兜底优选源 URL |
| `CFIP_COUNT` | 节点上限；留空=全量不限，正整数=按填的上限，`0`=全量不限 |
| `GENERATOR_URL` | 优选订阅生成器地址；别名 `SUB` |
| `PROXYIP` | ProxyIP 列表；不填用预置列表 |
| `SOCKS5` | SOCKS5 出站，格式 `host:port[:user:pass]` |
| `TROJAN_PASSWORD` | Trojan 密码；不填用 UUID |
| `CUSTOM_DNS` | ECH 的 DoH 地址；别名 `CUSTOMDNS`、`DOH_URL` |
| `ALPN` | ALPN 值；不填为空 |
| `XHTTPPATH` | xhttp 路径；不填用 `/xhttp` |
| `RACE_DIAL` | 并行拨号开关，填 `1/true/yes/on` 开 |
| `UP_BATCH` | 上行合包开关，填 `1/true/yes/on` 开 |
| `XHTTP_PADDING` | xhttp 填充开关，填 `1/true/yes/on` 开 |
| `XHTTP_XMUX` | xhttp xmux 开关，填 `1/true/yes/on` 开 |
| `DATA_BUDGET_MB` | 单会话流量上限（MB，上下行合计），默认 `2048`，填 `0` 不限；面板高级控制里也可改 |

## 安全提示

- UUID 同时出现在订阅地址中，拿到订阅的人可能进入面板。建议设置独立管理口令，确认能登录后开启严格模式。
- UUID、管理地址、订阅地址、API Token 不要发到公开聊天、Issue 或仓库。
- 怀疑 UUID 泄露时，立即更换 `UUID` 变量，重新部署并重新导入订阅。
- 内置防滥用：拨号目标为私有/保留地址（含云元数据地址）时直接拒绝；单会话流量默认上限 2048MB，超限自动断开。
- 忘记独立管理口令时，可在 Cloudflare 后台重设 `ADMIN_SECRET`，或把 KV `config` 中的 `adminStrict` 改为 `false` 恢复旧入口。
- 默认汇聚源（bestcf.pages.dev / GitHub 公开列表）、内置 11 个优选域名、生成器和预置 ProxyIP 为第三方服务；不需要时可在面板关闭或替换。内置优选域名删汇聚源行不关闭，需关「启用优选域名」开关。
- Clash/Mihomo 订阅内置 Loyalsoldier 规则集、MetaCubeX Geo 数据（经 jsDelivr 每日更新）及公共 DNS（223.5.5.5、119.29.29.29，fallback 1.1.1.1、8.8.8.8）；不需要请在客户端改/删。

## 说明

- Workers 不支持出站 UDP；DNS 53 端口经 DoH 兜底，其他纯 UDP 应用可能失败。
- xhttp 需要自定义域名，并需要在 Cloudflare 开启 gRPC（HTTP/2）。
- Pages 没有 Cron；需要定时预热时优先使用 Workers 版或 云端一键部署工具的 Workers 部署。

## ☕ 请喝咖啡

CFPulse 免费开源、持续迭代。如果它帮你省了时间、避了坑，欢迎请作者喝杯咖啡，支持后续更新：

**[☕ Buy Me a Coffee](https://coffee-tip.pages.dev)**

支持 Ko-fi、PayPal、USDT（TRON / Polygon / Arbitrum One）等多种方式，金额随意。打赏后可在页面登记上榜，名字会出现在打赏榜单里。每一份支持都是下一次更新的动力，谢谢你。

## 相关链接

- CFPulse 源项目：[github.com/SevBlog/CFPulse](https://github.com/SevBlog/CFPulse)（Fork 后请保留此链接，方便找回源项目与最新版本）
- 云端一键部署工具：[cfpanel.sevelin.dpdns.org](https://cfpanel.sevelin.dpdns.org/)
- 博客：[www.sevblog.xyz](https://www.sevblog.xyz/)

## 参考与致谢

CFPulse 的设计和迭代参考了 Cloudflare 生态中多个优秀项目的处理思路：

- [cfnew](https://github.com/byJoey/cfnew)：订阅生成与优选节点处理思路。
- [CFBox](https://github.com/PAICNI/CFBox)：请求内同步抓源、节点组装与管理面板形态。
- [edgetunnel](https://github.com/cmliu/edgetunnel)：优选订阅生成器与多协议输出经验。
- [CFPilot](https://github.com/xmwengxing/CFPilot)：优选测试与部署体验思路。

感谢这些项目在订阅生成、优选节点、ECH、WebSocket 数据转发和管理面板方面提供的经验与启发。

CFPulse 并非上述项目的简单复制，而是在对照其处理过程的基础上，结合自己的订阅管理、地区配额、双模式面板和 Workers / Pages 双部署形态重新实现。

## ⭐ 项目热度

[![Star History Chart](https://api.star-history.com/svg?repos=SevBlog/CFPulse&type=Date)](https://star-history.com/#SevBlog/CFPulse&Date)

## License

[MIT](LICENSE)

## 免责声明

本项目仅供学习与技术研究使用。请遵守你所在国家或地区的法律法规，以及 Cloudflare 的服务条款；因使用本项目产生的任何后果由使用者自行承担。
