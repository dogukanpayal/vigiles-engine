# Test-GitignoreAdvisor.ps1
# Vigiles Engine - TDD & Chaos Test Suite for gitignore_advisor.ps1 & /pushprep Integration

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8
$ErrorActionPreference    = "Continue"

$repoRoot       = Split-Path -Parent $PSScriptRoot
$advisorPath    = Join-Path $repoRoot "core\scripts\gitignore_advisor.ps1"
$pushMgrPath    = Join-Path $repoRoot "core\scripts\git_push_manager.ps1"
$sentinelPath   = Join-Path $repoRoot "core\scripts\sentinel_guard.ps1"
$profilesPath   = Join-Path $repoRoot "core\templates\gitignore_profiles.json"
$skillPath      = Join-Path $repoRoot "core\skills\gitignore\SKILL.md"

$global:passedCount = 0
$global:failedCount = 0

function Assert-Test([string]$name, [bool]$cond, [string]$detail = "") {
    if ($cond) {
        Write-Host "  [GECTI] $name" -ForegroundColor Green
        if ($detail) { Write-Host "     -> $detail" -ForegroundColor DarkGray }
        $global:passedCount++
    } else {
        Write-Host "  [BASARISIZ] $name" -ForegroundColor Red
        if ($detail) { Write-Host "     -> HATA: $detail" -ForegroundColor Yellow }
        $global:failedCount++
    }
}

function Test-HasUtf8Bom([string]$filePath) {
    if (-not (Test-Path -LiteralPath $filePath)) { return $false }
    $bytes = [System.IO.File]::ReadAllBytes($filePath)
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

$script:TempFolders = [System.Collections.Generic.List[string]]::new()

function New-IsolatedTempDir([string]$prefix = "vig_gi_test") {
    $id = [System.Guid]::NewGuid().ToString().Substring(0, 8)
    $dir = Join-Path ([System.IO.Path]::GetTempPath()) "${prefix}_${id}"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $script:TempFolders.Add($dir)
    return $dir
}

function New-IsolatedGitRepo {
    param(
        [string]$Prefix = "vig_gi_repo",
        [switch]$WithBareRemote
    )
    $repoDir = New-IsolatedTempDir -prefix $Prefix
    & git -C $repoDir init -b main 2>&1 | Out-Null
    & git -C $repoDir config user.email "tester@vigiles.local"
    & git -C $repoDir config user.name "Vigiles Tester"
    & git -C $repoDir config core.quotepath false
    & git -C $repoDir config commit.gpgsign false

    $bareDir = $null
    if ($WithBareRemote) {
        $bareDir = New-IsolatedTempDir -prefix "${Prefix}_bare"
        & git init --bare $bareDir 2>&1 | Out-Null
        & git -C $repoDir remote add origin $bareDir
    }
    return @{ Repo = $repoDir; Bare = $bareDir }
}

function Format-CliArg([string]$arg) {
    if ($null -eq $arg -or $arg -eq "") { return '""' }
    if ($arg -notmatch '[\s"]') { return $arg }
    $escaped = [regex]::Replace($arg, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

function Invoke-PsScript {
    param(
        [Parameter(Mandatory = $true)][string]$ScriptFile,
        [string[]]$ScriptArgs = @(),
        [string]$WorkingDir = $repoRoot,
        [hashtable]$EnvOverrides = @{}
    )

    $allArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $ScriptFile) + $ScriptArgs
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "powershell.exe"
    $psi.Arguments = (($allArgs | ForEach-Object { Format-CliArg $_ }) -join " ")
    $psi.WorkingDirectory = $WorkingDir
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $psi.EnvironmentVariables["CI"] = "true"
    $psi.EnvironmentVariables["GIT_TERMINAL_PROMPT"] = "0"
    $psi.EnvironmentVariables["VIGILES_SKIP_DB"] = "1"
    foreach ($k in $EnvOverrides.Keys) {
        if ($null -eq $EnvOverrides[$k]) {
            $psi.EnvironmentVariables.Remove($k)
        } else {
            $psi.EnvironmentVariables[$k] = [string]$EnvOverrides[$k]
        }
    }

    $proc = [System.Diagnostics.Process]::Start($psi)
    try { $proc.StandardInput.Close() } catch {}
    $errTask = $proc.StandardError.ReadToEndAsync()
    $stdout = $proc.StandardOutput.ReadToEnd()
    $proc.WaitForExit()
    $stderr = $errTask.GetAwaiter().GetResult()

    return @{
        ExitCode = $proc.ExitCode
        StdOut   = $stdout
        StdErr   = $stderr
        Combined = ($stdout + "`n" + $stderr).Trim()
    }
}

function Invoke-AdvisorJson {
    param(
        [string[]]$AdvisorArgs,
        [string]$WorkingDir = $repoRoot,
        [hashtable]$EnvOverrides = @{}
    )
    $res = Invoke-PsScript -ScriptFile $advisorPath -ScriptArgs ($AdvisorArgs + @("-Json")) -WorkingDir $WorkingDir -EnvOverrides $EnvOverrides
    $parsed = $null
    if (-not [string]::IsNullOrWhiteSpace($res.StdOut)) {
        try {
            $parsed = ($res.StdOut.Trim().Trim([char]65279) | ConvertFrom-Json)
        } catch {}
    }
    return @{
        ExitCode = $res.ExitCode
        StdOut   = $res.StdOut
        StdErr   = $res.StdErr
        Data     = $parsed
    }
}

function Invoke-SentinelGuardSim {
    param(
        [string]$ArtifactDir,
        [hashtable]$ToolCallPayload
    )
    $payloadJson = @{
        conversationId        = "gi-guard-session-01"
        artifactDirectoryPath = $ArtifactDir
        workspacePaths        = @($repoRoot)
        toolCall              = $ToolCallPayload
    } | ConvertTo-Json -Depth 6 -Compress

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "powershell.exe"
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$sentinelPath`""
    $psi.WorkingDirectory = $repoRoot
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8

    $p = [System.Diagnostics.Process]::Start($psi)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $inBytes = $utf8NoBom.GetBytes($payloadJson)
    $p.StandardInput.BaseStream.Write($inBytes, 0, $inBytes.Length)
    $p.StandardInput.BaseStream.Flush()
    $p.StandardInput.BaseStream.Close()
    $stdout = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()

    $liveStateExists = Test-Path -LiteralPath (Join-Path $ArtifactDir "live_state.json")
    return @{ StdOut = $stdout.Trim(); LiveStateExists = $liveStateExists; ExitCode = $p.ExitCode }
}

function Write-Utf8NoBomFile([string]$path, [string]$content) {
    $parent = Split-Path -Parent $path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($path, $content, (New-Object System.Text.UTF8Encoding($false)))
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES TDD & CHAOS: GITIGNORE ADVISOR + PUSHPREP TESTLERI" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$origConfigDir = $env:VIGILES_CONFIG_DIR
$origConvId    = $env:VIGILES_CONVERSATION_ID
$origSkipDb    = $env:VIGILES_SKIP_DB

try {
    # Izole test config klasoru (gercek ~/.gemini/config asla kirletilmez)
    $isoConfigDir = New-IsolatedTempDir -prefix "vig_gi_cfg"
    $isoTplDir = Join-Path $isoConfigDir "templates"
    New-Item -ItemType Directory -Path $isoTplDir -Force | Out-Null
    Copy-Item -LiteralPath $profilesPath -Destination (Join-Path $isoTplDir "gitignore_profiles.json") -Force
    $isoProfilesPath = Join-Path $isoTplDir "gitignore_profiles.json"

    $baseEnv = @{
        VIGILES_CONFIG_DIR      = $isoConfigDir
        VIGILES_CONVERSATION_ID = ""
        VIGILES_SKIP_DB         = "1"
    }

    # ------------------------------------------------------------------
    # GRUP 1: UTF-8 BOM, JSON Semasi ve SKILL.md Dogrulamasi
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 1: UTF-8 BOM, gitignore_profiles.json & SKILL.md]" -ForegroundColor Yellow

    Assert-Test "gitignore_advisor.ps1 UTF-8 BOM (EF BB BF) olmali" (Test-HasUtf8Bom $advisorPath)
    Assert-Test "git_push_manager.ps1 UTF-8 BOM (EF BB BF) olmali" (Test-HasUtf8Bom $pushMgrPath)
    Assert-Test "sentinel_guard.ps1 UTF-8 BOM (EF BB BF) olmali" (Test-HasUtf8Bom $sentinelPath)
    Assert-Test "Test-GitignoreAdvisor.ps1 UTF-8 BOM (EF BB BF) olmali" (Test-HasUtf8Bom $PSCommandPath)

    $profParsed = $null
    try {
        $profRaw = [System.IO.File]::ReadAllText($profilesPath, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279)
        $profParsed = $profRaw | ConvertFrom-Json
    } catch {}
    Assert-Test "gitignore_profiles.json gecerli JSON olmali ve profilleri icermeli" `
        ($null -ne $profParsed -and $profParsed.profiles.Count -ge 10 -and $profParsed.prunedDirs.Count -ge 10) `
        "Profiles=$($profParsed.profiles.Count)"

    $skillOk = (Test-Path -LiteralPath $skillPath)
    $skillRaw = if ($skillOk) { [System.IO.File]::ReadAllText($skillPath, [System.Text.Encoding]::UTF8) } else { "" }
    Assert-Test "core/skills/gitignore/SKILL.md mevcut ve -Untrack acik desen notu icermeli" `
        ($skillOk -and ($skillRaw -match '-Action Scan') -and ($skillRaw -match '-Untrack') -and ($skillRaw -match 'node_modules/'))

    # ------------------------------------------------------------------
    # GRUP 2: Teknoloji Yigini Algilama & Bozuk package.json Dayanikliligi
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 2: Teknoloji Yigini Algilama & Bozuk package.json]" -ForegroundColor Yellow

    $stackRepo = New-IsolatedTempDir -prefix "vig_gi_stacks"
    Write-Utf8NoBomFile (Join-Path $stackRepo "package.json") '{"name":"app","dependencies":{"next":"14.0.0","vite":"5.0.0"}}'
    Write-Utf8NoBomFile (Join-Path $stackRepo "requirements.txt") "flask==3.0.0`n"
    Write-Utf8NoBomFile (Join-Path $stackRepo "MyApp.csproj") "<Project Sdk=`"Microsoft.NET.Sdk`"></Project>"
    Write-Utf8NoBomFile (Join-Path $stackRepo "Cargo.toml") "[package]`nname = `"demo`"`n"
    Write-Utf8NoBomFile (Join-Path $stackRepo "go.mod") "module example.com/demo`n"
    Write-Utf8NoBomFile (Join-Path $stackRepo "pubspec.yaml") "name: demo_flutter`n"
    Write-Utf8NoBomFile (Join-Path $stackRepo "pom.xml") "<project></project>"
    Write-Utf8NoBomFile (Join-Path $stackRepo "Dockerfile") "FROM node:20-alpine`n"

    $scanStacks = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Scan", "-RepoPath", $stackRepo, "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $detectedIds = @()
    if ($scanStacks.Data -and $scanStacks.Data.DetectedStacks) {
        $detectedIds = @($scanStacks.Data.DetectedStacks | ForEach-Object { $_.id })
    }
    $expectedStacks = @("node_js", "nextjs_vite_nuxt", "python", "dotnet", "rust", "go", "flutter_dart", "java_android", "docker")
    $missingStacks = @($expectedStacks | Where-Object { $detectedIds -notcontains $_ })
    Assert-Test "Tum 9 teknoloji yigini (node_js + nextjs_vite_nuxt dahili deps ile) algilanmali" `
        ($scanStacks.ExitCode -eq 0 -and $missingStacks.Count -eq 0) `
        "Algilanan=$($detectedIds -join ', ') | Eksik=$($missingStacks -join ', ')"

    # Bozuk package.json cokmemeli
    $badPkgDir = New-IsolatedTempDir -prefix "vig_gi_badpkg"
    Write-Utf8NoBomFile (Join-Path $badPkgDir "package.json") "{ broken json : ["
    $scanBadPkg = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Scan", "-RepoPath", $badPkgDir, "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $badStackIds = if ($scanBadPkg.Data) { @($scanBadPkg.Data.DetectedStacks | ForEach-Object { $_.id }) } else { @() }
    Assert-Test "Bozuk package.json durumunda tarama cokmeden node_js profilini algilamali" `
        ($scanBadPkg.ExitCode -eq 0 -and ($badStackIds -contains "node_js")) `
        "Exit=$($scanBadPkg.ExitCode) Stacks=$($badStackIds -join ', ')"

    # ------------------------------------------------------------------
    # GRUP 3: Budamali Disk Taramasi, Buyuk Dosya, .env Istisnasi & Non-Git Mod
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 3: Budamali Tarama, Buyuk Dosya, .env Istisnasi & Git Olmayan Klasor]" -ForegroundColor Yellow

    $diskDir = New-IsolatedTempDir -prefix "vig_gi_disk"
    Write-Utf8NoBomFile (Join-Path $diskDir "package.json") '{"name":"disk-test"}'
    Write-Utf8NoBomFile (Join-Path $diskDir "node_modules\deep\secret.key") "should_not_traverse_key"
    Write-Utf8NoBomFile (Join-Path $diskDir ".env.local") "API_SECRET=xyz"
    Write-Utf8NoBomFile (Join-Path $diskDir ".env.example") "API_SECRET="
    Write-Utf8NoBomFile (Join-Path $diskDir "requirements.txt") "pytest`n"

    # Buyuk dosya (>= 1 MB) olustur (LargeFileMB = 1 ile test)
    $bigFilePath = Join-Path $diskDir "assets\huge_dump.bin"
    New-Item -ItemType Directory -Path (Split-Path -Parent $bigFilePath) -Force | Out-Null
    $fs = [System.IO.File]::Create($bigFilePath)
    try { $fs.SetLength(1200000) } finally { $fs.Dispose() }

    $scanDisk = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Scan", "-RepoPath", $diskDir, "-LargeFileMB", "1", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $recsDisk = if ($scanDisk.Data) { @($scanDisk.Data.Recommendations) } else { @() }

    $nmRec   = $recsDisk | Where-Object { $_.pattern -eq "node_modules/" } | Select-Object -First 1
    $keyRec  = $recsDisk | Where-Object { $_.pattern -eq "*.key" } | Select-Object -First 1
    $envRec  = $recsDisk | Where-Object { $_.pattern -eq ".env.*" } | Select-Object -First 1
    $bigRec  = $recsDisk | Where-Object { $_.pattern -eq "assets/huge_dump.bin" } | Select-Object -First 1

    Assert-Test "node_modules/ budanmali: node_modules/ onDisk=true, icindeki secret.key *.key onDisk=false olmali" `
        ($null -ne $nmRec -and $nmRec.onDisk -eq $true -and $null -ne $keyRec -and $keyRec.onDisk -eq $false) `
        "nmOnDisk=$($nmRec.onDisk) keyOnDisk=$($keyRec.onDisk)"

    Assert-Test "Buyuk dosya (>= 1 MB) large_file olarak tespit edilmeli" `
        ($null -ne $bigRec -and $bigRec.onDisk -eq $true -and $bigRec.source -eq "large_file") `
        "BigPat=$($bigRec.pattern) Source=$($bigRec.source)"

    $envPathsStr = if ($envRec -and $envRec.diskPaths) { ($envRec.diskPaths -join ",") } else { "" }
    Assert-Test ".env.local .env.* onerisini tetiklerken .env.example dislanmali" `
        ($null -ne $envRec -and $envRec.onDisk -eq $true -and ($envPathsStr -match '\.env\.local') -and ($envPathsStr -notmatch '\.env\.example')) `
        "EnvDiskPaths=$envPathsStr"

    # Yalnizca .env.example olan klasorde .env.* onDisk=false kalmali
    $onlyExDir = New-IsolatedTempDir -prefix "vig_gi_onlyex"
    Write-Utf8NoBomFile (Join-Path $onlyExDir ".env.example") "TOKEN="
    $scanOnlyEx = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Scan", "-RepoPath", $onlyExDir, "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $envRecEx = @($scanOnlyEx.Data.Recommendations) | Where-Object { $_.pattern -eq ".env.*" } | Select-Object -First 1
    Assert-Test "Yalnizca .env.example bulunan klasorde .env.* onDisk=false olmali" `
        ($null -ne $envRecEx -and $envRecEx.onDisk -eq $false)

    # Git olmayan klasorde Apply calismali
    $applyNonGit = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $diskDir, "-Targets", "node_modules/,.env.*", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $nonGitGi = Join-Path $diskDir ".gitignore"
    $nonGitGiText = if (Test-Path -LiteralPath $nonGitGi) { [System.IO.File]::ReadAllText($nonGitGi, [System.Text.Encoding]::UTF8) } else { "" }
    Assert-Test "Git olmayan yerel klasorde Scan + Apply hatasiz .gitignore olusturmali" `
        ($scanDisk.Data.IsGitRepo -eq $false -and $applyNonGit.ExitCode -eq 0 -and $applyNonGit.Data.IsGitRepo -eq $false -and $applyNonGit.Data.LedgerRegistered -eq $false -and ($nonGitGiText -match 'node_modules/') -and ($nonGitGiText -match '!\.env\.example')) `
        "Added=$($applyNonGit.Data.AddedCount)"

    # ------------------------------------------------------------------
    # GRUP 4: git check-ignore, Tekillestirme & Idempotent Apply
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 4: git check-ignore, Normalize Tekillestirme & Idempotent Apply]" -ForegroundColor Yellow

    $dedupPair = New-IsolatedGitRepo -Prefix "vig_gi_dedup"
    $dedupRepo = $dedupPair.Repo
    Write-Utf8NoBomFile (Join-Path $dedupRepo ".gitignore") "./node_modules`n"
    Write-Utf8NoBomFile (Join-Path $dedupRepo ".git\info\exclude") "*.log`n"
    Write-Utf8NoBomFile (Join-Path $dedupRepo "package.json") '{"name":"dedup"}'

    $scanDedup = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Scan", "-RepoPath", $dedupRepo, "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $dedupPats = @($scanDedup.Data.Recommendations | ForEach-Object { $_.pattern })
    Assert-Test ".gitignore ('./node_modules') ve .git/info/exclude ('*.log') icindeki kurallar onerilerden cikarilmali" `
        (($dedupPats -notcontains "node_modules/") -and ($dedupPats -notcontains "*.log")) `
        "NodeIn=$($dedupPats -contains 'node_modules/') LogIn=$($dedupPats -contains '*.log')"

    $appEnv1 = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $dedupRepo, "-Targets", ".env.*", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $giAfter1 = [System.IO.File]::ReadAllText((Join-Path $dedupRepo ".gitignore"), [System.Text.Encoding]::UTF8)
    $appEnv2 = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $dedupRepo, "-Targets", ".env.*", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $giAfter2 = [System.IO.File]::ReadAllText((Join-Path $dedupRepo ".gitignore"), [System.Text.Encoding]::UTF8)

    Assert-Test "Ilk Apply .env.* ile !.env.example istisnasini eklemeli; tekrar Apply idempotent (AddedCount=0) olmali" `
        ($appEnv1.ExitCode -eq 0 -and $appEnv1.Data.AddedCount -eq 4 -and ($giAfter1 -match '!\.env\.example') -and $appEnv2.ExitCode -eq 0 -and $appEnv2.Data.AddedCount -eq 0 -and ($giAfter1 -eq $giAfter2)) `
        "FirstAdded=$($appEnv1.Data.AddedCount) SecondAdded=$($appEnv2.Data.AddedCount)"

    # ------------------------------------------------------------------
    # GRUP 5: Takip Edilen Dosya Uyarisi & Guvenli -Untrack (git rm --cached)
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 5: Gercek Git Takip Taramasi, TrackedWarnings & -Untrack]" -ForegroundColor Yellow

    $trkPair = New-IsolatedGitRepo -Prefix "vig_gi_tracked"
    $trkRepo = $trkPair.Repo
    Write-Utf8NoBomFile (Join-Path $trkRepo "package.json") '{"name":"tracked-test"}'
    Write-Utf8NoBomFile (Join-Path $trkRepo "src\app.js") "console.log('ok');"
    Write-Utf8NoBomFile (Join-Path $trkRepo "node_modules\pkg\index.js") "module.exports = 1;"
    Write-Utf8NoBomFile (Join-Path $trkRepo ".env.local") "SECRET=topsecret"
    Write-Utf8NoBomFile (Join-Path $trkRepo ".env.example") "SECRET="
    Write-Utf8NoBomFile (Join-Path $trkRepo ".env.template") "SECRET="
    Write-Utf8NoBomFile (Join-Path $trkRepo ".env.sample") "SECRET="

    & git -C $trkRepo add -A 2>&1 | Out-Null
    & git -C $trkRepo commit -m "chore: accidentally committed node_modules and env.local" 2>&1 | Out-Null

    $scanTrk = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Scan", "-RepoPath", $trkRepo, "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $trkNm  = @($scanTrk.Data.Recommendations) | Where-Object { $_.pattern -eq "node_modules/" } | Select-Object -First 1
    $trkEnv = @($scanTrk.Data.Recommendations) | Where-Object { $_.pattern -eq ".env.*" } | Select-Object -First 1

    Assert-Test "Scan git ls-files ile tracked node_modules/ ve .env.local yakalamali, .env.example korunmali" `
        ($null -ne $trkNm -and $trkNm.alreadyTracked -eq $true -and $null -ne $trkEnv -and $trkEnv.alreadyTracked -eq $true -and (($trkEnv.trackedFiles -join ",") -match '\.env\.local') -and (($trkEnv.trackedFiles -join ",") -notmatch '\.env\.example')) `
        "NmTracked=$($trkNm.alreadyTracked) EnvFiles=$($trkEnv.trackedFiles -join ',')"

    # 5a: -Untrack olmadan Apply -> .gitignore guncellenir, TrackedWarnings doner, git ls-files hala takip eder
    $appNmNoUntrack = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $trkRepo, "-Targets", "node_modules/", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $lsAfterNoUntrack = (& git -C $trkRepo ls-files 2>&1 | Out-String)
    $warnPatterns = @($appNmNoUntrack.Data.TrackedWarnings | ForEach-Object { $_.pattern })
    Assert-Test "-Untrack olmadan Apply .gitignore'u gunceller, TrackedWarnings doner ve dosyayi takipten cikarmaz" `
        ($appNmNoUntrack.ExitCode -eq 0 -and $appNmNoUntrack.Data.AddedCount -ge 1 -and ($warnPatterns -contains "node_modules/") -and ($lsAfterNoUntrack -match 'node_modules/pkg/index\.js')) `
        "Warnings=$($warnPatterns -join ',')"

    # 5b: Tekrar explicit Apply ("node_modules/") -Untrack olmadan bile TrackedWarnings uyarisi donmeli (Task A.1)
    $appNmReWarn = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $trkRepo, "-Targets", "node_modules/", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $reWarnPats = @($appNmReWarn.Data.TrackedWarnings | ForEach-Object { $_.pattern })
    Assert-Test "Zaten .gitignore icindeki acik desen tekrar -Untrack olmadan uygulaninca TrackedWarnings yine uyarmali" `
        ($appNmReWarn.ExitCode -eq 0 -and $appNmReWarn.Data.AddedCount -eq 0 -and ($reWarnPats -contains "node_modules/")) `
        "ReWarn=$($reWarnPats -join ',')"

    # 5c: Takip eden explicit Apply -Targets "node_modules/" -Untrack -> git rm --cached yapar, yerel dosyayi korur
    $appNmUntrack = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $trkRepo, "-Targets", "node_modules/", "-Untrack", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $lsAfterUntrack = (& git -C $trkRepo ls-files 2>&1 | Out-String)
    $nmLocalExists = Test-Path -LiteralPath (Join-Path $trkRepo "node_modules\pkg\index.js")
    Assert-Test "Takip eden -Targets 'node_modules/' -Untrack indeks takibini kaldirir ve yerel dosyayi diskte korur" `
        ($appNmUntrack.ExitCode -eq 0 -and $appNmUntrack.Data.UntrackedCount -ge 1 -and ($lsAfterUntrack -notmatch 'node_modules/pkg/index\.js') -and $nmLocalExists) `
        "Untracked=$($appNmUntrack.Data.UntrackedCount) LocalExists=$nmLocalExists"

    # 5d: .env.* once eklenip ardindan acik desenle -Targets ".env.*" -Untrack cagrildiginda .env.example ASLA untrack olmamali (Task A.1!)
    $appEnvFirst = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $trkRepo, "-Targets", ".env.*", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $appEnvUntrack = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $trkRepo, "-Targets", ".env.*", "-Untrack", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    $lsAfterEnvUntrack = (& git -C $trkRepo ls-files 2>&1 | Out-String)
    $envLocalDisk    = Test-Path -LiteralPath (Join-Path $trkRepo ".env.local")
    $envExDisk       = Test-Path -LiteralPath (Join-Path $trkRepo ".env.example")
    $envTplDisk      = Test-Path -LiteralPath (Join-Path $trkRepo ".env.template")
    $envSampleDisk   = Test-Path -LiteralPath (Join-Path $trkRepo ".env.sample")
    Assert-Test "Acik -Targets '.env.*' -Untrack .env.local'i takipten cikarirken .env.example/.template/.sample ASLA cikarmaz" `
        ($appEnvFirst.ExitCode -eq 0 -and $appEnvUntrack.ExitCode -eq 0 -and ($appEnvUntrack.Data.UntrackedFiles -contains ".env.local") -and ($appEnvUntrack.Data.UntrackedFiles -notcontains ".env.example") -and ($appEnvUntrack.Data.UntrackedFiles -notcontains ".env.template") -and ($appEnvUntrack.Data.UntrackedFiles -notcontains ".env.sample") -and ($lsAfterEnvUntrack -notmatch '\.env\.local') -and ($lsAfterEnvUntrack -match '\.env\.example') -and ($lsAfterEnvUntrack -match '\.env\.template') -and ($lsAfterEnvUntrack -match '\.env\.sample') -and $envLocalDisk -and $envExDisk -and $envTplDisk -and $envSampleDisk) `
        "Untracked=$($appEnvUntrack.Data.UntrackedFiles -join ',')"

    # ------------------------------------------------------------------
    # GRUP 6: file_ledger.json Kaydi (VIGILES_CONVERSATION_ID ile)
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 6: file_ledger.json Zimmet Kaydi]" -ForegroundColor Yellow

    $ledgerPair = New-IsolatedGitRepo -Prefix "vig_gi_ledger"
    $ledgerRepo = $ledgerPair.Repo
    Write-Utf8NoBomFile (Join-Path $ledgerRepo "init.txt") "init"
    & git -C $ledgerRepo add init.txt 2>&1 | Out-Null
    & git -C $ledgerRepo commit -m "init" 2>&1 | Out-Null

    $cidTest = "conv-gitignore-ledger-77"
    $ledgerEnv = @{
        VIGILES_CONFIG_DIR        = $isoConfigDir
        VIGILES_CONVERSATION_ID   = $cidTest
        VIGILES_CONVERSATION_TITLE = "Gitignore Ledger Chat"
        VIGILES_SKIP_DB           = "1"
    }
    $appLed = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $ledgerRepo, "-Targets", "*.log", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $ledgerEnv
    $ledgerFile = Join-Path $ledgerRepo ".git\vigiles\file_ledger.json"
    $ledgerObj = if (Test-Path -LiteralPath $ledgerFile) { [System.IO.File]::ReadAllText($ledgerFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } else { $null }
    $edEntry = if ($ledgerObj -and $ledgerObj.files.PSObject.Properties[".gitignore"]) { $ledgerObj.files.".gitignore".editors.PSObject.Properties[$cidTest].Value } else { $null }

    Assert-Test "VIGILES_CONVERSATION_ID varken Apply .gitignore degisikligini file_ledger.json'a kaydetmeli" `
        ($appLed.ExitCode -eq 0 -and $appLed.Data.LedgerRegistered -eq $true -and $null -ne $edEntry -and $edEntry.tool -eq "gitignore_advisor") `
        "LedgerReg=$($appLed.Data.LedgerRegistered) Tool=$($edEntry.tool)"

    # ------------------------------------------------------------------
    # GRUP 7: /pushprep Entegrasyonu (git_push_manager.ps1)
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 7: /pushprep Entegrasyonu (Temiz Repo, Uyarili Repo & -Json)]" -ForegroundColor Yellow

    $ppPair = New-IsolatedGitRepo -Prefix "vig_gi_pp" -WithBareRemote
    $ppRepo = $ppPair.Repo
    Write-Utf8NoBomFile (Join-Path $ppRepo "README.md") "# clean repo`n"
    Write-Utf8NoBomFile (Join-Path $ppRepo "package.json") '{"name":"clean-app"}'
    & git -C $ppRepo add -A 2>&1 | Out-Null
    & git -C $ppRepo commit -m "chore: initial" 2>&1 | Out-Null
    & git -C $ppRepo push -u origin main 2>&1 | Out-Null

    # 7a: Temiz repoda sadece kaynak dosya degisikligi -> gitignore uyarisi cikmamali
    Write-Utf8NoBomFile (Join-Path $ppRepo "src\index.js") "export const ok = true;`n"
    $prepClean = Invoke-PsScript -ScriptFile $pushMgrPath -ScriptArgs @("-Action", "Prep", "-SkipTranscriptScan") -WorkingDir $ppRepo -EnvOverrides $baseEnv
    Assert-Test "Temiz repoda /pushprep ekstra GITIGNORE ONERISI basmamali" `
        ($prepClean.ExitCode -eq 0 -and ($prepClean.Combined -notmatch 'GITIGNORE ONERISI')) `
        "Exit=$($prepClean.ExitCode)"

    # 7b: Diskte unutulmus node_modules/ ve app.log -> [!] GITIGNORE ONERISI basmali ve .gitignore'a dokunmamali
    Write-Utf8NoBomFile (Join-Path $ppRepo "node_modules\dep\a.js") "1"
    Write-Utf8NoBomFile (Join-Path $ppRepo "app.log") "debug line"
    $giPathPP = Join-Path $ppRepo ".gitignore"
    $giBeforePP = Test-Path -LiteralPath $giPathPP

    $prepDirty = Invoke-PsScript -ScriptFile $pushMgrPath -ScriptArgs @("-Action", "Prep", "-SkipTranscriptScan") -WorkingDir $ppRepo -EnvOverrides $baseEnv
    $giAfterPP = Test-Path -LiteralPath $giPathPP
    Assert-Test "Uyarili repoda /pushprep [!] GITIGNORE ONERISI gostermeli ama .gitignore'a yazmamali" `
        ($prepDirty.ExitCode -eq 0 -and ($prepDirty.Combined -match '\[!\] GITIGNORE ONERISI') -and ($prepDirty.Combined -match 'node_modules/') -and ($prepDirty.Combined -match '\*\.log') -and (-not $giBeforePP) -and (-not $giAfterPP)) `
        "Exit=$($prepDirty.ExitCode) GiAfter=$giAfterPP"

    # 7b-2: -Action Reset insan ciktisi da uyari kutusunu gostermeli
    $resetDirty = Invoke-PsScript -ScriptFile $pushMgrPath -ScriptArgs @("-Action", "Reset", "-SkipTranscriptScan") -WorkingDir $ppRepo -EnvOverrides $baseEnv
    Assert-Test "Uyarili repoda /pushprep --reset (-Action Reset) de [!] GITIGNORE ONERISI gostermeli" `
        ($resetDirty.ExitCode -eq 0 -and ($resetDirty.Combined -match '\[!\] GITIGNORE ONERISI') -and -not (Test-Path -LiteralPath $giPathPP)) `
        "Exit=$($resetDirty.ExitCode)"

    # 7c: -SkipGitignoreCheck uyariyi bastirmali
    $prepSkip = Invoke-PsScript -ScriptFile $pushMgrPath -ScriptArgs @("-Action", "Prep", "-SkipTranscriptScan", "-SkipGitignoreCheck") -WorkingDir $ppRepo -EnvOverrides $baseEnv
    Assert-Test "-SkipGitignoreCheck parametresi gitignore uyari kutusunu gizlemeli" `
        ($prepSkip.ExitCode -eq 0 -and ($prepSkip.Combined -notmatch 'GITIGNORE ONERISI')) `
        "Exit=$($prepSkip.ExitCode)"

    # 7d: -Action Prep -Json gecerli ve semaya sadik JSON donmeli
    $prepJsonRes = Invoke-PsScript -ScriptFile $pushMgrPath -ScriptArgs @("-Action", "Prep", "-SkipTranscriptScan", "-Json") -WorkingDir $ppRepo -EnvOverrides $baseEnv
    $prepJsonObj = $null
    try { $prepJsonObj = ($prepJsonRes.StdOut.Trim().Trim([char]65279) | ConvertFrom-Json) } catch {}
    Assert-Test "/pushprep -Json ciktisi banner/uyari kirliligi olmadan gecerli JSON kalmali" `
        ($prepJsonRes.ExitCode -eq 0 -and $null -ne $prepJsonObj -and $null -ne $prepJsonObj.items -and ($prepJsonObj.branch -eq "main")) `
        "Exit=$($prepJsonRes.ExitCode) Items=$($prepJsonObj.items.Count)"

    # 7e: /pushremove -Ignore delegasyonu Add-GitignoreEntries uzerinden .gitignore'a yazmali
    $remIgnore = Invoke-PsScript -ScriptFile $pushMgrPath -ScriptArgs @("-Action", "Remove", "-Targets", "app.log", "-Ignore", "-SkipTranscriptScan") -WorkingDir $ppRepo -EnvOverrides $baseEnv
    $giContentPP = if (Test-Path -LiteralPath $giPathPP) { [System.IO.File]::ReadAllText($giPathPP, [System.Text.Encoding]::UTF8) } else { "" }
    Assert-Test "/pushremove -Ignore delegasyonu Add-GitignoreEntries ile .gitignore'a eklemeli" `
        ($remIgnore.ExitCode -eq 0 -and ($giContentPP -match 'app\.log')) `
        "Exit=$($remIgnore.ExitCode)"

    # ------------------------------------------------------------------
    # GRUP 8: Kaos & Sinir Testleri + sentinel_guard.ps1 Izolasyon
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 8: Kaos, Sinir Degerleri & sentinel_guard.ps1 Izolasyon]" -ForegroundColor Yellow

    $chaosDir = New-IsolatedTempDir -prefix "vig_gi_chaos"
    Write-Utf8NoBomFile (Join-Path $chaosDir "package.json") '{"name":"chaos"}'
    $chaosGi = Join-Path $chaosDir ".gitignore"

    # 8a: -Action Apply hedefsiz basarisiz olmali
    $noTgt = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $chaosDir, "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    Assert-Test "Kaos: -Action Apply -Targets ve -All olmadan hata ile cikmali" `
        ($noTgt.ExitCode -eq 1 -and $noTgt.Data.error -eq $true -and -not (Test-Path -LiteralPath $chaosGi))

    # 8b: -DryRun diske hicbir sey yazmamali
    $dryRes = Invoke-AdvisorJson -AdvisorArgs @("-Action", "Apply", "-RepoPath", $chaosDir, "-Targets", "1", "-DryRun", "-ProfilesPath", $isoProfilesPath) -EnvOverrides $baseEnv
    Assert-Test "Kaos: -DryRun AddedCount > 0 bildirse bile .gitignore olusturmamali" `
        ($dryRes.ExitCode -eq 0 -and $dryRes.Data.DryRun -eq $true -and $dryRes.Data.AddedCount -ge 1 -and -not (Test-Path -LiteralPath $chaosGi))

    # 8c: Gecersiz indeks, ters aralik, bos token, path traversal, Windows/UNC yol reddedilmeli
    $badTargetCases = @(
        @{ Label = "gecersiz indeks 999";         Args = @("-Targets", "999") },
        @{ Label = "ters aralik 3-1";             Args = @("-Targets", "3-1") },
        @{ Label = "bos token ''";                Args = @("-Targets", "") },
        @{ Label = "bos virgul ogesi '1,,2'";     Args = @("-Targets", "1,,2") },
        @{ Label = "path traversal '../evil'";    Args = @("-Targets", "../evil") },
        @{ Label = "mutlak Windows yolu 'C:\x'";  Args = @("-Targets", "C:\x") },
        @{ Label = "UNC yolu '\\srv\s'";          Args = @("-Targets", "\\srv\s") }
    )

    foreach ($btc in $badTargetCases) {
        $badRes = Invoke-AdvisorJson -AdvisorArgs (@("-Action", "Apply", "-RepoPath", $chaosDir, "-ProfilesPath", $isoProfilesPath) + $btc.Args) -EnvOverrides $baseEnv
        Assert-Test "Kaos Sinir: $($btc.Label) reddedilmeli ve .gitignore dokunulmamali" `
            ($badRes.ExitCode -eq 1 -and $badRes.Data.error -eq $true -and -not (Test-Path -LiteralPath $chaosGi)) `
            "Msg=$($badRes.Data.message)"
    }

    # 8d: Gercek satir sonu (newline) enjeksiyonu dot-source Invoke-GitignoreApply ile dogrulanir
    $newlineRejected = $false
    $newlineErr = ""
    try {
        . $advisorPath
        $null = Invoke-GitignoreApply -RepoPath $chaosDir -Targets @("a`nb") -ProfilesPath $isoProfilesPath
    } catch {
        $newlineRejected = $true
        $newlineErr = $_.Exception.Message
    }
    Assert-Test "Kaos Sinir: Newline enjeksiyonu ('a\nb') reddedilmeli ve .gitignore dokunulmamali" `
        ($newlineRejected -and -not (Test-Path -LiteralPath $chaosGi)) `
        "Err=$newlineErr"

    # 8e: sentinel_guard.ps1 gitignore_advisor.ps1 izni & sifir telemetri kontrolu
    $guardArtDir = New-IsolatedTempDir -prefix "vig_gi_guard"
    New-Item -ItemType File -Path (Join-Path $guardArtDir ".vigiles_active") -Force | Out-Null

    $sgScan = Invoke-SentinelGuardSim -ArtifactDir $guardArtDir -ToolCallPayload @{
        name = "run_command"
        args = @{ CommandLine = "powershell -NoProfile -ExecutionPolicy Bypass -File .\core\scripts\gitignore_advisor.ps1 -Action Scan -Json" }
    }
    Assert-Test "sentinel_guard.ps1: gitignore_advisor.ps1 -Action Scan allow vermeli ve telemetri uretmemeli" `
        (($sgScan.StdOut -match '"decision"\s*:\s*"allow"') -and (-not $sgScan.LiveStateExists)) `
        "StdOut=$($sgScan.StdOut) LiveState=$($sgScan.LiveStateExists)"

    $sgApply = Invoke-SentinelGuardSim -ArtifactDir $guardArtDir -ToolCallPayload @{
        name = "run_command"
        args = @{ CommandLine = "powershell -NoProfile -ExecutionPolicy Bypass -File .\core\scripts\gitignore_advisor.ps1 -Action Apply -Targets 1,2" }
    }
    Assert-Test "sentinel_guard.ps1: gitignore_advisor.ps1 -Action Apply allow vermeli ve telemetri uretmemeli" `
        (($sgApply.StdOut -match '"decision"\s*:\s*"allow"') -and (-not $sgApply.LiveStateExists)) `
        "StdOut=$($sgApply.StdOut) LiveState=$($sgApply.LiveStateExists)"

} finally {
    $env:VIGILES_CONFIG_DIR      = $origConfigDir
    $env:VIGILES_CONVERSATION_ID = $origConvId
    $env:VIGILES_SKIP_DB         = $origSkipDb

    foreach ($tf in $script:TempFolders) {
        if ($tf -and (Test-Path -LiteralPath $tf)) {
            Remove-Item -LiteralPath $tf -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Host "`n==========================================================" -ForegroundColor Cyan
$color = if ($global:failedCount -eq 0) { "Green" } else { "Red" }
Write-Host "TEST SONUCLARI: $global:passedCount Gecti | $global:failedCount Basarisiz" -ForegroundColor $color
Write-Host "==========================================================" -ForegroundColor Cyan

if ($global:failedCount -gt 0) {
    exit 1
} else {
    exit 0
}
