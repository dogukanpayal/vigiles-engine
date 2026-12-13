# core/scripts/visual_report_generator.ps1
# Vigiles Engine - Dusuk Tokenli Gorsel Degisiklik Raporu Uretici (/rapor)
# Base64 gomulu sade HTML raporu uretir ve raporlari otomatik olarak .gitignore + info/exclude icine kaydeder.

param(
    [string]$ProjectDir = "",
    [string]$ArtifactDir = "",
    [string]$ManifestPath = "",
    [string]$TemplatePath = "",
    [string]$ConversationId = "",
    [string]$Mode = "",
    [string]$Title = "Görsel Değişiklik Raporu",
    [string]$Summary = "",
    [string]$ItemsJson = "",
    [switch]$ScanArtifactImages = $false,
    [switch]$Json = $false
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if ([string]::IsNullOrWhiteSpace($ConversationId) -and -not [string]::IsNullOrWhiteSpace($env:VIGILES_CONVERSATION_ID)) {
    $ConversationId = $env:VIGILES_CONVERSATION_ID.Trim()
}
if ([string]::IsNullOrWhiteSpace($ArtifactDir) -and -not [string]::IsNullOrWhiteSpace($env:VIGILES_ARTIFACT_DIR)) {
    $ArtifactDir = $env:VIGILES_ARTIFACT_DIR.Trim()
}
if ([string]::IsNullOrWhiteSpace($ArtifactDir) -and -not [string]::IsNullOrWhiteSpace($ConversationId)) {
    $candidateArt = Join-Path $HOME ".gemini\antigravity\brain\$ConversationId"
    if (Test-Path -LiteralPath $candidateArt) {
        $ArtifactDir = $candidateArt
    }
}

function ConvertTo-ItemArray($val) {
    if ($null -eq $val) { return @() }
    if ($val -is [System.Array]) { return $val }
    if ($val -is [System.Collections.IEnumerable] -and -not ($val -is [string])) {
        $list = @()
        foreach ($x in $val) { $list += $x }
        return $list
    }
    return @($val)
}

function Html-Escape([string]$text) {
    if ($null -eq $text) { return "" }
    return [System.Net.WebUtility]::HtmlEncode($text)
}

function Format-GitArg([string]$arg) {
    if ($null -eq $arg -or $arg -eq "") { return '""' }
    if ($arg -notmatch '[\s"]') { return $arg }
    $escaped = [regex]::Replace($arg, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

function Invoke-GitLocal {
    param(
        [string]$WorkingDir,
        [string[]]$GitArgs
    )
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "git"
        $psi.Arguments = (($GitArgs | ForEach-Object { Format-GitArg $_ }) -join " ")
        if (-not [string]::IsNullOrWhiteSpace($WorkingDir) -and (Test-Path -LiteralPath $WorkingDir)) {
            $psi.WorkingDirectory = $WorkingDir
        }
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

        $proc = [System.Diagnostics.Process]::Start($psi)
        $errTask = $proc.StandardError.ReadToEndAsync()
        $stdout = $proc.StandardOutput.ReadToEnd()
        $proc.WaitForExit()
        $stderr = $errTask.GetAwaiter().GetResult()
        return @{ ExitCode = $proc.ExitCode; StdOut = $stdout; StdErr = $stderr }
    } catch {
        return @{ ExitCode = 1; StdOut = ""; StdErr = $_.Exception.Message }
    }
}

function Resolve-ProjectContext([string]$rawProjectDir, [string]$artDir) {
    $startDir = $rawProjectDir
    if ([string]::IsNullOrWhiteSpace($startDir) -and -not [string]::IsNullOrWhiteSpace($artDir)) {
        $wtFile = Join-Path $artDir ".vigiles_worktree"
        if (Test-Path -LiteralPath $wtFile) {
            try {
                $wtObj = [System.IO.File]::ReadAllText($wtFile, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279) | ConvertFrom-Json
                if ($wtObj -and $wtObj.worktreePath -and (Test-Path -LiteralPath $wtObj.worktreePath)) {
                    $startDir = [string]$wtObj.worktreePath
                }
            } catch {}
        }
    }
    if ([string]::IsNullOrWhiteSpace($startDir)) {
        $startDir = (Get-Location).Path
    }
    $fullStart = [System.IO.Path]::GetFullPath($startDir)

    $insideRes = Invoke-GitLocal -WorkingDir $fullStart -GitArgs @("rev-parse", "--is-inside-work-tree")
    if ($insideRes.ExitCode -eq 0 -and $insideRes.StdOut.Trim() -eq "true") {
        $topRes = Invoke-GitLocal -WorkingDir $fullStart -GitArgs @("rev-parse", "--show-toplevel")
        $repoRoot = if ($topRes.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($topRes.StdOut)) {
            [System.IO.Path]::GetFullPath($topRes.StdOut.Trim())
        } else {
            $fullStart
        }

        $commonRes = Invoke-GitLocal -WorkingDir $repoRoot -GitArgs @("rev-parse", "--git-common-dir")
        $commonGitDir = ""
        if ($commonRes.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($commonRes.StdOut)) {
            $rawCommon = $commonRes.StdOut.Trim()
            if ([System.IO.Path]::IsPathRooted($rawCommon)) {
                $commonGitDir = [System.IO.Path]::GetFullPath($rawCommon)
            } else {
                $commonGitDir = [System.IO.Path]::GetFullPath((Join-Path $repoRoot $rawCommon))
            }
        }

        return @{
            IsGitRepo    = $true
            RepoRoot     = $repoRoot
            CommonGitDir = $commonGitDir
        }
    }

    return @{
        IsGitRepo    = $false
        RepoRoot     = $fullStart
        CommonGitDir = ""
    }
}

function Ensure-IgnoreEntriesInFile {
    param(
        [string]$FilePath,
        [string]$HeaderComment,
        [string[]]$RequiredPatterns
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $existingNormalized = @{}

    if (Test-Path -LiteralPath $FilePath) {
        $raw = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
        if (-not [string]::IsNullOrEmpty($raw)) {
            foreach ($line in ($raw -split "`r?`n")) {
                $lines.Add($line)
                $t = $line.Trim()
                if (-not [string]::IsNullOrEmpty($t) -and -not $t.StartsWith("#")) {
                    $norm = $t.TrimStart('/').TrimEnd('/')
                    $existingNormalized[$norm.ToLowerInvariant()] = $true
                    $existingNormalized[$t.TrimStart('/').ToLowerInvariant()] = $true
                }
            }
        }
    }

    $toAdd = [System.Collections.Generic.List[string]]::new()
    foreach ($pat in $RequiredPatterns) {
        $patKey = $pat.Trim().TrimStart('/').TrimEnd('/').ToLowerInvariant()
        $patRawKey = $pat.Trim().TrimStart('/').ToLowerInvariant()
        if (-not $existingNormalized.ContainsKey($patKey) -and -not $existingNormalized.ContainsKey($patRawKey)) {
            $toAdd.Add($pat)
        }
    }

    if ($toAdd.Count -eq 0 -and (Test-Path -LiteralPath $FilePath)) {
        return $false
    }

    $parentDir = Split-Path -Parent $FilePath
    if (-not [string]::IsNullOrWhiteSpace($parentDir) -and -not (Test-Path -LiteralPath $parentDir)) {
        New-Item -ItemType Directory -Path $parentDir -Force | Out-Null
    }

    while ($lines.Count -gt 0 -and [string]::IsNullOrWhiteSpace($lines[$lines.Count - 1])) {
        $lines.RemoveAt($lines.Count - 1)
    }

    if ($toAdd.Count -gt 0) {
        if ($lines.Count -gt 0) {
            $lines.Add("")
        }
        if (-not [string]::IsNullOrWhiteSpace($HeaderComment)) {
            $lines.Add($HeaderComment)
        }
        foreach ($p in $toAdd) {
            $lines.Add($p)
        }
    }

    $finalText = ($lines.ToArray() -join "`n").TrimEnd("`n") + "`n"
    [System.IO.File]::WriteAllText($FilePath, $finalText, $Utf8NoBom)
    return $true
}

function Ensure-ReportGitProtection($ctx) {
    $patterns = @(".vigiles-raporlar/", "*.vigiles-rapor.html")
    $giPath = Join-Path $ctx.RepoRoot ".gitignore"
    $giUpdated = Ensure-IgnoreEntriesInFile -FilePath $giPath -HeaderComment "# Vigiles Visual Reports (Never commit/push)" -RequiredPatterns $patterns

    $excludeUpdated = $false
    if ($ctx.IsGitRepo -and -not [string]::IsNullOrWhiteSpace($ctx.CommonGitDir) -and (Test-Path -LiteralPath $ctx.CommonGitDir)) {
        $excludePath = Join-Path $ctx.CommonGitDir "info\exclude"
        $excludeUpdated = Ensure-IgnoreEntriesInFile -FilePath $excludePath -HeaderComment "# Vigiles Visual Reports (Local exclude)" -RequiredPatterns $patterns
    }

    return @{
        GitIgnorePath    = $giPath
        GitIgnoreUpdated = $giUpdated
        ExcludeUpdated   = $excludeUpdated
    }
}

function Resolve-TemplateFile([string]$explicitTpl, [string]$repoRoot) {
    $candidates = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($explicitTpl)) { $candidates.Add($explicitTpl) }
    if (-not [string]::IsNullOrWhiteSpace($repoRoot)) {
        $candidates.Add((Join-Path $repoRoot "core\templates\visual_report.template.html"))
    }
    if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONFIG_DIR)) {
        $candidates.Add((Join-Path $env:VIGILES_CONFIG_DIR "templates\visual_report.template.html"))
    }
    $candidates.Add((Join-Path $PSScriptRoot "..\templates\visual_report.template.html"))
    $candidates.Add((Join-Path $HOME ".gemini\config\templates\visual_report.template.html"))

    foreach ($c in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($c) -and (Test-Path -LiteralPath $c -PathType Leaf)) {
            return [System.IO.Path]::GetFullPath($c)
        }
    }
    return ""
}

function Resolve-ImagePath([string]$rawPath, [string]$artDir, [string]$repoRoot) {
    if ([string]::IsNullOrWhiteSpace($rawPath)) { return "" }
    $clean = $rawPath.Trim()
    if ($clean -match '^file:///') {
        try {
            $uri = [System.Uri]$clean
            $clean = $uri.LocalPath
        } catch {}
    }

    $probes = [System.Collections.Generic.List[string]]::new()
    if ([System.IO.Path]::IsPathRooted($clean)) {
        $probes.Add($clean)
    } else {
        if (-not [string]::IsNullOrWhiteSpace($artDir)) {
            $probes.Add((Join-Path $artDir $clean))
            $probes.Add((Join-Path $artDir (Join-Path "screenshots" $clean)))
        }
        if (-not [string]::IsNullOrWhiteSpace($repoRoot)) {
            $probes.Add((Join-Path $repoRoot $clean))
        }
    }

    foreach ($p in $probes) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p -PathType Leaf)) {
            return [System.IO.Path]::GetFullPath($p)
        }
    }
    return ""
}

function Get-MimeTypeForImage([string]$path) {
    $ext = ([System.IO.Path]::GetExtension($path)).ToLowerInvariant()
    switch ($ext) {
        ".png"  { return "image/png" }
        ".jpg"  { return "image/jpeg" }
        ".jpeg" { return "image/jpeg" }
        ".webp" { return "image/webp" }
        ".gif"  { return "image/gif" }
        default { return "image/png" }
    }
}

function Convert-ImageToDataUri([string]$imgPath) {
    if ([string]::IsNullOrWhiteSpace($imgPath) -or -not (Test-Path -LiteralPath $imgPath -PathType Leaf)) {
        return $null
    }
    try {
        $info = Get-Item -LiteralPath $imgPath
        # Bellek korumasi: 15 MB ustu gorseller raporu sisirmesin
        if ($info.Length -le 0 -or $info.Length -gt 15728640) {
            return $null
        }
        $bytes = [System.IO.File]::ReadAllBytes($imgPath)
        $b64 = [System.Convert]::ToBase64String($bytes)
        $mime = Get-MimeTypeForImage $imgPath
        return "data:$mime;base64,$b64"
    } catch {
        return $null
    }
}

function Resolve-BadgeClass([string]$badgeText) {
    $t = if ($badgeText) { $badgeText.Trim().ToLowerInvariant() } else { "" }
    if ($t -match 'eklen|yeni|added|new') { return "badge-added" }
    if ($t -match 'duzelt|düzelt|fix|onar') { return "badge-fixed" }
    return "badge-updated"
}

function Detect-SessionMode([string]$explicitMode, [string]$artDir, [string]$cid = "") {
    if (-not [string]::IsNullOrWhiteSpace($explicitMode)) {
        $m = $explicitMode.Trim().ToLowerInvariant()
        if ($m -eq "pro" -or $m -eq "/pro") { return "/pro" }
        if ($m -eq "lite" -or $m -eq "/lite") { return "/lite" }
        return $explicitMode.Trim()
    }
    if (-not [string]::IsNullOrWhiteSpace($artDir)) {
        $wtFile = Join-Path $artDir ".vigiles_worktree"
        if (Test-Path -LiteralPath $wtFile) { return "/pro" }

        $sessFile = Join-Path $artDir ".vigiles_session"
        if (Test-Path -LiteralPath $sessFile) { return "/pro" }

        $activeFile = Join-Path $artDir ".vigiles_active"
        if (Test-Path -LiteralPath $activeFile) {
            try {
                $markerVal = ([System.IO.File]::ReadAllText($activeFile, [System.Text.Encoding]::UTF8)).Trim().ToLowerInvariant()
                if ($markerVal -eq "pro" -or $markerVal -eq "/pro") { return "/pro" }
                if ($markerVal -eq "lite" -or $markerVal -eq "/lite") { return "/lite" }
            } catch {}
        }
    }

    $lookupKey = if (-not [string]::IsNullOrWhiteSpace($cid)) { $cid } elseif (-not [string]::IsNullOrWhiteSpace($artDir)) { Split-Path -Leaf $artDir } else { "" }
    if (-not [string]::IsNullOrWhiteSpace($lookupKey)) {
        $cfgRoot = if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONFIG_DIR)) { $env:VIGILES_CONFIG_DIR } else { Join-Path $HOME ".gemini\config" }
        $safeKey = ($lookupKey -replace '[^a-zA-Z0-9\-_]', '_')
        if ($safeKey.Length -gt 80) { $safeKey = $safeKey.Substring(0, 80) }
        $missionFile = Join-Path (Join-Path $cfgRoot "state\missions") "$safeKey.json"
        if (Test-Path -LiteralPath $missionFile) {
            try {
                $mObj = ([System.IO.File]::ReadAllText($missionFile, [System.Text.Encoding]::UTF8)).Trim().Trim([char]65279) | ConvertFrom-Json
                if ($mObj -and $mObj.mode) {
                    $mm = ([string]$mObj.mode).Trim().ToLowerInvariant()
                    if ($mm -eq "pro") { return "/pro" }
                    if ($mm -eq "lite") { return "/lite" }
                }
            } catch {}
        }
    }

    return "Vigiles"
}

function Build-ReportItemsHtml($itemsList, [string]$artDir, [string]$repoRoot) {
    if (-not $itemsList -or $itemsList.Count -eq 0) {
        return @"
      <div class="empty-state">
        <h2>Henüz görsel değişiklik kaydı bulunamadı</h2>
        <p>Bu oturumda arayüz ekran görüntüsü veya görsel değişiklik notu oluşturulmamış.</p>
      </div>
"@
    }

    $sb = [System.Text.StringBuilder]::new()
    $idx = 1
    foreach ($it in $itemsList) {
        $numStr = "{0:D2}" -f $idx
        $rawTitle = if ($it.title) { [string]$it.title } else { "Görsel Değişiklik #$idx" }
        $rawDesc  = if ($it.description) { [string]$it.description } elseif ($it.note) { [string]$it.note } else { "Arayüz bileşeninde güncelleme yapıldı." }
        $rawBadge = if ($it.badge) { [string]$it.badge } else { "Güncellendi" }
        $badgeCls = Resolve-BadgeClass $rawBadge

        $rawShot = ""
        if ($it.screenshot) { $rawShot = [string]$it.screenshot }
        elseif ($it.image) { $rawShot = [string]$it.image }
        elseif ($it.path) { $rawShot = [string]$it.path }

        $resolvedShot = Resolve-ImagePath -rawPath $rawShot -artDir $artDir -repoRoot $repoRoot
        $dataUri = if ($resolvedShot) { Convert-ImageToDataUri $resolvedShot } else { $null }
        $shotName = if ($resolvedShot) { [System.IO.Path]::GetFileName($resolvedShot) } elseif ($rawShot) { [System.IO.Path]::GetFileName($rawShot) } else { "goruntu-$numStr.png" }

        $escTitle = Html-Escape $rawTitle
        $escDesc  = Html-Escape $rawDesc
        $escBadge = Html-Escape $rawBadge
        $escShotName = Html-Escape $shotName

        $imgPartHtml = if ($dataUri) {
            "<img class=`"shot-img`" src=`"$dataUri`" alt=`"$escTitle`" loading=`"lazy`" onerror=`"this.closest('.shot-trigger').classList.add('is-error')`">"
        } else {
            "<img class=`"shot-img`" src=`"`" alt=`"$escTitle`" style=`"display:none`">"
        }
        $btnErrClass = if ($dataUri) { "" } else { " is-error" }

        $filesHtml = [System.Text.StringBuilder]::new()
        $fileItems = @(ConvertTo-ItemArray $it.files)
        foreach ($f in $fileItems) {
            if ([string]::IsNullOrWhiteSpace([string]$f)) { continue }
            $escFile = Html-Escape ([string]$f).Replace('\', '/')
            $null = $filesHtml.Append("<span class=`"file-tag`">$escFile</span>")
        }
        $filesBlock = if ($filesHtml.Length -gt 0) {
            "<div class=`"file-tags`">$($filesHtml.ToString())</div>"
        } else {
            ""
        }

        $null = $sb.AppendLine(@"
      <article class="report-item">
        <div class="shot-column">
          <button type="button" class="shot-trigger$btnErrClass" data-title="$escTitle" aria-label="$escTitle ekran görüntüsünü büyüt">
            $imgPartHtml
            <div class="shot-fallback">Ekran görüntüsü yüklenemedi ($escShotName)</div>
            <div class="shot-caption">
              <span>$escShotName</span>
              <span>Büyüt</span>
            </div>
          </button>
        </div>
        <div class="detail-column">
          <div class="item-meta">
            <span class="item-index">#$numStr</span>
            <span class="badge $badgeCls">$escBadge</span>
          </div>
          <h2 class="item-title">$escTitle</h2>
          <p class="item-desc">$escDesc</p>
          $filesBlock
        </div>
      </article>
"@)
        $idx++
    }
    return $sb.ToString()
}

# --- ANA AKIS ---

$ctx = Resolve-ProjectContext -rawProjectDir $ProjectDir -artDir $ArtifactDir

# 1. Rapor uretilmeden ONCE .gitignore + info/exclude guvencesini yaz
$gitProtection = Ensure-ReportGitProtection $ctx

# 2. Sablonu yukle
$resolvedTpl = Resolve-TemplateFile -explicitTpl $TemplatePath -repoRoot $ctx.RepoRoot
if ([string]::IsNullOrWhiteSpace($resolvedTpl)) {
    Write-Error "[HATA]: visual_report.template.html sablonu bulunamadi!"
    exit 1
}
$tplRaw = [System.IO.File]::ReadAllText($resolvedTpl, [System.Text.Encoding]::UTF8)

# 3. Gorsel degisiklik listesini yukle (ItemsJson -> ManifestPath -> ScanArtifactImages)
$items = [System.Collections.Generic.List[object]]::new()
$manifestSummary = ""
$manifestMode = ""

if (-not [string]::IsNullOrWhiteSpace($ItemsJson)) {
    try {
        $parsedItems = $ItemsJson | ConvertFrom-Json
        foreach ($pi in (ConvertTo-ItemArray $parsedItems)) {
            $items.Add($pi)
        }
    } catch {}
} else {
    $resolvedManifest = $ManifestPath
    if ([string]::IsNullOrWhiteSpace($resolvedManifest) -and -not [string]::IsNullOrWhiteSpace($ArtifactDir)) {
        $resolvedManifest = Join-Path $ArtifactDir "visual_changes.json"
    }

    if (-not [string]::IsNullOrWhiteSpace($resolvedManifest) -and (Test-Path -LiteralPath $resolvedManifest -PathType Leaf)) {
        try {
            $mRaw = [System.IO.File]::ReadAllText($resolvedManifest, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279)
            if (-not [string]::IsNullOrWhiteSpace($mRaw)) {
                $mObj = $mRaw | ConvertFrom-Json
                if ($mObj -is [System.Array]) {
                    foreach ($x in $mObj) { $items.Add($x) }
                } elseif ($mObj) {
                    if ($mObj.taskSummary) { $manifestSummary = [string]$mObj.taskSummary }
                    if ($mObj.mode) { $manifestMode = [string]$mObj.mode }
                    if ($mObj.PSObject.Properties["items"]) {
                        foreach ($x in (ConvertTo-ItemArray $mObj.items)) { $items.Add($x) }
                    } elseif ($mObj.PSObject.Properties["screenshot"] -or $mObj.PSObject.Properties["image"]) {
                        $items.Add($mObj)
                    }
                }
            }
        } catch {}
    } elseif ($ScanArtifactImages -and -not [string]::IsNullOrWhiteSpace($ArtifactDir) -and (Test-Path -LiteralPath $ArtifactDir)) {
        $searchDirs = @($ArtifactDir)
        $shotsDir = Join-Path $ArtifactDir "screenshots"
        if (Test-Path -LiteralPath $shotsDir) { $searchDirs += $shotsDir }

        $imgFiles = [System.Collections.Generic.List[object]]::new()
        foreach ($sd in $searchDirs) {
            $found = Get-ChildItem -LiteralPath $sd -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -match '^\.(png|jpg|jpeg|webp)$' } |
                Sort-Object LastWriteTime
            foreach ($f in $found) { $imgFiles.Add($f) }
        }
        foreach ($imgFile in $imgFiles) {
            $cleanStem = ($imgFile.BaseName -replace '[_-]+', ' ').Trim()
            if ([string]::IsNullOrWhiteSpace($cleanStem)) { $cleanStem = "Ekran Görüntüsü" }
            $items.Add([PSCustomObject]@{
                screenshot  = $imgFile.FullName
                title       = $cleanStem
                description = "Oturum sırasında yakalanan arayüz ekran görüntüsü."
                files       = @()
                badge       = "Güncellendi"
            })
        }
    }
}

# 4. Sablon alanlarini doldur
$projectName = Split-Path -Leaf $ctx.RepoRoot
if ([string]::IsNullOrWhiteSpace($projectName)) { $projectName = "Proje" }

$rawModeInput = if ($Mode) { $Mode } else { $manifestMode }
$finalMode = Detect-SessionMode -explicitMode $rawModeInput -artDir $ArtifactDir -cid $ConversationId
$finalSummary = if (-not [string]::IsNullOrWhiteSpace($Summary)) { $Summary } elseif (-not [string]::IsNullOrWhiteSpace($manifestSummary)) { $manifestSummary } else { "Uygulamanın görünen arayüzünde yapılan değişikliklerin ekran görüntülü özeti." }
$generatedAt = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")

$itemsHtml = Build-ReportItemsHtml -itemsList $items -artDir $ArtifactDir -repoRoot $ctx.RepoRoot

$htmlOut = $tplRaw
$htmlOut = $htmlOut.Replace("{{REPORT_TITLE}}", (Html-Escape $Title))
$htmlOut = $htmlOut.Replace("{{TASK_SUMMARY}}", (Html-Escape $finalSummary))
$htmlOut = $htmlOut.Replace("{{PROJECT_NAME}}", (Html-Escape $projectName))
$htmlOut = $htmlOut.Replace("{{MODE_BADGE}}", (Html-Escape $finalMode))
$htmlOut = $htmlOut.Replace("{{GENERATED_AT}}", (Html-Escape $generatedAt))
$htmlOut = $htmlOut.Replace("{{ITEM_COUNT}}", [string]$items.Count)
$htmlOut = $htmlOut.Replace("{{REPORT_ITEMS_HTML}}", $itemsHtml)

# 5. Proje ici .vigiles-raporlar/ altina yaz
$reportsDir = Join-Path $ctx.RepoRoot ".vigiles-raporlar"
if (-not (Test-Path -LiteralPath $reportsDir)) {
    New-Item -ItemType Directory -Path $reportsDir -Force | Out-Null
}

$stamp = (Get-Date).ToString("yyyyMMdd-HHmmss")
$reportFileName = "rapor-$stamp.vigiles-rapor.html"
$reportFilePath = Join-Path $reportsDir $reportFileName
$dupIdx = 1
while (Test-Path -LiteralPath $reportFilePath) {
    $reportFileName = ("rapor-{0}-{1:D2}.vigiles-rapor.html" -f $stamp, $dupIdx)
    $reportFilePath = Join-Path $reportsDir $reportFileName
    $dupIdx++
}

[System.IO.File]::WriteAllText($reportFilePath, $htmlOut, $Utf8NoBom)

# 6. Antigravity artifact onizleme kopyasi (yan panel acilisi icin)
$artifactPreviewPath = ""
if (-not [string]::IsNullOrWhiteSpace($ArtifactDir)) {
    try {
        if (-not (Test-Path -LiteralPath $ArtifactDir)) {
            New-Item -ItemType Directory -Path $ArtifactDir -Force | Out-Null
        }
        $artifactPreviewPath = Join-Path $ArtifactDir "visual_report.html"
        [System.IO.File]::WriteAllText($artifactPreviewPath, $htmlOut, $Utf8NoBom)
    } catch {
        $artifactPreviewPath = ""
    }
}

$resultObj = [PSCustomObject]@{
    reportPath          = $reportFilePath
    reportUrl           = ("file:///" + $reportFilePath.Replace('\', '/'))
    artifactPreviewPath = $artifactPreviewPath
    repoRoot            = $ctx.RepoRoot
    isGitRepo           = $ctx.IsGitRepo
    gitignorePath       = $gitProtection.GitIgnorePath
    gitignoreUpdated    = $gitProtection.GitIgnoreUpdated
    excludeUpdated      = $gitProtection.ExcludeUpdated
    itemCount           = $items.Count
    mode                = $finalMode
    blockedFromGit      = $true
}

if ($Json) {
    Write-Output ($resultObj | ConvertTo-Json -Depth 4 -Compress)
} else {
    Write-Host "[OK] Gorsel Degisiklik Raporu olusturuldu:" -ForegroundColor Green
    Write-Host "   Rapor      : $reportFilePath" -ForegroundColor Cyan
    Write-Host "   Kayit      : $($items.Count) adet ekran goruntusu" -ForegroundColor White
    Write-Host "   .gitignore : $($gitProtection.GitIgnorePath) (otomatik koruma aktif)" -ForegroundColor Gray
    if ($artifactPreviewPath) {
        Write-Host "   Onizleme   : $artifactPreviewPath" -ForegroundColor DarkGray
    }
}

exit 0
