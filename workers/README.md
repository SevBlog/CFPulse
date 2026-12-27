# CFPulse Workers 版

适用于 Cloudflare Workers，带每 20 分钟 Cron 预热。

## 部署方法

### 1. 准备

安装 Node.js LTS，解压本包，在目录中打开 PowerShell 或终端。

### 2. 登录 Cloudflare

```powershell
npx wrangler login
npx wrangler whoami
```

### 3. 创建 KV

```powershell
npx wrangler kv namespace create cfpulse-kv
```

把输出的 `id` 填入 `wrangler.toml`，替换 `REPLACE_WITH_KV_NAMESPACE_ID`。绑定名必须保持 `KV`。

### 4. 设置 Secret

先生成 UUID：

```powershell
[guid]::NewGuid().ToString()
```

保存 UUID，不要公开。然后运行：

```powershell
npx wrangler secret put UUID
npx wrangler secret put ADMIN_SECRET
```

`UUID` 粘贴刚生成的 UUID；`ADMIN_SECRET` 设置至少 8 位独立管理口令，不能与 UUID 相同。

### 5. 部署

```powershell
npx wrangler deploy
```

部署输出会给出 `workers.dev` 地址。打开根路径应返回登录页。

### 6. 绑定自定义域名（可选）

在 `wrangler.toml` 顶层加入并重新部署：

```toml
routes = [
  { pattern = "cfpulse-随机串.example.com", custom_domain = true }
]
```

域名所在 Zone 必须在同一 Cloudflare 账号；同名已有 A、AAAA、CNAME 记录时先确认用途再处理。

### 7. 验证

```powershell
curl.exe -I https://你的域名/
```

预期 200。管理入口为 `https://你的域名/<UUID>`，订阅为 `https://你的域名/<UUID>/sub`。手机和电脑不连节点更新订阅，再连节点测试。

## 更新代码

替换 `worker.js` 后运行：

```powershell
npx wrangler deploy
```

KV 配置、Secret、Cron 和域名绑定保留。

## 常见问题

- `1101`：先看 Worker Logs；确认 `compatibility_date` 与 `compatibility_flags` 在 TOML 顶层，没有写进 `[observability]`。
- 自定义域名 `522`：先确认 `workers.dev` 能打开，再检查 Custom Domain 状态与 DNS 是否只有一条 proxied AAAA `100::`。
- 不要把 UUID、管理口令或完整订阅地址发到公开渠道。
