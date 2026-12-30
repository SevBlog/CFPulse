# CFPulse Windows 11 auto deploy script
# Default web auth (Wrangler OAuth login to Cloudflare), fallback API Token.
# Auto: account detect, KV create, UUID/ADMIN_SECRET, Worker/Pages deploy,
# Cron (Worker), optional custom domain binding, health check.
# Run: powershell -ExecutionPolicy Bypass -File .\cfpulse-deploy.ps1
# Optional: -Type worker|pages  -Name xxx  -Domain cfpulse.example.com
# Custom domain must be name.<zone> format; root domain alone is rejected.
#           -Token xxx  -AccountId xxx
& {
param(
  [ValidateSet("worker", "pages", "")]
  [string]$Type = "",
  [string]$Name = "",
  [string]$Domain = "",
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

function Normalize-Domain($d) {
  if (-not $d) { return "" }
  $s = ([string]$d).Trim().ToLower()
  $s = $s -replace '^https?://', ''
  $s = ($s -split '/')[0]
  $s = $s.TrimEnd('.')
  return $s
}

function Find-Zone($DomainName, $Zones) {
  # Longest suffix match wins (sub.example.com zone beats example.com zone).
  $bestZone = $null
  foreach ($z in @($Zones)) {
    $zn = ([string]$z.name).ToLower()
    if ($DomainName -eq $zn -or $DomainName.EndsWith(".$zn")) {
      if (-not $bestZone -or $zn.Length -gt ([string]$bestZone.name).Length) { $bestZone = $z }
    }
  }
  return $bestZone
}

function Get-DnsRecordsSafe($ZoneId, $DomainName) {
  # Returns record array, or $null when DNS cannot be read. Web auth
  # (Wrangler OAuth) has no DNS scope, so a read failure must not abort
  # the deploy; the bind call itself then decides.
  try {
    $records = CfJson "GET" "/zones/$ZoneId/dns_records?name=$([uri]::EscapeDataString($DomainName))&per_page=100" $null
    return @($records)
  } catch { return $null }
}

function Bind-WorkerDomain($AccountId, $Name, $DomainName, $ZoneId) {
  # Remove the old Route-era AAAA 100:: placeholder if present and
  # readable; a real A/AAAA/CNAME conflict was already rejected in
  # preflight, and the PUT below errors out on anything left over.
  $records = Get-DnsRecordsSafe $ZoneId $DomainName
  if ($null -ne $records) {
    foreach ($r in $records) {
      if ($r.type -eq "AAAA" -and $r.content -eq "100::") {
        try {
          CfJson "DELETE" "/zones/$ZoneId/dns_records/$($r.id)" $null | Out-Null
          Log "Removed old placeholder DNS: AAAA $DomainName -> 100::"
        } catch { Log "Could not remove placeholder DNS (no DNS permission), trying bind anyway." }
      }
    }
  }
  # Custom Domain: Cloudflare auto-creates the DNS record and cert.
  CfJson "PUT" "/accounts/$AccountId/workers/domains" @{
    zone_id     = $ZoneId
    hostname    = $DomainName
    service     = $Name
    environment = "production"
  } | Out-Null
  Log "Custom domain bound: $DomainName -> Worker $Name"
}

function Invoke-CfCli($CfArgs, $UseOwnLogin) {
  # Cloudflare command line. Wrangler itself has NO Pages domain or DNS
  # command (verified: wrangler 4.177.0 `pages --help` lists only
  # dev/functions/project/deployment/deploy/secret/download, and its
  # OAuth scopes have no dns scope). The successor `cf` CLI does:
  #   cf pages domains create <project> --name <domain>
  #   cf dns records create --zone <zone-id> --body <json>
  # and `cf auth login` grants product scopes including dns, unlike
  # the Wrangler OAuth token. So Pages domain binding goes through
  # the cf command; API calls remain as fallback.
  $npx = Get-Command npx -ErrorAction SilentlyContinue
  if (-not $npx) { return $false }
  $oldToken = $env:CLOUDFLARE_API_TOKEN
  $oldAccount = $env:CLOUDFLARE_ACCOUNT_ID
  try {
    $env:CLOUDFLARE_ACCOUNT_ID = $script:CfAccountId
    if ($UseOwnLogin) {
      # Use cf's own OAuth login (has DNS scope), not the Wrangler
      # token (no DNS scope, CNAME create returns 403 code 10000).
      Remove-Item Env:CLOUDFLARE_API_TOKEN -ErrorAction SilentlyContinue
    } else {
      $env:CLOUDFLARE_API_TOKEN = Clean-Token $script:AuthToken
    }
    & npx --yes cf@latest @CfArgs | Out-Host
    return ($LASTEXITCODE -eq 0)
  } catch {
    return $false
  } finally {
    if ($null -eq $oldToken) { Remove-Item Env:CLOUDFLARE_API_TOKEN -ErrorAction SilentlyContinue }
    else { $env:CLOUDFLARE_API_TOKEN = $oldToken }
    if ($null -eq $oldAccount) { Remove-Item Env:CLOUDFLARE_ACCOUNT_ID -ErrorAction SilentlyContinue }
    else { $env:CLOUDFLARE_ACCOUNT_ID = $oldAccount }
  }
}

function Bind-PagesDomain($AccountId, $Name, $DomainName, $ZoneId) {
  $script:CfAccountId = $AccountId
  $target = "$Name.pages.dev"
  $useOwnLogin = ($script:AuthMethod -eq "web")
  # Web auth: one cf login so the command line holds DNS permission.
  # Token auth already carries Zone DNS Edit, pass it via env instead.
  if ($useOwnLogin) {
    Log "Pages custom domain via Cloudflare cf command (Wrangler has no Pages domain/DNS command). Opening cf auth login..."
    if (-not (Invoke-CfCli @("auth", "login", "--no-device") $true)) {
      Log "cf auth login failed, falling back to API binding."
      $useOwnLogin = $false
    }
  }
  # Step 1: attach domain with the cf command; API as fallback.
  $attached = $false
  try {
    $domains = @(CfJson "GET" "/accounts/$AccountId/pages/projects/$Name/domains" $null)
    foreach ($d in $domains) { if ($d.name -eq $DomainName) { $attached = $true } }
  } catch { }
  if ($attached) {
    Log "Custom domain already attached to Pages project: $DomainName"
  } elseif (Invoke-CfCli @("pages", "domains", "create", $Name, "--name", $DomainName) $useOwnLogin) {
    Log "Custom domain attached via cf command: $DomainName"
    $attached = $true
  } else {
    CfJson "POST" "/accounts/$AccountId/pages/projects/$Name/domains" @{ name = $DomainName } | Out-Null
    Log "Custom domain attached to Pages project (API fallback): $DomainName"
    $attached = $true
  }
  # Step 2: create the proxied CNAME with the cf command; API fallback.
  # The Pages API alone does not create DNS (official docs), which left
  # the domain stuck at "CNAME record not set" under web auth.
  $records = Get-DnsRecordsSafe $ZoneId $DomainName
  if ($null -ne $records) {
    foreach ($r in $records) {
      if ($r.type -eq "CNAME" -and $r.content -eq $target) {
        Log "Pages DNS already exists: CNAME $DomainName -> $target"
        return $true
      }
    }
  }
  # Escaped quotes: Windows PowerShell 5.1 strips bare double quotes
  # when passing JSON to a native .cmd shim such as npx.
  $body = '{\"type\":\"CNAME\",\"name\":\"' + $DomainName + '\",\"content\":\"' + $target + '\",\"ttl\":1,\"proxied\":true}'
  if (Invoke-CfCli @("dns", "records", "create", "--zone", $ZoneId, "--body", $body) $useOwnLogin) {
    Log "Pages DNS created via cf command: CNAME $DomainName -> $target (proxied)"
    return $true
  }
  try {
    CfJson "POST" "/zones/$ZoneId/dns_records" @{
      type = "CNAME"; name = $DomainName; content = $target; ttl = 1; proxied = $true
    } | Out-Null
    Log "Pages DNS created (API fallback): CNAME $DomainName -> $target (proxied)"
    return $true
  } catch {
    $prefix = $DomainName
    $zoneName = [string]$script:DomainZoneName
    if ($zoneName -and $DomainName.EndsWith(".$zoneName")) {
      $prefix = $DomainName.Substring(0, $DomainName.Length - $zoneName.Length - 1)
    }
    Write-Host "[CFPulse] WARNING: domain attached, but CNAME not created: $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host "[CFPulse] Add it manually: Cloudflare dashboard -> $zoneName -> DNS -> Records -> Add record: Type CNAME, Name $prefix, Target $target, Proxy ON, TTL Auto." -ForegroundColor Yellow
    Write-Host "[CFPulse] Primary URL below stays on pages.dev until the CNAME exists." -ForegroundColor Yellow
    return $false
  }
}

# ---------- Auth ----------
$script:AuthToken = $Token
$script:AuthMethod = "token"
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
    if ($script:AuthToken) { $script:AuthMethod = "web" }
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

# ---------- Custom domain (optional) ----------
$Domain = Normalize-Domain $Domain
$DomainZone = $null
$zones = @()
$zonesListed = $true
try {
  $zones = @(CfJson "GET" "/zones?account.id=$AccountId&status=active&per_page=50" $null)
} catch {
  $zonesListed = $false
  Log "Could not list zones (missing Zone Read permission?): $($_.Exception.Message)"
}
if (-not $Domain) {
  if ($zones.Count -gt 0) {
    Write-Host "Zones in this account: $(($zones | ForEach-Object { $_.name }) -join ', ')"
    $example = "$Name.$($zones[0].name)"
    while ($true) {
      Write-Host "Custom domain:"
      Write-Host "  Enter. Skip (use workers.dev/pages.dev only)"
      Write-Host "  1. $example"
      Write-Host "  2. Custom domain (name.<zone> format)"
      $domainChoice = (Read-Host "Enter to skip, or 1 / 2").Trim()
      if (-not $domainChoice) { $Domain = ""; break }
      if ($domainChoice -eq "1") {
        if ($zones.Count -eq 1) {
          $Domain = "$Name.$($zones[0].name)"
        } else {
          Write-Host "Select zone:"
          for ($i = 0; $i -lt $zones.Count; $i++) {
            Write-Host "  $($i + 1). $Name.$($zones[$i].name)"
          }
          $zonePick = (Read-Host "Enter zone number, Enter to skip").Trim()
          if (-not $zonePick) { $Domain = ""; break }
          $zoneIndex = 0
          if (-not [int]::TryParse($zonePick, [ref]$zoneIndex) -or $zoneIndex -lt 1 -or $zoneIndex -gt $zones.Count) {
            Write-Host "[CFPulse] Invalid zone number: $zonePick" -ForegroundColor Yellow
            continue
          }
          $Domain = "$Name.$($zones[$zoneIndex - 1].name)"
        }
        break
      }
      if ($domainChoice -eq "2") {
        while ($true) {
          $inputDomain = Read-Host "Custom domain in name.<zone> format, e.g. $example (root domain alone not allowed), Enter to skip"
          $Domain = Normalize-Domain $inputDomain
          if (-not $Domain) { break }
          $matchedZone = Find-Zone $Domain $zones
          if ($matchedZone -and $Domain -eq ([string]$matchedZone.name).ToLower()) {
            Write-Host "[CFPulse] Root domain $Domain is not allowed. Use name.$Domain format, e.g. $Name.$Domain" -ForegroundColor Yellow
            $Domain = ""
            continue
          }
          if (-not $matchedZone) {
            Write-Host "[CFPulse] $Domain is not under any zone in this account. Use name.<zone> format, e.g. $example, or Enter to skip." -ForegroundColor Yellow
            $Domain = ""
            continue
          }
          break
        }
        break
      }
      Write-Host "[CFPulse] Invalid choice: $domainChoice (Enter to skip, 1, or 2)" -ForegroundColor Yellow
    }
  } elseif ($zonesListed) {
    Log "No active zone in this account, skipping custom domain."
  } else {
    while ($true) {
      Write-Host "Custom domain (zone list unavailable):"
      Write-Host "  Enter. Skip (use workers.dev/pages.dev only)"
      Write-Host "  2. Custom domain (name.<zone> format)"
      $domainChoice = (Read-Host "Enter to skip, or 2").Trim()
      if (-not $domainChoice) { $Domain = ""; break }
      if ($domainChoice -eq "2") {
        $inputDomain = Read-Host "Custom domain in name.<zone> format (root domain alone not allowed), Enter to skip"
        $Domain = Normalize-Domain $inputDomain
        break
      }
      Write-Host "[CFPulse] Invalid choice: $domainChoice (Enter to skip, or 2)" -ForegroundColor Yellow
    }
  }
}
if ($Domain) {
  if ($Domain -notmatch '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$') {
    Fail "Invalid domain: $Domain"
  }
  $DomainZone = Find-Zone $Domain $zones
  if (-not $DomainZone) {
    if (-not $zonesListed) {
      Fail "Cannot verify zone for $Domain because listing zones failed (see above). Use API Token auth with Zone Read, or rerun and press Enter to skip custom domain."
    }
    $zoneNames = ($zones | ForEach-Object { $_.name }) -join ", "
    Fail "Domain $Domain is not under any active zone in this account (zones: $zoneNames). Add the zone to Cloudflare first, or rerun and press Enter to skip."
  }
  # Root domain alone must never be bound (it would take over the whole
  # zone). Only name.<zone> subdomains are accepted. This check is after
  # auth merge, so web auth and API Token auth are both covered,
  # including -Domain passed as a parameter.
  if ($Domain -eq ([string]$DomainZone.name).ToLower()) {
    Fail "Root domain $Domain is not allowed. Use name.$($DomainZone.name) format, e.g. cfpulse.$($DomainZone.name)"
  }
  Log "Custom domain: $Domain (zone $($DomainZone.name))"
  $script:DomainZoneName = [string]$DomainZone.name
  # Preflight conflicts BEFORE deploying, so a taken hostname fails
  # fast instead of leaving a half-finished deploy. Existing records
  # are never overwritten.
  if ($Type -eq "worker") {
    $existingService = ""
    try {
      $existing = @(CfJson "GET" "/accounts/$AccountId/workers/domains?hostname=$([uri]::EscapeDataString($Domain))" $null)
      foreach ($e in $existing) { if ($e.hostname -eq $Domain) { $existingService = [string]$e.service } }
    } catch { }
    if ($existingService -and $existingService -ne $Name) {
      Fail "$Domain is already bound to Worker $existingService, not overwriting. Pick another domain or unbind it first."
    }
    if (-not $existingService) {
      $records = Get-DnsRecordsSafe $DomainZone.id $Domain
      if ($null -ne $records) {
        foreach ($r in $records) {
          $isPlaceholder = ($r.type -eq "AAAA" -and $r.content -eq "100::")
          if ((@("A", "AAAA", "CNAME") -contains $r.type) -and -not $isPlaceholder) {
            Fail "$Domain already has a $($r.type) record ($($r.content)), not overwriting. Delete it first or pick another domain."
          }
        }
      }
    }
  } else {
    $records = Get-DnsRecordsSafe $DomainZone.id $Domain
    if ($null -ne $records) {
      foreach ($r in $records) {
        if ($r.type -eq "CNAME" -and $r.content -ne "$Name.pages.dev") {
          Fail "$Domain already has CNAME -> $($r.content), not overwriting. Delete it first or pick another domain."
        }
        if (@("A", "AAAA") -contains $r.type) {
          Fail "$Domain already has a $($r.type) record ($($r.content)), not overwriting. Delete it first or pick another domain."
        }
      }
    }
  }
}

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
if ($code.Length -lt 10000 -or ($code -notmatch "CFPULSE_VERSION" -and -not ($code -match "atob\(" -and $code -match "TextDecoder"))) {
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

# ---------- Bind custom domain ----------
# A bind failure must not lose the deploy: credentials are still
# printed and saved below, with the workers.dev/pages.dev fallback.
$domainBound = $false
$domainDnsOk = $false
if ($Domain) {
  try {
    if ($Type -eq "worker") {
      Bind-WorkerDomain $AccountId $Name $Domain $DomainZone.id
      $domainBound = $true
      $domainDnsOk = $true
    } else {
      $domainDnsOk = Bind-PagesDomain $AccountId $Name $Domain $DomainZone.id
      $domainBound = $true
    }
  } catch {
    Write-Host "[CFPulse] WARNING: custom domain bind failed: $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host "[CFPulse] Deploy itself is done; use the fallback URL below, or bind $Domain manually in the dashboard (Workers & Pages -> $Name -> Settings -> Domains & Routes / Custom domains)." -ForegroundColor Yellow
  }
}
$primaryUrl = $baseUrl
if ($domainBound -and $domainDnsOk) { $primaryUrl = "https://$Domain" }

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
$domainOk = $false
if ($domainBound -and $domainDnsOk) {
  Log "Verifying https://$Domain/healthz (cert/DNS can take 1-3 min on Pages) ..."
  for ($i = 0; $i -lt 12; $i++) {
    try {
      $health = Invoke-WebRequest -Uri "https://$Domain/healthz" -UseBasicParsing -TimeoutSec 15
      if ($health.StatusCode -eq 200) { $domainOk = $true; break }
    } catch { }
    Start-Sleep -Seconds 5
  }
  if ($domainOk) { Log "Custom domain healthz 200: https://$Domain" }
  else { Log "Custom domain bound but not answering yet, wait 1-3 min (cert/DNS propagation), fallback URL works meanwhile." }
}
Remove-Item $codeFile -Force -ErrorAction SilentlyContinue

Write-Host ""
if ($ok) { Log "Deploy done, healthz 200." } else { Log "Deploy submitted, healthz not up yet, wait 1-2 min then open admin URL." }
Write-Host "Admin URL: $primaryUrl/$Uuid"
Write-Host "Sub URL: $primaryUrl/$Uuid/sub"
if ($domainBound) {
  Write-Host "Fallback Admin URL: $baseUrl/$Uuid"
  Write-Host "Fallback Sub URL: $baseUrl/$Uuid/sub"
}
Write-Host "UUID: $Uuid"
Write-Host "ADMIN_SECRET: $AdminSecret"
$credFile = Join-Path (Get-Location) "cfpulse-credentials-$Name.txt"
@"
name=$Name
type=$Type
domain=$Domain
admin=$primaryUrl/$Uuid
sub=$primaryUrl/$Uuid/sub
fallback_admin=$baseUrl/$Uuid
fallback_sub=$baseUrl/$Uuid/sub
uuid=$Uuid
admin_secret=$AdminSecret
kv_id=$KvId
"@ | Set-Content -Encoding utf8 $credFile
Log "Credentials saved: $credFile (keep private, do not share)"
} @args
