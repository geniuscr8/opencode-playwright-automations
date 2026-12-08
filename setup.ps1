# setup.ps1 — Cross-platform auto-setup for opencode-playwright-automations.
#
# Windows PowerShell counterpart to setup.sh (Windows desktop path).
# This script never reads, prints, or invents credentials; project
# secrets belong in a gitignored .env you fill in.
#
# Examples:
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Help
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Scope Global
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Scope Project -ProjectDir C:\path\to\app -CreateEnv
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Scope Global -Scaffold -ProjectDir C:\path\to\app -Variant Auto -DryRun

[CmdletBinding()]
param(
  [ValidateSet('Global', 'Project')]
  [string]$Scope = 'Global',

  [string]$ProjectDir = '',
  [string]$TargetDir = '',
  [string]$ConfigDir = '',

  [ValidateSet('Auto', 'Cjs', 'Esm')]
  [string]$Variant = 'Auto',

  [ValidateSet('Auto', 'Install', 'System', 'Skip')]
  [string]$Browser = 'Auto',

  [string]$BaseUrl = '',
  [switch]$Scaffold,
  [switch]$NoScaffold,
  [switch]$RegisterPlugin,
  [switch]$NoRegisterPlugin,
  [switch]$SkillOnly,
  [switch]$InstallDeps,
  [switch]$SkipDeps,
  [switch]$CreateEnv,
  [switch]$Force,
  [switch]$DryRun,
  [switch]$NoReload
)

$ErrorActionPreference = 'Stop'
$ScriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ScriptDir)) { $ScriptDir = (Get-Location).Path }

function Read-BundleVersion {
  $manifest = Join-Path $ScriptDir 'package.json'
  if (Test-Path -LiteralPath $manifest) {
    try {
      $json = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
      if ($json.version) { return [string]$json.version }
    } catch { }
  }
  return 'unknown'
}
$BundleVersion = Read-BundleVersion

function Info([string]$Message) { Write-Host $Message }
function Warn([string]$Message) { Write-Warning $Message }
function Die([string]$Message) { throw $Message }

function Invoke-Checked([scriptblock]$Action, [string]$What) {
  if ($DryRun) {
    Info "DRY-RUN: would run $What"
    return
  }
  Info "+ $What"
  & $Action
  if ($LASTEXITCODE -ne 0) { Die "Command failed ($LASTEXITCODE): $What" }
}

function Test-Truthy([bool]$Value) { return [bool]$Value }

# --- Resolve scope defaults --------------------------------------------------
if ($Scope -eq 'Project' -and [string]::IsNullOrWhiteSpace($ProjectDir)) {
  $ProjectDir = (Get-Location).Path
}
$DoScaffold = $false
if ($PSBoundParameters.ContainsKey('Scaffold') -and $Scaffold) { $DoScaffold = $true }
elseif ($PSBoundParameters.ContainsKey('NoScaffold') -and $NoScaffold) { $DoScaffold = $false }
else { $DoScaffold = ($Scope -eq 'Project') }
if ($DoScaffold -and [string]::IsNullOrWhiteSpace($ProjectDir)) {
  $ProjectDir = (Get-Location).Path
}
if (-not [string]::IsNullOrWhiteSpace($ProjectDir)) {
  $ProjectDir = [System.IO.Path]::GetFullPath($ProjectDir)
}
if ([string]::IsNullOrWhiteSpace($TargetDir)) {
  if (-not [string]::IsNullOrWhiteSpace($ProjectDir)) {
    $TargetDir = Join-Path $ProjectDir 'e2e'
  } else {
    $TargetDir = Join-Path (Get-Location).Path 'e2e'
  }
} else {
  $TargetDir = [System.IO.Path]::GetFullPath($TargetDir)
}

# --- OpenCode config directory ----------------------------------------------
if (-not [string]::IsNullOrWhiteSpace($ConfigDir)) {
  $OpenCodeConfigDir = [System.IO.Path]::GetFullPath($ConfigDir)
} elseif (-not [string]::IsNullOrWhiteSpace($env:OPENCODE_CONFIG_DIR)) {
  $OpenCodeConfigDir = [System.IO.Path]::GetFullPath($env:OPENCODE_CONFIG_DIR)
} elseif (-not [string]::IsNullOrWhiteSpace($env:XDG_CONFIG_HOME)) {
  $OpenCodeConfigDir = Join-Path $env:XDG_CONFIG_HOME 'opencode'
} else {
  $OpenCodeConfigDir = Join-Path $HOME '.config\opencode'
}

$InstallPlugin = $true
if ($NoRegisterPlugin -or $SkillOnly) { $InstallPlugin = $false }
if (-not $PSBoundParameters.ContainsKey('NoRegisterPlugin') -and -not $PSBoundParameters.ContainsKey('SkillOnly')) {
  if ($RegisterPlugin -or $Scope -eq 'Global') { $InstallPlugin = $true }
}
$InstallDeps = -not $SkipDeps
if ($PSBoundParameters.ContainsKey('InstallDeps') -and $InstallDeps) { $InstallDeps = $true }

# --- Variant detection --------------------------------------------------------
$VariantLower = $Variant.ToLowerInvariant()
if ($VariantLower -eq 'auto') {
  $VariantLower = 'cjs'
  $pkgPath = Join-Path $ProjectDir 'package.json'
  if (-not [string]::IsNullOrWhiteSpace($ProjectDir) -and (Test-Path -LiteralPath $pkgPath)) {
    try {
      $pkg = Get-Content -LiteralPath $pkgPath -Raw | ConvertFrom-Json
      if ($pkg.type -eq 'module') { $VariantLower = 'esm' }
    } catch { }
  }
}

$SkillSrc = Join-Path $ScriptDir 'skills\playwright-automations'
$TemplateRoot = Join-Path $SkillSrc 'assets\templates'

if ($Scope -eq 'Global') {
  $SkillDest = Join-Path $OpenCodeConfigDir 'skills\playwright-automations'
  $PluginDest = Join-Path $OpenCodeConfigDir 'plugins-hub\playwright-automations-plugin'
  $ReplaceRoot = $OpenCodeConfigDir
} else {
  $SkillDest = Join-Path $ProjectDir '.opencode\skills\playwright-automations'
  $PluginDest = Join-Path $ProjectDir '.opencode\plugins\opencode-playwright-automations'
  $ReplaceRoot = $ProjectDir
}

# --- Node checks ---------------------------------------------------------------
$HasNode = $null -ne (Get-Command node -ErrorAction SilentlyContinue)
$NodeMajor = 0
if ($HasNode) {
  try { $NodeMajor = [int](node -p "String(process.versions.node).split('.')[0]") } catch { $NodeMajor = 0 }
}

function Assert-Bundle {
  if (-not (Test-Path -LiteralPath (Join-Path $ScriptDir 'src\index.js'))) {
    Die "Bundle source not found at $ScriptDir (src\index.js missing). Run setup.ps1 from the extracted release folder."
  }
  if (-not (Test-Path -LiteralPath (Join-Path $SkillSrc 'SKILL.md'))) {
    Die "Skill not found at $SkillSrc\SKILL.md."
  }
  if (-not (Test-Path -LiteralPath (Join-Path $TemplateRoot $VariantLower))) {
    Die "Template variant not found: $(Join-Path $TemplateRoot $VariantLower)."
  }
  if (-not $HasNode) {
    Warn 'Node.js not found. Files will be copied, but syntax checks, config updates, dependency installs, and reload need Node >= 18.'
    return
  }
  if ($NodeMajor -lt 18) { Die "Node.js >= 18 is required (found major version: $NodeMajor)." }
  Invoke-Checked { node --check (Join-Path $ScriptDir 'src\index.js') } 'node --check src\index.js'
  $names = @('screenshots', 'videos', 'api-crud')
  foreach ($name in $names) {
    $ext = if ($VariantLower -eq 'esm') { 'mjs' } else { 'cjs' }
    $file = Join-Path $TemplateRoot "$VariantLower\$name.$ext"
    Invoke-Checked { node --check $file } "node --check $file"
  }
  $coreExt = if ($VariantLower -eq 'esm') { 'mjs' } else { 'cjs' }
  Invoke-Checked { node --check (Join-Path $TemplateRoot "$VariantLower\lib\core.$coreExt") } 'node --check lib\core'
  if ($VariantLower -eq 'esm') {
    Invoke-Checked { node --check (Join-Path $TemplateRoot 'esm\spoof-platform.mjs') } 'node --check spoof-platform.mjs'
  }
  foreach ($jsonName in @('playwright.config.example.json', 'routes.example.json')) {
    $jsonPath = Join-Path $TemplateRoot $jsonName
    Invoke-Checked {
      node -e 'JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"))' $jsonPath
    } "JSON parse $jsonName"
  }
}

function Copy-Tree {
  param([string]$Source, [string]$Destination)
  if (-not (Test-Path -LiteralPath $Source)) { Die "Source directory not found: $Source" }
  if ($DryRun) {
    Info "DRY-RUN: copy tree $Source -> $Destination (force=$Force)"
    return
  }
  $resolvedSource = (Resolve-Path -LiteralPath $Source).Path
  $files = Get-ChildItem -LiteralPath $Source -Recurse -File | Where-Object {
    $_.FullName -notmatch '\\.git\\' -and $_.FullName -notmatch '\\node_modules\\' -and
    $_.FullName -notmatch '\\screenshots\\' -and $_.FullName -notmatch '\\test-results\\'
  }
  $copied = 0
  $skipped = 0
  foreach ($file in $files) {
    $relative = $file.FullName.Substring($resolvedSource.Length).TrimStart('\', '/')
    $dest = Join-Path $Destination $relative
    if ($file.FullName -eq $dest) { $skipped++; continue }
    if ((Test-Path -LiteralPath $dest) -and -not $Force) { $skipped++; continue }
    $parent = Split-Path -Parent $dest
    if (-not [string]::IsNullOrWhiteSpace($parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    Copy-Item -LiteralPath $file.FullName -Destination $dest -Force
    $copied++
  }
  Info "Copied $copied file(s), skipped $skipped existing file(s) -> $Destination"
}

function Replace-Tree {
  param([string]$Source, [string]$Destination, [string]$Root, [string]$Label)
  if ($Force) {
    $rootFull = [System.IO.Path]::GetFullPath($Root)
    $destFull = [System.IO.Path]::GetFullPath($Destination)
    if (-not $destFull.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
      Die "Refusing unsafe --Force replace outside $Root : $Destination"
    }
    $srcFull = [System.IO.Path]::GetFullPath($Source)
    if ($srcFull -ne $destFull -and (Test-Path -LiteralPath $Destination)) {
      if ($DryRun) {
        Info "DRY-RUN: remove existing $Label tree $Destination"
      } else {
        Remove-Item -LiteralPath $Destination -Recurse -Force
      }
    }
  }
  Copy-Tree -Source $Source -Destination $Destination
}

function Copy-FileNoClobber {
  param([string]$Source, [string]$Destination)
  if (-not (Test-Path -LiteralPath $Source)) { Die "Source file not found: $Source" }
  if ((Test-Path -LiteralPath $Destination) -and -not $Force) {
    Info "Kept existing file: $Destination"
    return
  }
  if ($DryRun) {
    Info "DRY-RUN: copy file $Source -> $Destination"
    return
  }
  $parent = Split-Path -Parent $Destination
  if (-not [string]::IsNullOrWhiteSpace($parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
  Copy-Item -LiteralPath $Source -Destination $Destination -Force
  Info "Wrote: $Destination"
}

function Update-Gitignore {
  param([string]$ExamplePath, [string]$TargetPath)
  if (-not (Test-Path -LiteralPath $ExamplePath)) { return }
  if ($DryRun) {
    Info "DRY-RUN: append missing Playwright output ignore rules to $TargetPath"
    return
  }
  $parent = Split-Path -Parent $TargetPath
  if (-not [string]::IsNullOrWhiteSpace($parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
  if (-not (Test-Path -LiteralPath $TargetPath)) { New-Item -ItemType File -Force -Path $TargetPath | Out-Null }
  $existing = @(Get-Content -LiteralPath $TargetPath)
  if ($existing -notcontains '# Playwright automation outputs — added by setup.ps1') {
    Add-Content -LiteralPath $TargetPath -Value '# Playwright automation outputs — added by setup.ps1'
  }
  foreach ($line in (Get-Content -LiteralPath $ExamplePath)) {
    if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith('#')) { continue }
    if ($existing -notcontains $line) {
      Add-Content -LiteralPath $TargetPath -Value $line
      $existing += $line
    }
  }
  Info "Updated ignore rules: $TargetPath"
}

function Print-PluginSnippet {
  Info 'Add this to your OpenCode config manually (JSONC-safe):'
  Info '{'
  Info '  "$schema": "https://opencode.ai/config.json",'
  Info "  `"plugins`": [`"$PluginDest`"]"
  Info '}'
}

function Get-GlobalConfigFile {
  $json = Join-Path $OpenCodeConfigDir 'opencode.json'
  $jsonc = Join-Path $OpenCodeConfigDir 'opencode.jsonc'
  if (Test-Path -LiteralPath $json) { return $json }
  if (Test-Path -LiteralPath $jsonc) { return $jsonc }
  return $json
}

function Update-GlobalConfig {
  $configFile = Get-GlobalConfigFile
  if ($configFile -like '*.jsonc') {
    Warn "Config is JSONC ($configFile); setup.ps1 will not rewrite it automatically."
    Print-PluginSnippet
    return
  }
  if (-not $HasNode) {
    Warn "Node.js not found; cannot update $configFile automatically."
    Print-PluginSnippet
    return
  }
  if ($DryRun) {
    Info "DRY-RUN: ensure plugins contains entry in $configFile : $PluginDest"
    return
  }
  $parent = Split-Path -Parent $configFile
  New-Item -ItemType Directory -Force -Path $parent | Out-Null
  if (Test-Path -LiteralPath $configFile) {
    $backup = "$configFile.bak.autosetup.$(Get-Date -Format yyyyMMddHHmmss)"
    Copy-Item -LiteralPath $configFile -Destination $backup -Force
    Info "Config backup: $backup"
  }
  $tmpScript = Join-Path ([System.IO.Path]::GetTempPath()) "opencode-playwright-config-$PID.js"
  @'
const fs = require("fs");
const [file, pluginPath] = process.argv.slice(2);
let data = {};
if (fs.existsSync(file)) {
  const raw = fs.readFileSync(file, "utf8").trim();
  if (raw) data = JSON.parse(raw);
}
if (!data || typeof data !== "object" || Array.isArray(data)) {
  throw new Error("OpenCode config root must be a JSON object");
}
if (!Array.isArray(data.plugins)) data.plugins = [];
if (!data.plugins.includes(pluginPath)) data.plugins.push(pluginPath);
fs.writeFileSync(file, JSON.stringify(data, null, 2) + "\n");
'@ | Set-Content -LiteralPath $tmpScript -Encoding UTF8
  try {
    node $tmpScript $configFile $PluginDest
    if ($LASTEXITCODE -ne 0) { Die "Failed to update $configFile. Add this plugin path manually: $PluginDest" }
  } finally {
    Remove-Item -LiteralPath $tmpScript -Force -ErrorAction SilentlyContinue
  }
  Info "Registered plugin in $configFile"
}

function Install-ProjectDeps {
  if (-not $InstallDeps) {
    Info 'Skipping dependency installation (-SkipDeps).'
    return
  }
  if (-not $HasNode) { Die 'Node.js is required to install project dependencies.' }
  if ($null -eq (Get-Command npm -ErrorAction SilentlyContinue)) {
    Die 'npm not found. Install Node.js >= 18, then re-run setup.ps1, or use -SkipDeps.'
  }
  $depRoot = $TargetDir
  $projectPkg = Join-Path $ProjectDir 'package.json'
  if (-not [string]::IsNullOrWhiteSpace($ProjectDir) -and (Test-Path -LiteralPath $projectPkg)) {
    $depRoot = $ProjectDir
  }
  Info "Dependency root: $depRoot"
  if (-not (Test-Path -LiteralPath (Join-Path $depRoot 'package.json'))) {
    if ($DryRun) {
      Info "DRY-RUN: create minimal $depRoot\package.json"
    } else {
      New-Item -ItemType Directory -Force -Path $depRoot | Out-Null
      '{"name":"playwright-automations-e2e","private":true,"version":"0.0.0"}' | Set-Content -LiteralPath (Join-Path $depRoot 'package.json') -Encoding UTF8
      Info "Created minimal package.json in $depRoot"
    }
  }
  if ($Browser -eq 'System') {
    Info 'Installing playwright-core (system Chromium via PW_EXECUTABLE_PATH/CHROME_PATH).'
    Invoke-Checked {
      Push-Location $depRoot
      try {
        $env:PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = '1'
        npm install --ignore-scripts --save-dev playwright-core
      } finally { Pop-Location }
    } "npm install playwright-core in $depRoot"
    $linkPath = Join-Path $depRoot 'node_modules\playwright'
    $corePath = Join-Path $depRoot 'node_modules\playwright-core'
    if (-not (Test-Path -LiteralPath $linkPath) -and (Test-Path -LiteralPath $corePath)) {
      try {
        New-Item -ItemType Junction -Path $linkPath -Target $corePath | Out-Null
      } catch {
        Warn "Could not create playwright -> playwright-core junction in $depRoot\node_modules. Set NODE_PATH to a driver install or create the shim manually."
      }
    }
    return
  }
  Invoke-Checked {
    Push-Location $depRoot
    try {
      $env:PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = '1'
      npm install --ignore-scripts --save-dev playwright
    } finally { Pop-Location }
  } "npm install playwright in $depRoot"
  if ($Browser -eq 'Install' -or $Browser -eq 'Auto') {
    Invoke-Checked {
      Push-Location $depRoot
      try { npx playwright install chromium } finally { Pop-Location }
    } "npx playwright install chromium in $depRoot"
  } else {
    Info "Browser download skipped (-Browser $Browser). Install Chromium manually or set PW_EXECUTABLE_PATH."
  }
}

function Test-BaseUrl {
  param([string]$Url)
  if ([string]::IsNullOrWhiteSpace($Url)) { return }
  if ($DryRun) {
    Info "DRY-RUN: would health-check $Url"
    return
  }
  try {
    $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 5 -ErrorAction Stop
    Info "Health check OK: $Url responded ($($response.StatusCode))."
  } catch {
    Warn "Health check failed for $Url (is the dev server running?)"
  }
}

function Print-Summary {
  Info ''
  Info "Setup complete (bundle v$BundleVersion, scope=$Scope, variant=$VariantLower, scaffold=$DoScaffold, dry-run=$DryRun)."
  Info "Skill:  $SkillDest"
  if ($InstallPlugin) {
    Info "Plugin: $PluginDest"
    if ($Scope -eq 'Global') {
      Info "Global config registration: $(Get-GlobalConfigFile)"
    } else {
      Info "Project plugin auto-discovery: $(Join-Path $ProjectDir '.opencode\plugins\')"
    }
  } else {
    Info 'Plugin part: skipped (-SkillOnly / -NoRegisterPlugin)'
  }
  if ($DoScaffold) {
    $shots = if ($VariantLower -eq 'esm') { 'screenshots.mjs' } else { 'screenshots.cjs' }
    $videos = if ($VariantLower -eq 'esm') { 'videos.mjs' } else { 'videos.cjs' }
    $api = if ($VariantLower -eq 'esm') { 'api-crud.mjs' } else { 'api-crud.cjs' }
    Info ''
    Info 'Next steps (from the project root):'
    Info "  1. Edit $(Join-Path $TargetDir 'playwright.config.json') from source discovery (routes, auth, api)."
    Info "  2. Copy $(Join-Path $ProjectDir '.env.example') to $(Join-Path $ProjectDir '.env') and fill secrets there (never commit .env)."
    Info '  3. Load env for this shell only, e.g.:  Get-Content .env | ForEach-Object { if ($_ -match "^([^#=]+)=(.*)$") { Set-Item "env:$($matches[1])" $matches[2] } }'
    Info "  4. Run: node `"$(Join-Path $TargetDir $shots)`""
    Info "        node `"$(Join-Path $TargetDir $videos)`""
    Info "        node `"$(Join-Path $TargetDir $api)`"  (read-only unless PW_ALLOW_MUTATION=1)"
    Info 'Outputs follow outputDir in playwright.config.json (relative to the config file).'
  } else {
    Info ''
    Info 'Next steps:'
    Info '  - Reload OpenCode (/reload or: opencode reload), then ask it to use the playwright-automations skill.'
    Info "  - To scaffold a project later: .\setup.ps1 -Scope Project -ProjectDir C:\path\to\app"
  }
  if ($DryRun) {
    Info ''
    Info 'Dry run only — no files were changed.'
  }
}

# --- Main ---------------------------------------------------------------------
Info "opencode-playwright-automations v$BundleVersion auto-setup"
Info "Source: $ScriptDir"
Info "Scope: $Scope | Variant: $VariantLower | Scaffold: $DoScaffold | Dry-run: $DryRun"
Assert-Bundle
if (-not [string]::IsNullOrWhiteSpace($ProjectDir) -and -not (Test-Path -LiteralPath $ProjectDir)) {
  Die "Project directory does not exist: $ProjectDir"
}
if ($DoScaffold) {
  if ($DryRun) {
    Info "DRY-RUN: create scaffold directory $TargetDir"
  } else {
    New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
  }
}
Replace-Tree -Source $SkillSrc -Destination $SkillDest -Root $ReplaceRoot -Label 'skill'
if ($InstallPlugin) {
  Replace-Tree -Source $ScriptDir -Destination $PluginDest -Root $ReplaceRoot -Label 'plugin bundle'
}
if ($Scope -eq 'Global' -and $InstallPlugin) {
  Update-GlobalConfig
}
if ($DoScaffold) {
  Info "Scaffolding $VariantLower templates into $TargetDir"
  Copy-Tree -Source (Join-Path $TemplateRoot $VariantLower) -Destination $TargetDir
  Copy-FileNoClobber -Source (Join-Path $TemplateRoot 'playwright.config.example.json') -Destination (Join-Path $TargetDir 'playwright.config.json')
  Copy-FileNoClobber -Source (Join-Path $TemplateRoot '.env.example') -Destination (Join-Path $ProjectDir '.env.example')
  if ($CreateEnv) {
    Copy-FileNoClobber -Source (Join-Path $TemplateRoot '.env.example') -Destination (Join-Path $ProjectDir '.env')
  }
  Update-Gitignore -ExamplePath (Join-Path $TemplateRoot '.gitignore.example') -TargetPath (Join-Path $ProjectDir '.gitignore')
  Install-ProjectDeps
}
Test-BaseUrl -Url $BaseUrl
if (-not $NoReload) {
  $opencode = Get-Command opencode -ErrorAction SilentlyContinue
  if ($opencode) {
    if ($DryRun) {
      Info 'DRY-RUN: opencode reload'
    } else {
      try { opencode reload | Out-Null } catch { Warn 'opencode reload failed or is unavailable in this shell. Run /reload in the TUI or: opencode reload' }
    }
  } else {
    Info 'opencode CLI not found on PATH; run /reload in the TUI after setup.'
  }
}
Print-Summary
