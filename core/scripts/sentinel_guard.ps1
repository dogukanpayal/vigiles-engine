param()

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

$rawInput = [Console]::In.ReadToEnd()

if ([string]::IsNullOrWhiteSpace($rawInput)) {
    Write-Output '{"decision":"allow"}'
    exit 0
}

$rawInput = $rawInput.Trim().Trim([char]65279)

try {
    $payload = $rawInput | ConvertFrom-Json
} catch {
    Write-Output '{"decision":"allow"}'
    exit 0
}

$toolCall = $payload.toolCall
if (-not $toolCall) {
    Write-Output '{"decision":"allow"}'
    exit 0
}

$toolName = $toolCall.name
$args = $toolCall.args

# Dizin belirleme (Oncelik: payload.artifactDirectoryPath -> payload.conversationId)
$artifactDir = $payload.artifactDirectoryPath
$cid = $payload.conversationId

if ([string]::IsNullOrWhiteSpace($artifactDir) -and -not [string]::IsNullOrWhiteSpace($cid)) {
    $artifactDir = Join-Path $HOME ".gemini\antigravity\brain\$cid"
}

# Vigiles Izolasyon Kontrolu:
# Bu oturumda /pro veya /lite komutu calistirilmamissa (artifact dizininde .vigiles_active yoksa)
# kanca hicbir guvenlik kisitlamasi uygulamadan aninda 'allow' vererek cikar.
$isVigilesActive = $false
if (-not [string]::IsNullOrWhiteSpace($artifactDir) -and (Test-Path $artifactDir)) {
    $markerFile = Join-Path $artifactDir ".vigiles_active"
    if (Test-Path $markerFile) {
        $isVigilesActive = $true
    }
}

if (-not $isVigilesActive) {
    Write-Output '{"decision":"allow"}'
    exit 0
}

# --- 0. COKLU OTURUM NABIZ & WORKTREE YOL KALKANI (ADR-025) ---
function Normalize-GuardPath([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return "" }
    try {
        return [System.IO.Path]::GetFullPath($p.Trim().Replace('/', '\')).TrimEnd('\')
    } catch {
        return $p.Trim().Replace('/', '\').TrimEnd('\')
    }
}

function Test-PathUnderDir([string]$candidatePath, [string]$dirPath) {
    if ([string]::IsNullOrWhiteSpace($candidatePath) -or [string]::IsNullOrWhiteSpace($dirPath)) { return $false }
    $c = Normalize-GuardPath $candidatePath
    $d = Normalize-GuardPath $dirPath
    return ($c.Equals($d, [System.StringComparison]::OrdinalIgnoreCase) -or
            $c.StartsWith("$d\", [System.StringComparison]::OrdinalIgnoreCase))
}

$worktreeSessionInfo = $null
if (-not [string]::IsNullOrWhiteSpace($artifactDir) -and (Test-Path $artifactDir)) {
    # 0.1 Nabiz damgasini (lastHeartbeatAt) yenile
    $sessPointerPath = Join-Path $artifactDir ".vigiles_session"
    if (Test-Path $sessPointerPath) {
        try {
            $ptr = [System.IO.File]::ReadAllText($sessPointerPath, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279) | ConvertFrom-Json
            if ($ptr -and $ptr.sessionFile -and (Test-Path $ptr.sessionFile)) {
                $sRaw = [System.IO.File]::ReadAllText($ptr.sessionFile, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279)
                $sObj = $sRaw | ConvertFrom-Json
                if ($sObj) {
                    $sObj | Add-Member -NotePropertyName "lastHeartbeatAt" -NotePropertyValue ([datetimeoffset]::Now.ToString("o")) -Force
                    if ($sObj.status -in @("COMPLETED", "READY_TO_MERGE", "STALE")) {
                        $sObj | Add-Member -NotePropertyName "status" -NotePropertyValue "ACTIVE" -Force
                    }
                    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                    [System.IO.File]::WriteAllText($ptr.sessionFile, ($sObj | ConvertTo-Json -Depth 6), $utf8NoBom)
                }
            }
        } catch {}
    }

    # 0.2 Worktree izolasyon bilgisini yukle
    $wtMarkerPath = Join-Path $artifactDir ".vigiles_worktree"
    if (Test-Path $wtMarkerPath) {
        try {
            $worktreeSessionInfo = [System.IO.File]::ReadAllText($wtMarkerPath, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279) | ConvertFrom-Json
        } catch {}
    }
}

# --- 1. GUVENLIK, WORKTREE YOL KALKANI VE SIZINTI KONTROLLERI (Zero-Leak + ADR-025) ---
$writeLikeTools = @("write_file", "edit_file", "write_to_file", "replace_file_content", "multi_replace_file_content", "delete_file")

if ($worktreeSessionInfo -and $worktreeSessionInfo.mode -eq "WORKTREE" -and
    -not [string]::IsNullOrWhiteSpace($worktreeSessionInfo.repoRoot) -and
    -not [string]::IsNullOrWhiteSpace($worktreeSessionInfo.worktreePath)) {
    if ($toolName -in $writeLikeTools) {
        $targetArgPath = ""
        if ($args.Path) { $targetArgPath = [string]$args.Path }
        elseif ($args.TargetFile) { $targetArgPath = [string]$args.TargetFile }
        elseif ($args.path) { $targetArgPath = [string]$args.path }

        if (-not [string]::IsNullOrWhiteSpace($targetArgPath)) {
            $normTarget = Normalize-GuardPath $targetArgPath
            $normRepo   = Normalize-GuardPath $worktreeSessionInfo.repoRoot
            $normWt     = Normalize-GuardPath $worktreeSessionInfo.worktreePath

            $inMainRepo = Test-PathUnderDir -candidatePath $normTarget -dirPath $normRepo
            $inWorktree = Test-PathUnderDir -candidatePath $normTarget -dirPath $normWt
            $inArtifact = (-not [string]::IsNullOrWhiteSpace($artifactDir)) -and (Test-PathUnderDir -candidatePath $normTarget -dirPath $artifactDir)

            if ($inMainRepo -and -not $inWorktree -and -not $inArtifact) {
                $relPart = $normTarget.Substring($normRepo.Length).TrimStart('\')
                $redirectPath = if ([string]::IsNullOrWhiteSpace($relPart)) { $normWt } else { Join-Path $normWt $relPart }
                $shortWtId = if ($worktreeSessionInfo.shortId) { $worktreeSessionInfo.shortId } else { "izole" }

                $wtResp = @{
                    decision = "deny"
                    reason   = "[VIGILES WORKTREE YOL KALKANI]: Bu oturum paralel izole santiyede (.worktrees/pro-$shortWtId) calisiyor! Ana klasordeki '$targetArgPath' dosyasina yazamazsiniz; bunun yerine su izole worktree yolunu kullanin: '$redirectPath'"
                }
                Write-Output ($wtResp | ConvertTo-Json -Compress)
                exit 0
            }
        }
    }
}

if ($toolName -in $writeLikeTools) {
    $textToCheck = ""
    if ($args.Content) { $textToCheck += $args.Content }
    if ($args.CodeContent) { $textToCheck += " " + $args.CodeContent }
    if ($args.Replacement) { $textToCheck += " " + $args.Replacement }
    if ($args.ReplacementContent) { $textToCheck += " " + $args.ReplacementContent }

    $secretPatterns = @(
        'AKIA[0-9A-Z]{16}',
        '(?<![a-zA-Z0-9_-])sk-(?:proj-|svcacct-|admin-)[a-zA-Z0-9_-]{20,}|(?<![a-zA-Z0-9_-])sk-[a-zA-Z0-9]{20,}',
        '(sk|rk)_(live|test)_[0-9a-zA-Z]{24,}',
        'ghp_[0-9a-zA-Z]{36}',
        '-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----'
    )

    foreach ($pattern in $secretPatterns) {
        if ($textToCheck -match $pattern) {
            $response = @{
                decision = "deny"
                reason = "[ZERO-LEAK GÜVENLİK MUHAFIZI]: Kod içinde açık API anahtarı tespit edildi! Lütfen process.env kullanın."
            }
            Write-Output ($response | ConvertTo-Json -Compress)
            exit 0
        }
    }
}

function Resolve-EffectiveCommandLine([string]$rawCmd) {
    if ([string]::IsNullOrWhiteSpace($rawCmd)) { return "" }
    if ($rawCmd -match 'invoke_with_timeout\.ps1' -and $rawCmd -match '-PayloadFile\s+(?:"([^"]+)"|''([^'']+)''|([^\s]+))') {
        $pFile = if ($matches[1]) { $matches[1] } elseif ($matches[2]) { $matches[2] } else { $matches[3] }
        if ($pFile -and (Test-Path -LiteralPath $pFile)) {
            try {
                $pJson = [System.IO.File]::ReadAllText($pFile, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279) | ConvertFrom-Json
                if ($pJson -and $pJson.command) {
                    return [string]$pJson.command
                }
            } catch {}
        }
    }
    return $rawCmd
}

if ($toolName -eq "run_command") {
    $rawCmd = if ($args.CommandLine) { [string]$args.CommandLine } else { "" }
    $cmd = Resolve-EffectiveCommandLine $rawCmd

    if ($cmd -match 'git\s+add\s+.*\.env(?!\.(example|template|sample))(\.[a-zA-Z0-9_-]+)?(\s|$|["''])' -or
        $cmd -match 'git\s+commit\s+.*\.env(?!\.(example|template|sample))(\.[a-zA-Z0-9_-]+)?(\s|$|["''])' -or
        $cmd -match 'git_push_manager.*-Action\s+Add.*\.env(?!\.(example|template|sample))(\.[a-zA-Z0-9_-]+)?(\s|$|["''])') {
        $response = @{
            decision = "deny"
            reason = "[ZERO-LEAK GÜVENLİK MUHAFIZI]: .env dosyasını git deposuna veya push paketine ekleyemezsiniz!"
        }
        Write-Output ($response | ConvertTo-Json -Compress)
        exit 0
    }

    if ($cmd -match '(?i)\bgit\s+(add|commit)\b.*(\.vigiles-raporlar|\.vigiles-rapor\.html|visual_changes\.json)' -or
        $cmd -match '(?i)git_push_manager.*-Action\s+Add.*(\.vigiles-raporlar|\.vigiles-rapor\.html|visual_changes\.json)') {
        $response = @{
            decision = "deny"
            reason   = "[RAPOR PUSH ENGELI]: Vigiles gorsel raporlari (.vigiles-raporlar/ ve *.vigiles-rapor.html) asla Git deposuna veya GitHub push paketine eklenemez!"
        }
        Write-Output ($response | ConvertTo-Json -Compress)
        exit 0
    }

    if ($cmd -match 'git\s+push\s+.*--force.*(main|master)') {
        $response = @{
            decision = "deny"
            reason = "[GÜVENLİK MUHAFIZI]: Ana branch üzerine force push yapamazsınız!"
        }
        Write-Output ($response | ConvertTo-Json -Compress)
        exit 0
    }

    if ($cmd -match '(npm\s+(i|install|add)|yarn\s+add|pnpm\s+add)\s+.*(moment|lodash)(\s|$)' -and -not ($cmd -match 'lodash-es')) {
        $response = @{
            decision = "deny"
            reason = "[ANTI-BLOAT MUHAFIZI]: 15MB+ şişkin kütüphane (moment/lodash) tespit edildi!"
        }
        Write-Output ($response | ConvertTo-Json -Compress)
        exit 0
    }

    if ($worktreeSessionInfo -and $worktreeSessionInfo.mode -eq "WORKTREE") {
        $isReadInspectCmd = ($cmd -match '^\s*(Get-Content|gc|cat|type|Select-String|rg|grep|git\s+(status|diff|log|show)|Test-|Chaos-)') -or ($cmd -match '\bchat_diff_viewer\.ps1\b')
        $isInstallExec = (-not $isReadInspectCmd) -and ($cmd -match '(?i)(^|[;&|\s"''\\/])install\.ps1(\s|$|["'';&|])')
        if ($isInstallExec) {
            $response = @{
                decision = "deny"
                reason = "[VIGILES WORKTREE KALKANI]: Izole paralel santiyede kuresel install.ps1 calistirilamaz! Once degisiklikleri /merge ile ana klasore aktarin, ardindan install.ps1 calistirin."
            }
            Write-Output ($response | ConvertTo-Json -Compress)
            exit 0
        }
    }
}

Write-Output '{"decision":"allow"}'
exit 0
