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

# --- 1. GUVENLIK VE SIZINTI KONTROLLERI (Zero-Leak) ---
$writeLikeTools = @("write_file", "edit_file", "write_to_file", "replace_file_content", "multi_replace_file_content", "delete_file")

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
        $cmd -match 'git\s+commit\s+.*\.env(?!\.(example|template|sample))(\.[a-zA-Z0-9_-]+)?(\s|$|["''])') {
        $response = @{
            decision = "deny"
            reason = "[ZERO-LEAK GÜVENLİK MUHAFIZI]: .env dosyasını git deposuna ekleyemezsiniz!"
        }
        Write-Output ($response | ConvertTo-Json -Compress)
        exit 0
    }

    if ($cmd -match '(?i)\bgit\s+(add|commit)\b.*(\.vigiles-raporlar|\.vigiles-rapor\.html|visual_changes\.json)') {
        $response = @{
            decision = "deny"
            reason   = "[RAPOR PUSH ENGELI]: Vigiles gorsel raporlari (.vigiles-raporlar/ ve *.vigiles-rapor.html) asla Git deposuna eklenemez!"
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
}

Write-Output '{"decision":"allow"}'
exit 0
