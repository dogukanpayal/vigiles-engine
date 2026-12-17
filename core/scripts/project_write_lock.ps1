# core/scripts/project_write_lock.ps1
# Vigiles Engine - Proje Basina Tek Yazici Kuyrugu, Alt Ajan Paylasimi & Evrensel Zero Auto-Git Kancasi
# Worktree/merge/push olmadan ayni projede tek aktif yazici, schedule sirasi ve 3dk/1dk ask_question eskalasyonu saglar.

param(
    [ValidateSet("", "Status", "Takeover", "ResetWait", "LeaveQueue", "Release")]
    [string]$Action = "",
    [string]$WorkspacePath = "",
    [string]$ConversationId = "",
    [switch]$Json = $false
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-HookAllow([string]$hookEventName = "PreToolUse", [string]$overwriteCmd = $null) {
    if ($hookEventName -eq "PreToolUse") {
        if (-not [string]::IsNullOrWhiteSpace($overwriteCmd)) {
            $obj = @{
                decision  = "allow"
                overwrite = @{
                    CommandLine = $overwriteCmd
                }
            }
            Write-Output ($obj | ConvertTo-Json -Depth 4 -Compress)
        } else {
            Write-Output '{"decision":"allow"}'
        }
    } else {
        Write-Output '{}'
    }
    exit 0
}

function Write-HookDeny([string]$reasonText) {
    $obj = @{
        decision = "deny"
        reason   = $reasonText
    }
    Write-Output ($obj | ConvertTo-Json -Depth 4 -Compress)
    exit 0
}

function ConvertTo-LockArray($val) {
    if ($null -eq $val) { return @() }
    if ($val -is [System.Array]) { return $val }
    if ($val -is [System.Collections.IEnumerable] -and -not ($val -is [string])) {
        $list = @()
        foreach ($x in $val) { $list += $x }
        return $list
    }
    return @($val)
}

function Get-ConfigRoot {
    if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONFIG_DIR)) {
        return $env:VIGILES_CONFIG_DIR.Trim()
    }
    return (Join-Path $HOME ".gemini\config")
}

function Get-EnvInt([string]$name, [int]$defaultVal, [int]$minVal = 1) {
    $raw = [Environment]::GetEnvironmentVariable($name)
    if (-not [string]::IsNullOrWhiteSpace($raw) -and $raw.Trim() -match '^\d+$') {
        $v = [int]$raw.Trim()
        if ($v -ge $minVal) { return $v }
    }
    return $defaultVal
}

function Normalize-FullWinPath([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return "" }
    $clean = $p.Trim().Trim('"', "'").Replace('/', '\')
    try {
        return [System.IO.Path]::GetFullPath($clean).TrimEnd('\')
    } catch {
        return $clean.TrimEnd('\')
    }
}

function Test-IsPathUnderDir([string]$candidatePath, [string]$dirPath) {
    if ([string]::IsNullOrWhiteSpace($candidatePath) -or [string]::IsNullOrWhiteSpace($dirPath)) { return $false }
    $c = Normalize-FullWinPath $candidatePath
    $d = Normalize-FullWinPath $dirPath
    if ([string]::IsNullOrWhiteSpace($c) -or [string]::IsNullOrWhiteSpace($d)) { return $false }
    return ($c.Equals($d, [System.StringComparison]::OrdinalIgnoreCase) -or
            $c.StartsWith($d + "\", [System.StringComparison]::OrdinalIgnoreCase))
}

function Get-Sha256Short([string]$text, [int]$len = 16) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($text.ToLowerInvariant())
        $hash = $sha.ComputeHash($bytes)
        return ([BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant().Substring(0, $len)
    } finally {
        $sha.Dispose()
    }
}

function Find-GitRepoRootForPath([string]$probePath) {
    if ([string]::IsNullOrWhiteSpace($probePath)) { return "" }
    $norm = Normalize-FullWinPath $probePath
    if ([string]::IsNullOrWhiteSpace($norm)) { return "" }

    $dir = if (Test-Path -LiteralPath $norm -PathType Container) { $norm } else { Split-Path -Parent $norm }
    while (-not [string]::IsNullOrWhiteSpace($dir)) {
        $dotGit = Join-Path $dir ".git"
        if (Test-Path -LiteralPath $dotGit) {
            return (Normalize-FullWinPath $dir)
        }
        $parent = Split-Path -Parent $dir
        if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $dir) { break }
        $dir = $parent
    }
    return ""
}

function Test-IsExemptArtifactPath([string]$fullPath, [string]$artifactDir) {
    if ([string]::IsNullOrWhiteSpace($fullPath)) { return $false }
    if (-not [string]::IsNullOrWhiteSpace($artifactDir) -and (Test-IsPathUnderDir $fullPath $artifactDir)) {
        return $true
    }
    $brainRoot = Join-Path $HOME ".gemini\antigravity\brain"
    if (Test-IsPathUnderDir $fullPath $brainRoot) {
        return $true
    }
    return $false
}

function Resolve-ProjectRootForFile([string]$rawTarget, [string]$cwd, [string[]]$workspacePaths, [string]$artifactDir) {
    if ([string]::IsNullOrWhiteSpace($rawTarget)) { return "" }
    $probe = $rawTarget.Trim().Trim('"', "'")
    if (-not [System.IO.Path]::IsPathRooted($probe)) {
        $baseDir = if (-not [string]::IsNullOrWhiteSpace($cwd)) { $cwd } elseif ($workspacePaths -and $workspacePaths.Count -gt 0) { [string]$workspacePaths[0] } else { "" }
        if ([string]::IsNullOrWhiteSpace($baseDir)) { return "" }
        $probe = Join-Path $baseDir $probe
    }
    $fullTarget = Normalize-FullWinPath $probe
    if ([string]::IsNullOrWhiteSpace($fullTarget)) { return "" }

    if (Test-IsExemptArtifactPath -fullPath $fullTarget -artifactDir $artifactDir) {
        return ""
    }

    $gitRoot = Find-GitRepoRootForPath $fullTarget
    if (-not [string]::IsNullOrWhiteSpace($gitRoot)) {
        return $gitRoot
    }

    if ($workspacePaths) {
        foreach ($wp in $workspacePaths) {
            if ([string]::IsNullOrWhiteSpace($wp)) { continue }
            $normWp = Normalize-FullWinPath $wp
            if (Test-IsPathUnderDir $fullTarget $normWp) {
                return $normWp
            }
        }
    }

    return ""
}

function Resolve-ProjectRootForCommand([string]$cwd, [string[]]$workspacePaths) {
    $effectiveCwd = ""
    if (-not [string]::IsNullOrWhiteSpace($cwd)) {
        $effectiveCwd = Normalize-FullWinPath $cwd
    } elseif ($workspacePaths -and $workspacePaths.Count -gt 0) {
        $effectiveCwd = Normalize-FullWinPath ([string]$workspacePaths[0])
    }

    if (-not [string]::IsNullOrWhiteSpace($effectiveCwd)) {
        $gitRoot = Find-GitRepoRootForPath $effectiveCwd
        if (-not [string]::IsNullOrWhiteSpace($gitRoot)) {
            return $gitRoot
        }
        if ($workspacePaths) {
            foreach ($wp in $workspacePaths) {
                if ([string]::IsNullOrWhiteSpace($wp)) { continue }
                $normWp = Normalize-FullWinPath $wp
                if (Test-IsPathUnderDir $effectiveCwd $normWp) {
                    return $normWp
                }
            }
        }
        return $effectiveCwd
    }

    if ($workspacePaths -and $workspacePaths.Count -gt 0) {
        return (Normalize-FullWinPath ([string]$workspacePaths[0]))
    }
    return ""
}

function Extract-FilePathsFromToolCall([string]$toolName, $toolArgs) {
    $paths = [System.Collections.Generic.List[string]]::new()
    if (-not $toolArgs) { return @() }

    foreach ($prop in @("Path", "path", "TargetFile", "targetFile", "file_path", "NotebookPath", "notebookPath")) {
        if ($toolArgs.PSObject.Properties[$prop]) {
            $val = [string]$toolArgs.$prop
            if (-not [string]::IsNullOrWhiteSpace($val)) { $paths.Add($val) }
        }
    }

    if ($toolName -eq "apply_patch") {
        $patchText = ""
        foreach ($pProp in @("Patch", "patch", "Input", "input", "Content", "content")) {
            if ($toolArgs.PSObject.Properties[$pProp] -and $toolArgs.$pProp) {
                $patchText = [string]$toolArgs.$pProp
                break
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($patchText)) {
            foreach ($line in ($patchText -split "`r?`n")) {
                if ($line -match '^\*\*\*\s+(?:Update|Add|Delete)\s+File:\s*(.+)$') {
                    $paths.Add($matches[1].Trim())
                }
            }
        }
    }

    return @($paths.ToArray())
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

function Test-IsPureTestRunner($cmdAst, [string]$cmd) {
    $testScriptRx = '^(?i)(Test-|Chaos-|Scenario-|Run-MasterVerification).*\.ps1$'
    $hasChainTokens = ($cmd -match '[;&|\r\n]')
    if ($cmdAst) {
        $allCmdNodes = @($cmdAst.FindAll({ param($n) $n.GetType().Name -eq "CommandAst" }, $true))
        if (-not $hasChainTokens -and $allCmdNodes.Count -eq 1) {
            $cn0 = $allCmdNodes[0]
            $rn0 = $cn0.GetCommandName()
            if (-not [string]::IsNullOrWhiteSpace($rn0)) {
                $lf0 = [System.IO.Path]::GetFileName($rn0.Trim('"', "'"))
                if ($lf0 -match $testScriptRx) { return $true }
                if ($lf0 -match '^(?i)(powershell|pwsh)(\.exe)?$') {
                    $elems0 = $cn0.CommandElements
                    for ($ei = 1; $ei -lt $elems0.Count; $ei++) {
                        if ($elems0[$ei].Extent.Text -match '^(?i)-File$' -and ($ei + 1) -lt $elems0.Count) {
                            $sfLeaf0 = [System.IO.Path]::GetFileName($elems0[$ei + 1].Extent.Text.Trim('"', "'"))
                            if ($sfLeaf0 -match $testScriptRx) { return $true }
                            break
                        }
                    }
                }
            }
        }
        return $false
    }
    return ($cmd -match '^\s*(?:powershell(?:\.exe)?\s+(?:[^;&|\r\n]*?-File\s+["'']?)?)?(?:[^;&|\r\n]*[\\/])?(?:Test-|Chaos-|Scenario-|Run-MasterVerification)[^;&|\r\n]*\.ps1(?:\s|$|["''])')
}

function Test-IsDirectLockInvocation($cmdAst, [string]$cmd) {
    $hasChainTokens = ($cmd -match '[;&|\r\n]')
    if ($cmdAst -and -not $hasChainTokens) {
        $allCmdNodes = @($cmdAst.FindAll({ param($n) $n.GetType().Name -eq "CommandAst" }, $true))
        if ($allCmdNodes.Count -eq 1) {
            $cn = $allCmdNodes[0]
            $rn = $cn.GetCommandName()
            if (-not [string]::IsNullOrWhiteSpace($rn)) {
                $lf = [System.IO.Path]::GetFileName($rn.Trim('"', "'"))
                if ($lf -match '^(?i)project_write_lock\.ps1$') { return $true }
                if ($lf -match '^(?i)(powershell|pwsh)(\.exe)?$') {
                    $elems = $cn.CommandElements
                    for ($ei = 1; $ei -lt $elems.Count; $ei++) {
                        if ($elems[$ei].Extent.Text -match '^(?i)-File$' -and ($ei + 1) -lt $elems.Count) {
                            $sfLeaf = [System.IO.Path]::GetFileName($elems[$ei + 1].Extent.Text.Trim('"', "'"))
                            if ($sfLeaf -match '^(?i)project_write_lock\.ps1$') { return $true }
                            if ($sfLeaf.StartsWith('$') -and ($cmd -match '\bproject_write_lock\.ps1\b')) { return $true }
                            break
                        }
                    }
                }
            }
        }
    }
    return $false
}

function Get-SafeLeafName([string]$raw) {
    if ([string]::IsNullOrWhiteSpace($raw)) { return "" }
    $clean = $raw.Trim().Trim('"', "'")
    $parts = $clean -split '[\\/]'
    for ($i = $parts.Length - 1; $i -ge 0; $i--) {
        if (-not [string]::IsNullOrWhiteSpace($parts[$i])) {
            return $parts[$i]
        }
    }
    return ""
}

function Normalize-GitDirHint([string]$gitDirVal) {
    if ([string]::IsNullOrWhiteSpace($gitDirVal)) { return "" }
    $g = $gitDirVal.Trim().Trim('"', "'").TrimEnd('\', '/')
    if ($g -match '(?i)(^|[\\/])\.git$') {
        $parent = Split-Path -Parent $g
        if (-not [string]::IsNullOrWhiteSpace($parent)) { return $parent }
    }
    return $g
}

function Test-IsPushTurn([string]$rawUserInput) {
    if ([string]::IsNullOrWhiteSpace($rawUserInput)) { return $false }
    return ($rawUserInput -match '^\s*/push(\s|$)')
}

function Get-AstElementString($elem) {
    if (-not $elem) { return "" }
    $tName = $elem.GetType().Name
    if ($tName -in @("StringConstantExpressionAst", "ConstantExpressionAst")) {
        return [string]$elem.Value
    }
    if ($tName -eq "ExpandableStringExpressionAst" -and (-not $elem.NestedExpressions -or $elem.NestedExpressions.Count -eq 0)) {
        return [string]$elem.Value
    }
    return ([string]$elem.Extent.Text).Trim('"', "'")
}

function Expand-AstArgValues($elem) {
    $vals = [System.Collections.Generic.List[string]]::new()
    if (-not $elem) { return @() }
    $tName = $elem.GetType().Name
    if ($tName -eq "ArrayLiteralAst") {
        foreach ($sub in $elem.Elements) {
            foreach ($v in (Expand-AstArgValues $sub)) { $vals.Add($v) }
        }
        return @($vals.ToArray())
    }
    if ($tName -eq "ArrayExpressionAst" -and $elem.SubExpression) {
        $subNodes = $elem.SubExpression.FindAll({
            param($n)
            $n.GetType().Name -in @("StringConstantExpressionAst", "ConstantExpressionAst", "ExpandableStringExpressionAst")
        }, $true)
        foreach ($sn in $subNodes) {
            $s = Get-AstElementString $sn
            if (-not [string]::IsNullOrWhiteSpace($s)) { $vals.Add($s) }
        }
        return @($vals.ToArray())
    }
    $sVal = Get-AstElementString $elem
    if (-not [string]::IsNullOrWhiteSpace($sVal)) { $vals.Add($sVal) }
    return @($vals.ToArray())
}

function Parse-GitArgsFromRawSegment([string]$segmentText) {
    $tokens = [System.Collections.Generic.List[string]]::new()
    if ([string]::IsNullOrWhiteSpace($segmentText)) { return @() }
    $rx = [regex]::Matches($segmentText, '"([^"]*)"|''([^'']*)''|(\S+)')
    foreach ($m in $rx) {
        if ($m.Groups[1].Success) { $tokens.Add($m.Groups[1].Value) }
        elseif ($m.Groups[2].Success) { $tokens.Add($m.Groups[2].Value) }
        elseif ($m.Groups[3].Success) { $tokens.Add($m.Groups[3].Value) }
    }
    return @($tokens.ToArray())
}

function Parse-GitTokenListToMutation([string[]]$toks, [string]$rawSeg) {
    if (-not $toks -or $toks.Count -eq 0) { return $null }
    $repoHint = ""
    $workTreeHint = ""
    $gitDirHint = ""
    $verb = ""
    $rest = [System.Collections.Generic.List[string]]::new()
    $foundVerb = $false
    for ($i = 0; $i -lt $toks.Count; $i++) {
        $tk = [string]$toks[$i]
        if (-not $foundVerb) {
            if ($tk.StartsWith("-")) {
                if ($tk -ceq "-C" -and ($i + 1) -lt $toks.Count) {
                    $repoHint = [string]$toks[$i + 1]
                    $i++
                    continue
                }
                if ($tk -clike "-C*" -and $tk.Length -gt 2) {
                    $repoHint = $tk.Substring(2)
                    continue
                }
                if ($tk -eq "--work-tree" -and ($i + 1) -lt $toks.Count) {
                    $workTreeHint = [string]$toks[$i + 1]
                    $i++
                    continue
                }
                if ($tk -like "--work-tree=*") {
                    $workTreeHint = $tk.Substring(12)
                    continue
                }
                if ($tk -eq "--git-dir" -and ($i + 1) -lt $toks.Count) {
                    $gitDirHint = Normalize-GitDirHint ([string]$toks[$i + 1])
                    $i++
                    continue
                }
                if ($tk -like "--git-dir=*") {
                    $gitDirHint = Normalize-GitDirHint ($tk.Substring(10))
                    continue
                }
                if ($tk -in @("-c", "--namespace", "--config-env", "--super-prefix")) {
                    $i++
                }
                continue
            }
            $verb = $tk.ToLowerInvariant()
            $foundVerb = $true
        } else {
            $rest.Add($tk)
        }
    }
    if ($verb -in @("add", "commit", "push")) {
        $effectiveHint = if (-not [string]::IsNullOrWhiteSpace($workTreeHint)) {
            $workTreeHint
        } elseif (-not [string]::IsNullOrWhiteSpace($repoHint)) {
            $repoHint
        } else {
            $gitDirHint
        }
        return [PSCustomObject]@{
            Verb     = $verb
            Args     = @($rest.ToArray())
            RepoHint = $effectiveHint
            RawText  = $rawSeg
        }
    }
    return $null
}

function Extract-GitMutationsFromText([string]$textSnippet, [System.Collections.Generic.List[object]]$collector) {
    if ([string]::IsNullOrWhiteSpace($textSnippet)) { return }
    $segments = $textSnippet -split '[;&|\r\n]+'
    foreach ($seg in $segments) {
        $s = $seg.Trim()
        if ([string]::IsNullOrWhiteSpace($s)) { continue }
        $s = $s -replace '^(?:[\(\)@\s]|(?i)\bcall\b|&)+', ''
        $s = $s.TrimEnd(')', ' ')
        if ([string]::IsNullOrWhiteSpace($s)) { continue }
        if ($s -match '^(?i)(?:["'']?[^"''\s]*[\\/])?git(?:\.exe)?["'']?\s+(.+)$') {
            $argStr = $matches[1]
            $toks = @(Parse-GitArgsFromRawSegment $argStr)
            $mut = Parse-GitTokenListToMutation -toks $toks -rawSeg $s
            if ($null -ne $mut) {
                $collector.Add($mut)
            }
        }
    }
}

function Invoke-NestedGitScan([string]$innerText, [int]$depth, [System.Collections.Generic.List[object]]$collector) {
    if ([string]::IsNullOrWhiteSpace($innerText) -or $depth -gt 4) { return }
    $innerErrs = $null
    $innerAst = $null
    try {
        $innerAst = [System.Management.Automation.Language.Parser]::ParseInput($innerText, [ref]$null, [ref]$innerErrs)
    } catch {}
    $innerValid = ($null -ne $innerAst -and (-not $innerErrs -or $innerErrs.Count -eq 0))
    $nested = @(Get-GitMutationCommands -cmdAst $(if ($innerValid) { $innerAst } else { $null }) -cmd $innerText -depth ($depth + 1))
    if ($nested.Count -gt 0) {
        foreach ($nItem in $nested) { $collector.Add($nItem) }
    } elseif (-not $innerValid) {
        Extract-GitMutationsFromText -textSnippet $innerText -collector $collector
    }
}

function Get-GitMutationCommands($cmdAst, [string]$cmd, [int]$depth = 0) {
    $results = [System.Collections.Generic.List[object]]::new()
    if ($depth -gt 4) { return @() }

    if ($cmdAst) {
        $cmdNodes = $cmdAst.FindAll({ param($n) $n.GetType().Name -eq "CommandAst" }, $true)
        foreach ($cn in $cmdNodes) {
            $rawName = $cn.GetCommandName()
            $elems = $cn.CommandElements
            if ([string]::IsNullOrWhiteSpace($rawName) -and $elems.Count -ge 1) {
                if ($elems[0].PSObject.Properties["Value"]) {
                    $rawName = [string]$elems[0].Value
                }
            }
            if ([string]::IsNullOrWhiteSpace($rawName)) { continue }
            $leafCmd = (Get-SafeLeafName $rawName).ToLowerInvariant()

            if ($leafCmd -in @("git", "git.exe")) {
                $tokList = [System.Collections.Generic.List[string]]::new()
                for ($idx = 1; $idx -lt $elems.Count; $idx++) {
                    $piece = Get-AstElementString $elems[$idx]
                    while (($idx + 1) -lt $elems.Count -and
                           $elems[$idx].Extent.EndOffset -eq $elems[$idx + 1].Extent.StartOffset) {
                        $idx++
                        $piece += (Get-AstElementString $elems[$idx])
                    }
                    $tokList.Add($piece)
                }
                $mut = Parse-GitTokenListToMutation -toks $tokList.ToArray() -rawSeg $cn.Extent.Text
                if ($null -ne $mut) {
                    $results.Add($mut)
                }
            } elseif ($leafCmd -in @("cmd", "cmd.exe")) {
                $innerChunks = [System.Collections.Generic.List[string]]::new()
                for ($ci = 1; $ci -lt $elems.Count; $ci++) {
                    $argVal = Get-AstElementString $elems[$ci]
                    if ($argVal -match '^(?i)/[ck]$' -and ($ci + 1) -lt $elems.Count) {
                        $tailParts = @()
                        for ($tj = $ci + 1; $tj -lt $elems.Count; $tj++) {
                            $tailParts += (Get-AstElementString $elems[$tj])
                        }
                        $innerChunks.Add(($tailParts -join " "))
                        break
                    } elseif ($argVal -match '^(?i)/[ck](.+)$') {
                        $firstPart = $matches[1].Trim().Trim('"', "'")
                        $tailParts = @($firstPart)
                        for ($tj = $ci + 1; $tj -lt $elems.Count; $tj++) {
                            $tailParts += (Get-AstElementString $elems[$tj])
                        }
                        $innerChunks.Add(($tailParts -join " "))
                        break
                    }
                }
                if ($innerChunks.Count -eq 0) {
                    $innerChunks.Add($cn.Extent.Text)
                }
                foreach ($chunk in $innerChunks) {
                    Extract-GitMutationsFromText -textSnippet $chunk -collector $results
                }
            } elseif ($leafCmd -in @("powershell", "powershell.exe", "pwsh", "pwsh.exe")) {
                $psValueFlags = @("executionpolicy", "windowstyle", "outputformat", "inputformat", "version", "configurationname", "workingdirectory", "settingsfile", "custompipename")
                $psValueAliases = @("ep", "ex", "w", "of", "if", "v", "wd")
                $psSwitchFlags = @("noprofile", "nologo", "noninteractive", "sta", "mta", "noexit", "login", "help")
                $psSwitchAliases = @("nop", "nol", "noni", "noe", "l", "h", "?")
                $isFileMode = $false
                $handledPs = $false

                for ($pi = 1; $pi -lt $elems.Count; $pi++) {
                    $el = $elems[$pi]
                    $isParam = $false
                    $pName = ""
                    $pInline = $null

                    if ($el.GetType().Name -eq "CommandParameterAst") {
                        $isParam = $true
                        $pName = ([string]$el.ParameterName).ToLowerInvariant()
                        if ($null -ne $el.Argument) {
                            $pInline = Get-AstElementString $el.Argument
                        }
                    } else {
                        $rawTok = Get-AstElementString $el
                        if ($rawTok -match '^[-/]([a-zA-Z?]+)(?::(.*))?$') {
                            $isParam = $true
                            $pName = $matches[1].ToLowerInvariant()
                            if ($matches[2] -ne $null -and $rawTok.Contains(':')) {
                                $pInline = $matches[2].Trim('"', "'")
                            }
                        }
                    }

                    if ($isParam) {
                        if ($pName -eq "ec" -or ($pName -match '^e[a-z]*$' -and "encodedcommand".StartsWith($pName) -and $pName -ne "ep" -and $pName -ne "ex")) {
                            $b64 = if (-not [string]::IsNullOrWhiteSpace($pInline)) { $pInline } elseif (($pi + 1) -lt $elems.Count) { Get-AstElementString $elems[$pi + 1] } else { "" }
                            if (-not [string]::IsNullOrWhiteSpace($b64)) {
                                try {
                                    $decoded = [System.Text.Encoding]::Unicode.GetString([System.Convert]::FromBase64String($b64))
                                    Invoke-NestedGitScan -innerText $decoded -depth $depth -collector $results
                                } catch {}
                            }
                            $handledPs = $true
                            break
                        }

                        if ($pName -match '^c[a-z]*$' -and "command".StartsWith($pName)) {
                            $cmdParts = [System.Collections.Generic.List[string]]::new()
                            if (-not [string]::IsNullOrWhiteSpace($pInline)) { $cmdParts.Add($pInline) }
                            for ($pj = $pi + 1; $pj -lt $elems.Count; $pj++) {
                                $cmdParts.Add((Get-AstElementString $elems[$pj]))
                            }
                            $innerCmd = ($cmdParts.ToArray() -join " ").Trim()
                            Invoke-NestedGitScan -innerText $innerCmd -depth $depth -collector $results
                            $handledPs = $true
                            break
                        }

                        if ($pName -match '^f[a-z]*$' -and "file".StartsWith($pName)) {
                            $isFileMode = $true
                            $handledPs = $true
                            break
                        }

                        $matchedSwitch = $false
                        if ($pName -in $psSwitchAliases) { $matchedSwitch = $true }
                        else {
                            foreach ($sf in $psSwitchFlags) {
                                if ($sf.StartsWith($pName)) { $matchedSwitch = $true; break }
                            }
                        }
                        if ($matchedSwitch) { continue }

                        $matchedVal = $false
                        if ($pName -in $psValueAliases) { $matchedVal = $true }
                        else {
                            foreach ($vf in $psValueFlags) {
                                if ($vf.StartsWith($pName)) { $matchedVal = $true; break }
                            }
                        }
                        if ($matchedVal) {
                            if ($null -eq $pInline) { $pi++ }
                            continue
                        }
                        continue
                    }

                    # Bayraksiz pozisyonel PowerShell komutu (orn. powershell -NoProfile "git push" veya powershell git add -A)
                    if (-not $isFileMode) {
                        $posParts = [System.Collections.Generic.List[string]]::new()
                        for ($pj = $pi; $pj -lt $elems.Count; $pj++) {
                            $posParts.Add((Get-AstElementString $elems[$pj]))
                        }
                        $posCmd = ($posParts.ToArray() -join " ").Trim()
                        Invoke-NestedGitScan -innerText $posCmd -depth $depth -collector $results
                        $handledPs = $true
                    }
                    break
                }
            } elseif ($leafCmd -in @("invoke-expression", "iex")) {
                $iexParts = [System.Collections.Generic.List[string]]::new()
                for ($ii = 1; $ii -lt $elems.Count; $ii++) {
                    $iel = $elems[$ii]
                    if ($iel.GetType().Name -eq "CommandParameterAst") {
                        $ipName = ([string]$iel.ParameterName).ToLowerInvariant()
                        if ($ipName -match '^c[a-z]*$' -and "command".StartsWith($ipName)) {
                            if ($null -ne $iel.Argument) {
                                $iexParts.Add((Get-AstElementString $iel.Argument))
                            }
                        }
                        continue
                    }
                    $iexParts.Add((Get-AstElementString $iel))
                }
                if ($iexParts.Count -gt 0) {
                    $iexInner = ($iexParts.ToArray() -join " ").Trim()
                    Invoke-NestedGitScan -innerText $iexInner -depth $depth -collector $results
                }
                # Pipeline uzerinden gelen ifade ("git push" | iex)
                if ($cn.Parent -and $cn.Parent.GetType().Name -eq "PipelineAst") {
                    $pipeElems = $cn.Parent.PipelineElements
                    for ($peIdx = 0; $peIdx -lt $pipeElems.Count; $peIdx++) {
                        if ($pipeElems[$peIdx] -eq $cn) { break }
                        $peNode = $pipeElems[$peIdx]
                        $strNodes = $peNode.FindAll({
                            param($n)
                            $n.GetType().Name -in @("StringConstantExpressionAst", "ExpandableStringExpressionAst")
                        }, $true)
                        foreach ($sn in $strNodes) {
                            $sTxt = Get-AstElementString $sn
                            if (-not [string]::IsNullOrWhiteSpace($sTxt)) {
                                Invoke-NestedGitScan -innerText $sTxt -depth $depth -collector $results
                            }
                        }
                    }
                }
            } elseif ($leafCmd -in @("start-process", "saps", "start")) {
                $spFile = ""
                $spArgs = [System.Collections.Generic.List[string]]::new()
                $spPos = [System.Collections.Generic.List[object]]::new()
                for ($si = 1; $si -lt $elems.Count; $si++) {
                    $sel = $elems[$si]
                    if ($sel.GetType().Name -eq "CommandParameterAst") {
                        $spName = ([string]$sel.ParameterName).ToLowerInvariant()
                        if ("filepath".StartsWith($spName)) {
                            if ($null -ne $sel.Argument) { $spFile = Get-AstElementString $sel.Argument }
                            elseif (($si + 1) -lt $elems.Count) { $spFile = Get-AstElementString $elems[$si + 1]; $si++ }
                        } elseif ("argumentlist".StartsWith($spName) -or $spName -eq "args") {
                            $argNode = if ($null -ne $sel.Argument) { $sel.Argument } elseif (($si + 1) -lt $elems.Count) { $si++; $elems[$si] } else { $null }
                            foreach ($av in (Expand-AstArgValues $argNode)) { $spArgs.Add($av) }
                        } elseif ($null -eq $sel.Argument -and $spName -notin @("wait", "nonewwindow", "passThru", "passthru", "loaduserprofile")) {
                            $si++
                        }
                        continue
                    }
                    $spPos.Add($sel)
                }
                if ([string]::IsNullOrWhiteSpace($spFile) -and $spPos.Count -ge 1) {
                    $spFile = Get-AstElementString $spPos[0]
                    for ($spi = 1; $spi -lt $spPos.Count; $spi++) {
                        foreach ($av in (Expand-AstArgValues $spPos[$spi])) { $spArgs.Add($av) }
                    }
                } elseif ($spArgs.Count -eq 0 -and $spPos.Count -ge 1) {
                    for ($spi = 0; $spi -lt $spPos.Count; $spi++) {
                        foreach ($av in (Expand-AstArgValues $spPos[$spi])) { $spArgs.Add($av) }
                    }
                }
                if (-not [string]::IsNullOrWhiteSpace($spFile)) {
                    $spLeaf = (Get-SafeLeafName $spFile).ToLowerInvariant()
                    if ($spLeaf -in @("git", "git.exe")) {
                        $flatToks = [System.Collections.Generic.List[string]]::new()
                        foreach ($aItem in $spArgs) {
                            foreach ($ft in (Parse-GitArgsFromRawSegment $aItem)) { $flatToks.Add($ft) }
                        }
                        $mut = Parse-GitTokenListToMutation -toks $flatToks.ToArray() -rawSeg ("git " + ($spArgs.ToArray() -join " "))
                        if ($null -ne $mut) { $results.Add($mut) }
                    } elseif ($spLeaf -in @("cmd", "cmd.exe", "powershell", "powershell.exe", "pwsh", "pwsh.exe")) {
                        $rebuilt = "$spLeaf " + ($spArgs.ToArray() -join " ")
                        Invoke-NestedGitScan -innerText $rebuilt -depth $depth -collector $results
                    }
                }
            }
        }
        return @($results.ToArray())
    }

    # AST ayristirilamadiysa yalnizca o zaman regex yedegi devreye girer
    Extract-GitMutationsFromText -textSnippet $cmd -collector $results
    return @($results.ToArray())
}

function Get-RawGitMutationVerb($cmdAst, [string]$cmd) {
    $muts = @(Get-GitMutationCommands -cmdAst $cmdAst -cmd $cmd)
    if ($muts.Count -gt 0) {
        return [string]$muts[0].Verb
    }
    return ""
}

function Invoke-GitReadQuery([string]$repoDir, [string[]]$gitArgs) {
    if ([string]::IsNullOrWhiteSpace($repoDir) -or -not (Test-Path -LiteralPath $repoDir -PathType Container)) {
        return @{ Ok = $false; ExitCode = -1; StdOut = ""; StdErr = "invalid-dir" }
    }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "git"
        $escapedArgs = [System.Collections.Generic.List[string]]::new()
        $escapedArgs.Add("-c")
        $escapedArgs.Add("core.quotepath=false")
        $escapedArgs.Add("-C")
        $escapedArgs.Add('"' + $repoDir.Replace('"', '\"') + '"')
        foreach ($a in $gitArgs) {
            if ($a -match '[\s"]') {
                $escapedArgs.Add('"' + $a.Replace('"', '\"') + '"')
            } else {
                $escapedArgs.Add($a)
            }
        }
        $psi.Arguments = ($escapedArgs.ToArray() -join " ")
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
        $psi.EnvironmentVariables["GIT_TERMINAL_PROMPT"] = "0"

        $proc = [System.Diagnostics.Process]::Start($psi)
        $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
        $stderrTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(4000)) {
            try { $proc.Kill() } catch {}
            return @{ Ok = $false; ExitCode = -1; StdOut = ""; StdErr = "timeout" }
        }
        $outText = $stdoutTask.Result
        $errText = $stderrTask.Result
        return @{ Ok = ($proc.ExitCode -eq 0); ExitCode = $proc.ExitCode; StdOut = $outText; StdErr = $errText }
    } catch {
        return @{ Ok = $false; ExitCode = -1; StdOut = ""; StdErr = $_.Exception.Message }
    }
}

function Test-IsForbiddenGitPath([string]$relPath) {
    if ([string]::IsNullOrWhiteSpace($relPath)) { return "" }
    $p = $relPath.Trim()
    if ($p.Length -ge 2 -and $p.StartsWith('"') -and $p.EndsWith('"')) {
        $p = $p.Substring(1, $p.Length - 2)
    }
    $p = $p.Trim("'").Replace('\', '/')
    if ($p -match '^:\([^)]*\)(.*)$') { $p = $matches[1] }
    elseif ($p -match '^:/(.*)$') { $p = $matches[1] }
    if ($p.StartsWith("./")) { $p = $p.Substring(2) }
    $leaf = Get-SafeLeafName $p

    # 1. Vigiles gorsel raporlari (her kosulda yasak)
    if ($p -match '(?i)(^|/)\.vigiles-raporlar(/|$)' -or
        $leaf -match '(?i)\.vigiles-rapor\.html$' -or
        $leaf -match '(?i)^visual_changes\.json$') {
        return "RAPOR"
    }

    # 2. .env dosyalari (.env.example / .env.template / .env.sample haric)
    if ($leaf -match '(?i)^\.env(\..+)?$') {
        if ($leaf -notmatch '(?i)^\.env\.(example|template|sample)$') {
            return "ENV"
        }
    }

    # 3. Ozel anahtar ve sertifika dosyalari
    if ($leaf -match '(?i)\.(pem|key|p12|pfx)$' -or
        $leaf -match '(?i)^id_(rsa|ed25519|ecdsa|dsa)(\.ppk)?$') {
        return "SECRET_FILE"
    }

    return ""
}

function Parse-GitPathspec([string]$rawSpec) {
    $s = $rawSpec.Trim().Trim('"', "'").Replace('\', '/')
    $isTop = $false
    $innerPath = $s
    if ($s -match '^:\(([^)]*)\)(.*)$') {
        $magic = $matches[1].ToLowerInvariant()
        $innerPath = $matches[2]
        if ($magic -match '(^|,)top($|,)' -or $magic.Contains('/')) {
            $isTop = $true
        }
    } elseif ($s -match '^:/(.*)$') {
        $isTop = $true
        $innerPath = $matches[1]
    }
    $innerPath = $innerPath.TrimEnd('/')
    if ($innerPath.StartsWith("./")) { $innerPath = $innerPath.Substring(2) }
    $isAllTarget = ($innerPath -in @("", ".", "*"))
    return @{
        IsTop       = $isTop
        InnerPath   = $innerPath
        IsAllTarget = $isAllTarget
    }
}

function Get-RepoRelativeCwdPrefix([string]$cwd, [string]$repoDir) {
    if ([string]::IsNullOrWhiteSpace($cwd) -or [string]::IsNullOrWhiteSpace($repoDir)) { return "" }
    $normCwd = Normalize-FullWinPath $cwd
    $normRepo = Normalize-FullWinPath $repoDir
    if ($normCwd.Equals($normRepo, [System.StringComparison]::OrdinalIgnoreCase)) { return "" }
    if ($normCwd.StartsWith($normRepo + "\", [System.StringComparison]::OrdinalIgnoreCase)) {
        return $normCwd.Substring($normRepo.Length + 1).Replace('\', '/').Trim('/')
    }
    return ""
}

function Test-GitAddArgCoversPath([string]$argSpec, [string]$repoRelPath, [string]$cwdRelPrefix = "") {
    $ps = Parse-GitPathspec $argSpec
    $rp = $repoRelPath.Trim().Trim('"', "'").Replace('\', '/')
    if ($rp.StartsWith("./")) { $rp = $rp.Substring(2) }

    if ($ps.IsAllTarget) {
        if ($ps.IsTop -or [string]::IsNullOrWhiteSpace($cwdRelPrefix)) {
            return $true
        }
        return ($rp.Equals($cwdRelPrefix, [System.StringComparison]::OrdinalIgnoreCase) -or
                $rp.StartsWith($cwdRelPrefix + "/", [System.StringComparison]::OrdinalIgnoreCase))
    }

    $spec = $ps.InnerPath
    if (-not $ps.IsTop -and -not [string]::IsNullOrWhiteSpace($cwdRelPrefix)) {
        $spec = "$cwdRelPrefix/$spec"
    }
    $spec = $spec.Trim('/')

    if ($rp.Equals($spec, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    if ($rp.StartsWith($spec + "/", [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    if ($spec -match '[\*\?\[]') {
        try {
            $wc = New-Object System.Management.Automation.WildcardPattern($spec, [System.Management.Automation.WildcardOptions]::IgnoreCase)
            if ($wc.IsMatch($rp) -or $wc.IsMatch((Get-SafeLeafName $rp))) { return $true }
        } catch {}
    }
    return $false
}

function Find-SecretInDiffLines([string]$diffText) {
    if ([string]::IsNullOrWhiteSpace($diffText)) { return "" }
    $secretPatterns = @(
        @{ Name = "AWS Access Key";  Regex = 'AKIA[0-9A-Z]{16}' },
        @{ Name = "API Secret Key";  Regex = '(?<![a-zA-Z0-9_-])sk-(?:proj-|svcacct-|admin-)[a-zA-Z0-9_-]{20,}|(?<![a-zA-Z0-9_-])sk-[a-zA-Z0-9]{20,}' },
        @{ Name = "Stripe Key";      Regex = '(sk|rk)_(live|test)_[0-9a-zA-Z]{24,}' },
        @{ Name = "GitHub Token";    Regex = 'ghp_[0-9a-zA-Z]{36}' },
        @{ Name = "Private Key";     Regex = '-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----' }
    )
    foreach ($line in ($diffText -split "`r?`n")) {
        if (-not $line.StartsWith("+") -or $line.StartsWith("+++")) { continue }
        $added = $line.Substring(1)
        foreach ($sp in $secretPatterns) {
            if ($added -match $sp.Regex) {
                return $sp.Name
            }
        }
    }
    return ""
}

function Format-ForbiddenPathDenyReason([string]$category, [string[]]$files) {
    $fileList = ($files | Select-Object -Unique) -join ", "
    if ($category -eq "RAPOR") {
        return "[RAPOR PUSH ENGELI]: Vigiles gorsel rapor dosyalari ($fileList) asla Git deposuna eklenemez veya gonderilemez!"
    }
    return "[ZERO-LEAK PUSH ENGELI]: Hassas dosya tespit edildi ($fileList)! .env veya ozel anahtar dosyalari Git deposuna eklenemez/gonderilemez. Islemi durdurun ve kullaniciya .gitignore veya /gitignore ile dislamasini onererek bilgi verin."
}

function Resolve-GitTargetRepoDir([string]$repoHint, [string]$cwd, [string[]]$workspacePaths) {
    if (-not [string]::IsNullOrWhiteSpace($repoHint)) {
        $probe = $repoHint.Trim().Trim('"', "'")
        if (-not [System.IO.Path]::IsPathRooted($probe)) {
            $baseDir = if (-not [string]::IsNullOrWhiteSpace($cwd)) { $cwd } elseif ($workspacePaths -and $workspacePaths.Count -gt 0) { [string]$workspacePaths[0] } else { "" }
            if (-not [string]::IsNullOrWhiteSpace($baseDir)) {
                $probe = Join-Path $baseDir $probe
            }
        }
        $normProbe = Normalize-FullWinPath $probe
        $found = Find-GitRepoRootForPath $normProbe
        if (-not [string]::IsNullOrWhiteSpace($found)) { return $found }
        return $normProbe
    }
    return (Resolve-ProjectRootForCommand -cwd $cwd -workspacePaths $workspacePaths)
}

function Test-GitPushSafetyGuard {
    param(
        [object[]]$GitMutations,
        [string]$Cwd,
        [string[]]$WorkspacePaths
    )

    if (-not $GitMutations -or $GitMutations.Count -eq 0) {
        return @{ Allowed = $true; Reason = ""; TargetRepo = "" }
    }

    # 1) Ayni komutta birden fazla git yazma adiminin zincirlenmesi yasak (diff inceleme ve sizinti taramasi atlanamaz)
    if ($GitMutations.Count -gt 1) {
        $verbsJoined = (@($GitMutations | ForEach-Object { "git $($_.Verb)" }) -join " + ")
        return @{
            Allowed    = $false
            Reason     = "[PUSH GUVENLIK ENGELI]: '$verbsJoined' tek komutta zincirlenemez! Sahnelenmis diff incelemesi ve sizinti taramasi icin git add, git commit ve git push ayri adimlar halinde calistirilmalidir."
            TargetRepo = ""
        }
    }

    $mut      = $GitMutations[0]
    $verb     = [string]$mut.Verb
    $mArgs    = @($mut.Args)
    $rawText  = [string]$mut.RawText
    $repoDir  = Resolve-GitTargetRepoDir -repoHint ([string]$mut.RepoHint) -cwd $Cwd -workspacePaths $WorkspacePaths
    $hasGit   = (-not [string]::IsNullOrWhiteSpace($repoDir)) -and (Test-Path -LiteralPath (Join-Path $repoDir ".git"))
    $cwdRelPrefix = if ([string]::IsNullOrWhiteSpace([string]$mut.RepoHint)) { Get-RepoRelativeCwdPrefix -cwd $Cwd -repoDir $repoDir } else { "" }

    # 2) Zorla push (--force / -f / --force-with-lease / --mirror / +refspec) tum dallarda yasak
    if ($verb -eq "push") {
        foreach ($a in $mArgs) {
            if ([string]::IsNullOrWhiteSpace($a)) { continue }
            if (($a -ceq "-f") -or
                ($a -match '^(?i)--force(-with-lease|-if-includes)?(=.*)?$') -or
                ($a -match '^(?i)--mirror$') -or
                ($a -cmatch '^-[a-zA-Z]*f[a-zA-Z]*$') -or
                ($a.StartsWith("+"))) {
                return @{
                    Allowed    = $false
                    Reason     = "[PUSH GUVENLIK ENGELI]: Zorla push ('$a') yasaktir! Uzak depo ondeyse once kullaniciya bildirip guvenli esitleme isteyin."
                    TargetRepo = $repoDir
                }
            }
        }
        if ($rawText -match '(?i)(^|\s)(-f|--force|--force-with-lease|--force-if-includes|--mirror)(\s|$|=)') {
            return @{
                Allowed    = $false
                Reason     = "[PUSH GUVENLIK ENGELI]: Zorla push (--force / -f / --force-with-lease / --mirror) yasaktir! Uzak depo ondeyse once kullaniciya bilgi verin."
                TargetRepo = $repoDir
            }
        }

        if ($hasGit) {
            # Gonderilecek TUM commit gecmisini tara (yalnizca HEAD veya net diff degil!)
            $upRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}")
            $outgoingFiles = @()
            $outgoingDiff = ""
            if ($upRes.Ok -and -not [string]::IsNullOrWhiteSpace($upRes.StdOut)) {
                $range = "$($upRes.StdOut.Trim())..HEAD"
                $fRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("log", "--format=", "--name-only", "--diff-filter=ACMR", "-m", "--first-parent", $range)
                if ($fRes.Ok) { $outgoingFiles = @($fRes.StdOut -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) }
                $dRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("log", "--format=", "-p", "--unified=0", "--no-color", "-m", "--first-parent", $range)
                if ($dRes.Ok) { $outgoingDiff = [string]$dRes.StdOut }
            } else {
                $fRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("log", "HEAD", "--not", "--remotes", "--format=", "--name-only", "--diff-filter=ACMR", "-m", "--first-parent")
                if ($fRes.Ok) { $outgoingFiles = @($fRes.StdOut -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) }
                $dRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("log", "HEAD", "--not", "--remotes", "--format=", "-p", "--unified=0", "--no-color", "-m", "--first-parent")
                if ($dRes.Ok) { $outgoingDiff = [string]$dRes.StdOut }
            }

            $blockedRapor = [System.Collections.Generic.List[string]]::new()
            $blockedSens  = [System.Collections.Generic.List[string]]::new()
            foreach ($of in $outgoingFiles) {
                $cat = Test-IsForbiddenGitPath $of
                if ($cat -eq "RAPOR") { $blockedRapor.Add($of.Trim()) }
                elseif (-not [string]::IsNullOrWhiteSpace($cat)) { $blockedSens.Add($of.Trim()) }
            }
            if ($blockedRapor.Count -gt 0) {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "RAPOR" $blockedRapor.ToArray()); TargetRepo = $repoDir }
            }
            if ($blockedSens.Count -gt 0) {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "ENV" $blockedSens.ToArray()); TargetRepo = $repoDir }
            }

            $secretHit = Find-SecretInDiffLines $outgoingDiff
            if (-not [string]::IsNullOrWhiteSpace($secretHit)) {
                return @{
                    Allowed    = $false
                    Reason     = "[ZERO-LEAK PUSH ENGELI]: Gonderilecek commit gecmisinde acik gizli anahtar ($secretHit) tespit edildi! Push durduruldu; once gizli veriyi temizleyin."
                    TargetRepo = $repoDir
                }
            }
        }

        return @{ Allowed = $true; Reason = ""; TargetRepo = $repoDir }
    }

    # 3) git add kontrolleri (acik hedef argumanlari + '--' sonrasi dahil + gercek calisma dizini taramasi)
    if ($verb -eq "add") {
        $isBulkAll = $false
        $isUpdateTracked = $false
        $afterDoubleDash = $false
        $nonFlagArgs = [System.Collections.Generic.List[string]]::new()

        for ($ai = 0; $ai -lt $mArgs.Count; $ai++) {
            $a = [string]$mArgs[$ai]
            if ([string]::IsNullOrWhiteSpace($a)) { continue }
            if (-not $afterDoubleDash -and $a -eq "--") {
                $afterDoubleDash = $true
                continue
            }
            if (-not $afterDoubleDash -and $a.StartsWith("-")) {
                if (($a -ceq "-f") -or ($a -match '^(?i)--force$') -or ($a -cmatch '^-[a-zA-Z]*f[a-zA-Z]*$')) {
                    return @{
                        Allowed    = $false
                        Reason     = "[PUSH GUVENLIK ENGELI]: 'git add $a' ile .gitignore disindaki yoksayilan dosyalari zorla eklemek yasaktir!"
                        TargetRepo = $repoDir
                    }
                }
                if ($a -in @("-A", "--all") -or $a -cmatch '^-[a-zA-Z]*A[a-zA-Z]*$') { $isBulkAll = $true }
                if ($a -in @("-u", "--update") -or $a -cmatch '^-[a-zA-Z]*u[a-zA-Z]*$') { $isUpdateTracked = $true }
                continue
            }

            $nonFlagArgs.Add($a)
            $psArg = Parse-GitPathspec $a
            if ($psArg.IsAllTarget -and ($psArg.IsTop -or [string]::IsNullOrWhiteSpace($cwdRelPrefix))) {
                $isBulkAll = $true
            }
            $catArg = Test-IsForbiddenGitPath $a
            if ($catArg -eq "RAPOR") {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "RAPOR" @($a)); TargetRepo = $repoDir }
            }
            if (-not [string]::IsNullOrWhiteSpace($catArg)) {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason $catArg @($a)); TargetRepo = $repoDir }
            }
            if ($a -match '(?i)(\.vigiles-raporlar|\.vigiles-rapor\.html|visual_changes\.json)') {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "RAPOR" @($a)); TargetRepo = $repoDir }
            }
            if ($a -match '(?i)(^|[\\/])\*?\.env(?:\.(?!example$|template$|sample$)[^\s"'']*)?$') {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "ENV" @($a)); TargetRepo = $repoDir }
            }
        }

        if ($hasGit) {
            $stRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("status", "--porcelain=v1", "-uall")
            if ($stRes.Ok -and -not [string]::IsNullOrWhiteSpace($stRes.StdOut)) {
                $blockedRapor = [System.Collections.Generic.List[string]]::new()
                $blockedSens  = [System.Collections.Generic.List[string]]::new()

                foreach ($line in ($stRes.StdOut -split "`r?`n")) {
                    if ($line.Length -lt 4) { continue }
                    $xy = $line.Substring(0, 2)
                    # Sadece silme islemi (D) hassas dosya sizintisi degildir
                    if ($xy -in @(" D", "D ", "DD")) { continue }

                    $pathPart = $line.Substring(3)
                    if (($xy[0] -in @('R', 'C')) -and ($pathPart -match '^.+ -> (.+)$')) {
                        $pathPart = $matches[1]
                    }
                    if ($pathPart.Length -ge 2 -and $pathPart.StartsWith('"') -and $pathPart.EndsWith('"')) {
                        $pathPart = $pathPart.Substring(1, $pathPart.Length - 2)
                    }

                    $cat = Test-IsForbiddenGitPath $pathPart
                    if ([string]::IsNullOrWhiteSpace($cat)) { continue }

                    $isCovered = $isBulkAll -or ($isUpdateTracked -and $xy -ne "??")
                    if (-not $isCovered) {
                        foreach ($nf in $nonFlagArgs) {
                            if (Test-GitAddArgCoversPath -argSpec $nf -repoRelPath $pathPart -cwdRelPrefix $cwdRelPrefix) {
                                $isCovered = $true
                                break
                            }
                        }
                    }

                    if ($isCovered) {
                        if ($cat -eq "RAPOR") { $blockedRapor.Add($pathPart) }
                        else { $blockedSens.Add($pathPart) }
                    }
                }

                if ($blockedRapor.Count -gt 0) {
                    return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "RAPOR" $blockedRapor.ToArray()); TargetRepo = $repoDir }
                }
                if ($blockedSens.Count -gt 0) {
                    return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "ENV" $blockedSens.ToArray()); TargetRepo = $repoDir }
                }
            }
        }

        return @{ Allowed = $true; Reason = ""; TargetRepo = $repoDir }
    }

    # 4) git commit kontrolleri (case-sensitive kisa bayraklar, acik pathspec + sahnelenmis / -a Zero-Leak taramasi)
    if ($verb -eq "commit") {
        $hasAutoStage = $false
        $afterDoubleDash = $false
        $explicitPaths = [System.Collections.Generic.List[string]]::new()
        $shortValueFlags = @("-m", "-F", "-C", "-c", "-t", "-u")
        $longValueFlags  = @("--message", "--file", "--reuse-message", "--reedit-message", "--author", "--date", "--fixup", "--squash", "--template", "--cleanup", "--trailer", "--untracked-files")

        for ($ci = 0; $ci -lt $mArgs.Count; $ci++) {
            $ca = [string]$mArgs[$ci]
            if ([string]::IsNullOrWhiteSpace($ca)) { continue }
            if (-not $afterDoubleDash -and $ca -eq "--") {
                $afterDoubleDash = $true
                continue
            }
            if (-not $afterDoubleDash) {
                if (($ca -cin $shortValueFlags) -or ($ca -in $longValueFlags)) {
                    $ci++
                    continue
                }
                if ($ca -ceq "-a" -or $ca -eq "--all" -or $ca -cmatch '^-[a-zA-Z]*a[a-zA-Z]*$') {
                    $hasAutoStage = $true
                    if ($ca -cmatch '^-[a-zA-Z]*m$') { $ci++ }
                    continue
                }
                if ($ca -cmatch '^-[a-zA-Z]*m$') {
                    $ci++
                    continue
                }
                if ($ca.StartsWith("-")) { continue }
            }

            $resolvedExp = $ca
            if (-not [string]::IsNullOrWhiteSpace($cwdRelPrefix) -and -not [System.IO.Path]::IsPathRooted($ca) -and -not $ca.StartsWith(":")) {
                $cleanExp = $ca.Trim().Trim('"', "'").Replace('\', '/')
                if ($cleanExp.StartsWith("./")) { $cleanExp = $cleanExp.Substring(2) }
                $resolvedExp = "$cwdRelPrefix/$cleanExp"
            }
            $explicitPaths.Add($resolvedExp)
            $cCat = Test-IsForbiddenGitPath $ca
            if (-not [string]::IsNullOrWhiteSpace($cCat)) {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason $cCat @($ca)); TargetRepo = $repoDir }
            }
        }

        if ($hasGit) {
            $filesToCheck = [System.Collections.Generic.List[string]]::new()
            $stagedFilesRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("diff", "--cached", "--name-only", "--diff-filter=ACMR")
            if ($stagedFilesRes.Ok) {
                foreach ($sf in ($stagedFilesRes.StdOut -split "`r?`n")) {
                    if (-not [string]::IsNullOrWhiteSpace($sf)) { $filesToCheck.Add($sf.Trim()) }
                }
            }
            if ($hasAutoStage) {
                $wtFilesRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("diff", "--name-only", "--diff-filter=ACMR")
                if ($wtFilesRes.Ok) {
                    foreach ($wf in ($wtFilesRes.StdOut -split "`r?`n")) {
                        if (-not [string]::IsNullOrWhiteSpace($wf)) { $filesToCheck.Add($wf.Trim()) }
                    }
                }
            } elseif ($explicitPaths.Count -gt 0) {
                $expFileArgs = @("diff", "--name-only", "--diff-filter=ACMR", "--") + @($explicitPaths.ToArray())
                $expFilesRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs $expFileArgs
                if ($expFilesRes.Ok) {
                    foreach ($ef in ($expFilesRes.StdOut -split "`r?`n")) {
                        if (-not [string]::IsNullOrWhiteSpace($ef)) { $filesToCheck.Add($ef.Trim()) }
                    }
                }
            }

            $blockedRapor = [System.Collections.Generic.List[string]]::new()
            $blockedSens  = [System.Collections.Generic.List[string]]::new()
            foreach ($fc in $filesToCheck) {
                $cat = Test-IsForbiddenGitPath $fc
                if ($cat -eq "RAPOR") { $blockedRapor.Add($fc) }
                elseif (-not [string]::IsNullOrWhiteSpace($cat)) { $blockedSens.Add($fc) }
            }
            if ($blockedRapor.Count -gt 0) {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "RAPOR" $blockedRapor.ToArray()); TargetRepo = $repoDir }
            }
            if ($blockedSens.Count -gt 0) {
                return @{ Allowed = $false; Reason = (Format-ForbiddenPathDenyReason "ENV" $blockedSens.ToArray()); TargetRepo = $repoDir }
            }

            $stagedDiffRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("diff", "--cached", "--unified=0", "--no-color")
            if ($stagedDiffRes.Ok) {
                $secHit = Find-SecretInDiffLines ([string]$stagedDiffRes.StdOut)
                if (-not [string]::IsNullOrWhiteSpace($secHit)) {
                    return @{
                        Allowed    = $false
                        Reason     = "[ZERO-LEAK PUSH ENGELI]: Sahnelenmis degisikliklerde acik gizli anahtar ($secHit) tespit edildi! Commit durduruldu; once gizli veriyi temizleyin."
                        TargetRepo = $repoDir
                    }
                }
            }
            if ($hasAutoStage) {
                $wtDiffRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs @("diff", "--unified=0", "--no-color")
                if ($wtDiffRes.Ok) {
                    $secHitWt = Find-SecretInDiffLines ([string]$wtDiffRes.StdOut)
                    if (-not [string]::IsNullOrWhiteSpace($secHitWt)) {
                        return @{
                            Allowed    = $false
                            Reason     = "[ZERO-LEAK PUSH ENGELI]: Degisikliklerde acik gizli anahtar ($secHitWt) tespit edildi! Commit durduruldu; once gizli veriyi temizleyin."
                            TargetRepo = $repoDir
                        }
                    }
                }
            } elseif ($explicitPaths.Count -gt 0) {
                $expDiffArgs = @("diff", "--unified=0", "--no-color", "--") + @($explicitPaths.ToArray())
                $expDiffRes = Invoke-GitReadQuery -repoDir $repoDir -gitArgs $expDiffArgs
                if ($expDiffRes.Ok) {
                    $secHitExp = Find-SecretInDiffLines ([string]$expDiffRes.StdOut)
                    if (-not [string]::IsNullOrWhiteSpace($secHitExp)) {
                        return @{
                            Allowed    = $false
                            Reason     = "[ZERO-LEAK PUSH ENGELI]: Acik dosya hedefiyle commit edilecek degisikliklerde gizli anahtar ($secHitExp) tespit edildi! Commit durduruldu."
                            TargetRepo = $repoDir
                        }
                    }
                }
            }
        }

        return @{ Allowed = $true; Reason = ""; TargetRepo = $repoDir }
    }

    return @{ Allowed = $true; Reason = ""; TargetRepo = $repoDir }
}

function Test-IsReadOnlyCommandAst($cmdAst, [string]$cmd) {
    if (-not $cmdAst) { return $false }

    $redirs = $cmdAst.FindAll({ param($n) $n.GetType().Name -eq "RedirectionAst" }, $true)
    if ($redirs -and $redirs.Count -gt 0) { return $false }

    $assigns = $cmdAst.FindAll({ param($n) $n.GetType().Name -eq "AssignmentStatementAst" }, $true)
    if ($assigns -and $assigns.Count -gt 0) { return $false }

    $invokes = $cmdAst.FindAll({ param($n) $n.GetType().Name -eq "InvokeMemberExpressionAst" }, $true)
    if ($invokes -and $invokes.Count -gt 0) { return $false }

    $cmdNodes = @($cmdAst.FindAll({ param($n) $n.GetType().Name -eq "CommandAst" }, $true))
    if ($cmdNodes.Count -eq 0) { return $false }

    $safeCmds = @(
        "get-childitem", "gci", "dir", "ls",
        "get-content", "gc", "cat", "type",
        "select-string", "rg", "grep", "findstr", "tree",
        "test-path", "get-item", "get-itemproperty", "get-filehash",
        "where-object", "where", "select-object", "select", "sort-object", "sort",
        "format-table", "ft", "format-list", "fl", "compare-object", "measure-object",
        "write-output", "write-host", "out-string", "convertfrom-json",
        "join-path", "split-path", "resolve-path", "get-date", "get-location"
    )
    $safeGitSubcmds = @(
        "status", "diff", "log", "show", "remote", "rev-parse",
        "ls-files", "ls-tree", "cat-file", "check-ignore", "describe"
    )

    foreach ($cn in $cmdNodes) {
        $rawName = $cn.GetCommandName()
        if ([string]::IsNullOrWhiteSpace($rawName)) { return $false }
        $leaf = [System.IO.Path]::GetFileName($rawName.Trim('"', "'")).ToLowerInvariant()

        if ($leaf -in @("git", "git.exe")) {
            $elems = $cn.CommandElements
            $subCmd = ""
            for ($idx = 1; $idx -lt $elems.Count; $idx++) {
                $elTxt = $elems[$idx].Extent.Text.Trim('"', "'")
                if ($elTxt.StartsWith("-")) {
                    if ($elTxt -in @("-c", "-C", "--git-dir", "--work-tree")) { $idx++ }
                    continue
                }
                $subCmd = $elTxt.ToLowerInvariant()
                break
            }
            if ($subCmd -eq "branch") {
                # git branch -D/-d/-m/-M/-c/-C/-f mutasyon sayilir
                if ($cn.Extent.Text -match '\s-[dDmMcCf](\s|$)|\s--(?:delete|move|copy|force|set-upstream|unset-upstream)') {
                    return $false
                }
                continue
            }
            if ($subCmd -notin $safeGitSubcmds) {
                return $false
            }
            continue
        }

        if ($leaf -in @("powershell", "powershell.exe", "pwsh", "pwsh.exe")) {
            $elems = $cn.CommandElements
            $isGitignoreScan = $false
            for ($ei = 1; $ei -lt $elems.Count; $ei++) {
                if ($elems[$ei].Extent.Text -match '^(?i)-File$' -and ($ei + 1) -lt $elems.Count) {
                    $sfLeaf = [System.IO.Path]::GetFileName($elems[$ei + 1].Extent.Text.Trim('"', "'"))
                    if ($sfLeaf -match '^(?i)gitignore_advisor\.ps1$' -and
                        $cn.Extent.Text -match '(?i)-Action\s+Scan\b' -and
                        $cn.Extent.Text -notmatch '(?i)-Action\s+Apply\b|-Untrack\b') {
                        $isGitignoreScan = $true
                    }
                    break
                }
            }
            if (-not $isGitignoreScan) { return $false }
            continue
        }

        if ($leaf -notin $safeCmds) {
            return $false
        }
    }

    return $true
}

function Get-RootConversationAndTitle {
    param(
        [string]$Cid,
        [string]$LockStateDir,
        [string]$FallbackTitle = "",
        [switch]$ForceFreshDb = $false
    )

    if ([string]::IsNullOrWhiteSpace($Cid)) {
        return @{ RootCid = ""; Title = "" }
    }

    $rootCid = $Cid.Trim()
    $title = $FallbackTitle

    # 1. Test / ozel alt ajan harita dosyasi ($env:VIGILES_SUBAGENT_MAP_PATH veya state/project_locks/subagent_map.json)
    $mapCandidates = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_SUBAGENT_MAP_PATH)) {
        $mapCandidates.Add($env:VIGILES_SUBAGENT_MAP_PATH.Trim())
    }
    if (-not [string]::IsNullOrWhiteSpace($LockStateDir)) {
        $mapCandidates.Add((Join-Path $LockStateDir "subagent_map.json"))
    }
    foreach ($mapFile in $mapCandidates) {
        if (-not (Test-Path -LiteralPath $mapFile -PathType Leaf)) { continue }
        try {
            $mapObj = ([System.IO.File]::ReadAllText($mapFile, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279)) | ConvertFrom-Json
            if ($mapObj) {
                $visited = @{}
                while ($mapObj.PSObject.Properties[$rootCid] -and -not $visited.ContainsKey($rootCid)) {
                    $visited[$rootCid] = $true
                    $parentVal = [string]$mapObj.$rootCid
                    if ([string]::IsNullOrWhiteSpace($parentVal)) { break }
                    $rootCid = $parentVal.Trim()
                }
            }
        } catch {}
    }

    # 2. Antigravity Resmi DB (conversation_summaries.db) uzerinden alt ajan & baslik cozumlemesi
    $dbPath = if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_DB_PATH)) { $env:VIGILES_DB_PATH } else { Join-Path $HOME ".gemini\antigravity\conversation_summaries.db" }
    $agyNode = Join-Path $env:APPDATA "Antigravity\bin\agy-node.cmd"
    if (-not $env:VIGILES_SKIP_DB -and (Test-Path -LiteralPath $dbPath) -and (Test-Path -LiteralPath $agyNode)) {
        $cachePath = Join-Path $LockStateDir "db_chat_cache.json"
        $cacheObj = $null
        $useCache = $false

        if (-not $ForceFreshDb -and (Test-Path -LiteralPath $cachePath)) {
            try {
                $age = ((Get-Date) - (Get-Item -LiteralPath $cachePath).LastWriteTime).TotalSeconds
                if ($age -lt 15) {
                    $cacheObj = ([System.IO.File]::ReadAllText($cachePath, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279)) | ConvertFrom-Json
                    if ($cacheObj -and $cacheObj.PSObject.Properties[$rootCid]) {
                        $useCache = $true
                    }
                }
            } catch {}
        }

        if (-not $useCache) {
            try {
                $dbFwd = $dbPath.Replace('\', '/')
                $js = "const { DatabaseSync } = require('node:sqlite'); const db = new DatabaseSync('$dbFwd', { open: true, readOnly: true }); const rows = db.prepare('SELECT conversation_id, title, preview, parent_conversation_id FROM conversation_summaries').all(); const m = {}; for (const r of rows) { m[r.conversation_id] = { t: r.title || '', p: r.preview || '', parent: r.parent_conversation_id || '' }; } console.log(Buffer.from(JSON.stringify(m), 'utf8').toString('base64'));"
                $b64 = & $agyNode -e $js 2>$null
                if (-not [string]::IsNullOrWhiteSpace($b64)) {
                    $jsonRaw = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String(($b64 -join '').Trim()))
                    if (-not (Test-Path -LiteralPath $LockStateDir)) {
                        New-Item -ItemType Directory -Path $LockStateDir -Force | Out-Null
                    }
                    $tmpCache = "$cachePath.tmp." + ([guid]::NewGuid().ToString("N").Substring(0, 6))
                    [System.IO.File]::WriteAllText($tmpCache, $jsonRaw, $Utf8NoBom)
                    Move-Item -LiteralPath $tmpCache -Destination $cachePath -Force
                    $cacheObj = $jsonRaw | ConvertFrom-Json
                }
            } catch {}
        }

        if ($cacheObj) {
            $visited = @{}
            while ($cacheObj.PSObject.Properties[$rootCid] -and -not $visited.ContainsKey($rootCid)) {
                $visited[$rootCid] = $true
                $entry = $cacheObj.$rootCid
                if ($entry -and -not [string]::IsNullOrWhiteSpace([string]$entry.parent)) {
                    $rootCid = ([string]$entry.parent).Trim()
                } else {
                    break
                }
            }
            if ($cacheObj.PSObject.Properties[$rootCid]) {
                $rootEntry = $cacheObj.$rootCid
                if ($rootEntry -and -not [string]::IsNullOrWhiteSpace([string]$rootEntry.t)) {
                    $title = ([string]$rootEntry.t).Trim()
                } elseif ($rootEntry -and -not [string]::IsNullOrWhiteSpace([string]$rootEntry.p) -and $rootEntry.p -ne "ping" -and [string]::IsNullOrWhiteSpace($title)) {
                    $pClean = (([string]$rootEntry.p) -replace '[\r\n]+', ' ').Trim()
                    $title = if ($pClean.Length -gt 60) { $pClean.Substring(0, 57) + "..." } else { $pClean }
                }
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONVERSATION_TITLE) -and $rootCid -eq $Cid.Trim() -and [string]::IsNullOrWhiteSpace($title)) {
        $title = $env:VIGILES_CONVERSATION_TITLE.Trim()
    }

    if ([string]::IsNullOrWhiteSpace($title)) {
        $shortId = if ($rootCid.Length -ge 8) { $rootCid.Substring(0, 8) } else { $rootCid }
        $title = "Sohbet ($shortId)"
    }

    return @{
        RootCid = $rootCid
        Title   = $title
    }
}

function Invoke-WithProjectLock {
    param(
        [string]$LockStateDir,
        [string]$ProjectRoot,
        [scriptblock]$Body
    )

    if (-not (Test-Path -LiteralPath $LockStateDir)) {
        New-Item -ItemType Directory -Path $LockStateDir -Force | Out-Null
    }

    $projHash = Get-Sha256Short -text $ProjectRoot -len 16
    $lockFilePath = Join-Path $LockStateDir "$projHash.json"
    $mutexName = "Local\VigilesProjectLock_$projHash"
    $mutex = New-Object System.Threading.Mutex($false, $mutexName)
    $acquired = $false

    try {
        try {
            $acquired = $mutex.WaitOne(5000)
        } catch [System.Threading.AbandonedMutexException] {
            $acquired = $true
        }

        $lockObj = $null
        if (Test-Path -LiteralPath $lockFilePath -PathType Leaf) {
            try {
                $raw = [System.IO.File]::ReadAllText($lockFilePath, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279)
                if (-not [string]::IsNullOrWhiteSpace($raw)) {
                    $lockObj = $raw | ConvertFrom-Json
                }
            } catch {}
        }

        if (-not $lockObj) {
            $lockObj = [PSCustomObject]@{
                version             = 1
                projectRoot         = $ProjectRoot
                ownerRootCid        = ""
                ownerTitle          = ""
                acquiredAt          = ""
                lastHeartbeatAt     = ""
                waitingForUser      = $false
                waitingForUserSince = ""
                queue               = @()
            }
        }

        $normQueue = [System.Collections.Generic.List[object]]::new()
        foreach ($qItem in (ConvertTo-LockArray $lockObj.queue)) {
            if ($qItem -and -not [string]::IsNullOrWhiteSpace([string]$qItem.rootCid)) {
                $normQueue.Add([PSCustomObject]@{
                    rootCid       = [string]$qItem.rootCid
                    title         = if ($qItem.title) { [string]$qItem.title } else { "" }
                    enqueuedAt    = if ($qItem.enqueuedAt) { [string]$qItem.enqueuedAt } else { "" }
                    lastCheckedAt = if ($qItem.lastCheckedAt) { [string]$qItem.lastCheckedAt } else { "" }
                    waitCount     = if ($null -ne $qItem.waitCount) { [int]$qItem.waitCount } else { 1 }
                    escalatedAt   = if ($qItem.escalatedAt) { [string]$qItem.escalatedAt } else { "" }
                })
            }
        }
        $lockObj | Add-Member -NotePropertyName "queueList" -NotePropertyValue $normQueue -Force

        $res = & $Body $lockObj
        $shouldSave = ($res -and $res.Save -eq $true)

        if ($shouldSave) {
            $outObj = [PSCustomObject]@{
                version             = 1
                projectRoot         = $ProjectRoot
                ownerRootCid        = [string]$lockObj.ownerRootCid
                ownerTitle          = [string]$lockObj.ownerTitle
                acquiredAt          = [string]$lockObj.acquiredAt
                lastHeartbeatAt     = [string]$lockObj.lastHeartbeatAt
                waitingForUser      = [bool]$lockObj.waitingForUser
                waitingForUserSince = [string]$lockObj.waitingForUserSince
                queue               = @($lockObj.queueList.ToArray())
            }
            $jsonStr = $outObj | ConvertTo-Json -Depth 6
            $tmpPath = "$lockFilePath.tmp." + ([guid]::NewGuid().ToString("N").Substring(0, 6))
            [System.IO.File]::WriteAllText($tmpPath, $jsonStr, $Utf8NoBom)
            Move-Item -LiteralPath $tmpPath -Destination $lockFilePath -Force
        }

        return $res
    } finally {
        if ($acquired) {
            try { $mutex.ReleaseMutex() } catch {}
        }
        $mutex.Dispose()
    }
}

function Get-ElapsedSecondsSince([string]$isoStr) {
    if ([string]::IsNullOrWhiteSpace($isoStr)) { return [double]::PositiveInfinity }
    try {
        $dt = [datetimeoffset]::Parse($isoStr)
        return ([datetimeoffset]::UtcNow - $dt.ToUniversalTime()).TotalSeconds
    } catch {
        return [double]::PositiveInfinity
    }
}

function Format-ElapsedShort([double]$sec) {
    if ($sec -ge 60) {
        $m = [Math]::Floor($sec / 60)
        $s = [Math]::Floor($sec % 60)
        return "${m} dk ${s} sn"
    }
    return ("{0} sn" -f [Math]::Floor($sec))
}

function Normalize-LockState($lockObj, [int]$staleSec, [int]$queueStaleSec) {
    $changed = $false

    if (-not [string]::IsNullOrWhiteSpace([string]$lockObj.ownerRootCid)) {
        $ownerAge = Get-ElapsedSecondsSince ([string]$lockObj.lastHeartbeatAt)
        if ($ownerAge -gt $staleSec) {
            $lockObj.ownerRootCid        = ""
            $lockObj.ownerTitle          = ""
            $lockObj.acquiredAt          = ""
            $lockObj.lastHeartbeatAt     = ""
            $lockObj.waitingForUser      = $false
            $lockObj.waitingForUserSince = ""
            $changed = $true
        }
    }

    $keptQueue = [System.Collections.Generic.List[object]]::new()
    foreach ($q in $lockObj.queueList) {
        $qTtl = if (-not [string]::IsNullOrWhiteSpace([string]$q.escalatedAt)) { [Math]::Max($queueStaleSec, 600) } else { $queueStaleSec }
        $qAge = Get-ElapsedSecondsSince ([string]$q.lastCheckedAt)
        if ($qAge -le $qTtl) {
            $keptQueue.Add($q)
        } else {
            $changed = $true
        }
    }
    if ($keptQueue.Count -ne $lockObj.queueList.Count) {
        $lockObj.queueList = $keptQueue
    }

    return $changed
}

function Clear-OwnerLock($lockObj) {
    $lockObj.ownerRootCid        = ""
    $lockObj.ownerTitle          = ""
    $lockObj.acquiredAt          = ""
    $lockObj.lastHeartbeatAt     = ""
    $lockObj.waitingForUser      = $false
    $lockObj.waitingForUserSince = ""
}

function Grant-OwnerLock($lockObj, [string]$rootCid, [string]$title, [string]$nowIso) {
    $lockObj.ownerRootCid        = $rootCid
    $lockObj.ownerTitle          = $title
    $lockObj.acquiredAt          = $nowIso
    $lockObj.lastHeartbeatAt     = $nowIso
    $lockObj.waitingForUser      = $false
    $lockObj.waitingForUserSince = ""

    $remaining = [System.Collections.Generic.List[object]]::new()
    foreach ($q in $lockObj.queueList) {
        if ($q.rootCid -ne $rootCid) {
            $remaining.Add($q)
        }
    }
    $lockObj.queueList = $remaining
}

function Remove-FromQueue($lockObj, [string]$rootCid) {
    $remaining = [System.Collections.Generic.List[object]]::new()
    $removed = $false
    foreach ($q in $lockObj.queueList) {
        if ($q.rootCid -eq $rootCid) {
            $removed = $true
        } else {
            $remaining.Add($q)
        }
    }
    $lockObj.queueList = $remaining
    return $removed
}

function Build-WaitDenyReason {
    param(
        [string]$ProjectRoot,
        [string]$OwnerTitle,
        [int]$QueuePos,
        [int]$QueueCount,
        [double]$WaitSec,
        [bool]$OwnerWaitingUser,
        [double]$UserWaitElapsed,
        [bool]$ShouldEscalate,
        [string]$ScriptPath
    )

    $projLeaf = Split-Path -Leaf $ProjectRoot
    if ([string]::IsNullOrWhiteSpace($projLeaf)) { $projLeaf = $ProjectRoot }
    $escProj = $ProjectRoot.Replace('"', '\"')
    $escScript = $ScriptPath.Replace('"', '\"')

    if ($ShouldEscalate) {
        $elapsedVal = if ($OwnerWaitingUser -and $UserWaitElapsed -gt $WaitSec) { $UserWaitElapsed } else { $WaitSec }
        $elapsedStr = Format-ElapsedShort $elapsedVal
        $stateNote = if ($OwnerWaitingUser) {
            "sahip sohbet kullanicidan ask_question yaniti bekliyor"
        } else {
            "normal bekleme esigi asildi"
        }
        return ("[ESKALASYON - ASK_QUESTION ZORUNLU]: '$projLeaf' projesinin kilidi $elapsedStr suredir acilmadi ($stateNote; mevcut sahip: '$OwnerTitle'). " +
                "Sohbete duz metin yazmayin - HEMEN ``ask_question`` aracini su 3 secenekle acin ve kullanici secimine gore hareket edin: " +
                "(1) '(Recommended) Beklemeye devam et (3 dk daha)' -> ``powershell -NoProfile -ExecutionPolicy Bypass -File `"$escScript`" -Action ResetWait -WorkspacePath `"$escProj`"`` calistirip ``schedule`` (30sn) ile beklemeye devam edin. " +
                "(2) 'Kilidi devral ve bu sohbeti baslat' -> ``powershell -NoProfile -ExecutionPolicy Bypass -File `"$escScript`" -Action Takeover -WorkspacePath `"$escProj`"`` calistirin, ardindan duzenleyeceginiz dosyalarin son halini ``read_file`` ile yeniden okuyup devam edin. " +
                "(3) 'Bu sohbeti simdilik durdur' -> ``powershell -NoProfile -ExecutionPolicy Bypass -File `"$escScript`" -Action LeaveQueue -WorkspacePath `"$escProj`"`` calistirip islemi durdurun.")
    }

    $ownerNote = if ($OwnerWaitingUser) { " (sahip sohbet kullanicidan yanit bekliyor)" } else { "" }
    return ("[PROJE YAZMA KILIDI - SIRA BEKLEME]: '$projLeaf' projesi su anda '$OwnerTitle' sohbeti tarafindan duzenleniyor$ownerNote (Kuyruk siraniz: $QueuePos/$QueueCount). " +
            "Kancada uyumayin: ``schedule`` aracini ``DurationSeconds: 30`` ve ``Prompt: `"Kilit kontrolu: powershell -NoProfile -ExecutionPolicy Bypass -File '$escScript' -Action Status -WorkspacePath '$escProj' -Json calistir; acildiysa dosyalarin son halini read_file ile yeniden okuyup devam et.`"`` ile baslatip bu turu bitirin. " +
            "Kilit acildiginda eski bellege guvenmeden hedef dosyalari mutlaka ``read_file`` ile yeniden okuyun.")
}

# --- ANA AKIS ---

$cfgRoot       = Get-ConfigRoot
$lockStateDir  = Join-Path $cfgRoot "state\project_locks"
$escalateSec   = Get-EnvInt -name "VIGILES_LOCK_ESCALATE_SEC" -defaultVal 180 -minVal 1
$userWaitSec   = Get-EnvInt -name "VIGILES_LOCK_USER_WAIT_SEC" -defaultVal 60 -minVal 1
$staleSec      = Get-EnvInt -name "VIGILES_LOCK_STALE_SEC" -defaultVal 900 -minVal 1
$queueStaleSec = Get-EnvInt -name "VIGILES_QUEUE_STALE_SEC" -defaultVal 90 -minVal 1
$selfPath      = if (-not [string]::IsNullOrWhiteSpace($PSCommandPath)) { $PSCommandPath } else { Join-Path $cfgRoot "scripts\project_write_lock.ps1" }

# 1. CLI MODU (-Action verilmişse)
if (-not [string]::IsNullOrWhiteSpace($Action)) {
    if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONVERSATION_ID)) {
        $ConversationId = $env:VIGILES_CONVERSATION_ID.Trim()
    } elseif ([string]::IsNullOrWhiteSpace($ConversationId) -and -not [string]::IsNullOrWhiteSpace($env:VIGILES_HOOK_CONVERSATION_ID)) {
        $ConversationId = $env:VIGILES_HOOK_CONVERSATION_ID.Trim()
    }

    $wsInput = if (-not [string]::IsNullOrWhiteSpace($WorkspacePath)) { $WorkspacePath } else { (Get-Location).Path }
    $projRoot = Resolve-ProjectRootForCommand -cwd $wsInput -workspacePaths @($wsInput)
    if ([string]::IsNullOrWhiteSpace($projRoot)) {
        $projRoot = Normalize-FullWinPath $wsInput
    }

    $identity = Get-RootConversationAndTitle -Cid $ConversationId -LockStateDir $lockStateDir
    $rootCid = $identity.RootCid
    $title   = $identity.Title
    $nowIso  = ([datetimeoffset]::Now).ToString("o")

    $cliResult = Invoke-WithProjectLock -LockStateDir $lockStateDir -ProjectRoot $projRoot -Body {
        param($lockObj)
        $dirty = Normalize-LockState -lockObj $lockObj -staleSec $staleSec -queueStaleSec $queueStaleSec

        if ($Action -eq "Takeover") {
            if ([string]::IsNullOrWhiteSpace($rootCid)) {
                return @{ Save = $dirty; Ok = $false; Message = "Sohbet kimligi bulunamadigi icin kilit devralinamadi." }
            }
            $prevOwner = [string]$lockObj.ownerTitle
            Grant-OwnerLock -lockObj $lockObj -rootCid $rootCid -title $title -nowIso $nowIso
            return @{
                Save      = $true
                Ok        = $true
                Action    = "Takeover"
                PrevOwner = $prevOwner
                OwnerCid  = $rootCid
                Message   = "Kilit devralindi. Duzenleyeceginiz dosyalarin son halini read_file ile yeniden okuyup devam edebilirsiniz."
            }
        }

        if ($Action -eq "ResetWait") {
            $found = $false
            foreach ($q in $lockObj.queueList) {
                if ($q.rootCid -eq $rootCid) {
                    $q.enqueuedAt    = $nowIso
                    $q.lastCheckedAt = $nowIso
                    $q.escalatedAt   = ""
                    $found = $true
                    $dirty = $true
                    break
                }
            }
            if (-not $found -and -not [string]::IsNullOrWhiteSpace($rootCid)) {
                $lockObj.queueList.Add([PSCustomObject]@{
                    rootCid       = $rootCid
                    title         = $title
                    enqueuedAt    = $nowIso
                    lastCheckedAt = $nowIso
                    waitCount     = 1
                    escalatedAt   = ""
                })
                $dirty = $true
            }
            return @{
                Save    = $dirty
                Ok      = $true
                Action  = "ResetWait"
                Message = "Bekleme sayaci 3 dakika daha uzatildi; schedule (30sn) ile beklemeye devam edebilirsiniz."
            }
        }

        if ($Action -eq "LeaveQueue") {
            $removed = Remove-FromQueue -lockObj $lockObj -rootCid $rootCid
            return @{
                Save    = ($dirty -or $removed)
                Ok      = $true
                Action  = "LeaveQueue"
                Removed = $removed
                Message = "Kuyruktan cikildi."
            }
        }

        if ($Action -eq "Release") {
            $released = $false
            if (-not [string]::IsNullOrWhiteSpace($rootCid) -and $lockObj.ownerRootCid -eq $rootCid) {
                Clear-OwnerLock $lockObj
                $released = $true
            }
            $removed = Remove-FromQueue -lockObj $lockObj -rootCid $rootCid
            return @{
                Save     = ($dirty -or $released -or $removed)
                Ok       = $true
                Action   = "Release"
                Released = $released
                Message  = if ($released) { "Proje yazma kilidi serbest birakildi." } else { "Aktif kilit bu sohbette degildi." }
            }
        }

        # Action -eq "Status"
        $curOwner = [string]$lockObj.ownerRootCid
        $qCount = $lockObj.queueList.Count
        $firstQueueCid = if ($qCount -gt 0) { [string]$lockObj.queueList[0].rootCid } else { "" }

        $canProceed = [string]::IsNullOrWhiteSpace($curOwner) -and ($qCount -eq 0 -or $firstQueueCid -eq $rootCid)
        if ($curOwner -eq $rootCid -and -not [string]::IsNullOrWhiteSpace($rootCid)) {
            $canProceed = $true
        }

        $myPos = 0
        $myEntry = $null
        for ($i = 0; $i -lt $lockObj.queueList.Count; $i++) {
            if ($lockObj.queueList[$i].rootCid -eq $rootCid) {
                $myPos = $i + 1
                $myEntry = $lockObj.queueList[$i]
                $myEntry.lastCheckedAt = $nowIso
                $dirty = $true
                break
            }
        }

        $shouldEscalate = $false
        $waitElapsed = 0
        $userWaitElapsed = 0
        $ownerWaiting = [bool]$lockObj.waitingForUser
        if (-not $canProceed -and $myEntry) {
            $waitElapsed = Get-ElapsedSecondsSince ([string]$myEntry.enqueuedAt)
            if ($ownerWaiting -and -not [string]::IsNullOrWhiteSpace([string]$lockObj.waitingForUserSince)) {
                $userWaitElapsed = Get-ElapsedSecondsSince ([string]$lockObj.waitingForUserSince)
            }
            $shouldEscalate = (-not [string]::IsNullOrWhiteSpace([string]$myEntry.escalatedAt)) -or
                              ($waitElapsed -ge $escalateSec) -or
                              ($ownerWaiting -and ($waitElapsed -ge $userWaitSec -or $userWaitElapsed -ge $userWaitSec))
            if ($shouldEscalate -and [string]::IsNullOrWhiteSpace([string]$myEntry.escalatedAt)) {
                $myEntry.escalatedAt = $nowIso
                $dirty = $true
            }
        }

        return @{
            Save                   = $dirty
            Ok                     = $true
            Action                 = "Status"
            projectRoot            = $projRoot
            locked                 = (-not $canProceed)
            canProceed             = $canProceed
            shouldRereadFiles      = $canProceed
            ownerRootCid           = $curOwner
            ownerTitle             = [string]$lockObj.ownerTitle
            waitingForUser         = $ownerWaiting
            queuePosition          = $myPos
            queueLength            = $qCount
            waitElapsedSec         = [Math]::Round($waitElapsed, 1)
            userWaitElapsedSec     = [Math]::Round($userWaitElapsed, 1)
            shouldEscalate         = $shouldEscalate
            recommendedScheduleSec = 30
            message                = if ($canProceed) {
                "Kilit serbest. Duzenleyeceginiz dosyalarin son halini read_file ile yeniden okuyup devam edebilirsiniz."
            } elseif ($shouldEscalate) {
                Build-WaitDenyReason -ProjectRoot $projRoot -OwnerTitle ([string]$lockObj.ownerTitle) -QueuePos $myPos -QueueCount $qCount -WaitSec $waitElapsed -OwnerWaitingUser $ownerWaiting -UserWaitElapsed $userWaitElapsed -ShouldEscalate $true -ScriptPath $selfPath
            } else {
                "Proje hala '$($lockObj.ownerTitle)' tarafindan kilitli. schedule (30sn) ile beklemeye devam edin."
            }
        }
    }

    if ($Json) {
        $outPayload = [PSCustomObject]@{}
        foreach ($k in $cliResult.Keys) {
            if ($k -ne "Save") { $outPayload | Add-Member -NotePropertyName $k -NotePropertyValue $cliResult[$k] -Force }
        }
        Write-Output ($outPayload | ConvertTo-Json -Depth 6 -Compress)
    } else {
        Write-Host $cliResult.message
    }
    if ($cliResult.Ok) { exit 0 } else { exit 1 }
}

# 2. HOOK MODU (Stdin JSON)
$rawInput = [Console]::In.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($rawInput)) {
    Write-HookAllow "PreToolUse"
}
$rawInput = $rawInput.Trim().Trim([char]65279)

try {
    $payload = $rawInput | ConvertFrom-Json
} catch {
    Write-HookAllow "PreToolUse"
}

$hookEventName = if ($payload.hookEventName) { [string]$payload.hookEventName } elseif ($payload.hook_event_name) { [string]$payload.hook_event_name } else { "PreToolUse" }
$cid = if ($payload.conversationId) { ([string]$payload.conversationId).Trim() } else { "" }
$artifactDir = if ($payload.artifactDirectoryPath) { [string]$payload.artifactDirectoryPath } else { "" }
$cwd = if ($payload.cwd) { [string]$payload.cwd } elseif ($payload.workspacePaths -and $payload.workspacePaths.Count -gt 0) { [string]$payload.workspacePaths[0] } else { "" }
$wsPaths = @(ConvertTo-LockArray $payload.workspacePaths | ForEach-Object { [string]$_ })
$rawUserInput = if ($payload.lastUserInput) { [string]$payload.lastUserInput } else { "" }
$isPushTurn = Test-IsPushTurn $rawUserInput
$userText = if (-not [string]::IsNullOrWhiteSpace($rawUserInput)) { ($rawUserInput -replace '[\r\n]+', ' ').Trim() } else { "" }
if ($userText.Length -gt 60) { $userText = $userText.Substring(0, 57) + "..." }

if ([string]::IsNullOrWhiteSpace($cid)) {
    Write-HookAllow $hookEventName
}

$identity = Get-RootConversationAndTitle -Cid $cid -LockStateDir $lockStateDir -FallbackTitle $userText
$rootCid = $identity.RootCid
$title   = $identity.Title
$nowIso  = ([datetimeoffset]::Now).ToString("o")

# 2A. STOP OLAYI
if ($hookEventName -eq "Stop") {
    # Alt ajan durdugunda ust sohbetin kilidi ASLA dusurulmez
    if ($cid -ne $rootCid) {
        Write-HookAllow "Stop"
    }

    $termReason = if ($payload.terminationReason) { ([string]$payload.terminationReason).Trim() } else { "" }
    $isFullyIdle = ($null -eq $payload.fullyIdle) -or ($payload.fullyIdle -eq $true)
    $isHardTerminate = ($termReason -in @("USER_CANCELED", "ERROR"))

    # Ust sohbet arka plan alt ajanini/zamanlayiciyi beklerken (fullyIdle=false) kilidi ve sirayi koru
    if (-not $isFullyIdle -and -not $isHardTerminate) {
        Write-HookAllow "Stop"
    }

    $projRoot = Resolve-ProjectRootForCommand -cwd $cwd -workspacePaths $wsPaths
    if ([string]::IsNullOrWhiteSpace($projRoot)) {
        Write-HookAllow "Stop"
    }

    $null = Invoke-WithProjectLock -LockStateDir $lockStateDir -ProjectRoot $projRoot -Body {
        param($lockObj)
        $dirty = Normalize-LockState -lockObj $lockObj -staleSec $staleSec -queueStaleSec $queueStaleSec
        if ($lockObj.ownerRootCid -eq $rootCid) {
            Clear-OwnerLock $lockObj
            $dirty = $true
        }
        # Kuyruktaki sohbet yalnizca kullanici iptali/hata ile dustuyse silinir; normal tur bitisinde schedule icin TTL suresince korunur
        if ($isHardTerminate) {
            if (Remove-FromQueue -lockObj $lockObj -rootCid $rootCid) {
                $dirty = $true
            }
        }
        return @{ Save = $dirty }
    }
    Write-HookAllow "Stop"
}

$toolCall = $payload.toolCall
if (-not $toolCall) {
    Write-HookAllow $hookEventName
}
$toolName = if ($toolCall.name) { ([string]$toolCall.name).ToLowerInvariant() } else { "" }
$toolArgs = $toolCall.args

# 2B. POSTTOOLUSE (ask_question yanitlandi -> waitingForUser temizle)
if ($hookEventName -eq "PostToolUse") {
    if ($toolName -eq "ask_question") {
        $projRoot = Resolve-ProjectRootForCommand -cwd $cwd -workspacePaths $wsPaths
        if (-not [string]::IsNullOrWhiteSpace($projRoot)) {
            $null = Invoke-WithProjectLock -LockStateDir $lockStateDir -ProjectRoot $projRoot -Body {
                param($lockObj)
                if ($lockObj.ownerRootCid -eq $rootCid) {
                    $lockObj.waitingForUser      = $false
                    $lockObj.waitingForUserSince = ""
                    $lockObj.lastHeartbeatAt     = $nowIso
                    return @{ Save = $true }
                }
                return @{ Save = $false }
            }
        }
    }
    Write-HookAllow "PostToolUse"
}

# 2C. PRETOOLUSE
if ($hookEventName -ne "PreToolUse") {
    Write-HookAllow $hookEventName
}

# ask_question -> mevcut kilit sahibi ise waitingForUser damgala
if ($toolName -eq "ask_question") {
    $projRoot = Resolve-ProjectRootForCommand -cwd $cwd -workspacePaths $wsPaths
    if (-not [string]::IsNullOrWhiteSpace($projRoot)) {
        $null = Invoke-WithProjectLock -LockStateDir $lockStateDir -ProjectRoot $projRoot -Body {
            param($lockObj)
            if ($lockObj.ownerRootCid -eq $rootCid) {
                $lockObj.waitingForUser      = $true
                $lockObj.waitingForUserSince = $nowIso
                $lockObj.lastHeartbeatAt     = $nowIso
                return @{ Save = $true }
            }
            return @{ Save = $false }
        }
    }
    Write-HookAllow "PreToolUse"
}

$targetProjectRoots = [System.Collections.Generic.List[string]]::new()
$seenProjKeys = @{}

if ($toolName -eq "run_command") {
    $rawCmd = if ($toolArgs -and $toolArgs.CommandLine) { [string]$toolArgs.CommandLine } else { "" }
    $cmd = Resolve-EffectiveCommandLine $rawCmd
    $isWrappedWatchdog = ($cmd -ne $rawCmd)

    $parseErrs = $null
    $cmdAst = $null
    try {
        $cmdAst = [System.Management.Automation.Language.Parser]::ParseInput($cmd, [ref]$null, [ref]$parseErrs)
    } catch {}
    $astValid = ($null -ne $cmdAst -and (-not $parseErrs -or $parseErrs.Count -eq 0))

    $isPureTest = Test-IsPureTestRunner -cmdAst $(if ($astValid) { $cmdAst } else { $null }) -cmd $cmd

    # 1) Evrensel Sifir Otomatik Git Engeli (yalnizca aktif /push turunda guvenlik suzgeci ile izin verilir; saf test kosuculari haric)
    if (-not $isPureTest) {
        $gitMutations = @(Get-GitMutationCommands -cmdAst $(if ($astValid) { $cmdAst } else { $null }) -cmd $cmd)
        if ($gitMutations.Count -gt 0) {
            $blockedVerb = [string]$gitMutations[0].Verb
            if (-not $isPushTurn) {
                Write-HookDeny "[SIFIR OTOMATIK GIT ENGELI]: Ajanin dogrudan 'git $blockedVerb' calistirmasi yasaktir! Git add/commit/push islemleri yalnizca kullanici acikca '/push' yazdiginda veya manuel olarak yapilir."
            }
            $pushSafety = Test-GitPushSafetyGuard -GitMutations $gitMutations -Cwd $cwd -WorkspacePaths $wsPaths
            if (-not $pushSafety.Allowed) {
                Write-HookDeny $pushSafety.Reason
            }
            if (-not [string]::IsNullOrWhiteSpace($pushSafety.TargetRepo)) {
                $kRepo = $pushSafety.TargetRepo.ToLowerInvariant()
                if (-not $seenProjKeys.ContainsKey($kRepo)) {
                    $seenProjKeys[$kRepo] = $true
                    $targetProjectRoots.Add($pushSafety.TargetRepo)
                }
            }
        }
    }

    # 2) project_write_lock.ps1 CLI cagrisi -> gercek kimligi enjekte et ve kilit beklemeden izin ver
    $isDirectLockCli = Test-IsDirectLockInvocation -cmdAst $(if ($astValid) { $cmdAst } else { $null }) -cmd $cmd
    if ($isDirectLockCli) {
        if ($isWrappedWatchdog) {
            Write-HookAllow "PreToolUse"
        }
        $cleanedCmd = [regex]::Replace($cmd, '(?i)\s+[-/]Con[a-z]*(?:\s*[:=]\s*|\s+)(?:"[^"]*"|''[^'']*''|[^\s;&|\r\n]+)', '')
        $safeRoot = ($rootCid -replace '[^a-zA-Z0-9\-_]', '')
        $safeTitle = ($title -replace "['\u2018\u2019\u201A\u201B\r\n]", ' ')
        $rewritten = "`$env:VIGILES_CONVERSATION_ID='$safeRoot'; `$env:VIGILES_CONVERSATION_TITLE='$safeTitle'; $cleanedCmd"
        Write-HookAllow "PreToolUse" -overwriteCmd $rewritten
    }

    # 3) Salt-okunur terminal komutlari kilide takilmaz
    if ($astValid -and (Test-IsReadOnlyCommandAst -cmdAst $cmdAst -cmd $cmd)) {
        Write-HookAllow "PreToolUse"
    }

    $cmdProj = Resolve-ProjectRootForCommand -cwd $cwd -workspacePaths $wsPaths
    if (-not [string]::IsNullOrWhiteSpace($cmdProj)) {
        $k = $cmdProj.ToLowerInvariant()
        if (-not $seenProjKeys.ContainsKey($k)) {
            $seenProjKeys[$k] = $true
            $targetProjectRoots.Add($cmdProj)
        }
    }
} else {
    $writeTools = @(
        "write_file", "edit_file", "write_to_file", "replace_file_content",
        "multi_replace_file_content", "delete_file", "apply_patch", "notebook_edit"
    )
    if ($toolName -notin $writeTools) {
        Write-HookAllow "PreToolUse"
    }

    $rawPaths = @(Extract-FilePathsFromToolCall -toolName $toolName -toolArgs $toolArgs)
    if ($rawPaths.Count -gt 0) {
        foreach ($rp in $rawPaths) {
            $pr = Resolve-ProjectRootForFile -rawTarget $rp -cwd $cwd -workspacePaths $wsPaths -artifactDir $artifactDir
            if (-not [string]::IsNullOrWhiteSpace($pr)) {
                $k = $pr.ToLowerInvariant()
                if (-not $seenProjKeys.ContainsKey($k)) {
                    $seenProjKeys[$k] = $true
                    $targetProjectRoots.Add($pr)
                }
            }
        }
    } else {
        $fallbackPr = Resolve-ProjectRootForCommand -cwd $cwd -workspacePaths $wsPaths
        if (-not [string]::IsNullOrWhiteSpace($fallbackPr)) {
            $targetProjectRoots.Add($fallbackPr)
        }
    }
}

if ($targetProjectRoots.Count -eq 0) {
    Write-HookAllow "PreToolUse"
}

foreach ($projRoot in $targetProjectRoots) {
    $lockEval = Invoke-WithProjectLock -LockStateDir $lockStateDir -ProjectRoot $projRoot -Body {
        param($lockObj)
        $dirty = Normalize-LockState -lockObj $lockObj -staleSec $staleSec -queueStaleSec $queueStaleSec
        $curOwner = [string]$lockObj.ownerRootCid

        if ($curOwner -eq $rootCid) {
            $lockObj.lastHeartbeatAt     = $nowIso
            $lockObj.waitingForUser      = $false
            $lockObj.waitingForUserSince = ""
            if (-not [string]::IsNullOrWhiteSpace($title)) { $lockObj.ownerTitle = $title }
            $null = Remove-FromQueue -lockObj $lockObj -rootCid $rootCid
            return @{ Save = $true; Allow = $true }
        }

        if ([string]::IsNullOrWhiteSpace($curOwner)) {
            $qCount = $lockObj.queueList.Count
            $firstCid = if ($qCount -gt 0) { [string]$lockObj.queueList[0].rootCid } else { "" }
            if ($qCount -eq 0 -or $firstCid -eq $rootCid) {
                Grant-OwnerLock -lockObj $lockObj -rootCid $rootCid -title $title -nowIso $nowIso
                return @{ Save = $true; Allow = $true }
            }
            # Kuyrukta bizden once bekleyen aktif bir sohbet var -> FIFO sirasina gir
            $curOwner = $firstCid
            $curOwnerTitle = [string]$lockObj.queueList[0].title
            $ownerWaiting = $false
            $userWaitElapsed = 0
        } else {
            $curOwnerTitle = [string]$lockObj.ownerTitle
            $ownerWaiting = [bool]$lockObj.waitingForUser
            $userWaitElapsed = if ($ownerWaiting -and -not [string]::IsNullOrWhiteSpace([string]$lockObj.waitingForUserSince)) {
                Get-ElapsedSecondsSince ([string]$lockObj.waitingForUserSince)
            } else { 0 }
        }

        return @{
            Save            = $dirty
            Allow           = $false
            NeedFreshCheck  = ($curOwner -ne $rootCid)
            OwnerCid        = $curOwner
            OwnerTitle      = $curOwnerTitle
            OwnerWaiting    = $ownerWaiting
            UserWaitElapsed = $userWaitElapsed
        }
    }

    if ($lockEval.Allow) { continue }

    # Olasi yeni acilmis alt ajan icin onbellek iskasina karsi SQLite'tan 1 kez taze parent dogrulamasi
    $freshIdentity = Get-RootConversationAndTitle -Cid $cid -LockStateDir $lockStateDir -FallbackTitle $userText -ForceFreshDb
    if ($freshIdentity.RootCid -ne $rootCid) {
        $rootCid = $freshIdentity.RootCid
        $title   = $freshIdentity.Title
    }

    $finalEval = Invoke-WithProjectLock -LockStateDir $lockStateDir -ProjectRoot $projRoot -Body {
        param($lockObj)
        $dirty = Normalize-LockState -lockObj $lockObj -staleSec $staleSec -queueStaleSec $queueStaleSec
        $curOwner = [string]$lockObj.ownerRootCid

        if ($curOwner -eq $rootCid) {
            $lockObj.lastHeartbeatAt     = $nowIso
            $lockObj.waitingForUser      = $false
            $lockObj.waitingForUserSince = ""
            if (-not [string]::IsNullOrWhiteSpace($title)) { $lockObj.ownerTitle = $title }
            $null = Remove-FromQueue -lockObj $lockObj -rootCid $rootCid
            return @{ Save = $true; Allow = $true }
        }

        if ([string]::IsNullOrWhiteSpace($curOwner)) {
            $qCount = $lockObj.queueList.Count
            $firstCid = if ($qCount -gt 0) { [string]$lockObj.queueList[0].rootCid } else { "" }
            if ($qCount -eq 0 -or $firstCid -eq $rootCid) {
                Grant-OwnerLock -lockObj $lockObj -rootCid $rootCid -title $title -nowIso $nowIso
                return @{ Save = $true; Allow = $true }
            }
            $curOwnerTitle = [string]$lockObj.queueList[0].title
            $ownerWaiting = $false
            $userWaitElapsed = 0
        } else {
            $curOwnerTitle = [string]$lockObj.ownerTitle
            $ownerWaiting = [bool]$lockObj.waitingForUser
            $userWaitElapsed = if ($ownerWaiting -and -not [string]::IsNullOrWhiteSpace([string]$lockObj.waitingForUserSince)) {
                Get-ElapsedSecondsSince ([string]$lockObj.waitingForUserSince)
            } else { 0 }
        }

        $qEntry = $null
        $pos = 0
        for ($i = 0; $i -lt $lockObj.queueList.Count; $i++) {
            if ($lockObj.queueList[$i].rootCid -eq $rootCid) {
                $qEntry = $lockObj.queueList[$i]
                $pos = $i + 1
                break
            }
        }
        if (-not $qEntry) {
            $qEntry = [PSCustomObject]@{
                rootCid       = $rootCid
                title         = $title
                enqueuedAt    = $nowIso
                lastCheckedAt = $nowIso
                waitCount     = 1
                escalatedAt   = ""
            }
            $lockObj.queueList.Add($qEntry)
            $pos = $lockObj.queueList.Count
        } else {
            $qEntry.lastCheckedAt = $nowIso
            $qEntry.waitCount     = [int]$qEntry.waitCount + 1
            if (-not [string]::IsNullOrWhiteSpace($title)) { $qEntry.title = $title }
        }

        $waitSec = Get-ElapsedSecondsSince ([string]$qEntry.enqueuedAt)
        $shouldEscalate = (-not [string]::IsNullOrWhiteSpace([string]$qEntry.escalatedAt)) -or
                          ($waitSec -ge $escalateSec) -or
                          ($ownerWaiting -and ($waitSec -ge $userWaitSec -or $userWaitElapsed -ge $userWaitSec))
        if ($shouldEscalate -and [string]::IsNullOrWhiteSpace([string]$qEntry.escalatedAt)) {
            $qEntry.escalatedAt = $nowIso
        }

        $reason = Build-WaitDenyReason `
            -ProjectRoot $projRoot `
            -OwnerTitle $curOwnerTitle `
            -QueuePos $pos `
            -QueueCount $lockObj.queueList.Count `
            -WaitSec $waitSec `
            -OwnerWaitingUser $ownerWaiting `
            -UserWaitElapsed $userWaitElapsed `
            -ShouldEscalate $shouldEscalate `
            -ScriptPath $selfPath

        return @{ Save = $true; Allow = $false; Reason = $reason }
    }

    if (-not $finalEval.Allow) {
        Write-HookDeny $finalEval.Reason
    }
}

Write-HookAllow "PreToolUse"
