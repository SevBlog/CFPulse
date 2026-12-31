#!/usr/bin/env node
// CFPulse AI 一键部署：一条命令完成 KV、Secret、Cron、域名与验证。
// 用法见 README「方式二：AI 智能部署」。
import { readFile, writeFile, chmod } from "node:fs/promises";
import { existsSync } from "node:fs";
import { randomUUID, randomBytes, createHash } from "node:crypto";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const API = "https://api.cloudflare.com/client/v4";
const COMPATIBILITY_DATE = "2026-12-23";
const SOURCE_URL = "https://raw.githubusercontent.com/SevBlog/CFPulse/main/worker.js";

const args = {};
for (let i = 2; i < process.argv.length; i++) {
  const a = process.argv[i];
  if (a.startsWith("--")) {
    const key = a.slice(2);
    args[key] = process.argv[i + 1] && !process.argv[i + 1].startsWith("--") ? process.argv[++i] : true;
  }
}
const log = m => console.log(`[CFPulse] ${m}`);
const fail = m => { console.error(`[CFPulse] 失败：${m}`); process.exit(1); };

const token = process.env.CLOUDFLARE_API_TOKEN || "";
if (!token) fail("缺少 CLOUDFLARE_API_TOKEN 环境变量。按 README 方式一权限表创建 Token 后注入 AI 运行环境，不要发到聊天。");
if (Number(process.versions.node.split(".")[0]) < 18) fail(`Node.js 版本太旧（${process.version}），需要 18 或更新版本。`);

async function cf(path, opts = {}) {
  const headers = { Authorization: `Bearer ${token}` };
  let body = opts.body;
  if (body && !(body instanceof FormData)) {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(body);
  }
  const res = await fetch(API + path, { method: opts.method || "GET", headers, body });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || data.success === false) {
    const msg = (data.errors || []).map(e => `${e.code} ${e.message}`).join("; ") || `HTTP ${res.status}`;
    throw Error(`${path} -> ${msg}`);
  }
  return data.result;
}

async function loadSource() {
  const root = join(dirname(fileURLToPath(import.meta.url)), "..");
  const local = join(root, "worker.js");
  if (existsSync(local) && !args.latest) {
    const code = await readFile(local, "utf8");
    log("使用仓库内 worker.js 源码");
    return code;
  }
  const res = await fetch(`${SOURCE_URL}?t=${Date.now()}`, { headers: { "Cache-Control": "no-cache" } });
  if (!res.ok) fail(`读取 GitHub 最新源码失败：HTTP ${res.status}`);
  log("使用 GitHub main 最新源码");
  return res.text();
}

function validateSource(code) {
  if (code.length < 10000 || !code.includes("CFPULSE_VERSION") || !code.includes("export default")) {
    fail("CFPulse 源码校验失败，已停止部署。");
  }
  const m = code.match(/CFPULSE_VERSION\s*=\s*["']([^"']+)["']/);
  log(`源码校验通过${m ? `，版本 ${m[1]}` : ""}，大小 ${code.length} 字节`);
}

async function resolveAccount() {
  if (process.env.CLOUDFLARE_ACCOUNT_ID) return process.env.CLOUDFLARE_ACCOUNT_ID;
  const accounts = await cf("/accounts?per_page=100");
  if (!accounts.length) fail("Token 下没有可用账号，检查 Token 权限与 Account Resources。");
  if (accounts.length > 1) {
    fail(`Token 下有 ${accounts.length} 个账号，请设置 CLOUDFLARE_ACCOUNT_ID 指定目标账号：${accounts.map(a => `${a.name}=${a.id}`).join(", ")}`);
  }
  log(`自动识别账号：${accounts[0].name}`);
  return accounts[0].id;
}

async function resolveKv(accountId, title) {
  const list = await cf(`/accounts/${accountId}/storage/kv/namespaces?per_page=100`);
  let candidate = title;
  let n = 1;
  while (list.some(x => x.title === candidate)) candidate = `${title}-${n++}`;
  const created = await cf(`/accounts/${accountId}/storage/kv/namespaces`, { method: "POST", body: { title: candidate } });
  log(`已创建 KV：${created.title}`);
  return created.id;
}

async function findZone(domain) {
  const zones = await cf("/zones?per_page=100&status=active");
  return zones
    .filter(z => domain === z.name || domain.endsWith("." + z.name))
    .sort((a, b) => b.name.length - a.name.length)[0] || null;
}

async function deployWorker(accountId, name, code, uuid, adminSecret, kvId, update) {
  let bindings = [];
  let compat = COMPATIBILITY_DATE;
  if (update) {
    const settings = await cf(`/accounts/${accountId}/workers/scripts/${encodeURIComponent(name)}/settings`);
    bindings = Array.isArray(settings.bindings) ? [...settings.bindings] : [];
    compat = settings.compatibility_date || compat;
    log("更新模式：保留原有绑定与 Secret");
  }
  const upsert = b => {
    const i = bindings.findIndex(x => x.name === b.name);
    if (i >= 0) bindings[i] = b; else bindings.push(b);
  };
  if (uuid) upsert({ type: "plain_text", name: "UUID", text: uuid });
  if (adminSecret) upsert({ type: "secret_text", name: "ADMIN_SECRET", text: adminSecret });
  if (kvId) upsert({ type: "kv_namespace", name: "KV", namespace_id: kvId });
  const form = new FormData();
  form.append("metadata", new Blob([JSON.stringify({
    main_module: "worker.js",
    compatibility_date: compat,
    compatibility_flags: ["nodejs_compat"],
    bindings
  })], { type: "application/json" }), "metadata.json");
  form.append("worker.js", new Blob([code], { type: "application/javascript+module" }), "worker.js");
  await cf(`/accounts/${accountId}/workers/scripts/${encodeURIComponent(name)}`, { method: "PUT", body: form });
  log("Worker 已上传，UUID 为文本变量（后台可见）、ADMIN_SECRET 为 Secret，KV 绑定名为 KV");
  await cf(`/accounts/${accountId}/workers/scripts/${encodeURIComponent(name)}/schedules`, {
    method: "PUT", body: [{ cron: "*/20 * * * *" }]
  });
  log("Cron 已设置：*/20 * * * *");
  const path = `/accounts/${accountId}/workers/scripts/${encodeURIComponent(name)}/subdomain`;
  const state = await cf(path).catch(() => null);
  if (!state?.enabled) await cf(path, { method: "POST", body: { enabled: true } });
  const account = await cf(`/accounts/${accountId}/workers/subdomain`);
  if (!account?.subdomain) fail("无法读取 workers.dev 子域。");
  return `https://${name}.${account.subdomain}.workers.dev`;
}

async function bindWorkerDomain(accountId, name, domain) {
  const zone = await findZone(domain);
  if (!zone) fail(`未找到 ${domain} 所在 Zone，确认域名已接入同一 Cloudflare 账号。`);
  const existing = await cf(`/accounts/${accountId}/workers/domains?hostname=${encodeURIComponent(domain)}`).catch(() => []);
  const bound = Array.isArray(existing) ? existing.find(x => x.hostname === domain) : null;
  if (bound && bound.service !== name) fail(`${domain} 已绑定 Worker ${bound.service}，未覆盖。`);
  await cf(`/accounts/${accountId}/workers/domains`, {
    method: "PUT",
    body: { zone_id: zone.id, hostname: domain, service: name, environment: "production" }
  });
  log(`自定义域名已绑定：${domain} -> Worker ${name}`);
}

async function deployPages(accountId, name, code, uuid, adminSecret, kvId) {
  try {
    await cf(`/accounts/${accountId}/pages/projects/${encodeURIComponent(name)}`);
    log(`Pages 项目已存在：${name}`);
  } catch {
    await cf(`/accounts/${accountId}/pages/projects`, { method: "POST", body: { name, production_branch: "main" } });
    log(`Pages 项目已创建：${name}`);
  }
  const project = await cf(`/accounts/${accountId}/pages/projects/${encodeURIComponent(name)}`);
  const current = project.deployment_configs || {};
  const build = env => {
    const old = current[env] || {};
    const envVars = { ...(old.env_vars || {}) };
    const kvNamespaces = { ...(old.kv_namespaces || {}) };
    if (uuid) envVars.UUID = { type: "plain_text", value: uuid };
    if (adminSecret) envVars.ADMIN_SECRET = { type: "secret_text", value: adminSecret };
    if (kvId) kvNamespaces.KV = { namespace_id: kvId };
    return { ...old, compatibility_date: COMPATIBILITY_DATE, compatibility_flags: ["nodejs_compat"], env_vars: envVars, kv_namespaces: kvNamespaces };
  };
  await cf(`/accounts/${accountId}/pages/projects/${encodeURIComponent(name)}`, {
    method: "PATCH",
    body: { deployment_configs: { production: build("production"), preview: build("preview") } }
  });
  const hash = createHash("md5").update(code).digest("hex");
  const form = new FormData();
  form.append("_worker.js", new Blob([code], { type: "application/javascript" }), "_worker.js");
  form.append("manifest", JSON.stringify({})); // _worker.js is form-field attachment only (advanced mode), never in asset manifest
  form.append("branch", "main");
  form.append("commit_dirty", "true");
  await cf(`/accounts/${accountId}/pages/projects/${encodeURIComponent(name)}/deployments`, { method: "POST", body: form });
  log("Pages 已部署，Secret 与 KV 绑定已配置");
  return `https://${name}.pages.dev`;
}

async function bindPagesDomain(accountId, name, domain) {
  const zone = await findZone(domain);
  if (!zone) fail(`未找到 ${domain} 所在 Zone，确认域名已接入同一 Cloudflare 账号。`);
  const domains = await cf(`/accounts/${accountId}/pages/projects/${encodeURIComponent(name)}/domains`).catch(() => []);
  if (!domains.some(x => x.name === domain)) {
    await cf(`/accounts/${accountId}/pages/projects/${encodeURIComponent(name)}/domains`, { method: "POST", body: { name: domain } });
  }
  const records = await cf(`/zones/${zone.id}/dns_records?name=${encodeURIComponent(domain)}&per_page=100`);
  if (!records.some(r => r.type === "CNAME")) {
    if (records.some(r => ["A", "AAAA"].includes(r.type))) fail(`${domain} 已有 A/AAAA 记录，未覆盖。`);
    await cf(`/zones/${zone.id}/dns_records`, {
      method: "POST",
      body: { type: "CNAME", name: domain, content: `${name}.pages.dev`, ttl: 1, proxied: true }
    });
  }
  log(`Pages 自定义域名已绑定：${domain}`);
}

async function verify(url, uuid) {
  for (let i = 0; i < 6; i++) {
    try {
      const res = await fetch(url + "/", { redirect: "manual" });
      if (res.status === 200) {
        log(`验证通过：根路径 200（${url}）`);
        break;
      }
      if (i === 5) fail(`根路径验证失败：HTTP ${res.status}。新域名证书签发可能需要几分钟，稍后重试。`);
    } catch (e) {
      if (i === 5) fail(`根路径验证失败：${e.message}`);
    }
    await new Promise(r => setTimeout(r, 5000));
  }
  if (uuid) {
    const res = await fetch(`${url}/${uuid}/sub`);
    const text = await res.text();
    let count = 0;
    try {
      count = Buffer.from(text.trim(), "base64").toString("utf8").split("\n").filter(l => l.includes("://")).length;
    } catch {}
    if (!res.ok || count === 0) fail(`订阅验证失败：HTTP ${res.status}，节点数 ${count}。`);
    log(`验证通过：订阅可生成，节点数 ${count}`);
  }
}

async function main() {
  const type = args.type === "pages" ? "pages" : "worker";
  const update = !!args.update;
  const name = String(args.name || `cfpulse-${randomBytes(3).toString("hex")}`).toLowerCase().replace(/[^a-z0-9-]/g, "-");
  await cf("/user/tokens/verify");
  log("Token 验证通过");
  const accountId = await resolveAccount();
  if (args.check) {
    const zones = await cf("/zones?per_page=100&status=active").catch(() => []);
    log(`检查完成：账号可用，活跃 Zone ${zones.length} 个。未执行部署。`);
    return;
  }
  const code = await loadSource();
  validateSource(code);
  const uuid = update ? "" : randomUUID();
  const adminSecret = update ? "" : randomBytes(12).toString("base64url");
  const kvId = update && !args["new-kv"] ? "" : await resolveKv(accountId, `${name}-kv`);
  let url;
  if (type === "worker") {
    url = await deployWorker(accountId, name, code, uuid, adminSecret, kvId, update);
  } else {
    url = await deployPages(accountId, name, code, uuid, adminSecret, kvId);
  }
  const domain = args.domain ? String(args.domain).toLowerCase()
    : args.zone ? `${name}.${String(args.zone).toLowerCase()}` : "";
  if (domain) {
    if (type === "worker") await bindWorkerDomain(accountId, name, domain);
    else await bindPagesDomain(accountId, name, domain);
    url = `https://${domain}`;
  }
  if (!update) {
    const file = join(process.cwd(), ".cfpulse-credentials.txt");
    await writeFile(file, `项目=${name}\n访问地址=${url}\nUUID=${uuid}\nADMIN_SECRET=${adminSecret}\n`, { mode: 0o600 });
    await chmod(file, 0o600).catch(() => {});
    log(`凭据已写入 ${file}（保存后请删除，不要公开）`);
  }
  await verify(url, uuid);
  log(`部署完成：${url}`);
  log("下一步：打开访问地址，用凭据文件中的 UUID 或管理口令登录面板，复制订阅地址导入客户端。");
  log("安全提醒：部署完成后删除或缩短 API Token 有效期。");
}

main().catch(e => fail(e.message || String(e)));
