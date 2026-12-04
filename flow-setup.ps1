# flow-mcp one-shot installer for Windows 10/11
# Usage (PowerShell):  irm https://raw.githubusercontent.com/ocha1986ocha-tech/story-clips/main/flow-setup.ps1 | iex
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
function Say($m){ Write-Host "`n==> $m" -ForegroundColor Cyan }
function RefreshPath { $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User') }

$ver = [Environment]::OSVersion.Version
if ($ver.Major -lt 10) { Write-Host "This Windows is too old. Windows 10 or 11 is required." -ForegroundColor Red; return }
$hasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)
$tmp = Join-Path $env:TEMP 'flowsetup'; New-Item -ItemType Directory -Force $tmp | Out-Null

# 1) Node.js 22+
RefreshPath
$nodeOk = $false
if (Get-Command node -ErrorAction SilentlyContinue) { $nodeOk = ([int]((node --version).TrimStart('v').Split('.')[0]) -ge 22) }
if (-not $nodeOk) {
  Say "Installing Node.js ..."
  if ($hasWinget) { winget install -e --id OpenJS.NodeJS.LTS --accept-source-agreements --accept-package-agreements --silent }
  else {
    $rel = (Invoke-RestMethod https://nodejs.org/dist/index.json) | Where-Object { $_.lts -and [int]($_.version.TrimStart('v').Split('.')[0]) -ge 22 } | Select-Object -First 1
    $msi = Join-Path $tmp 'node.msi'
    Invoke-WebRequest "https://nodejs.org/dist/$($rel.version)/node-$($rel.version)-x64.msi" -OutFile $msi
    Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn" -Wait -Verb RunAs
  }
  RefreshPath
}
# 2) Git
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
  Say "Installing Git ..."
  if ($hasWinget) { winget install -e --id Git.Git --accept-source-agreements --accept-package-agreements --silent }
  else {
    $asset = (Invoke-RestMethod https://api.github.com/repos/git-for-windows/git/releases/latest).assets | Where-Object { $_.name -match '^Git-.*-64-bit\.exe$' } | Select-Object -First 1
    $exe = Join-Path $tmp 'git.exe'; Invoke-WebRequest $asset.browser_download_url -OutFile $exe
    Start-Process $exe -ArgumentList '/VERYSILENT /NORESTART' -Wait -Verb RunAs
  }
  RefreshPath
}
# 3) flow-mcp
$dir = Join-Path $HOME 'flow-mcp'
if (-not (Test-Path (Join-Path $dir 'package.json'))) { Say "Downloading flow-mcp ..."; git clone https://github.com/GTAI-1/flow-mcp.git $dir }
Set-Location $dir
Say "Installing packages (1-3 minutes) ..."
npm install --no-fund --no-audit
npm run build
$entry = (Join-Path $dir 'dist\index.js') -replace '\\','/'
if (-not (Test-Path $entry)) { Write-Host "BUILD FAILED - send a photo of this screen" -ForegroundColor Red; return }

# 4) Claude Desktop config (keeps whatever is already there)
$cfgDir = Join-Path $env:APPDATA 'Claude'; New-Item -ItemType Directory -Force $cfgDir | Out-Null
$cfg = Join-Path $cfgDir 'claude_desktop_config.json'
$j = $null
if (Test-Path $cfg) { Copy-Item $cfg "$cfg.bak" -Force; try { $j = Get-Content $cfg -Raw | ConvertFrom-Json } catch { $j = $null } }
if ($null -eq $j) { $j = New-Object psobject }
if (-not ($j.PSObject.Properties.Name -contains 'mcpServers')) { $j | Add-Member -NotePropertyName mcpServers -NotePropertyValue (New-Object psobject) }
$srv = [pscustomobject]@{ command = 'node'; args = @($entry) }
if ($j.mcpServers.PSObject.Properties.Name -contains 'flow') { $j.mcpServers.flow = $srv } else { $j.mcpServers | Add-Member -NotePropertyName flow -NotePropertyValue $srv }
[IO.File]::WriteAllText($cfg, ($j | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding($false)))
Say "Claude Desktop config updated: $cfg"

# 5) Claude Desktop app
$claudeExe = Get-ChildItem "$env:LOCALAPPDATA\AnthropicClaude\claude.exe","$env:LOCALAPPDATA\Programs\Claude\Claude.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $claudeExe -and $hasWinget) { Say "Installing Claude Desktop ..."; winget install -e --id Anthropic.Claude --accept-source-agreements --accept-package-agreements --silent }

# 6) Sign-in window
Say "Opening Chrome for Google sign-in"
Start-Process powershell -ArgumentList "-NoExit","-Command","cd '$dir'; npm run login"
Write-Host ""
Write-Host "DONE! 3 more things:" -ForegroundColor Green
Write-Host " 1) In the new Chrome window: sign in to Google, open labs.google/flow, keep it open"
Write-Host " 2) Quit Claude Desktop (right-click its icon by the clock > Quit), then open it again"
Write-Host " 3) Open the same chat in Claude Desktop, press + > Add folder > choose the flow-mcp folder"
