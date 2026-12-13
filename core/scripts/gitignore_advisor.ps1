# core/scripts/gitignore_advisor.ps1
# Vigiles Engine - Cevrimdisi .gitignore Danismani & Guvenli Kural Uygulayici (/gitignore)
# Salt-okunur teknoloji/disk/gizli-anahtar/takip taramasi yapar ve secili kurallari guvenle uygular.

param(
    [ValidateSet("Scan", "Apply")]
    [string]$Action = "Scan",
    [string]$RepoPath = "",
    [string[]]$Targets = @(),
    [switch]$All = $false,
    [switch]$Untrack = $false,
    [switch]$DryRun = $false,
    [switch]$Json = $false,
    [int]$LargeFileMB = 10,
    [string]$ProfilesPath = "",
    [string]$ConversationId = ""
)

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:DefaultMaxScanDepth = 12
$script:StackDetectMaxDepth = 2
$script:LevelRank = @{
    "critical"    = 3
    "recommended" = 2
    "optional"    = 1
}

if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONVERSATION_ID)) {
    $ConversationId = $env:VIGILES_CONVERSATION_ID.Trim()
}

# --- TEMEL YARDIMCI FONKSIYONLAR ---

function ConvertTo-GitignoreArray($val) {
    if ($null -eq $val) { return @() }
    if ($val -is [System.Array]) { return $val }
    if ($val -is [System.Collections.IEnumerable] -and -not ($val -is [string])) {
        $list = [System.Collections.Generic.List[object]]::new()
        foreach ($x in $val) { $list.Add($x) }
        return @($list.ToArray())
    }
    return @($val)
}

function Normalize-RepoSlashPath([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return "" }
    $n = $p.Trim().Replace('\', '/')
    while ($n.StartsWith("./")) { $n = $n.Substring(2) }
    return $n.TrimEnd('/')
}

function Set-ObjProp($obj, [string]$name, $value) {
    if ($obj.PSObject.Properties[$name]) {
        $obj.$name = $value
    } else {
        $obj | Add-Member -NotePropertyName $name -NotePropertyValue $value -Force
    }
}

function Get-VigilesRepoHash([string]$text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $script:Utf8NoBom.GetBytes($text.ToLowerInvariant())
        $hash = $sha.ComputeHash($bytes)
        return ([BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant().Substring(0, 12)
    } finally {
        $sha.Dispose()
    }
}

function Format-GitProcessArg([string]$arg) {
    if ($null -eq $arg -or $arg -eq "") { return '""' }
    if ($arg -notmatch '[\s"]') { return $arg }
    $escaped = [regex]::Replace($arg, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

function Read-Utf8JsonFile([string]$path) {
    $raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
    $clean = $raw.Trim().Trim([char]65279)
    if ([string]::IsNullOrWhiteSpace($clean)) { return $null }
    return ($clean | ConvertFrom-Json)
}

function Invoke-GitInDir {
    param(
        [Parameter(Mandatory = $true)][string]$WorkingDir,
        [Parameter(Mandatory = $true)][string[]]$GitArgs,
        [string]$StdinText = $null,
        [switch]$UseQuotepathFalse
    )

    $allArgs = [System.Collections.Generic.List[string]]::new()
    if ($UseQuotepathFalse) {
        $allArgs.Add("-c")
        $allArgs.Add("core.quotepath=false")
    }
    foreach ($a in $GitArgs) {
        $allArgs.Add($a)
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "git"
    $psi.Arguments = (($allArgs | ForEach-Object { Format-GitProcessArg $_ }) -join " ")
    $psi.WorkingDirectory = $WorkingDir
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = ($null -ne $StdinText)
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    $proc = [System.Diagnostics.Process]::Start($psi)
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()

    if ($null -ne $StdinText) {
        $inBytes = $script:Utf8NoBom.GetBytes($StdinText)
        $proc.StandardInput.BaseStream.Write($inBytes, 0, $inBytes.Length)
        $proc.StandardInput.BaseStream.Flush()
        # BaseStream dogrudan kapatilir; StreamWriter.Close() UTF8 BOM enjekte edebilir.
        $proc.StandardInput.BaseStream.Close()
    }

    $proc.WaitForExit()
    $stdout = $outTask.GetAwaiter().GetResult()
    $stderr = $errTask.GetAwaiter().GetResult()

    return @{
        ExitCode = $proc.ExitCode
        StdOut   = $stdout
        StdErr   = $stderr
    }
}

# --- PROFIL YOLU VE DEPO BAGLAMI ---

function Resolve-GitignoreProfilesPath {
    param(
        [string]$explicitPath = "",
        [string]$repoRoot = ""
    )

    if (-not [string]::IsNullOrWhiteSpace($explicitPath)) {
        $candidate = $explicitPath.Trim()
        if (-not [System.IO.Path]::IsPathRooted($candidate)) {
            $candidate = Join-Path (Get-Location).Path $candidate
        }
        $fullExplicit = [System.IO.Path]::GetFullPath($candidate)
        if (-not (Test-Path -LiteralPath $fullExplicit -PathType Leaf)) {
            throw "Belirtilen profil dosyasi bulunamadi: $fullExplicit"
        }
        return $fullExplicit
    }

    $candidates = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($repoRoot)) {
        $candidates.Add((Join-Path $repoRoot "core\templates\gitignore_profiles.json"))
    }
    if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $coreDir = Split-Path -Parent $PSScriptRoot
        $candidates.Add((Join-Path $coreDir "templates\gitignore_profiles.json"))
    }
    if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONFIG_DIR)) {
        $candidates.Add((Join-Path $env:VIGILES_CONFIG_DIR "templates\gitignore_profiles.json"))
    }
    $candidates.Add((Join-Path $HOME ".gemini\config\templates\gitignore_profiles.json"))

    foreach ($cand in $candidates) {
        try {
            $full = [System.IO.Path]::GetFullPath($cand)
            if (Test-Path -LiteralPath $full -PathType Leaf) {
                return $full
            }
        } catch {}
    }

    throw ("gitignore_profiles.json bulunamadi. Denenen yollar: " + ($candidates.ToArray() -join "; "))
}

function Get-GitignoreAdvisorContext {
    param(
        [string]$repoPath = ""
    )

    $rawTarget = if ([string]::IsNullOrWhiteSpace($repoPath)) { (Get-Location).Path } else { $repoPath.Trim() }
    if (-not [System.IO.Path]::IsPathRooted($rawTarget)) {
        $rawTarget = Join-Path (Get-Location).Path $rawTarget
    }
    $fullTarget = [System.IO.Path]::GetFullPath($rawTarget)

    if (-not (Test-Path -LiteralPath $fullTarget -PathType Container)) {
        throw "Hedef dizin bulunamadi veya bir klasor degil: $fullTarget"
    }

    $isGitRepo = $false
    $repoRoot = $fullTarget
    $gitDir = ""
    $commonGitDir = ""
    $excludePath = ""
    $vigilesDir = ""
    $ledgerPath = ""

    try {
        $insideRes = Invoke-GitInDir -WorkingDir $fullTarget -GitArgs @("rev-parse", "--is-inside-work-tree")
        if ($insideRes.ExitCode -eq 0 -and $insideRes.StdOut.Trim() -eq "true") {
            $isGitRepo = $true

            $topRes = Invoke-GitInDir -WorkingDir $fullTarget -GitArgs @("rev-parse", "--show-toplevel")
            if ($topRes.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($topRes.StdOut)) {
                $repoRoot = [System.IO.Path]::GetFullPath($topRes.StdOut.Trim())
            }

            $gitDirRes = Invoke-GitInDir -WorkingDir $fullTarget -GitArgs @("rev-parse", "--git-dir")
            $gitDirRaw = if ($gitDirRes.ExitCode -eq 0) { $gitDirRes.StdOut.Trim() } else { ".git" }
            if (-not [System.IO.Path]::IsPathRooted($gitDirRaw)) {
                $gitDir = [System.IO.Path]::GetFullPath((Join-Path $fullTarget $gitDirRaw))
            } else {
                $gitDir = [System.IO.Path]::GetFullPath($gitDirRaw)
            }

            $commonRes = Invoke-GitInDir -WorkingDir $fullTarget -GitArgs @("rev-parse", "--git-common-dir")
            $commonRaw = if ($commonRes.ExitCode -eq 0) { $commonRes.StdOut.Trim() } else { "" }
            if (-not [string]::IsNullOrWhiteSpace($commonRaw)) {
                if (-not [System.IO.Path]::IsPathRooted($commonRaw)) {
                    $commonGitDir = [System.IO.Path]::GetFullPath((Join-Path $fullTarget $commonRaw))
                } else {
                    $commonGitDir = [System.IO.Path]::GetFullPath($commonRaw)
                }
            } else {
                $commonGitDir = $gitDir
            }

            $exclRes = Invoke-GitInDir -WorkingDir $fullTarget -GitArgs @("rev-parse", "--git-path", "info/exclude")
            if ($exclRes.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($exclRes.StdOut)) {
                $exclRaw = $exclRes.StdOut.Trim()
                if (-not [System.IO.Path]::IsPathRooted($exclRaw)) {
                    $excludePath = [System.IO.Path]::GetFullPath((Join-Path $fullTarget $exclRaw))
                } else {
                    $excludePath = [System.IO.Path]::GetFullPath($exclRaw)
                }
            } else {
                $excludePath = Join-Path $commonGitDir "info\exclude"
            }

            $vigilesDir = Join-Path $gitDir "vigiles"
            $ledgerPath = Join-Path $vigilesDir "file_ledger.json"
        }
    } catch {
        $isGitRepo = $false
    }

    $gitignorePath = Join-Path $repoRoot ".gitignore"
    $gitignoreExists = Test-Path -LiteralPath $gitignorePath -PathType Leaf
    $excludeExists = (-not [string]::IsNullOrWhiteSpace($excludePath)) -and (Test-Path -LiteralPath $excludePath -PathType Leaf)

    return [PSCustomObject]@{
        IsGitRepo       = $isGitRepo
        RepoRoot        = $repoRoot
        TargetPath      = $fullTarget
        GitDir          = $gitDir
        CommonGitDir    = $commonGitDir
        VigilesDir      = $vigilesDir
        LedgerPath      = $ledgerPath
        GitignorePath   = $gitignorePath
        GitignoreExists = $gitignoreExists
        ExcludePath     = $excludePath
        ExcludeExists   = $excludeExists
    }
}

# --- GITIGNORE DESEN ESLEME & MEVCUT KURAL ANALIZI ---

function Get-NormalizedIgnoreCoreKey([string]$pattern) {
    if ([string]::IsNullOrWhiteSpace($pattern)) { return "" }
    $p = $pattern.Trim().Replace('\', '/')
    while ($p.StartsWith("./")) { $p = $p.Substring(2) }
    $p = $p.TrimStart('/').TrimEnd('/')
    return $p
}

function Convert-GitignorePatternToRegex {
    param(
        [Parameter(Mandatory = $true)][string]$Pattern,
        [switch]$MatchDirectoryProbe
    )

    $p = $Pattern.Trim().Replace('\', '/')
    $dirOnly = $p.EndsWith("/")
    $core = $p.TrimEnd('/')
    if ($core.StartsWith("!")) { $core = $core.Substring(1) }
    while ($core.StartsWith("./")) { $core = $core.Substring(2) }
    $anchored = $core.StartsWith("/")
    $core = $core.TrimStart('/')
    if ([string]::IsNullOrEmpty($core)) { return $null }
    $hasSlash = $core.Contains("/")

    $sb = [System.Text.StringBuilder]::new()
    $i = 0
    while ($i -lt $core.Length) {
        $ch = $core[$i]
        if ($ch -eq '*') {
            if ($i + 1 -lt $core.Length -and $core[$i + 1] -eq '*') {
                $hasNextSlash = ($i + 2 -lt $core.Length -and $core[$i + 2] -eq '/')
                $hasPrevSlash = ($i -gt 0 -and $core[$i - 1] -eq '/')
                if ($hasNextSlash -and ($i -eq 0 -or $hasPrevSlash)) {
                    [void]$sb.Append("(?:.+/)?")
                    $i += 3
                    continue
                } elseif ($hasPrevSlash -and ($i + 2 -eq $core.Length)) {
                    # Trailing /** zaten onceki '/' eklendigi icin esneklestirilir
                    [void]$sb.Append(".*")
                    $i += 2
                    continue
                } else {
                    [void]$sb.Append(".*")
                    $i += 2
                    continue
                }
            } else {
                [void]$sb.Append("[^/]*")
                $i++
                continue
            }
        } elseif ($ch -eq '?') {
            [void]$sb.Append("[^/]")
            $i++
            continue
        } elseif ($ch -eq '[') {
            $closeIdx = $core.IndexOf(']', $i + 1)
            if ($closeIdx -gt $i) {
                $inner = $core.Substring($i, ($closeIdx - $i + 1))
                [void]$sb.Append($inner)
                $i = $closeIdx + 1
                continue
            } else {
                [void]$sb.Append([regex]::Escape("["))
                $i++
                continue
            }
        } else {
            [void]$sb.Append([regex]::Escape([string]$ch))
            $i++
        }
    }

    $expr = $sb.ToString()
    $prefix = if ($anchored -or $hasSlash) { "^" } else { "(?:^|/)" }

    if ($dirOnly) {
        $suffix = if ($MatchDirectoryProbe) { "(?:/|$)" } else { "/" }
        $fullPattern = $prefix + $expr + $suffix
    } else {
        $fullPattern = $prefix + $expr + "(?:/|$)"
    }

    return ([regex]::new($fullPattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase))
}

function Get-ExistingIgnoreState {
    param(
        [string]$gitignorePath = "",
        [string]$excludePath = ""
    )

    $exactPositive = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $normPositive = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $exactNegations = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $rawOrderedRules = [System.Collections.Generic.List[object]]::new()

    foreach ($filePath in @($gitignorePath, $excludePath)) {
        if ([string]::IsNullOrWhiteSpace($filePath) -or -not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
            continue
        }
        $raw = [System.IO.File]::ReadAllText($filePath, [System.Text.Encoding]::UTF8).Trim([char]65279)
        if ([string]::IsNullOrEmpty($raw)) { continue }

        foreach ($line in ($raw -split "`r?`n")) {
            $trimmed = $line.Trim()
            if ([string]::IsNullOrEmpty($trimmed) -or $trimmed.StartsWith("#")) { continue }

            if ($trimmed.StartsWith("!")) {
                $negBody = $trimmed.Substring(1).Trim().Replace('\', '/')
                while ($negBody.StartsWith("./")) { $negBody = $negBody.Substring(2) }
                $negKey = "!" + $negBody.TrimStart('/')
                [void]$exactNegations.Add($negKey)
                [void]$exactNegations.Add("!" + (Get-NormalizedIgnoreCoreKey $negBody))
                $rxNeg = Convert-GitignorePatternToRegex -Pattern $negBody -MatchDirectoryProbe
                if ($rxNeg) {
                    $rawOrderedRules.Add([PSCustomObject]@{ IsNegation = $true; Regex = $rxNeg; Pattern = $trimmed })
                }
            } else {
                $cleanPos = $trimmed.Replace('\', '/')
                while ($cleanPos.StartsWith("./")) { $cleanPos = $cleanPos.Substring(2) }
                [void]$exactPositive.Add($cleanPos.TrimStart('/'))
                $coreKey = Get-NormalizedIgnoreCoreKey $cleanPos
                if (-not [string]::IsNullOrEmpty($coreKey)) {
                    [void]$normPositive.Add($coreKey)
                    if ($coreKey.StartsWith("**/")) {
                        [void]$normPositive.Add($coreKey.Substring(3))
                    }
                }
                $rxPos = Convert-GitignorePatternToRegex -Pattern $cleanPos -MatchDirectoryProbe
                if ($rxPos) {
                    $rawOrderedRules.Add([PSCustomObject]@{ IsNegation = $false; Regex = $rxPos; Pattern = $trimmed })
                }
            }
        }
    }

    return [PSCustomObject]@{
        ExactPositive  = $exactPositive
        NormPositive   = $normPositive
        ExactNegations = $exactNegations
        OrderedRules   = @($rawOrderedRules.ToArray())
    }
}

function Test-PatternAlreadyInIgnoreState {
    param(
        $ignoreState,
        [string]$pattern
    )

    if (-not $ignoreState -or [string]::IsNullOrWhiteSpace($pattern)) { return $false }
    $clean = $pattern.Trim().Replace('\', '/')
    while ($clean.StartsWith("./")) { $clean = $clean.Substring(2) }
    $cleanNoLead = $clean.TrimStart('/')

    if ($ignoreState.ExactPositive.Contains($cleanNoLead)) { return $true }
    $coreKey = Get-NormalizedIgnoreCoreKey $cleanNoLead
    if (-not [string]::IsNullOrEmpty($coreKey) -and $ignoreState.NormPositive.Contains($coreKey)) {
        return $true
    }
    return $false
}

function Test-PathsIgnoredOffline {
    param(
        $ignoreState,
        [string[]]$paths
    )

    $ignoredSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if (-not $ignoreState -or -not $paths -or $paths.Count -eq 0) { return ,$ignoredSet }

    foreach ($p in $paths) {
        if ([string]::IsNullOrWhiteSpace($p)) { continue }
        $norm = Normalize-RepoSlashPath $p
        $isIgnored = $false
        foreach ($rule in $ignoreState.OrderedRules) {
            if ($rule.Regex.IsMatch($norm)) {
                $isIgnored = (-not $rule.IsNegation)
            }
        }
        if ($isIgnored) {
            [void]$ignoredSet.Add($norm)
        }
    }
    return ,$ignoredSet
}

function Get-GitIgnoredPathSet {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [string[]]$FilePaths = @(),
        [string[]]$DirPaths = @()
    )

    $ignoredSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $probeList = [System.Collections.Generic.List[string]]::new()
    $probeToOriginal = @{}

    foreach ($fp in $FilePaths) {
        $norm = Normalize-RepoSlashPath $fp
        if ([string]::IsNullOrWhiteSpace($norm)) { continue }
        if (-not $probeToOriginal.ContainsKey($norm)) {
            $probeToOriginal[$norm] = $norm
            $probeList.Add($norm)
        }
    }

    foreach ($dp in $DirPaths) {
        $norm = Normalize-RepoSlashPath $dp
        if ([string]::IsNullOrWhiteSpace($norm)) { continue }
        if (-not $probeToOriginal.ContainsKey($norm)) {
            $probeToOriginal[$norm] = $norm
            $probeList.Add($norm)
        }
        $subProbe = "$norm/.vigiles_probe"
        if (-not $probeToOriginal.ContainsKey($subProbe)) {
            $probeToOriginal[$subProbe] = $norm
            $probeList.Add($subProbe)
        }
    }

    if ($probeList.Count -eq 0) { return ,$ignoredSet }

    # Buyuk listeler icin parcali gonderim (2000 yol/parti)
    $batchSize = 2000
    for ($offset = 0; $offset -lt $probeList.Count; $offset += $batchSize) {
        $count = [Math]::Min($batchSize, $probeList.Count - $offset)
        $sb = [System.Text.StringBuilder]::new()
        for ($k = 0; $k -lt $count; $k++) {
            [void]$sb.Append($probeList[$offset + $k])
            [void]$sb.Append([char]0)
        }

        $res = Invoke-GitInDir -WorkingDir $RepoRoot -GitArgs @("check-ignore", "--no-index", "-v", "-z", "--stdin") -StdinText $sb.ToString() -UseQuotepathFalse
        if (-not [string]::IsNullOrEmpty($res.StdOut)) {
            $tokens = $res.StdOut.Split([char]0)
            for ($idx = 0; ($idx + 3) -lt $tokens.Length; $idx += 4) {
                $pat = $tokens[$idx + 2]
                $matchedPath = Normalize-RepoSlashPath $tokens[$idx + 3]
                if (-not [string]::IsNullOrEmpty($pat) -and -not $pat.StartsWith("!")) {
                    if ($probeToOriginal.ContainsKey($matchedPath)) {
                        [void]$ignoredSet.Add($probeToOriginal[$matchedPath])
                    } else {
                        [void]$ignoredSet.Add($matchedPath)
                    }
                }
            }
        }
    }

    return ,$ignoredSet
}

function Get-GitTrackedFiles {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot
    )

    $res = Invoke-GitInDir -WorkingDir $RepoRoot -GitArgs @("ls-files", "-z") -UseQuotepathFalse
    if ($res.ExitCode -ne 0 -or [string]::IsNullOrEmpty($res.StdOut)) {
        return @()
    }

    $list = [System.Collections.Generic.List[string]]::new()
    foreach ($part in $res.StdOut.Split([char]0)) {
        if (-not [string]::IsNullOrWhiteSpace($part)) {
            $list.Add((Normalize-RepoSlashPath $part))
        }
    }
    return @($list.ToArray())
}

function Get-TrackedMatchesForPattern {
    param(
        [string]$Pattern,
        [string[]]$CompanionExceptions = @(),
        [string[]]$ProtectedExceptions = @(),
        [string[]]$TrackedFiles = @()
    )

    if (-not $TrackedFiles -or $TrackedFiles.Count -eq 0 -or [string]::IsNullOrWhiteSpace($Pattern)) {
        return @()
    }

    $rx = Convert-GitignorePatternToRegex -Pattern $Pattern
    if (-not $rx) { return @() }

    $exRxList = [System.Collections.Generic.List[regex]]::new()
    foreach ($ce in (ConvertTo-GitignoreArray $CompanionExceptions)) {
        $ceText = ([string]$ce).Trim().TrimStart('!')
        if (-not [string]::IsNullOrWhiteSpace($ceText)) {
            $erx = Convert-GitignorePatternToRegex -Pattern $ceText
            if ($erx) { $exRxList.Add($erx) }
        }
    }

    $protectedNameSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pe in (ConvertTo-GitignoreArray $ProtectedExceptions)) {
        if (-not [string]::IsNullOrWhiteSpace($pe)) {
            [void]$protectedNameSet.Add($pe.Trim())
        }
    }

    $hits = [System.Collections.Generic.List[string]]::new()
    foreach ($tf in $TrackedFiles) {
        if ($rx.IsMatch($tf)) {
            $excluded = $false
            foreach ($erx in $exRxList) {
                if ($erx.IsMatch($tf)) {
                    $excluded = $true
                    break
                }
            }
            if (-not $excluded -and $Pattern -like "*.env.*") {
                $leaf = [System.IO.Path]::GetFileName($tf)
                if ($protectedNameSet.Contains($leaf)) {
                    $excluded = $true
                }
            }
            if (-not $excluded) {
                $hits.Add($tf)
            }
        }
    }

    return @($hits.ToArray())
}

# --- PROFIL PARSER & TEKNOLOJI/DISK TARAMASI (INVOKE-GITIGNORESCAN) ---

function Read-PackageJsonKeywords([string]$packageJsonPath) {
    $keywords = [System.Collections.Generic.List[string]]::new()
    try {
        $pkg = Read-Utf8JsonFile $packageJsonPath
        if (-not $pkg) { return @() }
        foreach ($depSection in @("dependencies", "devDependencies", "peerDependencies", "optionalDependencies")) {
            if ($pkg.PSObject.Properties[$depSection] -and $pkg.$depSection) {
                foreach ($prop in $pkg.$depSection.PSObject.Properties) {
                    if (-not [string]::IsNullOrWhiteSpace($prop.Name)) {
                        $keywords.Add($prop.Name.Trim())
                    }
                }
            }
        }
    } catch {}
    return @($keywords.ToArray())
}

function Get-PrunedDirDefaultInfo([string]$dirName, $profiles) {
    $targetPat = "$dirName/"
    $bestRule = $null
    $bestProfile = $null
    $bestRank = 0

    foreach ($prof in (ConvertTo-GitignoreArray $profiles)) {
        foreach ($r in (ConvertTo-GitignoreArray $prof.rules)) {
            if (([string]$r.pattern).Trim() -ieq $targetPat) {
                $lvl = ([string]$r.level).ToLowerInvariant()
                $rk = if ($script:LevelRank.ContainsKey($lvl)) { $script:LevelRank[$lvl] } else { 1 }
                if ($rk -gt $bestRank) {
                    $bestRank = $rk
                    $bestRule = $r
                    $bestProfile = $prof
                }
            }
        }
    }

    if ($bestRule) {
        return @{
            pattern  = [string]$bestRule.pattern
            category = [string]$bestProfile.name
            level    = [string]$bestRule.level
            reason   = [string]$bestRule.reason
        }
    }

    if ($dirName -ieq "env") {
        return @{
            pattern  = "env/"
            category = "Disk Taraması (Klasör)"
            level    = "recommended"
            reason   = "Diskte tespit edilen yerel sanal ortam veya çevre klasörü depoya gönderilmemelidir."
        }
    }

    return @{
        pattern  = "$dirName/"
        category = "Disk Taraması (Klasör)"
        level    = "recommended"
        reason   = "Diskte tespit edilen derleme veya çıktı klasörü kaynak kodla takip edilmemelidir."
    }
}

function Invoke-GitignoreScan {
    param(
        [string]$RepoPath = "",
        [int]$LargeFileMB = 10,
        [string]$ProfilesPath = ""
    )

    $ctx = Get-GitignoreAdvisorContext -repoPath $RepoPath
    $resolvedProfPath = Resolve-GitignoreProfilesPath -explicitPath $ProfilesPath -repoRoot $ctx.RepoRoot
    $cfg = Read-Utf8JsonFile $resolvedProfPath
    if (-not $cfg -or -not $cfg.profiles) {
        throw "Gecersiz veya bos gitignore_profiles.json: $resolvedProfPath"
    }

    $prunedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pd in (ConvertTo-GitignoreArray $cfg.prunedDirs)) {
        if (-not [string]::IsNullOrWhiteSpace($pd)) { [void]$prunedSet.Add(([string]$pd).Trim()) }
    }

    $protectedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pe in (ConvertTo-GitignoreArray $cfg.protectedExceptions)) {
        if (-not [string]::IsNullOrWhiteSpace($pe)) { [void]$protectedSet.Add(([string]$pe).Trim()) }
    }

    # Tum kurallardan disk probe eslestiricileri derle
    $fileProbeSpecs = [System.Collections.Generic.List[object]]::new()
    $dirProbeSpecs = [System.Collections.Generic.List[object]]::new()

    foreach ($prof in (ConvertTo-GitignoreArray $cfg.profiles)) {
        $always = [bool]$prof.alwaysEvaluate
        foreach ($r in (ConvertTo-GitignoreArray $prof.rules)) {
            $probes = ConvertTo-GitignoreArray $r.diskProbePatterns
            if ($probes.Count -eq 0) { continue }
            $companions = ConvertTo-GitignoreArray $r.companionExceptions
            $compWc = [System.Collections.Generic.List[object]]::new()
            foreach ($ce in $companions) {
                $ceCore = ([string]$ce).Trim().TrimStart('!').TrimStart('/')
                if (-not [string]::IsNullOrWhiteSpace($ceCore)) {
                    $compWc.Add((New-Object System.Management.Automation.WildcardPattern ($ceCore, [System.Management.Automation.WildcardOptions]::IgnoreCase)))
                }
            }

            foreach ($dp in $probes) {
                $dpStr = ([string]$dp).Trim()
                if ([string]::IsNullOrEmpty($dpStr)) { continue }
                if ($dpStr.EndsWith("/")) {
                    $dpName = $dpStr.TrimEnd('/')
                    $dirProbeSpecs.Add([PSCustomObject]@{
                        ProfileId       = [string]$prof.id
                        ProfileName     = [string]$prof.name
                        AlwaysEvaluate  = $always
                        Rule            = $r
                        Wildcard        = (New-Object System.Management.Automation.WildcardPattern ($dpName, [System.Management.Automation.WildcardOptions]::IgnoreCase))
                    })
                } else {
                    $fileProbeSpecs.Add([PSCustomObject]@{
                        ProfileId         = [string]$prof.id
                        ProfileName       = [string]$prof.name
                        AlwaysEvaluate    = $always
                        Rule              = $r
                        Wildcard          = (New-Object System.Management.Automation.WildcardPattern ($dpStr, [System.Management.Automation.WildcardOptions]::IgnoreCase))
                        CompanionWildcards = @($compWc.ToArray())
                    })
                }
            }
        }
    }

    # Pruned BFS Tarama (depth <= 2 stack marker + tam agac disk probe & buyuk dosya)
    $stackCandidateFiles = [System.Collections.Generic.List[object]]::new()
    $packageKeywords = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $prunedDirDiskHits = @{}     # dirName -> List[relPath]
    $probeRuleDiskHits = @{}     # "profileId|pattern" -> @{ ProfileId; ProfileName; AlwaysEvaluate; Rule; FilePaths; DirPaths }
    $largeFileHits = [System.Collections.Generic.List[object]]::new()

    $largeFileThresholdBytes = if ($LargeFileMB -gt 0) { [int64]$LargeFileMB * 1MB } else { [int64]::MaxValue }

    $queue = [System.Collections.Generic.Queue[object]]::new()
    $rootDirInfo = [System.IO.DirectoryInfo]::new($ctx.RepoRoot)
    $queue.Enqueue([PSCustomObject]@{ DirInfo = $rootDirInfo; RelDir = ""; Depth = 0 })

    while ($queue.Count -gt 0) {
        $curr = $queue.Dequeue()
        $dirInfo = $curr.DirInfo
        $relDir = $curr.RelDir
        $depth = $curr.Depth

        $files = @()
        try {
            $files = $dirInfo.GetFiles()
        } catch {
            $files = @()
        }

        foreach ($f in $files) {
            if (($f.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
            $fRel = if ($relDir) { "$relDir/$($f.Name)" } else { $f.Name }

            if ($depth -le $script:StackDetectMaxDepth) {
                $stackCandidateFiles.Add([PSCustomObject]@{ Name = $f.Name; RelPath = $fRel })
                if ($f.Name -ieq "package.json") {
                    foreach ($kw in (Read-PackageJsonKeywords $f.FullName)) {
                        [void]$packageKeywords.Add($kw)
                    }
                }
            }

            # Disk probe dosya eslestirme
            foreach ($spec in $fileProbeSpecs) {
                if (-not $spec.Wildcard.IsMatch($f.Name)) { continue }

                # .env.* icin *.example / *.template / *.sample ve protectedExceptions disla
                if ($spec.Rule.pattern -eq ".env.*") {
                    if ($protectedSet.Contains($f.Name)) { continue }
                    if ($f.Name -match '\.(example|template|sample)$') { continue }
                }
                $excludedByCompanion = $false
                foreach ($cw in $spec.CompanionWildcards) {
                    if ($cw.IsMatch($f.Name)) {
                        $excludedByCompanion = $true
                        break
                    }
                }
                if ($excludedByCompanion) { continue }

                $key = "$($spec.ProfileId)|$($spec.Rule.pattern)"
                if (-not $probeRuleDiskHits.ContainsKey($key)) {
                    $probeRuleDiskHits[$key] = @{
                        ProfileId      = $spec.ProfileId
                        ProfileName    = $spec.ProfileName
                        AlwaysEvaluate = $spec.AlwaysEvaluate
                        Rule           = $spec.Rule
                        FilePaths      = [System.Collections.Generic.List[string]]::new()
                        DirPaths       = [System.Collections.Generic.List[string]]::new()
                    }
                }
                $probeRuleDiskHits[$key].FilePaths.Add($fRel)
            }

            # Buyuk dosya taramasi (protectedExceptions disinda)
            if ($f.Length -ge $largeFileThresholdBytes -and -not $protectedSet.Contains($f.Name)) {
                $largeFileHits.Add([PSCustomObject]@{
                    RelPath = $fRel
                    SizeMB  = [Math]::Round(($f.Length / 1MB), 2)
                })
            }
        }

        $subdirs = @()
        try {
            $subdirs = $dirInfo.GetDirectories()
        } catch {
            $subdirs = @()
        }

        foreach ($sd in $subdirs) {
            if (($sd.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
            $sdRel = if ($relDir) { "$relDir/$($sd.Name)" } else { $sd.Name }

            if ($prunedSet.Contains($sd.Name)) {
                if ($sd.Name -ine ".git" -and $sd.Name -ine ".worktrees") {
                    if (-not $prunedDirDiskHits.ContainsKey($sd.Name)) {
                        $prunedDirDiskHits[$sd.Name] = [System.Collections.Generic.List[string]]::new()
                    }
                    $prunedDirDiskHits[$sd.Name].Add($sdRel)
                }
                # prunedDirs icine asla inme
                continue
            }

            foreach ($dspec in $dirProbeSpecs) {
                if ($dspec.Wildcard.IsMatch($sd.Name)) {
                    $key = "$($dspec.ProfileId)|$($dspec.Rule.pattern)"
                    if (-not $probeRuleDiskHits.ContainsKey($key)) {
                        $probeRuleDiskHits[$key] = @{
                            ProfileId      = $dspec.ProfileId
                            ProfileName    = $dspec.ProfileName
                            AlwaysEvaluate = $dspec.AlwaysEvaluate
                            Rule           = $dspec.Rule
                            FilePaths      = [System.Collections.Generic.List[string]]::new()
                            DirPaths       = [System.Collections.Generic.List[string]]::new()
                        }
                    }
                    $probeRuleDiskHits[$key].DirPaths.Add($sdRel)
                }
            }

            if ($depth -lt $script:DefaultMaxScanDepth) {
                $queue.Enqueue([PSCustomObject]@{ DirInfo = $sd; RelDir = $sdRel; Depth = ($depth + 1) })
            }
        }
    }

    # Teknoloji Yigini (Stack) Algilama
    $detectedStacks = [System.Collections.Generic.List[object]]::new()
    $detectedProfileIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($prof in (ConvertTo-GitignoreArray $cfg.profiles)) {
        if ([bool]$prof.alwaysEvaluate) { continue }

        $triggers = [System.Collections.Generic.List[string]]::new()
        foreach ($df in (ConvertTo-GitignoreArray $prof.detectFiles)) {
            $dfStr = ([string]$df).Trim()
            if ([string]::IsNullOrEmpty($dfStr)) { continue }
            $wc = New-Object System.Management.Automation.WildcardPattern ($dfStr, [System.Management.Automation.WildcardOptions]::IgnoreCase)
            foreach ($scf in $stackCandidateFiles) {
                $targetToCheck = if ($dfStr.Contains("/")) { $scf.RelPath } else { $scf.Name }
                if ($wc.IsMatch($targetToCheck)) {
                    if (-not $triggers.Contains($scf.RelPath)) {
                        $triggers.Add($scf.RelPath)
                    }
                }
            }
        }

        foreach ($pk in (ConvertTo-GitignoreArray $prof.detectPackageKeywords)) {
            $pkStr = ([string]$pk).Trim()
            if (-not [string]::IsNullOrEmpty($pkStr) -and $packageKeywords.Contains($pkStr)) {
                $trigLabel = "package.json:$pkStr"
                if (-not $triggers.Contains($trigLabel)) {
                    $triggers.Add($trigLabel)
                }
            }
        }

        if ($triggers.Count -gt 0) {
            [void]$detectedProfileIds.Add([string]$prof.id)
            $detectedStacks.Add([PSCustomObject]@{
                id       = [string]$prof.id
                name     = [string]$prof.name
                triggers = @($triggers.ToArray() | Select-Object -First 8)
            })
        }
    }

    # Mevcut .gitignore ve .git/info/exclude yukle + disk yollari icin toplu check-ignore
    $ignoreState = Get-ExistingIgnoreState -gitignorePath $ctx.GitignorePath -excludePath $ctx.ExcludePath

    $allConcreteFileProbes = [System.Collections.Generic.List[string]]::new()
    $allConcreteDirProbes = [System.Collections.Generic.List[string]]::new()

    foreach ($dirList in $prunedDirDiskHits.Values) {
        foreach ($dp in $dirList) { $allConcreteDirProbes.Add($dp) }
    }
    foreach ($hit in $probeRuleDiskHits.Values) {
        foreach ($fp in $hit.FilePaths) { $allConcreteFileProbes.Add($fp) }
        foreach ($dp in $hit.DirPaths)  { $allConcreteDirProbes.Add($dp) }
    }
    foreach ($lf in $largeFileHits) {
        $allConcreteFileProbes.Add($lf.RelPath)
    }

    $ignoredDiskPathSet = if ($ctx.IsGitRepo) {
        Get-GitIgnoredPathSet -RepoRoot $ctx.RepoRoot -FilePaths $allConcreteFileProbes.ToArray() -DirPaths $allConcreteDirProbes.ToArray()
    } else {
        $offlinePaths = @($allConcreteFileProbes.ToArray()) + @($allConcreteDirProbes.ToArray())
        Test-PathsIgnoredOffline -ignoreState $ignoreState -paths $offlinePaths
    }

    # Aday kurallari topla ve tekillestir
    $mergedByPattern = [ordered]@{}

    $mergeCandidate = {
        param(
            [string]$Pattern,
            [string]$Category,
            [string]$Level,
            [string]$Reason,
            [bool]$OnDisk,
            [string]$Source,
            [string[]]$CompanionExceptions,
            [string[]]$DiskPaths
        )

        $cleanPat = $Pattern.Trim().Replace('\', '/')
        if ([string]::IsNullOrEmpty($cleanPat)) { return }

        # Mevcut .gitignore veya .git/info/exclude icinde varsa ekleme (tekrar engeli)
        if ($Source -ne "large_file" -and (Test-PatternAlreadyInIgnoreState -ignoreState $ignoreState -pattern $cleanPat)) {
            return
        }

        $lvlLower = $Level.ToLowerInvariant()
        if (-not $script:LevelRank.ContainsKey($lvlLower)) { $lvlLower = "recommended" }
        $newRank = $script:LevelRank[$lvlLower]

        if (-not $mergedByPattern.Contains($cleanPat)) {
            $compList = [System.Collections.Generic.List[string]]::new()
            foreach ($ce in (ConvertTo-GitignoreArray $CompanionExceptions)) {
                if (-not [string]::IsNullOrWhiteSpace($ce) -and -not $compList.Contains($ce)) {
                    $compList.Add($ce)
                }
            }
            $dpList = [System.Collections.Generic.List[string]]::new()
            foreach ($d in (ConvertTo-GitignoreArray $DiskPaths)) {
                if (-not [string]::IsNullOrWhiteSpace($d) -and -not $dpList.Contains($d)) {
                    $dpList.Add($d)
                }
            }

            $mergedByPattern[$cleanPat] = [PSCustomObject]@{
                pattern             = $cleanPat
                category            = $Category
                level               = $lvlLower
                rank                = $newRank
                reason              = $Reason
                onDisk              = $OnDisk
                source              = $Source
                companionExceptions = $compList
                diskPaths           = $dpList
            }
        } else {
            $cur = $mergedByPattern[$cleanPat]
            if ($OnDisk) { $cur.onDisk = $true }
            if ($newRank -gt $cur.rank -or ($cur.source -eq "disk_probe" -and $Source -like "profile*")) {
                $cur.level = $lvlLower
                $cur.rank = $newRank
                $cur.category = $Category
                $cur.reason = $Reason
            }
            if ($cur.source -ne $Source) {
                if (($cur.source -eq "profile" -and $Source -eq "disk_probe") -or ($cur.source -eq "disk_probe" -and $Source -eq "profile")) {
                    $cur.source = "profile+disk"
                } elseif ($Source -eq "profile+disk") {
                    $cur.source = "profile+disk"
                }
            }
            foreach ($ce in (ConvertTo-GitignoreArray $CompanionExceptions)) {
                if (-not [string]::IsNullOrWhiteSpace($ce) -and -not $cur.companionExceptions.Contains($ce)) {
                    $cur.companionExceptions.Add($ce)
                }
            }
            foreach ($d in (ConvertTo-GitignoreArray $DiskPaths)) {
                if (-not [string]::IsNullOrWhiteSpace($d) -and -not $cur.diskPaths.Contains($d)) {
                    $cur.diskPaths.Add($d)
                }
            }
        }
    }

    # 1) Aktif profiller (alwaysEvaluate + tespit edilen stackler)
    foreach ($prof in (ConvertTo-GitignoreArray $cfg.profiles)) {
        $profId = [string]$prof.id
        if (-not [bool]$prof.alwaysEvaluate -and -not $detectedProfileIds.Contains($profId)) { continue }

        foreach ($r in (ConvertTo-GitignoreArray $prof.rules)) {
            $pat = ([string]$r.pattern).Trim()
            $key = "$profId|$pat"
            $unignoredDiskPaths = [System.Collections.Generic.List[string]]::new()
            if ($probeRuleDiskHits.ContainsKey($key)) {
                $h = $probeRuleDiskHits[$key]
                foreach ($fp in $h.FilePaths) {
                    if (-not $ignoredDiskPathSet.Contains($fp)) { $unignoredDiskPaths.Add($fp) }
                }
                foreach ($dp in $h.DirPaths) {
                    if (-not $ignoredDiskPathSet.Contains($dp)) { $unignoredDiskPaths.Add($dp) }
                }
            }

            $isOnDisk = ($unignoredDiskPaths.Count -gt 0)
            $src = if ($isOnDisk) { "profile+disk" } else { "profile" }
            & $mergeCandidate $pat ([string]$prof.name) ([string]$r.level) ([string]$r.reason) $isOnDisk $src (ConvertTo-GitignoreArray $r.companionExceptions) ($unignoredDiskPaths.ToArray())
        }
    }

    # 2) Diskte kesfedilen prunedDirs klasorleri (ignore edilmemisse)
    foreach ($dirName in $prunedDirDiskHits.Keys) {
        $unignoredDirs = [System.Collections.Generic.List[string]]::new()
        foreach ($dp in $prunedDirDiskHits[$dirName]) {
            if (-not $ignoredDiskPathSet.Contains($dp)) {
                $unignoredDirs.Add($dp)
            }
        }
        if ($unignoredDirs.Count -eq 0) { continue }

        $info = Get-PrunedDirDefaultInfo -dirName $dirName -profiles $cfg.profiles
        & $mergeCandidate $info.pattern $info.category $info.level $info.reason $true "disk_probe" @() ($unignoredDirs.ToArray())
    }

    # 3) Diskte kesfedilen genel disk_probe dosyalari (aktif stack disi da olsa alwaysEvaluate disindaki durumlar icin guvenlik)
    foreach ($key in $probeRuleDiskHits.Keys) {
        $h = $probeRuleDiskHits[$key]
        if (-not $h.AlwaysEvaluate -and -not $detectedProfileIds.Contains($h.ProfileId)) { continue }

        $unignoredAll = [System.Collections.Generic.List[string]]::new()
        foreach ($fp in $h.FilePaths) {
            if (-not $ignoredDiskPathSet.Contains($fp)) { $unignoredAll.Add($fp) }
        }
        foreach ($dp in $h.DirPaths) {
            if (-not $ignoredDiskPathSet.Contains($dp)) { $unignoredAll.Add($dp) }
        }
        if ($unignoredAll.Count -eq 0) { continue }

        & $mergeCandidate ([string]$h.Rule.pattern) $h.ProfileName ([string]$h.Rule.level) ([string]$h.Rule.reason) $true "disk_probe" (ConvertTo-GitignoreArray $h.Rule.companionExceptions) ($unignoredAll.ToArray())
    }

    # 4) Buyuk dosyalar (>= LargeFileMB)
    foreach ($lf in $largeFileHits) {
        if ($ignoredDiskPathSet.Contains($lf.RelPath)) { continue }
        $lfReason = "$($lf.SizeMB) MB boyutundaki bu büyük dosya Git deposunu şişirebilir."
        & $mergeCandidate $lf.RelPath "Büyük Dosyalar (>= $LargeFileMB MB)" "recommended" $lfReason $true "large_file" @() @($lf.RelPath)
    }

    # Git takip taramasi (git ls-files -z)
    $trackedFilesAll = if ($ctx.IsGitRepo) { @(Get-GitTrackedFiles -RepoRoot $ctx.RepoRoot) } else { @() }

    $enrichedList = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $mergedByPattern.Values) {
        $trackedMatches = if ($ctx.IsGitRepo -and $trackedFilesAll.Count -gt 0) {
            @(Get-TrackedMatchesForPattern -Pattern $item.pattern -CompanionExceptions $item.companionExceptions.ToArray() -ProtectedExceptions (ConvertTo-GitignoreArray $cfg.protectedExceptions) -TrackedFiles $trackedFilesAll)
        } else {
            @()
        }

        $tier = switch ($item.level) {
            "critical"    { if ($item.onDisk) { 0 } else { 1 } }
            "recommended" { if ($item.onDisk) { 2 } else { 3 } }
            default       { if ($item.onDisk) { 4 } else { 5 } }
        }

        $enrichedList.Add([PSCustomObject]@{
            tier                = $tier
            alreadyTracked      = ($trackedMatches.Count -gt 0)
            pattern             = $item.pattern
            category            = $item.category
            level               = $item.level
            reason              = $item.reason
            onDisk              = $item.onDisk
            source              = $item.source
            trackedCount        = $trackedMatches.Count
            trackedSample       = @($trackedMatches | Select-Object -First 5)
            trackedFiles        = @($trackedMatches)
            companionExceptions = @($item.companionExceptions.ToArray())
            diskPaths           = @($item.diskPaths.ToArray() | Select-Object -First 10)
        })
    }

    # Sirala ve 1-bazli id ata
    $sorted = @($enrichedList.ToArray() | Sort-Object `
        @{ Expression = { $_.tier }; Ascending = $true }, `
        @{ Expression = { if ($_.alreadyTracked) { 0 } else { 1 } }; Ascending = $true }, `
        @{ Expression = { $_.pattern.ToLowerInvariant() }; Ascending = $true })

    $finalRecommendations = [System.Collections.Generic.List[object]]::new()
    $idx = 1
    $criticalCount = 0
    $recommendedCount = 0
    $optionalCount = 0
    $onDiskCount = 0
    $trackedWarningCount = 0

    foreach ($s in $sorted) {
        switch ($s.level) {
            "critical"    { $criticalCount++ }
            "recommended" { $recommendedCount++ }
            default       { $optionalCount++ }
        }
        if ($s.onDisk) { $onDiskCount++ }
        if ($s.alreadyTracked) { $trackedWarningCount++ }

        $finalRecommendations.Add([PSCustomObject]@{
            id                  = $idx
            pattern             = $s.pattern
            category            = $s.category
            level               = $s.level
            reason              = $s.reason
            onDisk              = [bool]$s.onDisk
            source              = $s.source
            alreadyTracked      = [bool]$s.alreadyTracked
            trackedCount        = [int]$s.trackedCount
            trackedSample       = @($s.trackedSample)
            trackedFiles        = @($s.trackedFiles)
            companionExceptions = @($s.companionExceptions)
            diskPaths           = @($s.diskPaths)
        })
        $idx++
    }

    return [PSCustomObject]@{
        IsGitRepo           = $ctx.IsGitRepo
        RepoRoot            = $ctx.RepoRoot
        GitignorePath       = $ctx.GitignorePath
        GitignoreExists     = $ctx.GitignoreExists
        DetectedStacks      = @($detectedStacks.ToArray())
        Recommendations     = @($finalRecommendations.ToArray())
        TrackedWarningCount = $trackedWarningCount
        Summary             = [PSCustomObject]@{
            TotalCount       = $finalRecommendations.Count
            CriticalCount    = $criticalCount
            RecommendedCount = $recommendedCount
            OptionalCount    = $optionalCount
            OnDiskCount      = $onDiskCount
            TrackedCount     = $trackedWarningCount
        }
    }
}

# --- SAF .GITIGNORE YAZICI & KURAL UYGULAYICI ---

function Add-GitignoreEntries {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [object[]]$Entries = @()
    )

    if ([string]::IsNullOrWhiteSpace($RepoRoot) -or -not (Test-Path -LiteralPath $RepoRoot -PathType Container)) {
        throw "Gecerli bir depo kok dizini saglanmali: $RepoRoot"
    }

    $giPath = Join-Path ([System.IO.Path]::GetFullPath($RepoRoot)) ".gitignore"
    $lines = [System.Collections.Generic.List[string]]::new()
    $existingState = Get-ExistingIgnoreState -gitignorePath $giPath -excludePath ""

    if (Test-Path -LiteralPath $giPath -PathType Leaf) {
        $raw = [System.IO.File]::ReadAllText($giPath, [System.Text.Encoding]::UTF8).Trim([char]65279)
        if (-not [string]::IsNullOrEmpty($raw)) {
            foreach ($line in ($raw -split "`r?`n")) {
                $lines.Add($line)
            }
            while ($lines.Count -gt 0 -and [string]::IsNullOrWhiteSpace($lines[$lines.Count - 1])) {
                $lines.RemoveAt($lines.Count - 1)
            }
        }
    }

    $addedPatterns = [System.Collections.Generic.List[string]]::new()
    $pendingGroups = [ordered]@{} # category -> List[string]

    foreach ($entry in (ConvertTo-GitignoreArray $Entries)) {
        if ($null -eq $entry) { continue }
        $pat = ""
        $cat = ""
        $companions = @()

        if ($entry -is [string]) {
            $pat = $entry
        } elseif ($entry -is [System.Collections.IDictionary]) {
            $pat = [string]$entry["pattern"]
            if ($entry.Contains("category")) { $cat = [string]$entry["category"] }
            if ($entry.Contains("companionExceptions")) { $companions = ConvertTo-GitignoreArray $entry["companionExceptions"] }
        } else {
            $pat = [string]$entry.pattern
            if ($entry.PSObject.Properties["category"]) { $cat = [string]$entry.category }
            if ($entry.PSObject.Properties["companionExceptions"]) { $companions = ConvertTo-GitignoreArray $entry.companionExceptions }
        }

        if ([string]::IsNullOrWhiteSpace($pat)) { continue }
        $cleanPat = $pat.Trim().Replace('\', '/')
        while ($cleanPat.StartsWith("./")) { $cleanPat = $cleanPat.Substring(2) }

        $isNeg = $cleanPat.StartsWith("!")
        $alreadyExists = if ($isNeg) {
            $negNorm = "!" + (Get-NormalizedIgnoreCoreKey $cleanPat.Substring(1))
            $existingState.ExactNegations.Contains($cleanPat.TrimStart('/')) -or $existingState.ExactNegations.Contains($negNorm)
        } else {
            Test-PatternAlreadyInIgnoreState -ignoreState $existingState -pattern $cleanPat
        }

        if ($alreadyExists) { continue }

        $catKey = if ([string]::IsNullOrWhiteSpace($cat)) { "" } else { $cat.Trim() }
        if (-not $pendingGroups.Contains($catKey)) {
            $pendingGroups[$catKey] = [System.Collections.Generic.List[string]]::new()
        }

        $pendingGroups[$catKey].Add($cleanPat)
        $addedPatterns.Add($cleanPat)

        if ($isNeg) {
            [void]$existingState.ExactNegations.Add($cleanPat)
            [void]$existingState.ExactNegations.Add("!" + (Get-NormalizedIgnoreCoreKey $cleanPat.Substring(1)))
        } else {
            [void]$existingState.ExactPositive.Add($cleanPat.TrimStart('/'))
            $ck = Get-NormalizedIgnoreCoreKey $cleanPat
            if (-not [string]::IsNullOrEmpty($ck)) { [void]$existingState.NormPositive.Add($ck) }
        }

        foreach ($ce in $companions) {
            if ([string]::IsNullOrWhiteSpace($ce)) { continue }
            $ceClean = ([string]$ce).Trim().Replace('\', '/')
            if (-not $ceClean.StartsWith("!")) { $ceClean = "!" + $ceClean }
            $ceNorm = "!" + (Get-NormalizedIgnoreCoreKey $ceClean.Substring(1))
            if (-not $existingState.ExactNegations.Contains($ceClean) -and -not $existingState.ExactNegations.Contains($ceNorm)) {
                $pendingGroups[$catKey].Add($ceClean)
                $addedPatterns.Add($ceClean)
                [void]$existingState.ExactNegations.Add($ceClean)
                [void]$existingState.ExactNegations.Add($ceNorm)
            }
        }
    }

    if ($addedPatterns.Count -gt 0) {
        foreach ($catKey in $pendingGroups.Keys) {
            $groupItems = $pendingGroups[$catKey]
            if ($groupItems.Count -eq 0) { continue }

            if ($lines.Count -gt 0) {
                $lines.Add("")
            }
            if (-not [string]::IsNullOrEmpty($catKey)) {
                $lines.Add("# [Vigiles Gitignore] $catKey")
            }
            foreach ($item in $groupItems) {
                $lines.Add($item)
            }
        }

        $finalContent = ($lines.ToArray() -join "`n").TrimEnd("`n") + "`n"
        [System.IO.File]::WriteAllText($giPath, $finalContent, $script:Utf8NoBom)
    }

    return @{
        AddedCount    = $addedPatterns.Count
        AddedPatterns = @($addedPatterns.ToArray())
        GitignorePath = $giPath
    }
}

function Register-GitignoreInLedger {
    param(
        [Parameter(Mandatory = $true)]$Ctx,
        [Parameter(Mandatory = $true)][string]$ConversationId
    )

    if (-not $Ctx.IsGitRepo -or [string]::IsNullOrWhiteSpace($ConversationId)) { return $false }
    if (-not (Test-Path -LiteralPath $Ctx.GitignorePath -PathType Leaf)) { return $false }

    $cid = $ConversationId.Trim()
    $mutexName = "Local\VigilesFileLedger_" + (Get-VigilesRepoHash $Ctx.GitDir)
    $mutex = New-Object System.Threading.Mutex($false, $mutexName)
    $acquired = $false

    try {
        try {
            $acquired = $mutex.WaitOne(5000)
        } catch [System.Threading.AbandonedMutexException] {
            $acquired = $true
        }

        if (-not (Test-Path -LiteralPath $Ctx.VigilesDir)) {
            New-Item -ItemType Directory -Path $Ctx.VigilesDir -Force | Out-Null
        }

        $ledger = $null
        if (Test-Path -LiteralPath $Ctx.LedgerPath -PathType Leaf) {
            try {
                $ledger = Read-Utf8JsonFile $Ctx.LedgerPath
            } catch {}
        }
        if (-not $ledger) {
            $ledger = [PSCustomObject]@{
                version = 1
                chats   = [PSCustomObject]@{}
                files   = [PSCustomObject]@{}
                commits = [PSCustomObject]@{}
            }
        }
        if (-not $ledger.chats)   { Set-ObjProp $ledger "chats"   ([PSCustomObject]@{}) }
        if (-not $ledger.files)   { Set-ObjProp $ledger "files"   ([PSCustomObject]@{}) }
        if (-not $ledger.commits) { Set-ObjProp $ledger "commits" ([PSCustomObject]@{}) }

        $nowIso = (Get-Date).ToString("o")
        $envTitle = if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONVERSATION_TITLE)) { $env:VIGILES_CONVERSATION_TITLE.Trim() } else { "" }
        $shortId = if ($cid.Length -ge 8) { $cid.Substring(0, 8) } else { $cid }
        $chatTitle = if ($envTitle) { $envTitle } else { "Sohbet ($shortId)" }

        if ($ledger.chats.PSObject.Properties[$cid]) {
            if ($envTitle) { Set-ObjProp $ledger.chats.$cid "title" $envTitle }
            Set-ObjProp $ledger.chats.$cid "lastSeenAt" $nowIso
        } else {
            Set-ObjProp $ledger.chats $cid ([PSCustomObject]@{
                title      = $chatTitle
                lastSeenAt = $nowIso
            })
        }

        $rel = ".gitignore"
        $mtimeTicks = (Get-Item -LiteralPath $Ctx.GitignorePath).LastWriteTimeUtc.Ticks
        if (-not $ledger.files.PSObject.Properties[$rel]) {
            Set-ObjProp $ledger.files $rel ([PSCustomObject]@{
                editors                = [PSCustomObject]@{}
                lastKnownMtimeUtcTicks = $mtimeTicks
                lastKnownExists        = $true
            })
        } else {
            Set-ObjProp $ledger.files.$rel "lastKnownMtimeUtcTicks" $mtimeTicks
            Set-ObjProp $ledger.files.$rel "lastKnownExists" $true
            if (-not $ledger.files.$rel.editors) {
                Set-ObjProp $ledger.files.$rel "editors" ([PSCustomObject]@{})
            }
        }

        $edMap = $ledger.files.$rel.editors
        if ($edMap.PSObject.Properties[$cid]) {
            Set-ObjProp $edMap.$cid "lastEditedAt" $nowIso
            Set-ObjProp $edMap.$cid "tool" "gitignore_advisor"
        } else {
            Set-ObjProp $edMap $cid ([PSCustomObject]@{
                firstEditedAt = $nowIso
                lastEditedAt  = $nowIso
                tool          = "gitignore_advisor"
            })
        }

        $jsonStr = $ledger | ConvertTo-Json -Depth 10
        $tmp = "$($Ctx.LedgerPath).tmp." + ([System.Guid]::NewGuid().ToString().Substring(0, 6))
        [System.IO.File]::WriteAllText($tmp, $jsonStr, $script:Utf8NoBom)
        Move-Item -LiteralPath $tmp -Destination $Ctx.LedgerPath -Force
        return $true
    } finally {
        if ($acquired) {
            try { $mutex.ReleaseMutex() } catch {}
        }
        $mutex.Dispose()
    }
}

function Test-ExplicitPatternSafety([string]$token) {
    if ([string]::IsNullOrWhiteSpace($token)) {
        throw "Bos veya yalnizca bosluk iceren hedef deseni kabul edilmez."
    }
    if ($token -match '[\x00-\x1F\x7F]') {
        throw "Hedef deseni gecersiz kontrol veya satir sonu karakteri iceriyor."
    }
    $trimmed = $token.Trim()
    if ($trimmed -match '^[A-Za-z]:' -or $trimmed -match '^(\\\\|//)') {
        throw "Mutlak surucu veya ag (UNC) yolu .gitignore desenine eklenemez: '$trimmed'"
    }
    if ($trimmed -eq '..' -or $trimmed -match '(^|[\\/])\.\.([\\/]|$)') {
        throw "Ust dizin gecisi ('..') iceren yol guvenlik nedeniyle reddedildi: '$trimmed'"
    }
    if ($trimmed -eq '.' -or $trimmed -eq '/' -or $trimmed -eq '\') {
        throw "Gecersiz veya cok genis desen reddedildi: '$trimmed'"
    }
    if ($trimmed -match '[<>|"]') {
        throw "Hedef deseni gecersiz karakter iceriyor: '$trimmed'"
    }
}

function Invoke-GitignoreApply {
    param(
        [string]$RepoPath = "",
        [string[]]$Targets = @(),
        [switch]$All = $false,
        [switch]$Untrack = $false,
        [switch]$DryRun = $false,
        [int]$LargeFileMB = 10,
        [string]$ProfilesPath = "",
        [string]$ConversationId = ""
    )

    if (-not $All -and ($null -eq $Targets -or $Targets.Count -eq 0)) {
        throw "Uygulama icin -All veya en az bir -Targets degeri belirtilmelidir."
    }

    # Tum ham tokenlari atomik olarak onden dogrula
    $validatedTokens = [System.Collections.Generic.List[string]]::new()
    if (-not $All) {
        foreach ($rawTok in $Targets) {
            if ($null -eq $rawTok -or [string]::IsNullOrWhiteSpace($rawTok)) {
                throw "Hedef listesinde bos token bulundu; islem iptal edildi."
            }
            if ($rawTok -match '[\x00-\x1F\x7F]') {
                throw "Hedef token gecersiz kontrol veya satir sonu karakteri iceriyor; islem iptal edildi."
            }
            foreach ($part in ($rawTok -split ',')) {
                $pTrim = $part.Trim()
                if ([string]::IsNullOrEmpty($pTrim)) {
                    throw "Hedef listesinde bos virgul ogesi bulundu; islem iptal edildi."
                }
                $validatedTokens.Add($pTrim)
            }
        }
    }

    $ctx = Get-GitignoreAdvisorContext -repoPath $RepoPath
    $scan = Invoke-GitignoreScan -RepoPath $ctx.RepoRoot -LargeFileMB $LargeFileMB -ProfilesPath $ProfilesPath

    $recById = @{}
    $recByPattern = @{}
    foreach ($r in $scan.Recommendations) {
        $recById[[int]$r.id] = $r
        $recByPattern[$r.pattern.ToLowerInvariant()] = $r
    }

    $selectedEntries = [System.Collections.Generic.List[object]]::new()
    $selectedPatternSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    $addSelectedRec = {
        param($recObj)
        if (-not $selectedPatternSet.Contains($recObj.pattern)) {
            [void]$selectedPatternSet.Add($recObj.pattern)
            $selectedEntries.Add($recObj)
        }
    }

    $selectAllFlag = [bool]$All
    if (-not $selectAllFlag) {
        foreach ($tok in $validatedTokens) {
            if ($tok -ieq "all" -or $tok -ieq "hepsi") {
                $selectAllFlag = $true
                break
            }
        }
    }

    if ($selectAllFlag) {
        foreach ($r in $scan.Recommendations) {
            & $addSelectedRec $r
        }
    }

    if (-not $selectAllFlag) {
        $trackedAllCache = $null
        $cfgCache = $null
        foreach ($tok in $validatedTokens) {
            if ($tok -match '^\d+$') {
                $num = [int]$tok
                if (-not $recById.ContainsKey($num)) {
                    throw "Gecersiz oneri numarasi: $num (Mevcut aralik: 1-$($scan.Recommendations.Count))."
                }
                & $addSelectedRec $recById[$num]
            } elseif ($tok -match '^(\d+)-(\d+)$') {
                $startNum = [int]$Matches[1]
                $endNum = [int]$Matches[2]
                if ($startNum -lt 1 -or $endNum -lt $startNum -or $endNum -gt $scan.Recommendations.Count) {
                    throw "Gecersiz oneri araligi: '$tok' (Mevcut aralik: 1-$($scan.Recommendations.Count))."
                }
                for ($i = $startNum; $i -le $endNum; $i++) {
                    & $addSelectedRec $recById[$i]
                }
            } else {
                Test-ExplicitPatternSafety $tok
                $normTok = $tok.Trim().Replace('\', '/')
                while ($normTok.StartsWith("./")) { $normTok = $normTok.Substring(2) }
                $low = $normTok.ToLowerInvariant()

                if ($recByPattern.ContainsKey($low)) {
                    & $addSelectedRec $recByPattern[$low]
                } else {
                    if ($null -eq $cfgCache) {
                        $resolvedProfPath = Resolve-GitignoreProfilesPath -explicitPath $ProfilesPath -repoRoot $ctx.RepoRoot
                        $cfgCache = Read-Utf8JsonFile $resolvedProfPath
                    }
                    $protectedEx = if ($cfgCache) { ConvertTo-GitignoreArray $cfgCache.protectedExceptions } else { @() }
                    $matchedCompanions = [System.Collections.Generic.List[string]]::new()
                    $normCore = Get-NormalizedIgnoreCoreKey $normTok
                    if ($cfgCache -and $cfgCache.profiles) {
                        foreach ($prof in (ConvertTo-GitignoreArray $cfgCache.profiles)) {
                            foreach ($r in (ConvertTo-GitignoreArray $prof.rules)) {
                                $rPat = ([string]$r.pattern).Trim().Replace('\', '/')
                                $rCore = Get-NormalizedIgnoreCoreKey $rPat
                                if ($rPat -ieq $normTok -or (-not [string]::IsNullOrEmpty($normCore) -and $rCore -ieq $normCore)) {
                                    foreach ($ce in (ConvertTo-GitignoreArray $r.companionExceptions)) {
                                        $ceStr = ([string]$ce).Trim()
                                        if (-not [string]::IsNullOrWhiteSpace($ceStr) -and -not $matchedCompanions.Contains($ceStr)) {
                                            $matchedCompanions.Add($ceStr)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    $customTracked = @()
                    if ($ctx.IsGitRepo) {
                        if ($null -eq $trackedAllCache) {
                            $trackedAllCache = @(Get-GitTrackedFiles -RepoRoot $ctx.RepoRoot)
                        }
                        $customTracked = @(Get-TrackedMatchesForPattern `
                            -Pattern $normTok `
                            -CompanionExceptions ($matchedCompanions.ToArray()) `
                            -ProtectedExceptions $protectedEx `
                            -TrackedFiles $trackedAllCache)
                    }
                    $customObj = [PSCustomObject]@{
                        id                  = 0
                        pattern             = $normTok
                        category            = "Özel Kurallar"
                        level               = "recommended"
                        reason              = "Kullanıcı tarafından doğrudan belirtilen özel dışlama deseni."
                        onDisk              = $false
                        source              = "explicit"
                        alreadyTracked      = ($customTracked.Count -gt 0)
                        trackedCount        = $customTracked.Count
                        trackedSample       = @($customTracked | Select-Object -First 5)
                        trackedFiles        = @($customTracked)
                        companionExceptions = @($matchedCompanions.ToArray())
                        diskPaths           = @()
                    }
                    & $addSelectedRec $customObj
                }
            }
        }
    }

    # Secili kayitlarin takip edilen dosyalarini topla
    $trackedToUntrack = [System.Collections.Generic.List[string]]::new()
    $trackedSeen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $trackedWarnings = [System.Collections.Generic.List[object]]::new()

    foreach ($sel in $selectedEntries) {
        if ($sel.alreadyTracked -and $sel.trackedFiles) {
            $trackedWarnings.Add([PSCustomObject]@{
                pattern       = $sel.pattern
                trackedCount  = $sel.trackedCount
                trackedSample = @($sel.trackedSample)
            })
            foreach ($tf in $sel.trackedFiles) {
                if (-not [string]::IsNullOrWhiteSpace($tf) -and -not $trackedSeen.Contains($tf)) {
                    [void]$trackedSeen.Add($tf)
                    $trackedToUntrack.Add($tf)
                }
            }
        }
    }

    $effectiveCid = if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONVERSATION_ID)) {
        $env:VIGILES_CONVERSATION_ID.Trim()
    } else {
        $ConversationId.Trim()
    }

    if ($DryRun) {
        # DryRun: diske veya git indexine hicbir sey yazmadan ne eklenecegini hesapla
        $previewState = Get-ExistingIgnoreState -gitignorePath $ctx.GitignorePath -excludePath ""
        $wouldAdd = [System.Collections.Generic.List[string]]::new()
        foreach ($sel in $selectedEntries) {
            $pat = $sel.pattern
            if (-not (Test-PatternAlreadyInIgnoreState -ignoreState $previewState -pattern $pat)) {
                $wouldAdd.Add($pat)
                [void]$previewState.ExactPositive.Add($pat.TrimStart('/'))
                $ck = Get-NormalizedIgnoreCoreKey $pat
                if (-not [string]::IsNullOrEmpty($ck)) { [void]$previewState.NormPositive.Add($ck) }
                foreach ($ce in (ConvertTo-GitignoreArray $sel.companionExceptions)) {
                    $ceClean = ([string]$ce).Trim()
                    if (-not $ceClean.StartsWith("!")) { $ceClean = "!" + $ceClean }
                    if (-not $previewState.ExactNegations.Contains($ceClean)) {
                        $wouldAdd.Add($ceClean)
                        [void]$previewState.ExactNegations.Add($ceClean)
                    }
                }
            }
        }

        return [PSCustomObject]@{
            DryRun              = $true
            IsGitRepo           = $ctx.IsGitRepo
            RepoRoot            = $ctx.RepoRoot
            GitignorePath       = $ctx.GitignorePath
            AddedCount          = $wouldAdd.Count
            AddedPatterns       = @($wouldAdd.ToArray())
            UntrackRequested    = [bool]$Untrack
            UntrackedCount      = if ($Untrack -and $ctx.IsGitRepo) { $trackedToUntrack.Count } else { 0 }
            UntrackedFiles      = if ($Untrack -and $ctx.IsGitRepo) { @($trackedToUntrack.ToArray()) } else { @() }
            TrackedWarnings     = if (-not $Untrack) { @($trackedWarnings.ToArray()) } else { @() }
            LedgerRegistered    = $false
        }
    }

    $addRes = Add-GitignoreEntries -RepoRoot $ctx.RepoRoot -Entries ($selectedEntries.ToArray())

    $ledgerRegistered = $false
    if ($ctx.IsGitRepo -and -not [string]::IsNullOrWhiteSpace($effectiveCid) -and $addRes.AddedCount -gt 0) {
        $ledgerRegistered = Register-GitignoreInLedger -Ctx $ctx -ConversationId $effectiveCid
    }

    $untrackedCount = 0
    $untrackedDone = @()
    if ($Untrack -and $ctx.IsGitRepo -and $trackedToUntrack.Count -gt 0) {
        $tmpSpec = [System.IO.Path]::GetTempFileName()
        try {
            $nulPayload = ($trackedToUntrack.ToArray() -join [char]0) + [char]0
            [System.IO.File]::WriteAllText($tmpSpec, $nulPayload, $script:Utf8NoBom)
            $rmRes = Invoke-GitInDir -WorkingDir $ctx.RepoRoot -GitArgs @("rm", "-r", "--cached", "--ignore-unmatch", "--pathspec-from-file=$tmpSpec", "--pathspec-file-nul")
            if ($rmRes.ExitCode -ne 0) {
                throw "git rm --cached basarisiz oldu: $($rmRes.StdErr.Trim())"
            }
            $untrackedDone = @($trackedToUntrack.ToArray())
            $untrackedCount = $untrackedDone.Count
        } finally {
            Remove-Item -LiteralPath $tmpSpec -Force -ErrorAction SilentlyContinue
        }
    }

    return [PSCustomObject]@{
        DryRun              = $false
        IsGitRepo           = $ctx.IsGitRepo
        RepoRoot            = $ctx.RepoRoot
        GitignorePath       = $addRes.GitignorePath
        AddedCount          = $addRes.AddedCount
        AddedPatterns       = @($addRes.AddedPatterns)
        UntrackRequested    = [bool]$Untrack
        UntrackedCount      = $untrackedCount
        UntrackedFiles      = $untrackedDone
        TrackedWarnings     = if (-not $Untrack) { @($trackedWarnings.ToArray()) } else { @() }
        LedgerRegistered    = $ledgerRegistered
    }
}

# --- INSAN DOSTU CIKTI FORMATLAYICILAR ---

function Write-ScanHumanReport($scan) {
    Write-Host ""
    Write-Host "==========================================================" -ForegroundColor Cyan
    Write-Host "VIGILES GITIGNORE DANISMANI - TARAMA RAPORU" -ForegroundColor Yellow
    Write-Host "==========================================================" -ForegroundColor Cyan
    Write-Host ("Depo Koku     : {0}" -f $scan.RepoRoot) -ForegroundColor Gray
    Write-Host ("Git Deposu    : {0}" -f $(if ($scan.IsGitRepo) { "Evet" } else { "Hayir (Yerel klasor modu)" })) -ForegroundColor Gray
    Write-Host (".gitignore    : {0}" -f $(if ($scan.GitignoreExists) { "Mevcut" } else { "Yok (olusturulacak)" })) -ForegroundColor Gray

    if ($scan.DetectedStacks.Count -gt 0) {
        $stackNames = ($scan.DetectedStacks | ForEach-Object { $_.name }) -join ", "
        Write-Host ("Tespit Edilen : {0}" -f $stackNames) -ForegroundColor Green
    } else {
        Write-Host "Tespit Edilen : Ozel yigin bulunamadi (Genel/Vigiles kurallari degerlendirildi)" -ForegroundColor Gray
    }

    Write-Host ("Ozet          : Toplam {0} oneri (Kesin: {1}, Onerilen: {2}, Istege Bagli: {3}, Diskte: {4})" -f `
        $scan.Summary.TotalCount, $scan.Summary.CriticalCount, $scan.Summary.RecommendedCount, $scan.Summary.OptionalCount, $scan.Summary.OnDiskCount) -ForegroundColor White

    if ($scan.Recommendations.Count -eq 0) {
        Write-Host ""
        Write-Host "[TAMAM] Eksik .gitignore kurali tespit edilmedi." -ForegroundColor Green
        Write-Host ""
        return
    }

    Write-Host ""
    Write-Host ("{0,-4} {1,-26} {2,-13} {3,-24} {4}" -f "#", "Desen", "Seviye", "Durum", "Neden?") -ForegroundColor Cyan
    Write-Host ("-" * 96) -ForegroundColor DarkGray

    foreach ($rec in $scan.Recommendations) {
        $lvlTr = switch ($rec.level) {
            "critical"    { "Kesin" }
            "recommended" { "Onerilen" }
            default       { "Istege Bagli" }
        }
        $statusParts = [System.Collections.Generic.List[string]]::new()
        $statusParts.Add($(if ($rec.onDisk) { "Diskte Var" } else { "Teknoloji Tahmini" }))
        if ($rec.alreadyTracked) {
            $statusParts.Add("[! GIT TAKIBINDE]")
        }
        $statusStr = $statusParts.ToArray() -join " | "

        $color = if ($rec.alreadyTracked) { "Red" } elseif ($rec.level -eq "critical") { "Yellow" } elseif ($rec.onDisk) { "White" } else { "Gray" }
        Write-Host ("{0,-4} {1,-26} {2,-13} {3,-24} {4}" -f $rec.id, $rec.pattern, $lvlTr, $statusStr, $rec.reason) -ForegroundColor $color
    }

    if ($scan.TrackedWarningCount -gt 0) {
        Write-Host ""
        Write-Host "[! GIT TAKIBINDE] Uyarisi Olan Kurallar:" -ForegroundColor Red
        foreach ($rec in $scan.Recommendations) {
            if (-not $rec.alreadyTracked) { continue }
            $sampleStr = ($rec.trackedSample -join ", ")
            Write-Host ("  - #{0} ({1}): {2} dosya zaten Git takibinde -> {3}" -f $rec.id, $rec.pattern, $rec.trackedCount, $sampleStr) -ForegroundColor Red
        }
        Write-Host "  Not: .gitignore'a eklemek takip edilen dosyalari otomatik cikarmaz." -ForegroundColor DarkYellow
        Write-Host "       Yerel dosyalari SILMEDEN yalnizca Git takibinden cikarmak icin -Untrack ekleyin." -ForegroundColor DarkYellow
    }

    Write-Host ""
    Write-Host "Uygulama Ornekleri:" -ForegroundColor Cyan
    Write-Host "  Secili numaralari ekle : -Action Apply -Targets `"1,2,4`"" -ForegroundColor Gray
    Write-Host "  Tumunu ekle            : -Action Apply -All" -ForegroundColor Gray
    Write-Host "  Onizleme (Dry-Run)     : -Action Apply -Targets `"1,2`" -DryRun" -ForegroundColor Gray
    Write-Host ""
}

function Write-ApplyHumanReport($res) {
    Write-Host ""
    if ($res.DryRun) {
        Write-Host "[DRY-RUN] .gitignore dosyasi degistirilmedi." -ForegroundColor Yellow
    } else {
        Write-Host "[TAMAM] .gitignore guncellendi." -ForegroundColor Green
    }
    Write-Host ("Hedef Dosya : {0}" -f $res.GitignorePath) -ForegroundColor Gray
    Write-Host ("Eklenen ({0}) : {1}" -f $res.AddedCount, $(if ($res.AddedCount -gt 0) { $res.AddedPatterns -join ", " } else { "(Yeni kural yok)" })) -ForegroundColor White

    if ($res.UntrackedCount -gt 0) {
        Write-Host ("Git Takibinden Cikarilan ({0}): {1}" -f $res.UntrackedCount, (($res.UntrackedFiles | Select-Object -First 10) -join ", ")) -ForegroundColor Cyan
        Write-Host "  (Yerel dosyalar diskte guvenle korundu.)" -ForegroundColor Gray
    }
    if ($res.TrackedWarnings.Count -gt 0) {
        Write-Host "[! GIT TAKIBINDE] Secilen bazi desenler halen Git tarafindan izleniyor:" -ForegroundColor Red
        foreach ($w in $res.TrackedWarnings) {
            Write-Host ("  - {0} ({1} dosya): {2}" -f $w.pattern, $w.trackedCount, ($w.trackedSample -join ", ")) -ForegroundColor Red
        }
        Write-Host "  Yerel dosyalari silmeden takipten cikarmak icin komutu -Untrack ile tekrar calistirin." -ForegroundColor DarkYellow
    }
    Write-Host ""
}

# --- CLI GIRIS NOKTASI (DOT-SOURCE EDILEBILIR YAPI) ---

if ($MyInvocation.InvocationName -ne '.') {
    try {
        [Console]::OutputEncoding = $script:Utf8NoBom
        [Console]::InputEncoding = $script:Utf8NoBom
    } catch {}
    $OutputEncoding = $script:Utf8NoBom

    try {
        if ($Action -eq "Scan") {
            $scanRes = Invoke-GitignoreScan -RepoPath $RepoPath -LargeFileMB $LargeFileMB -ProfilesPath $ProfilesPath
            if ($Json) {
                Write-Output ($scanRes | ConvertTo-Json -Depth 6)
            } else {
                Write-ScanHumanReport $scanRes
            }
        } elseif ($Action -eq "Apply") {
            $applyRes = Invoke-GitignoreApply -RepoPath $RepoPath -Targets $Targets -All:$All -Untrack:$Untrack -DryRun:$DryRun -LargeFileMB $LargeFileMB -ProfilesPath $ProfilesPath -ConversationId $ConversationId
            if ($Json) {
                Write-Output ($applyRes | ConvertTo-Json -Depth 6)
            } else {
                Write-ApplyHumanReport $applyRes
            }
        }
        exit 0
    } catch {
        $errMsg = $_.Exception.Message
        if ($Json) {
            $errObj = [PSCustomObject]@{
                error   = $true
                message = $errMsg
            }
            Write-Output ($errObj | ConvertTo-Json -Depth 4)
        } else {
            Write-Host "[HATA]: $errMsg" -ForegroundColor Red
        }
        exit 1
    }
}
