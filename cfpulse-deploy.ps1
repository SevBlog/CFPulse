# CFPulse Windows 11 auto deploy script
# Default web auth (Wrangler OAuth login to Cloudflare), fallback API Token.
# Auto: account detect, KV create, UUID/ADMIN_SECRET, Worker/Pages deploy, Cron (Worker), health check.
# Run: powershell -ExecutionPolicy Bypass -File .\cfpulse-deploy.ps1
# Optional: -Type worker|pages  -Name xxx  -Token xxx  -AccountId xxx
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
function Fail($m) { Write-Host "[CFPulse] FAILED: $m" -ForegroundColor Red; exit 1 }

function Clean-Token($t) {
  # Force a single scalar string: function output pollution (e.g. Wrangler
  # stdout) can turn the token into an array whose elements carry CRLF,
  # which Invoke-RestMethod rejects in the Authorization header.
  if ($null -eq $t) { return "" }
  $items = @($t | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() -ne "" })
  if ($items.Count -eq 0) { return "" }
  $s = [string]$items[$items.Count - 1]
  return ($s -replace '\s', '')
}

function CfJson($Method, $Path, $Body) {
  $headers = @{ Authorization = "Bearer $(Clean-Token $script:AuthToken)" }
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

function CfMultipart($Method, $Path, $Parts) {
  # Do NOT use curl.exe here. Evidence: every Invoke-RestMethod call in this
  # script (accounts, KV create) succeeds, only curl.exe died with exit 35
  # (SSL connect error), and --ssl-no-revoke did not help. Root cause:
  # curl.exe ignores the Windows system proxy (e.g. Clash) and connects
  # direct to api.cloudflare.com, where the TLS handshake gets reset;
  # .NET (Invoke-RestMethod) uses the system proxy and works. So send
  # multipart through .NET HttpClient too: same proxy, same TLS stack as
  # the requests that already succeed. Works on Windows PowerShell 5.1
  # (Invoke-RestMethod -Form only exists in PowerShell 6+).
  Add-Type -AssemblyName System.Net.Http
  $lastErr = $null
  for ($attempt = 1; $attempt -le 2; $attempt++) {
    $handler = New-Object System.Net.Http.HttpClientHandler
    $handler.UseProxy = $true
    $handler.DefaultProxyCredentials = [Net.CredentialCache]::DefaultCredentials
    $client = New-Object System.Net.Http.HttpClient($handler)
    $client.Timeout = [TimeSpan]::FromMinutes(5)
    $client.DefaultRequestHeaders.Authorization =
      New-Object System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", (Clean-Token $script:AuthToken))
    $content = New-Object System.Net.Http.MultipartFormDataContent
    foreach ($part in $Parts) {
      if ($part.File) {
        $bytes = [IO.File]::ReadAllBytes([string]$part.File)
        $fc = New-Object System.Net.Http.ByteArrayContent -ArgumentList (,$bytes)
        if ($part.ContentType) {
          $fc.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse([string]$part.ContentType)
        }
        $content.Add($fc, [string]$part.Name, [string]$part.FileName)
      } else {
        $sc = New-Object System.Net.Http.StringContent([string]$part.Value, [Text.Encoding]::UTF8)
        if ($part.ContentType) {
          $sc.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse([string]$part.ContentType)
        }
        $content.Add($sc, [string]$part.Name)
      }
    }
    $req = New-Object System.Net.Http.HttpRequestMessage((New-Object System.Net.Http.HttpMethod($Method)), "$Api$Path")
    $req.Content = $content
    try {
      $resp = $client.SendAsync($req).GetAwaiter().GetResult()
      $text = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
      $status = [int]$resp.StatusCode
      $resp.Dispose()
    } catch {
      $e = $_.Exception
      while ($e.InnerException) { $e = $e.InnerException }
      $lastErr = $e.Message
      $req.Dispose(); $client.Dispose(); $handler.Dispose()
      if ($attempt -lt 2) { Start-Sleep -Seconds 3; continue }
      throw "$Method $Path -> $lastErr"
    }
    $req.Dispose(); $client.Dispose(); $handler.Dispose()
    try { $res = $text | ConvertFrom-Json }
    catch { throw "$Method $Path -> HTTP $status non-JSON response: $($text.Substring(0, [Math]::Min(300, $text.Length)))" }
    if ($res.success -eq $false) {
      $msg = ($res.errors | ForEach-Object { "$($_.code) $($_.message)" }) -join "; "
      throw "$Method $Path -> HTTP $status $msg"
    }
    return $res.result
  }
}

function Get-WebAuthToken {
  # Web auth: official Wrangler login (browser opens Cloudflare auth page),
  # then read Wrangler local OAuth token for API calls.
  $npx = Get-Command npx -ErrorAction SilentlyContinue
  if (-not $npx) {
    Log "Node.js/npx not found, web auth needs it. Opening Node.js download page; install and rerun, or choose Token auth."
    Start-Process "https://nodejs.org/en/download"
    return $null
  }
  Log "Opening browser for Cloudflare web auth (Wrangler login)..."
  # Out-Host: keep Wrangler stdout out of this function's return value.
  # Without it the token becomes an array of output lines + token (CRLF bug).
  & npx --yes wrangler@latest login | Out-Host
  if ($LASTEXITCODE -ne 0) { return $null }
  $cfgPaths = @(
    (Join-Path $env:USERPROFILE ".wrangler\config\default.toml"),
    (Join-Path $env:APPDATA ".wrangler\config\default.toml"),
    (Join-Path $env:APPDATA "xdg.config\.wrangler\config\default.toml"),
    (Join-Path $env:USERPROFILE ".config\.wrangler\config\default.toml")
  )
  foreach ($p in $cfgPaths) {
    if (Test-Path $p) {
      $text = Get-Content $p -Raw
      if ($text -match 'oauth_token\s*=\s*"([^"]+)"') { return (Clean-Token ([string]$Matches[1])) }
    }
  }
  Log "Wrangler login done but no OAuth token found, switching to Token auth."
  return $null
}

function Get-TokenAuth {
  Log "Opening Cloudflare Token page (permissions prefilled), create then paste Token back."
  $tpl = "https://dash.cloudflare.com/profile/api-tokens?permissionGroupKeys=" +
    "%5B%7B%22key%22%3A%22workers_scripts%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22workers_kv_storage%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22page%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22account_settings%22%2C%22type%22%3A%22read%22%7D" +
    "%2C%7B%22key%22%3A%22workers_routes%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22dns%22%2C%22type%22%3A%22edit%22%7D" +
    "%2C%7B%22key%22%3A%22zone%22%2C%22type%22%3A%22read%22%7D%5D" +
    "&accountId=*&zoneId=all&name=CFPulse-Deploy"
  Start-Process $tpl
  $secure = Read-Host "Paste API Token" -AsSecureString
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  try { return (Clean-Token ([string][Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr))) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

# ---------- Auth ----------
$script:AuthToken = $Token
if (-not $script:AuthToken -and $env:CLOUDFLARE_API_TOKEN) { $script:AuthToken = $env:CLOUDFLARE_API_TOKEN }
if (-not $script:AuthToken) {
  Write-Host "Select auth method:"
  Write-Host "  1. Web auth (default, browser login to Cloudflare)"
  Write-Host "  2. API Token"
  $choice = Read-Host "Enter 1 or 2, Enter=1"
  if ($choice -eq "2") {
    $script:AuthToken = Get-TokenAuth
  } else {
    $script:AuthToken = Get-WebAuthToken
    if (-not $script:AuthToken) { $script:AuthToken = Get-TokenAuth }
  }
}
$script:AuthToken = Clean-Token $script:AuthToken
if (-not $script:AuthToken) { Fail "No auth credential obtained." }

# ---------- Account ----------
if (-not $AccountId -and $env:CLOUDFLARE_ACCOUNT_ID) { $AccountId = $env:CLOUDFLARE_ACCOUNT_ID }
if ($AccountId) { $AccountId = ([string]$AccountId -replace '\s', '') }
if (-not $AccountId) {
  $accounts = @(CfJson "GET" "/accounts?per_page=100" $null)
  if ($accounts.Count -eq 0) { Fail "No account available under this auth." }
  if ($accounts.Count -eq 1) {
    $AccountId = $accounts[0].id
    Log "Account: $($accounts[0].name)"
  } else {
    for ($i = 0; $i -lt $accounts.Count; $i++) { Write-Host "  $($i + 1). $($accounts[$i].name)" }
    $pick = Read-Host "Select account number"
    $AccountId = $accounts[[int]$pick - 1].id
  }
}

# ---------- Type and name ----------
if (-not $Type) {
  Write-Host "Select deploy type:"
  Write-Host "  1. Workers (default, with Cron refresh)"
  Write-Host "  2. Pages"
  $choice = Read-Host "Enter 1 or 2, Enter=1"
  if ($choice -eq "2") { $Type = "pages" } else { $Type = "worker" }
}
if (-not $Name) {
  $suffix = -join ((97..122) + (48..57) | Get-Random -Count 8 | ForEach-Object { [char]$_ })
  $Name = "cfpulse-$suffix"
  $inputName = Read-Host "Deploy name, Enter to use $Name"
  if ($inputName) { $Name = $inputName.Trim().ToLower() }
}
if ($Name -notmatch '^[a-z0-9][a-z0-9-]*$') { Fail "Name must be lowercase letters, digits, hyphens: $Name" }

$Uuid = [guid]::NewGuid().ToString()
$AdminSecret = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 24 | ForEach-Object { [char]$_ })

# ---------- Source ----------
$codeFile = Join-Path $env:TEMP "cfpulse-worker-$([guid]::NewGuid().ToString('N')).js"
$downloaded = $false
foreach ($url in $SourceUrls) {
  try {
    Log "Downloading source: $url"
    Invoke-WebRequest -Uri $url -OutFile $codeFile -UseBasicParsing -TimeoutSec 60
    $downloaded = $true
    break
  } catch { Log "Download failed, trying next source." }
}
if (-not $downloaded) { Fail "Source download failed, check network and retry." }
$code = Get-Content $codeFile -Raw
if ($code.Length -lt 10000 -or ($code -notmatch "CFPULSE_VERSION" -and $code -notmatch "__sfx")) {
  Fail "Source validation failed, stopped."
}
Log "Source OK, $((Get-Item $codeFile).Length) bytes."

# ---------- KV ----------
$kvTitle = "$Name-kv"
$existing = @(CfJson "GET" "/accounts/$AccountId/storage/kv/namespaces?per_page=100" $null)
$candidate = $kvTitle; $n = 1
while ($existing | Where-Object { $_.title -eq $candidate }) { $candidate = "$kvTitle-$n"; $n++ }
$kv = CfJson "POST" "/accounts/$AccountId/storage/kv/namespaces" @{ title = $candidate }
$KvId = $kv.id
Log "KV created: $candidate"

# ---------- Deploy ----------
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
    @{ Name = "metadata"; File = $metaFile; FileName = "metadata.json"; ContentType = "application/json" },
    @{ Name = "worker.js"; File = $codeFile; FileName = "worker.js"; ContentType = "application/javascript+module" }
  ) | Out-Null
  Log "Worker uploaded (UUID plain_text, visible in dashboard)."
  CfJson "PUT" "/accounts/$AccountId/workers/scripts/$Name/schedules" @(@{ cron = "*/20 * * * *" }) | Out-Null
  Log "Cron set: */20 * * * *"
  try {
    $state = CfJson "GET" "/accounts/$AccountId/workers/scripts/$Name/subdomain" $null
    if (-not $state.enabled) {
      CfJson "POST" "/accounts/$AccountId/workers/scripts/$Name/subdomain" @{ enabled = $true } | Out-Null
    }
  } catch {
    CfJson "POST" "/accounts/$AccountId/workers/scripts/$Name/subdomain" @{ enabled = $true } | Out-Null
  }
  $sub = CfJson "GET" "/accounts/$AccountId/workers/subdomain" $null
  if (-not $sub.subdomain) { Fail "Cannot read workers.dev subdomain." }
  $baseUrl = "https://$Name.$($sub.subdomain).workers.dev"
} else {
  $projectExists = $true
  try { CfJson "GET" "/accounts/$AccountId/pages/projects/$Name" $null | Out-Null }
  catch { $projectExists = $false }
  if (-not $projectExists) {
    CfJson "POST" "/accounts/$AccountId/pages/projects" @{ name = $Name; production_branch = "main" } | Out-Null
    Log "Pages project created: $Name"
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
  # _worker.js must be the form-field attachment only (advanced mode);
  # putting it in the asset manifest serves it as a static file instead.
  $manifest = "{}"
  CfMultipart "POST" "/accounts/$AccountId/pages/projects/$Name/deployments" @(
    @{ Name = "_worker.js"; File = $codeFile; FileName = "_worker.js"; ContentType = "application/javascript" },
    @{ Name = "manifest"; Value = $manifest },
    @{ Name = "branch"; Value = "main" },
    @{ Name = "commit_dirty"; Value = "true" }
  ) | Out-Null
  Log "Pages deployed (no Cron on Pages, pool refreshes on sub requests)."
  $baseUrl = "https://$Name.pages.dev"
}

# ---------- Verify ----------
Log "Waiting and verifying $baseUrl/healthz ..."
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
if ($ok) { Log "Deploy done, healthz 200." } else { Log "Deploy submitted, healthz not up yet, wait 1-2 min then open admin URL." }
Write-Host "Admin URL: $baseUrl/$Uuid"
Write-Host "Sub URL: $baseUrl/$Uuid/sub"
Write-Host "UUID: $Uuid"
Write-Host "ADMIN_SECRET: $AdminSecret"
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
Log "Credentials saved: $credFile (keep private, do not share)"
} @args
