#!/usr/bin/env pwsh
# Functional end-to-end tests for Git Profile Switcher (CLI + GUI smoke).
# Run from the repo root: pwsh -File scripts/functional-test.ps1
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

$script:passes = 0
$script:fails = 0
$script:exe = Join-Path $root 'out/git-profile-switcher.exe'
$script:sandbox = $null
$script:homeDir = $null
$script:appdataDir = $null
$script:binDir = $null
$script:startedPids = @()

function Pass([string]$msg) { $script:passes++; Write-Host "PASS: $msg" }
function Fail([string]$msg) { $script:fails++; Write-Host "FAIL: $msg" -ForegroundColor Red }
function Check([bool]$cond, [string]$msg) { if ($cond) { Pass $msg } else { Fail $msg } }
function Check-Eq($got, $want, [string]$msg) {
    if ("$got" -ceq "$want") { Pass "$msg [$got]" } else { Fail "$msg (got '$got', want '$want')" }
}
function Section([string]$name) { Write-Host "`n== $name ==" -ForegroundColor Cyan }
function Write-NoBom([string]$path, [string]$text) {
    $dir = Split-Path -Parent $path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    [System.IO.File]::WriteAllText($path, $text, [System.Text.UTF8Encoding]::new($false))
}
function Read-Text([string]$path) {
    if (Test-Path -LiteralPath $path) { return (Get-Content -Raw -LiteralPath $path) } else { return '' }
}
function Get-ProfilesPath { Join-Path $script:appdataDir 'GitProfileSwitcher/profiles.json' }
function Get-UndoPath { Join-Path $script:appdataDir 'GitProfileSwitcher/undo.json' }
function Get-BackupPath { Join-Path $script:appdataDir 'GitProfileSwitcher/profiles.backup.json' }
function Read-Profiles { Get-Content -Raw -LiteralPath (Get-ProfilesPath) | ConvertFrom-Json }
function Write-Profiles($obj) { Write-NoBom (Get-ProfilesPath) ($obj | ConvertTo-Json -Depth 12) }
function Get-SshConfigPath { Join-Path $script:homeDir '.ssh/config' }

# ---------------------------------------------------------------- build
Section 'Build'

foreach ($cand in @((Join-Path $env:LOCALAPPDATA 'Programs\Blood\bin'), 'C:\Program Files\LLVM\bin')) {
    if ((Test-Path -LiteralPath $cand) -and ($env:PATH -notlike "*$cand*")) { $env:PATH = "$cand;$env:PATH" }
}
if (-not (Get-Command blood -ErrorAction SilentlyContinue)) {
    Write-Host 'FAIL: blood not found on PATH' -ForegroundColor Red
    exit 1
}
$blood = (Get-Command blood).Source
$env:PATH = "$(Split-Path -Parent $blood);$env:PATH"

$vcvars = $null
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (Test-Path $vswhere) {
    $inst = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null | Select-Object -First 1
    if ($inst) {
        $cand = Join-Path $inst 'VC\Auxiliary\Build\vcvars64.bat'
        if (Test-Path $cand) { $vcvars = $cand }
    }
}
if (-not $vcvars) {
    $fallback = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat'
    if (Test-Path $fallback) { $vcvars = $fallback }
}
Check ($null -ne $vcvars) "found vcvars64.bat ($vcvars)"
if (-not $vcvars) { Write-Host 'Cannot build without vcvars64.bat'; exit 1 }

function Invoke-BloodBuild([string]$entry, [string]$outPath) {
    $outDir = Split-Path -Parent $outPath
    if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Force $outDir | Out-Null }
    $cmdLine = "`"$vcvars`" >nul && `"$blood`" build $entry -o `"$outPath`""
    & cmd /c $cmdLine 2>&1 | ForEach-Object { Write-Host "  $_" }
    return $LASTEXITCODE
}

New-Item -ItemType Directory -Force (Join-Path $root 'out'), (Join-Path $root 'out/fake-gh') | Out-Null
$code = Invoke-BloodBuild 'gitprofileswitcher.main' $script:exe
Check ($code -eq 0 -and (Test-Path $script:exe)) 'blood build gitprofileswitcher.main -> out/git-profile-switcher.exe'

# Blood's package scan skips the tests/ folder, so stage the helper at the package root for the build.
$fakeSrc = Join-Path $root 'tests/functional/fake_gh.blood'
$fakeExe = Join-Path $root 'out/fake-gh/gh.exe'
$staged = Join-Path $root 'fakegh_build.blood'
Copy-Item -LiteralPath $fakeSrc -Destination $staged -Force
$code = 1
try {
    $code = Invoke-BloodBuild 'gitprofileswitcher.fakegh.main' $fakeExe
} finally {
    Remove-Item -LiteralPath $staged -Force -ErrorAction SilentlyContinue
}
Check ($code -eq 0 -and (Test-Path $fakeExe)) 'blood build fake gh helper -> out/fake-gh/gh.exe'

if (-not (Test-Path $script:exe) -or -not (Test-Path $fakeExe)) {
    Write-Host 'Build failed; aborting functional tests.' -ForegroundColor Red
    exit 1
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host 'FAIL: git not found on PATH' -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------- sandbox helpers
$originalPath = $env:PATH
$runName = 'run-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
$script:sandbox = Join-Path $root "out/e2e/$runName"
New-Item -ItemType Directory -Force $script:sandbox | Out-Null
$script:binDir = Join-Path $script:sandbox 'bin'
New-Item -ItemType Directory -Force $script:binDir | Out-Null
Copy-Item -LiteralPath $fakeExe -Destination (Join-Path $script:binDir 'gh.exe') -Force

function Reset-Sandbox([string]$name) {
    $base = Join-Path $script:sandbox $name
    $script:homeDir = Join-Path $base 'home'
    $script:appdataDir = Join-Path $base 'appdata'
    New-Item -ItemType Directory -Force $script:homeDir, $script:appdataDir | Out-Null
    $env:USERPROFILE = $script:homeDir
    $env:HOME = $script:homeDir
    $env:APPDATA = $script:appdataDir
    $env:LOCALAPPDATA = Join-Path $base 'localappdata'
    $env:GH_CONFIG_DIR = Join-Path $base 'ghconfig'
    $env:FAKE_GH_LOG = Join-Path $base 'gh.log'
    New-Item -ItemType Directory -Force $env:LOCALAPPDATA, $env:GH_CONFIG_DIR | Out-Null
}

function New-GitFixture {
    $homeDir = $script:homeDir
    $gc = "[user]`n    name = Global User`n    email = global@example.com`n[core]`n    editor = vim`n[includeIf `"gitdir:C:/work/`"]`n    path = .gitconfig-trabajo`n"
    Write-NoBom (Join-Path $homeDir '.gitconfig') $gc
    $work = "[user]`n    name = Trabajo User`n    email = trabajo@example.com`n"
    Write-NoBom (Join-Path $homeDir '.gitconfig-trabajo') $work
    Write-NoBom (Join-Path $homeDir '.ssh/id_ed25519_trabajo') "dummy-private-key`n"
    Write-NoBom (Join-Path $homeDir '.ssh/id_ed25519_trabajo.pub') "ssh-ed25519 AAAAdummy`n"
    $hosts = "github.com:`n    git_protocol: https`n    users:`n        trabajo-gh:`n        personal-gh:`n    user: trabajo-gh`n    oauth_token: ghp_SuperSecretTokenValue123`n"
    Write-NoBom (Join-Path $script:appdataDir 'GitHub CLI/hosts.yml') $hosts
}

function Invoke-App {
    param([string[]]$AppArgs = @(), [switch]$NoGh, [string]$WorkDir = '')
    $savedPath = $env:PATH
    $savedLoc = Get-Location
    $wd = $WorkDir
    if (-not $wd) { $wd = $script:homeDir }
    if (-not $wd) { $wd = $script:sandbox }
    try {
        if ($NoGh) {
            $kept = @()
            foreach ($part in ($env:PATH -split ';')) {
                $p = $part.Trim().Trim('"')
                if (-not $p) { continue }
                if ($p -eq $script:binDir) { continue }
                $hasGh = $false
                try { $hasGh = Test-Path -LiteralPath (Join-Path $p 'gh.exe') } catch { $hasGh = $false }
                if (-not $hasGh) { $kept += $part }
            }
            $env:PATH = ($kept -join ';')
        } else {
            $env:PATH = "$($script:binDir);$savedPath"
        }
        Set-Location -LiteralPath $wd
        $raw = & $script:exe @AppArgs 2>&1 | Out-String
        $code = $LASTEXITCODE
        return [pscustomobject]@{ Output = $raw; ExitCode = $code }
    } finally {
        $env:PATH = $savedPath
        Set-Location $savedLoc
    }
}

function Get-GitConfig([string]$key) {
    $gc = Join-Path $script:homeDir '.gitconfig'
    $lines = & git config --file $gc --get $key 2>$null
    if ($LASTEXITCODE -ne 0) { return '' }
    return (($lines | Out-String).Trim())
}

function Set-GitConfig([string]$key, [string]$value) {
    $gc = Join-Path $script:homeDir '.gitconfig'
    & git config --file $gc $key $value | Out-Null
}

function Find-Profile($doc, [string]$name) {
    return (@($doc.profiles) | Where-Object { $_.name -eq $name } | Select-Object -First 1)
}

# ---------------------------------------------------------------- tests
try {
    Section '1. version'
    $r = Invoke-App -AppArgs @('version')
    Check-Eq $r.ExitCode 0 'version exit code'
    Check ($r.Output -match 'git-profile-switcher 2\.0\.0 \(Blood\)') 'version prints 2.0.0'

    Reset-Sandbox 'main'
    New-GitFixture

    Section '2. import'
    $r = Invoke-App -AppArgs @('import')
    Check-Eq $r.ExitCode 0 'import exit code'
    Check (Test-Path (Get-ProfilesPath)) 'profiles.json created'
    $doc = Read-Profiles
    $trabajo = Find-Profile $doc 'Trabajo'
    $global = Find-Profile $doc 'Global'
    Check ($null -ne $trabajo) 'imported profile Trabajo'
    Check ($null -ne $global) 'imported profile Global'
    if ($trabajo) {
        Check-Eq $trabajo.userEmail 'trabajo@example.com' 'Trabajo email'
        Check ($trabajo.sshKeyPath -like '*id_ed25519_trabajo' -and $trabajo.sshKeyPath -notlike '*.pub') "Trabajo sshKeyPath ($($trabajo.sshKeyPath))"
    }
    if ($global) { Check-Eq $global.userEmail 'global@example.com' 'Global email' }
    Check ($r.Output -match 'Importados: 2') 'import reports 2 profiles'
    Check (-not ($r.Output -match 'ghp_')) 'import output does not leak gh token'
    $r2 = Invoke-App -AppArgs @('import')
    Check ($r2.ExitCode -eq 0 -and $r2.Output -match 'Importados: 0' -and $r2.Output -match 'No se encontraron perfiles nuevos') 'second import adds nothing'

    Section '3. list'
    $r = Invoke-App -AppArgs @('list')
    Check-Eq $r.ExitCode 0 'list exit code'
    Check (($r.Output -match 'Trabajo') -and ($r.Output -match 'Global')) 'list contains Trabajo and Global'
    Check ($r.Output -match '\| trabajo@example\.com \| ') 'list row format'

    Section '4-5. preview with advanced fields'
    $doc = Read-Profiles
    $trabajo = Find-Profile $doc 'Trabajo'
    $trabajo | Add-Member -NotePropertyName ghAccount -NotePropertyValue 'trabajo-gh' -Force
    $trabajo | Add-Member -NotePropertyName signingKey -NotePropertyValue '~/.ssh/id_ed25519_trabajo' -Force
    $trabajo | Add-Member -NotePropertyName defaultBranch -NotePropertyValue 'main' -Force
    $trabajo | Add-Member -NotePropertyName extraConfig -NotePropertyValue @(
        [pscustomobject]@{ key = 'core.autocrlf'; value = 'input' },
        [pscustomobject]@{ key = 'pull.rebase'; value = 'true' }
    ) -Force
    Write-Profiles $doc

    $r = Invoke-App -AppArgs @('preview', 'Trabajo')
    Check-Eq $r.ExitCode 0 'preview Trabajo exit code'
    Check ($r.Output -match 'git config --global user\.name "Trabajo User"') 'preview shows user.name'
    Check ($r.Output -match 'git config --global user\.email "trabajo@example\.com"') 'preview shows user.email'
    Check ($r.Output -match 'IdentityFile') 'preview shows SSH IdentityFile'
    Check ($r.Output -match 'id_ed25519_trabajo') 'preview mentions ssh key path'
    Check ($r.Output -match 'user\.signingkey') 'preview shows user.signingkey'
    Check ($r.Output -match 'commit\.gpgsign') 'preview shows commit.gpgsign'
    Check ($r.Output -match 'init\.defaultBranch "main"') 'preview shows init.defaultBranch'
    Check ($r.Output -match 'core\.autocrlf "input"') 'preview shows core.autocrlf'
    Check ($r.Output -match 'pull\.rebase "true"') 'preview shows pull.rebase'
    Check ($r.Output -match 'trabajo-gh') 'preview mentions gh account'

    Section '6. use Trabajo'
    $r = Invoke-App -AppArgs @('use', 'Trabajo')
    Check-Eq $r.ExitCode 0 'use Trabajo exit code'
    Check ($r.Output -match "OK: Perfil 'Trabajo' aplicado") 'use prints OK'
    Check ($r.Output -match '\[ok\] ssh github\.com: Bloque actualizado\.') 'use reports updated ssh block'
    Check-Eq (Get-GitConfig 'user.name') 'Trabajo User' 'git user.name applied'
    Check-Eq (Get-GitConfig 'user.email') 'trabajo@example.com' 'git user.email applied'
    Check-Eq (Get-GitConfig 'user.signingkey') '~/.ssh/id_ed25519_trabajo' 'git user.signingkey applied'
    Check-Eq (Get-GitConfig 'commit.gpgsign') 'true' 'git commit.gpgsign applied'
    Check-Eq (Get-GitConfig 'init.defaultBranch') 'main' 'git init.defaultBranch applied'
    Check-Eq (Get-GitConfig 'core.autocrlf') 'input' 'git core.autocrlf applied'
    Check-Eq (Get-GitConfig 'pull.rebase') 'true' 'git pull.rebase applied'

    $sshPath = Get-SshConfigPath
    Check (Test-Path $sshPath) '.ssh/config created'
    $sshText = Read-Text $sshPath
    Check ($sshText.Contains('# >>> git-profile-switch (managed, do not edit) >>>')) 'ssh config has begin marker'
    Check ($sshText.Contains('# <<< git-profile-switch <<<')) 'ssh config has end marker'
    Check ($sshText -match 'IdentityFile .*id_ed25519_trabajo') 'ssh config IdentityFile points to trabajo key'
    Check ($sshText.Contains('IdentitiesOnly yes')) 'ssh config has IdentitiesOnly yes'

    Check (Test-Path $env:FAKE_GH_LOG) 'fake gh log exists'
    Check ((Read-Text $env:FAKE_GH_LOG) -match 'auth switch --user trabajo-gh') 'fake gh logged auth switch'
    $doc = Read-Profiles
    $trabajo = Find-Profile $doc 'Trabajo'
    Check ($doc.activeProfileId -eq $trabajo.id) 'activeProfileId is Trabajo'
    Check (Test-Path (Get-UndoPath)) 'undo.json exists after apply'

    Section '7. status'
    $r = Invoke-App -AppArgs @('status')
    Check-Eq $r.ExitCode 0 'status exit code'
    Check ($r.Output -match 'Perfil activo: Trabajo \(trabajo@example\.com\)') 'status shows active profile'
    Check ($r.Output -match '(?m)^Sincronizado\.') 'status shows Sincronizado'

    Section '8. drift and re-apply'
    Set-GitConfig 'user.email' 'otro@example.com'
    $r = Invoke-App -AppArgs @('status')
    Check ($r.ExitCode -eq 0 -and $r.Output -match 'Desincronizado' -and $r.Output -match 'otro@example\.com') 'status reports drift'
    $r = Invoke-App -AppArgs @('use', 'Trabajo')
    Check-Eq $r.ExitCode 0 're-apply exit code'
    Check ($r.Output -match '\[ok\] ssh github\.com: Sin cambios\.') 're-apply keeps ssh block unchanged'
    Check-Eq (Get-GitConfig 'user.email') 'trabajo@example.com' 're-apply restores email'
    $r = Invoke-App -AppArgs @('status')
    Check ($r.Output -match '(?m)^Sincronizado\.') 'status synced after re-apply'
    $sshText = Read-Text $sshPath
    $beginMarker = '# >>> git-profile-switch (managed, do not edit) >>>'
    Check-Eq ([regex]::Matches($sshText, [regex]::Escape($beginMarker)).Count) 1 'single managed ssh block after re-apply'

    Section '9. missing/failing gh is a warning'
    $logBefore = Read-Text $env:FAKE_GH_LOG
    $r = Invoke-App -AppArgs @('use', 'Trabajo') -NoGh
    Check-Eq $r.ExitCode 0 'use without fake gh exit code'
    Check ($r.Output -match '\[warn\] gh auth switch') 'use without fake gh reports warning step'
    Check-Eq (Get-GitConfig 'user.email') 'trabajo@example.com' 'git applied without fake gh'
    Check-Eq (Read-Text $env:FAKE_GH_LOG) $logBefore 'fake gh not called in no-gh run'

    Section '10. SSH conflict'
    Reset-Sandbox 'home2'
    $manualSsh = "Host github.com`n    User git`n"
    Write-NoBom (Get-SshConfigPath) $manualSsh
    Write-NoBom (Join-Path $script:homeDir '.gitconfig') "[user]`n    name = Base User`n    email = base@example.com`n"
    $conflict = [pscustomobject]@{
        activeProfileId = $null
        profiles = @([pscustomobject]@{
            id = 'p-conflict'; name = 'Conflicto'; userName = 'Conflicto User'; userEmail = 'conflicto@example.com';
            sshKeyPath = (Join-Path $script:homeDir '.ssh/id_ed25519_conflicto'); ghAccount = $null;
            signingKey = $null; defaultBranch = $null; extraConfig = @()
        })
    }
    Write-Profiles $conflict
    $r = Invoke-App -AppArgs @('use', 'Conflicto')
    Check-Eq $r.ExitCode 1 'ssh conflict exit code 1'
    Check ($r.Output -match 'Host github\.com') 'ssh conflict mentions Host github.com'
    Check ($r.Output -match '\[error\] ssh github\.com') 'ssh conflict reports ssh error step'
    Check-Eq (Read-Text (Get-SshConfigPath)) $manualSsh 'ssh config unchanged on conflict'
    Check-Eq (Get-GitConfig 'user.email') 'conflicto@example.com' 'git config applied before ssh abort'
    Check (-not (Test-Path (Get-UndoPath))) 'no undo.json after failed apply'

    Section '11. validation error'
    $doc = Read-Profiles
    $doc.profiles = @($doc.profiles) + @([pscustomobject]@{
        id = 'p-bad'; name = 'Malo'; userName = 'Malo User'; userEmail = 'sin-arroba';
        sshKeyPath = $null; ghAccount = $null; signingKey = $null; defaultBranch = $null; extraConfig = @()
    })
    Write-Profiles $doc
    $beforeEmail = Get-GitConfig 'user.email'
    $r = Invoke-App -AppArgs @('use', 'Malo')
    Check-Eq $r.ExitCode 1 'validation failure exit code 1'
    Check ($r.Output -match "git user\.email debe contener '@'\.") 'validation message shown'
    Check-Eq (Get-GitConfig 'user.email') $beforeEmail 'git config untouched by validation failure'

    Section '12. undo restores previous state'
    Reset-Sandbox 'home3'
    New-GitFixture
    $r = Invoke-App -AppArgs @('import')
    Check-Eq $r.ExitCode 0 'undo flow import exit code'
    $doc = Read-Profiles
    $globalProf = Find-Profile $doc 'Global'
    $r = Invoke-App -AppArgs @('use', 'Global')
    Check-Eq $r.ExitCode 0 'use Global baseline exit code'
    Check-Eq (Get-GitConfig 'user.email') 'global@example.com' 'baseline email is Global'
    $sshPath = Get-SshConfigPath
    $priorSsh = "Host prior.example`n    User git`n"
    Write-NoBom $sshPath $priorSsh
    $r = Invoke-App -AppArgs @('use', 'Trabajo')
    Check-Eq $r.ExitCode 0 'use Trabajo exit code'
    Check (Test-Path (Get-UndoPath)) 'undo.json exists before undo'
    Check ((Read-Text $sshPath) -match 'id_ed25519_trabajo') 'ssh config updated by Trabajo'
    $r = Invoke-App -AppArgs @('undo')
    Check-Eq $r.ExitCode 0 'undo exit code'
    Check ($r.Output -match 'OK: Cambios deshechos') 'undo prints OK'
    Check-Eq (Get-GitConfig 'user.email') 'global@example.com' 'undo restores previous email'
    Check-Eq (Get-GitConfig 'user.name') 'Global User' 'undo restores previous name'
    Check-Eq (Read-Text $sshPath) $priorSsh 'undo restores previous ssh config'
    $doc = Read-Profiles
    Check ($doc.activeProfileId -eq $globalProf.id) 'undo restores activeProfileId'
    Check (-not (Test-Path (Get-UndoPath))) 'undo.json removed after undo'

    Section '13. backup export/import'
    $beforeDoc = Read-Profiles
    $beforeIds = @($beforeDoc.profiles | ForEach-Object { $_.id } | Sort-Object)
    $r = Invoke-App -AppArgs @('export-backup')
    Check-Eq $r.ExitCode 0 'export-backup exit code'
    Check (Test-Path (Get-BackupPath)) 'profiles.backup.json created'
    Check ($r.Output -match 'Respaldo exportado') 'export-backup message'
    Remove-Item -LiteralPath (Get-ProfilesPath) -Force
    $r = Invoke-App -AppArgs @('import-backup')
    Check-Eq $r.ExitCode 0 'import-backup exit code'
    Check (Test-Path (Get-ProfilesPath)) 'profiles.json recreated'
    $afterDoc = Read-Profiles
    $afterIds = @($afterDoc.profiles | ForEach-Object { $_.id } | Sort-Object)
    Check ($afterIds.Count -ge 2) 'import-backup restored 2+ profiles'
    Check (($afterIds -join ',') -eq ($beforeIds -join ',')) 'import-backup keeps same ids'
    $r = Invoke-App -AppArgs @('list')
    Check ($r.ExitCode -eq 0 -and $r.Output -match 'Trabajo' -and $r.Output -match 'Global') 'list works after import-backup'

    Section '14. GUI smoke'
    $proc = Start-Process -FilePath $script:exe -WorkingDirectory $script:homeDir -PassThru
    $script:startedPids += $proc.Id
    try {
        Start-Sleep -Seconds 4
        $alive = $null -ne (Get-Process -Id $proc.Id -ErrorAction SilentlyContinue)
        Check $alive 'GUI process alive after 4s'
        if ($alive) {
            $title = ''
            for ($i = 0; $i -lt 10 -and $title -notlike '*Git Profile Switcher*'; $i++) {
                $p2 = Get-Process -Id $proc.Id -ErrorAction SilentlyContinue
                if ($null -eq $p2) { break }
                $title = $p2.MainWindowTitle
                if ($title -notlike '*Git Profile Switcher*') { Start-Sleep -Milliseconds 500 }
            }
            Check ($title -like '*Git Profile Switcher*') "GUI window title contains 'Git Profile Switcher' (got '$title')"
        }
    } finally {
        if ($proc -and -not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
    }
}
catch {
    Fail "unexpected error: $($_.Exception.Message)"
}
finally {
    foreach ($procId in $script:startedPids) {
        $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
        if ($p) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
    }
}

Write-Host ""
Write-Host "Sandbox: $script:sandbox"
Write-Host "PASSED: $($script:passes)  FAILED: $($script:fails)"
if ($script:fails -gt 0) { exit 1 } else { exit 0 }
