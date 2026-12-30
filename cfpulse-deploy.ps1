# CFPulse Windows 11 自动部署脚本
# 默认网页授权（Wrangler OAuth 登录 Cloudflare），备选 API Token。
# 自动完成：账号识别、KV 创建、UUID/ADMIN_SECRET 生成、Worker 或 Pages 部署、Cron（Worker）、健康验证。
# 运行：在 PowerShell 中执行  powershell -ExecutionPolicy Bypass -File .\cfpulse-deploy.ps1
# 可选参数：-Type worker|pages  -Name 名称  -Token xxx  -AccountId xxx
& {
param(
  [ValidateSet("worker", "pages", "")]
  [string]$Type = "",
  [string]$Name = "",
  [string]$Token = "",
  [string]$AccountId = ""
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Api = "https://api.cloudflare.com/client/v4"
$CompatDate = "2026-12-23"
$SourceUrls = @(
  "https://cfpanel.sevelin.dpdns.org/sources/worker.js",
  "https://raw.githubusercontent.com/lucas8864/CFPulse/main/worker.obfuscated.js"
)

function Log($m) { Write-Host "[CFPulse] $m" -ForegroundColor Cyan }
function Fail($m) { Write-Host "[CFPulse] 失败：$m" -ForegroundColor Red; exit 1 }

function CfJson($Method, $Path, $Body) {
  $headers = @{ Authorization = "Bearer $script:AuthToken" }
  $params = @{ Method = $Method; Uri = "$Api$Path"; Headers = $headers; UseBasicParsing = $true }
  if ($null -ne $Body) {
    $params.ContentType = "application/json"
    $params.Body = (ConvertTo-Json -InputObject $Body -Depth 10 -Compress)
  }
  try {
    $res = Invoke-RestMethod @params
  } catch {
    $detail = ""
    if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $detail = $_.ErrorDetails.Message }
    throw "$Method $Path -> $($_.Exception.Message) $detail"
  }
  if ($res.success -eq $false) {
    $msg = ($res.errors | ForEach-Object { "$($_.code) $($_.message)" }) -join "; "
    throw "$Method $Path -> $msg"
  }
  return $res.result
}

function CfMultipart($Method, $Path, [string[]]$FormArgs) {
  $out = & curl.exe -s -X $Method "$Api$Path" -H "Authorization: Bearer $script:AuthToken" @FormArgs
  if ($LASTEXITCODE -ne 0) { throw "curl $Method $Path 退出码 $LASTEXITCODE" }
  $res = $out | ConvertFrom-Json
  if ($res.success -eq $false) {
    $msg = ($res.errors | ForEach-Object { "$($_.code) $($_.message)" }) -join "; "
    throw "$Method $Path -> $msg"
  }
  return $res.result
}

function Get-WebAuthToken {
  # 网页授权：调用官方 Wrangler 登录（浏览器打开 Cloudflare 授权页），
  # 登录后读取 Wrangler 本地保存的 OAuth token 调 API。
  $npx = Get-Command npx -ErrorAction SilentlyContinue
  if (-not $npx) {
    Log "未检测到 Node.js/npx，网页授权需要它。正在打开 Node.js 下载页，装好后重跑；或改选 Token 授权。"
    Start-Process "https://nodejs.org/zh-cn/download"
    return $null
  }
  Log "打开浏览器进行 Cloudflare 网页授权（Wrangler 登录）..."
  & npx --yes wrangler@latest login
  if ($LASTEXITCODE -ne 0) { return $null }
  $cfgPaths = @(
    (Join-Path $env:USERPROFILE ".wrangler\config\default.toml"),
    (Join-Path $env:APPDATA "xdg.config\.wrangler\config\default.toml"),
    (Join-Path $env:USERPROFILE ".config\.wrangler\config\default.toml")
  )
  foreach ($p in $cfgPaths) {
    if (Test-Path $p) {
      $text = Get-Content $p -Raw
      if ($text -match 'oauth_token\s*=\s*"([^"]+)"') { return $Matches[1] }
    }
  }
  Log "Wrangler 登录完成但没读到 OAuth token，改用 Token 授权。"
  return $null
}

function Get-TokenAuth {
  Log "打开 Cloudflare Token 创建页（已预填所需权限），创建后复制 Token 粘贴回来。"
  $tpl = "https://dash.cloudflare.com/profile/api-tokens?permissionGroupKeys=" +
    "%5B%7B%22key%22%3A%22workers_scripts%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22workers_kv_storage%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22page%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22account_settings%22%2C%22type%22%3A%22read%22%7D%5D" +
    "&accountId=*&zoneId=all&name=CFPulse-Deploy"
  Start-Process $tpl
  $secure = Read-Host "粘贴 API Token" -AsSecureString
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

# ---------- 授权 ----------
$script:AuthToken = $Token
if (-not $script:AuthToken -and $env:CLOUDFLARE_API_TOKEN) { $script:AuthToken = $env:CLOUDFLARE_API_TOKEN }
if (-not $script:AuthToken) {
  Write-Host "选择授权方式："
  Write-Host "  1. 网页授权（默认，浏览器登录 Cloudflare）"
  Write-Host "  2. API Token"
  $choice = Read-Host "输入 1 或 2，直接回车=1"
  if ($choice -eq "2") {
    $script:AuthToken = Get-TokenAuth
  } else {
    $script:AuthToken = Get-WebAuthToken
    if (-not $script:AuthToken) { $script:AuthToken = Get-TokenAuth }
  }
}
if (-not $script:AuthToken) { Fail "没有拿到授权凭据。" }
$script:AuthToken = ($script:AuthToken -replace '[\r\n\s]', '').Trim()

# ---------- 账号 ----------
if (-not $AccountId -and $env:CLOUDFLARE_ACCOUNT_ID) { $AccountId = $env:CLOUDFLARE_ACCOUNT_ID }
if (-not $AccountId) {
  $accounts = @(CfJson "GET" "/accounts?per_page=100" $null)
  if ($accounts.Count -eq 0) { Fail "授权下没有可用账号。" }
  if ($accounts.Count -eq 1) {
    $AccountId = $accounts[0].id
    Log "账号：$($accounts[0].name)"
  } else {
    for ($i = 0; $i -lt $accounts.Count; $i++) { Write-Host "  $($i + 1). $($accounts[$i].name)" }
    $pick = Read-Host "选择账号编号"
    $AccountId = $accounts[[int]$pick - 1].id
  }
}

# ---------- 类型与名称 ----------
if (-not $Type) {
  Write-Host "选择部署类型："
  Write-Host "  1. Workers（默认，含 Cron 定时刷新）"
  Write-Host "  2. Pages"
  $choice = Read-Host "输入 1 或 2，直接回车=1"
  if ($choice -eq "2") { $Type = "pages" } else { $Type = "worker" }
}
if (-not $Name) {
  $suffix = -join ((97..122) + (48..57) | Get-Random -Count 8 | ForEach-Object { [char]$_ })
  $Name = "cfpulse-$suffix"
  $inputName = Read-Host "部署名称，直接回车用 $Name"
  if ($inputName) { $Name = $inputName.Trim().ToLower() }
}
if ($Name -notmatch '^[a-z0-9][a-z0-9-]*$') { Fail "名称只能小写字母、数字、连字符：$Name" }

$Uuid = [guid]::NewGuid().ToString()
$AdminSecret = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 24 | ForEach-Object { [char]$_ })

# ---------- 源码 ----------
$codeFile = Join-Path $env:TEMP "cfpulse-worker-$([guid]::NewGuid().ToString('N')).js"
$downloaded = $false
foreach ($url in $SourceUrls) {
  try {
    Log "下载源码：$url"
    Invoke-WebRequest -Uri $url -OutFile $codeFile -UseBasicParsing -TimeoutSec 60
    $downloaded = $true
    break
  } catch { Log "下载失败，换下一个源。" }
}
if (-not $downloaded) { Fail "源码下载失败，检查网络后重试。" }
$code = Get-Content $codeFile -Raw
if ($code.Length -lt 10000 -or ($code -notmatch "CFPULSE_VERSION" -and $code -notmatch "__sfx")) {
  Fail "源码校验失败，已停止。"
}
Log "源码校验通过，$($code.Length) 字节。"

# ---------- KV ----------
$kvTitle = "$Name-kv"
$existing = @(CfJson "GET" "/accounts/$AccountId/storage/kv/namespaces?per_page=100" $null)
$candidate = $kvTitle; $n = 1
while ($existing | Where-Object { $_.title -eq $candidate }) { $candidate = "$kvTitle-$n"; $n++ }
$kv = CfJson "POST" "/accounts/$AccountId/storage/kv/namespaces" @{ title = $candidate }
$KvId = $kv.id
Log "已创建 KV：$candidate"

# ---------- 部署 ----------
$baseUrl = ""
if ($Type -eq "worker") {
  $metadata = @{
    main_module         = "worker.js"
    compatibility_date  = $CompatDate
    compatibility_flags = @("nodejs_compat")
    bindings            = @(
      @{ type = "plain_text"; name = "UUID"; text = $Uuid },
      @{ type = "secret_text"; name = "ADMIN_SECRET"; text = $AdminSecret },
      @{ type = "kv_namespace"; name = "KV"; namespace_id = $KvId }
    )
  } | ConvertTo-Json -Depth 10 -Compress
  $metaFile = Join-Path $env:TEMP "cfpulse-metadata.json"
  [IO.File]::WriteAllText($metaFile, $metadata)
  CfMultipart "PUT" "/accounts/$AccountId/workers/scripts/$Name" @(
    "-F", "metadata=@$metaFile;type=application/json",
    "-F", "worker.js=@$codeFile;type=application/javascript+module"
  ) | Out-Null
  Log "Worker 已上传（UUID 文本变量，后台可见）。"
  CfJson "PUT" "/accounts/$AccountId/workers/scripts/$Name/schedules" @(@{ cron = "*/20 * * * *" }) | Out-Null
  Log "Cron 已设置：*/20 * * * *"
  try {
    $state = CfJson "GET" "/accounts/$AccountId/workers/scripts/$Name/subdomain" $null
    if (-not $state.enabled) {
      CfJson "POST" "/accounts/$AccountId/workers/scripts/$Name/subdomain" @{ enabled = $true } | Out-Null
    }
  } catch {
    CfJson "POST" "/accounts/$AccountId/workers/scripts/$Name/subdomain" @{ enabled = $true } | Out-Null
  }
  $sub = CfJson "GET" "/accounts/$AccountId/workers/subdomain" $null
  if (-not $sub.subdomain) { Fail "无法读取 workers.dev 子域。" }
  $baseUrl = "https://$Name.$($sub.subdomain).workers.dev"
} else {
  $projectExists = $true
  try { CfJson "GET" "/accounts/$AccountId/pages/projects/$Name" $null | Out-Null }
  catch { $projectExists = $false }
  if (-not $projectExists) {
    CfJson "POST" "/accounts/$AccountId/pages/projects" @{ name = $Name; production_branch = "main" } | Out-Null
    Log "Pages 项目已创建：$Name"
  }
  $envConfig = @{
    compatibility_date  = $CompatDate
    compatibility_flags = @("nodejs_compat")
    env_vars            = @{
      UUID         = @{ type = "plain_text"; value = $Uuid }
      ADMIN_SECRET = @{ type = "secret_text"; value = $AdminSecret }
    }
    kv_namespaces       = @{ KV = @{ namespace_id = $KvId } }
  }
  CfJson "PATCH" "/accounts/$AccountId/pages/projects/$Name" @{
    deployment_configs = @{ production = $envConfig; preview = $envConfig }
  } | Out-Null
  $md5 = [Security.Cryptography.MD5]::Create()
  $hash = -join ($md5.ComputeHash([IO.File]::ReadAllBytes($codeFile)) | ForEach-Object { $_.ToString("x2") })
  $manifest = (@{ "/_worker.js" = $hash } | ConvertTo-Json -Compress)
  CfMultipart "POST" "/accounts/$AccountId/pages/projects/$Name/deployments" @(
    "-F", "_worker.js=@$codeFile;type=application/javascript",
    "-F", "manifest=$manifest",
    "-F", "branch=main",
    "-F", "commit_dirty=true"
  ) | Out-Null
  Log "Pages 已部署（Pages 无 Cron，节点池靠订阅请求刷新）。"
  $baseUrl = "https://$Name.pages.dev"
}

# ---------- 验证 ----------
Log "等待生效并验证 $baseUrl/healthz ..."
$ok = $false
for ($i = 0; $i -lt 18; $i++) {
  Start-Sleep -Seconds 5
  try {
    $health = Invoke-WebRequest -Uri "$baseUrl/healthz" -UseBasicParsing -TimeoutSec 15
    if ($health.StatusCode -eq 200) { $ok = $true; break }
  } catch { }
}
Remove-Item $codeFile -Force -ErrorAction SilentlyContinue

Write-Host ""
if ($ok) { Log "部署完成，healthz 200。" } else { Log "部署已提交，healthz 暂未通，稍等 1-2 分钟再打开管理地址。" }
Write-Host "管理地址：$baseUrl/$Uuid"
Write-Host "订阅地址：$baseUrl/$Uuid/sub"
Write-Host "UUID：$Uuid"
Write-Host "ADMIN_SECRET：$AdminSecret"
$credFile = Join-Path (Get-Location) "cfpulse-credentials-$Name.txt"
@"
name=$Name
type=$Type
admin=$baseUrl/$Uuid
sub=$baseUrl/$Uuid/sub
uuid=$Uuid
admin_secret=$AdminSecret
kv_id=$KvId
"@ | Set-Content -Encoding utf8 $credFile
Log "凭据已保存：$credFile（自己保管，不要外发）"
} @args
