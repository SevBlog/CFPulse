# CFPulse Pages 版

适用于 Cloudflare Pages Advanced Mode，入口文件为 `dist/_worker.js`。Pages 没有 Cron，默认订阅在请求内同步抓源；需要预热时可另保留一个 Workers 版跑 Cron。

## 部署方法

### 1. 准备

安装 Node.js LTS，解压本包，在目录中打开 PowerShell 或终端。`dist` 里只放 `_worker.js`。

### 2. 登录 Cloudflare

```powershell
npx wrangler login
npx wrangler whoami
```

### 3. 创建 KV

```powershell
npx wrangler kv namespace create cfpulse-kv
```

把输出的 `id` 填入 `wrangler.toml`，替换 `REPLACE_WITH_KV_NAMESPACE_ID`。绑定名必须保持 `KV`。正式部署不需要 `preview_id`。

### 4. 创建 Pages 项目

项目名可改，但要与 `wrangler.toml` 的 `name` 一致：

```powershell
npx wrangler pages project create cfpulse-pages --production-branch main
```

### 5. 设置 Secret

先生成 UUID：

```powershell
[guid]::NewGuid().ToString()
```

保存 UUID，不要公开。然后运行：

```powershell
npx wrangler pages secret put UUID --project-name cfpulse-pages
npx wrangler pages secret put ADMIN_SECRET --project-name cfpulse-pages
```

`ADMIN_SECRET` 至少 8 位，不能与 UUID 相同。

### 6. 部署

```powershell
npx wrangler pages deploy dist --project-name cfpulse-pages --branch main --commit-dirty=true
```

打开 `https://cfpulse-pages.pages.dev/`，预期 200。

### 7. 绑定自定义域名（可选）

Cloudflare 控制台 → **Workers & Pages** → `cfpulse-pages` → **Custom domains** → **Set up a custom domain**，填写随机子域。Pages 会创建 proxied CNAME 指向 `cfpulse-pages.pages.dev`；同名已有 A、AAAA、CNAME 时先确认用途再处理。

### 8. 验证

```powershell
curl.exe -I https://你的域名/
```

预期 200。管理入口为 `https://你的域名/<UUID>`，订阅为 `https://你的域名/<UUID>/sub`。手机和电脑不连节点更新订阅，再连节点测试。

## 更新代码

替换 `dist/_worker.js` 后运行：

```powershell
npx wrangler pages deploy dist --project-name cfpulse-pages --branch main --commit-dirty=true
```

修改 Secret 后也要重新部署，Pages 新 Secret 才生效。

## 常见问题

- 部署报项目 blocked：记录完整错误码和项目名，不要反复换名刷部署；先确认是旧项目状态还是账号限制。
- 自定义域名 522：先确认 `pages.dev` 能打开，再检查 Custom Domain 状态和 CNAME。
- 不要把 UUID、管理口令或完整订阅地址发到公开渠道。
