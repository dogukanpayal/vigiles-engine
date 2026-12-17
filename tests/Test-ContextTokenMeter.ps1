# ==============================================================================
# Test-ContextTokenMeter.ps1
# Antigravity PostInvocation Baglam Token Sayaci (context-token-meter) TDD Paketi
# ==============================================================================
param()

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

$global:passedCount = 0
$global:failedCount = 0

function Assert-Test([string]$testName, [bool]$condition, [string]$detail = "") {
    if ($condition) {
        Write-Host "  [GECTI] $testName" -ForegroundColor Green
        if ($detail) { Write-Host "     -> $detail" -ForegroundColor DarkGray }
        $global:passedCount++
    } else {
        Write-Host "  [BASARISIZ] $testName" -ForegroundColor Red
        if ($detail) { Write-Host "     -> HATA: $detail" -ForegroundColor Yellow }
        $global:failedCount++
    }
}

function Test-HasUtf8Bom([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    $bytes = [System.IO.File]::ReadAllBytes($path)
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

function Invoke-TokenMeterRaw([string]$scriptPath, [string]$rawStdin, [hashtable]$extraEnv = @{}, [switch]$ViaCmd) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    if ($ViaCmd) {
        $psi.FileName = "cmd.exe"
        $psi.Arguments = "/c python -S `"$scriptPath`""
    } else {
        $psi.FileName = "python.exe"
        $psi.Arguments = "-S `"$scriptPath`""
    }
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    foreach ($k in $extraEnv.Keys) {
        $psi.EnvironmentVariables[$k] = [string]$extraEnv[$k]
    }

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $proc = [System.Diagnostics.Process]::Start($psi)
    if ($null -ne $rawStdin -and $rawStdin.Length -gt 0) {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($rawStdin)
        $proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    }
    $proc.StandardInput.Close()
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    $sw.Stop()

    return @{
        Stdout    = ($stdout -replace '[\r\n]+$', '').Trim()
        Stderr    = $stderr.Trim()
        ExitCode  = $proc.ExitCode
        ElapsedMs = $sw.ElapsedMilliseconds
    }
}

function Invoke-TokenMeter([string]$scriptPath, [hashtable]$payload, [hashtable]$extraEnv = @{}, [switch]$ViaCmd) {
    $json = $payload | ConvertTo-Json -Depth 8 -Compress
    return Invoke-TokenMeterRaw -scriptPath $scriptPath -rawStdin $json -extraEnv $extraEnv -ViaCmd:$ViaCmd
}

function Write-JsonLines([string]$path, [object[]]$items) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $sb = New-Object System.Text.StringBuilder
    foreach ($item in $items) {
        if ($item -is [string]) {
            [void]$sb.AppendLine($item)
        } else {
            [void]$sb.AppendLine(($item | ConvertTo-Json -Depth 8 -Compress))
        }
    }
    [System.IO.File]::WriteAllText($path, $sb.ToString(), $utf8NoBom)
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES TDD: CONTEXT TOKEN METER (PostInvocation)" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$wsRoot = Split-Path -Parent $PSScriptRoot
$isWorktree = ($wsRoot -match '[\\/]\.worktrees[\\/]pro-') -or (Test-Path -LiteralPath (Join-Path $wsRoot ".git") -PathType Leaf)
$coreScript = Join-Path $wsRoot "core\scripts\context_token_meter.py"
$coreHooks = Join-Path $wsRoot "core\hooks.json"
$masterRunner = Join-Path $wsRoot "Run-MasterVerification.ps1"
$globalConfig = Join-Path $HOME ".gemini\config"
$globalScript = Join-Path $globalConfig "scripts\context_token_meter.py"
$globalHooks = Join-Path $globalConfig "hooks.json"

$tempBase = Join-Path ([System.IO.Path]::GetTempPath()) "vigiles_token_meter_test_$(Get-Random)"
New-Item -ItemType Directory -Path $tempBase -Force | Out-Null

try {
    # T1: Mutlu Yol (cmd /c uzerinden de dogrula) + Tavsiye/Uyari Yok + 0-Token systemMessage
    $t1Path = Join-Path $tempBase "t1_transcript.jsonl"
    Write-JsonLines $t1Path @(
        @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; status = "DONE"; content = "Merhaba" },
        @{ step_index = 1; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 2142; cache_read_tokens = 454865; output_tokens = 320; content = "Yanit" }
    )
    $r1 = Invoke-TokenMeter -scriptPath $coreScript -ViaCmd -payload @{
        hookEventName   = "PostInvocation"
        invocationNum   = 0
        initialNumSteps = 1
        transcriptPath  = $t1Path
    }
    $r1Obj = $r1.Stdout | ConvertFrom-Json
    $r1Label = [string]$r1Obj.injectSteps[0].systemMessage.metadata.user_markdown
    $r1SysMsg = [string]$r1Obj.injectSteps[0].systemMessage.systemMessage
    $noAdvice = ($r1Label -notmatch 'compact|uyar|oner|sinir|dikkat|clear')

    # T1b: Bozuk/olmayan transcriptPath geldiginde artifactDirectoryPath yedeğine dusmeli
    $t1bArt = Join-Path $tempBase "t1b_art"
    $t1bLogs = Join-Path $t1bArt ".system_generated\logs"
    New-Item -ItemType Directory -Path $t1bLogs -Force | Out-Null
    Copy-Item $t1Path (Join-Path $t1bLogs "transcript.jsonl") -Force
    $r1b = Invoke-TokenMeter -scriptPath $coreScript -payload @{
        hookEventName         = "PostInvocation"
        initialNumSteps       = 1
        transcriptPath        = (Join-Path $tempBase "yanlis_yol.jsonl")
        artifactDirectoryPath = $t1bArt
    }
    $r1bLabel = [string]($r1b.Stdout | ConvertFrom-Json).injectSteps[0].systemMessage.metadata.user_markdown

    Assert-Test "T1. Nihai yanitta cmd /c uzerinden Token: 457K ve artifactDirectoryPath yedeği calismali" `
        ($r1.ExitCode -eq 0 -and $r1Label -eq "Token: 457K" -and $r1SysMsg -eq "" -and $r1Obj.terminationBehavior -eq "" -and $noAdvice -and $r1bLabel -eq "Token: 457K") `
        "Exit=$($r1.ExitCode) | Label='$r1Label' | Fallback='$r1bLabel' | SysLen=$($r1SysMsg.Length)"

    # T2: Kucuk degerler ve yuvarlama (850, 16K, 148K, 148K half-up)
    $t2Cases = @(
        @{ In = 850; Cache = 0; Expected = "Token: 850" },
        @{ In = 16034; Cache = 0; Expected = "Token: 16K" },
        @{ In = 147600; Cache = 0; Expected = "Token: 148K" },
        @{ In = 147500; Cache = 0; Expected = "Token: 148K" }
    )
    $t2Ok = $true
    $t2Diag = @()
    $idx2 = 0
    foreach ($tc in $t2Cases) {
        $idx2++
        $p2 = Join-Path $tempBase "t2_$idx2.jsonl"
        Write-JsonLines $p2 @(
            @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "test" },
            @{ step_index = 1; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = $tc.In; cache_read_tokens = $tc.Cache; content = "ok" }
        )
        $res2 = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $p2; initialNumSteps = 1 }
        $obj2 = $res2.Stdout | ConvertFrom-Json
        $lbl2 = [string]$obj2.injectSteps[0].systemMessage.metadata.user_markdown
        $t2Diag += "$($tc.In)->$lbl2"
        if ($lbl2 -ne $tc.Expected) { $t2Ok = $false }
    }
    Assert-Test "T2. Kucuk deger (<1000) ve K yuvarlama kurallari dogru calismali" $t2Ok ($t2Diag -join ", ")

    # T3: /compact sonrasi dusus
    $t3Path = Join-Path $tempBase "t3_compact.jsonl"
    Write-JsonLines $t3Path @(
        @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Basla" },
        @{ step_index = 5; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 279000; cache_read_tokens = 0; content = "Eski" },
        @{ step_index = 6; source = "SYSTEM"; type = "CHECKPOINT"; content = "# Resuming from a compaction" },
        @{ step_index = 8; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 24971; cache_read_tokens = 0; content = "Yeni" }
    )
    $r3 = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t3Path; initialNumSteps = 8 }
    $r3Label = [string]($r3.Stdout | ConvertFrom-Json).injectSteps[0].systemMessage.metadata.user_markdown
    Assert-Test "T3. /compact sonrasi eski 279K yerine yeni 25K degerini gostermeli" `
        ($r3Label -eq "Token: 25K") "Label='$r3Label'"

    # T4: Ara arac turu sessizligi vs bos tool_calls dizisi
    $t4aPath = Join-Path $tempBase "t4_tools.jsonl"
    Write-JsonLines $t4aPath @(
        @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Oku" },
        @{ step_index = 1; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 90000; cache_read_tokens = 10000; tool_calls = @(@{ name = "read_file" }) }
    )
    $r4a = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t4aPath; initialNumSteps = 1 }

    $t4bPath = Join-Path $tempBase "t4_empty_tools.jsonl"
    Write-JsonLines $t4bPath @(
        @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Oku" },
        @{ step_index = 1; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 90000; cache_read_tokens = 10000; tool_calls = @(); content = "Bitti" }
    )
    $r4b = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t4bPath; initialNumSteps = 1 }
    $r4bLabel = [string]($r4b.Stdout | ConvertFrom-Json).injectSteps[0].systemMessage.metadata.user_markdown
    Assert-Test "T4. Arac cagrili ara adimda {}, bos tool_calls dizisinde Token: 100K donmeli" `
        ($r4a.Stdout -eq "{}" -and $r4bLabel -eq "Token: 100K") "WithTools=$($r4a.Stdout) | EmptyTools=$r4bLabel"

    # T5: Alt ajan izolasyonu + SessionStart sonrasi USER_INPUT istisnasi
    $t5aPath = Join-Path $tempBase "t5_subagent.jsonl"
    Write-JsonLines $t5aPath @(
        @{ step_index = 0; source = "SYSTEM"; type = "SYSTEM_MESSAGE"; content = "The following is a <SYSTEM_MESSAGE> not actually sent by the user." },
        @{ step_index = 1; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 50000; cache_read_tokens = 0; content = "Alt ajan raporu" }
    )
    $r5a = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t5aPath; initialNumSteps = 1 }

    $t5bPath = Join-Path $tempBase "t5_sessionstart.jsonl"
    Write-JsonLines $t5bPath @(
        @{ step_index = 0; source = "SYSTEM"; type = "SYSTEM_MESSAGE"; content = "Welcome! Custom environment active." },
        @{ step_index = 1; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Selam" },
        @{ step_index = 2; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 12000; cache_read_tokens = 3000; content = "Merhaba" }
    )
    $r5b = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t5bPath; initialNumSteps = 2 }
    $r5bLabel = [string]($r5b.Stdout | ConvertFrom-Json).injectSteps[0].systemMessage.metadata.user_markdown
    Assert-Test "T5. Alt ajan oturumunda {}, SessionStart + USER_INPUT sohbette Token: 15K donmeli" `
        ($r5a.Stdout -eq "{}" -and $r5bLabel -eq "Token: 15K") "Subagent=$($r5a.Stdout) | SessionStart=$r5bLabel"

    # T6: Bayat adim korumasi & step_index=0/initialNumSteps=0 siniri
    $t6Path = Join-Path $tempBase "t6_stale.jsonl"
    Write-JsonLines $t6Path @(
        @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Selam" },
        @{ step_index = 42; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 180000; cache_read_tokens = 0; content = "Eski tur" }
    )
    $r6a = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t6Path; initialNumSteps = 50 }

    $t6bPath = Join-Path $tempBase "t6_zero.jsonl"
    Write-JsonLines $t6bPath @(
        @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Ilk" },
        @{ step_index = 0; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 4000; cache_read_tokens = 1000; content = "Sifir" }
    )
    $r6b = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t6bPath; initialNumSteps = 0 }
    $r6bLabel = [string]($r6b.Stdout | ConvertFrom-Json).injectSteps[0].systemMessage.metadata.user_markdown
    Assert-Test "T6. Bayat step (42 < 50) {} donmeli, step_index=0/initialNumSteps=0 calismali" `
        ($r6a.Stdout -eq "{}" -and $r6bLabel -eq "Token: 5K") "Stale=$($r6a.Stdout) | Zero=$r6bLabel"

    # T7: Buyuk dosya (>2 MB) ve uzun son satir (>80 KB) performans testi
    $t7Path = Join-Path $tempBase "t7_large.jsonl"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $swFile = [System.IO.StreamWriter]::new($t7Path, $false, $utf8NoBom)
    try {
        $swFile.WriteLine((@{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Buyuk sohbet" } | ConvertTo-Json -Compress))
        $filler = "X" * 2000
        for ($i = 1; $i -le 1100; $i++) {
            $swFile.WriteLine((@{ step_index = $i; source = "MODEL"; type = "GENERIC"; status = "DONE"; content = $filler } | ConvertTo-Json -Compress))
        }
        $hugeReply = "Y" * 85000
        $swFile.WriteLine((@{ step_index = 1101; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "DONE"; input_tokens = 100000; cache_read_tokens = 122000; content = $hugeReply } | ConvertTo-Json -Compress))
    } finally {
        $swFile.Dispose()
    }
    $t7SizeMb = [Math]::Round(((Get-Item $t7Path).Length / 1MB), 2)
    $r7 = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t7Path; initialNumSteps = 1101 }
    $r7Label = [string]($r7.Stdout | ConvertFrom-Json).injectSteps[0].systemMessage.metadata.user_markdown
    Assert-Test "T7. >2 MB dosya ve >85 KB son satirda 500 ms altinda Token: 222K donmeli" `
        ($r7Label -eq "Token: 222K" -and $r7.ElapsedMs -lt 500) `
        "Boyut=${t7SizeMb}MB | Sure=$($r7.ElapsedMs)ms | Label='$r7Label'"

    # T8: Fail-Open dayaniklilik ve Kill-Switch (VIGILES_TOKEN_METER=0)
    $r8a = Invoke-TokenMeterRaw -scriptPath $coreScript -rawStdin ""
    $r8b = Invoke-TokenMeterRaw -scriptPath $coreScript -rawStdin "{bozuk-json"
    $r8c = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = (Join-Path $tempBase "olmayan.jsonl") }
    $r8d = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t1Path; initialNumSteps = 1 } -extraEnv @{ VIGILES_TOKEN_METER = "0" }
    $r8e = Invoke-TokenMeter -scriptPath $coreScript -payload @{ hookEventName = "PreInvocation"; transcriptPath = $t1Path; initialNumSteps = 1 }

    $t8ErrPath = Join-Path $tempBase "t8_err.jsonl"
    Write-JsonLines $t8ErrPath @(
        @{ step_index = 0; source = "USER_EXPLICIT"; type = "USER_INPUT"; content = "Hata" },
        @{ step_index = 1; source = "MODEL"; type = "PLANNER_RESPONSE"; status = "ERROR"; input_tokens = 15000; cache_read_tokens = 0 }
    )
    $r8f = Invoke-TokenMeter -scriptPath $coreScript -payload @{ transcriptPath = $t8ErrPath; initialNumSteps = 1 }

    $t8Ok = ($r8a.ExitCode -eq 0 -and $r8a.Stdout -eq "{}") -and
            ($r8b.ExitCode -eq 0 -and $r8b.Stdout -eq "{}") -and
            ($r8c.ExitCode -eq 0 -and $r8c.Stdout -eq "{}") -and
            ($r8d.ExitCode -eq 0 -and $r8d.Stdout -eq "{}") -and
            ($r8e.ExitCode -eq 0 -and $r8e.Stdout -eq "{}") -and
            ($r8f.ExitCode -eq 0 -and $r8f.Stdout -eq "{}")
    Assert-Test "T8. Bos/bozuk/eksik/hata/PreInvocation ve kill-switch durumlarinda fail-open {} donmeli" `
        $t8Ok "Empty=$($r8a.Stdout) | Bad=$($r8b.Stdout) | Missing=$($r8c.Stdout) | Kill=$($r8d.Stdout) | Pre=$($r8e.Stdout) | Err=$($r8f.Stdout)"

    # T9: Kurulum, BOM & Senkron dogrulamasi (kisisel kancalar korunarak)
    $coreHooksObj = [System.IO.File]::ReadAllText($coreHooks, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    $coreHookEntry = $coreHooksObj.PSObject.Properties["context-token-meter"].Value

    $targetScript = $globalScript
    $targetHooks = $globalHooks
    $t9Label = "T9. Core <-> Global senkronizasyon, tasinabilir %USERPROFILE%, kisisel kanca ve UTF-8 BOM dogrulanmali"

    if ($isWorktree) {
        $t9Label = "T9. Worktree install.ps1 izole temp config senkronizasyonu, tasinabilir %USERPROFILE%, kisisel kanca ve UTF-8 BOM dogrulanmali"
        $tempSyncCfg = Join-Path $tempBase "sync_cfg"
        New-Item -ItemType Directory -Path $tempSyncCfg -Force | Out-Null
        $utf8NoBomSeed = New-Object System.Text.UTF8Encoding($false)
        $seedHooks = @{
            "statuslantern" = @{
                PostInvocation = @(
                    @{ type = "command"; command = "echo statuslantern-ok"; timeout = 5 }
                )
            }
        } | ConvertTo-Json -Depth 6
        [System.IO.File]::WriteAllText((Join-Path $tempSyncCfg "hooks.json"), $seedHooks, $utf8NoBomSeed)

        $prevTokenCfg = $env:VIGILES_CONFIG_DIR
        try {
            $env:VIGILES_CONFIG_DIR = $tempSyncCfg
            & { param($installerPath) & $installerPath } (Join-Path $wsRoot "install.ps1") 6>$null | Out-Null
        } finally {
            $env:VIGILES_CONFIG_DIR = $prevTokenCfg
        }
        $targetScript = Join-Path $tempSyncCfg "scripts\context_token_meter.py"
        $targetHooks = Join-Path $tempSyncCfg "hooks.json"
    }

    $targetHooksObj = if (Test-Path $targetHooks) { [System.IO.File]::ReadAllText($targetHooks, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } else { $null }
    $targetHookEntry = if ($targetHooksObj) { $targetHooksObj.PSObject.Properties["context-token-meter"].Value } else { $null }

    $hashMatch = (Test-Path $targetScript) -and
                 ((Get-FileHash $coreScript -Algorithm SHA256).Hash -eq (Get-FileHash $targetScript -Algorithm SHA256).Hash)
    $hooksPortable = ($null -ne $coreHookEntry) -and
                     ($coreHookEntry.enabled -eq $true) -and
                     ([string]$coreHookEntry.PostInvocation[0].command -match '%USERPROFILE%') -and
                     ([string]$coreHookEntry.PostInvocation[0].command -match 'context_token_meter\.py')
    $targetSynced = ($null -ne $targetHookEntry) -and
                    ($targetHookEntry.enabled -eq $true) -and
                    ([string]$targetHookEntry.PostInvocation[0].command -match 'context_token_meter\.py') -and
                    ($null -ne $targetHooksObj.PSObject.Properties["statuslantern"])
    $bomOk = (Test-HasUtf8Bom $PSCommandPath) -and (Test-HasUtf8Bom $masterRunner)

    Assert-Test $t9Label `
        ($hashMatch -and $hooksPortable -and $targetSynced -and $bomOk) `
        "Hash=$hashMatch | Portable=$hooksPortable | TargetSynced=$targetSynced | BOM=$bomOk"

} catch {
    Assert-Test "Beklenmeyen Test Hatasi Olmamali" $false "$($_.Exception.Message)"
} finally {
    Remove-Item -Path $tempBase -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray
$summaryColor = if ($global:failedCount -eq 0) { "Green" } else { "Red" }
Write-Host "SONUC: $global:passedCount Gecti | $global:failedCount Basarisiz" -ForegroundColor $summaryColor
Write-Host "==========================================================" -ForegroundColor Cyan

exit $global:failedCount
