@echo off
rem =====================================================================
rem  Hel-K_Update.bat - installs or updates Hel-K
rem  Source: https://github.com/Helwor/New-Hel-K
rem
rem  HOW TO USE
rem    1. Create a NEW EMPTY folder INSIDE your game install
rem       (for example a folder named Hel-K, next to the LuaUI folder).
rem    2. Put this file alone in it and double-click it.
rem    3. To update Hel-K later, just run it again.
rem
rem  OPTIONS (add them after the file name, on a command line)
rem    --dry-run   shows everything that would be done, changes nothing
rem
rem  NOTES FOR THE MAINTAINER
rem    - This file MUST keep CRLF line endings. Add a .gitattributes file
rem      to the repository containing the line:   *.bat text eol=crlf
rem    - Keep it ASCII only: no accents, no typographic quotes.
rem    - The batch part only starts PowerShell. All the real work is done
rem      by the PowerShell code found after the marker line at the bottom.
rem    - Do not write redirection, pipe, ampersand, percent or caret
rem      characters inside rem lines.
rem =====================================================================
if /I "%~1"=="__run__" goto :run
setlocal
cd /d "%~dp0"
set "HELK_ORIG=%~f0"
set "TEMPCOPY=%TEMP%\Hel-K_Update_%RANDOM%.bat"
copy /y "%~f0" "%TEMPCOPY%" >nul
call "%TEMPCOPY%" __run__ "%~nx0" %* & del "%TEMPCOPY%" >nul 2>&1 & exit /b

:run
rem  Everything below runs from the temporary copy made above, so the
rem  original file can be overwritten by the update itself without problem.
rem  Arguments: 1 = __run__   2 = name of the original file   3 and more = options
set "HELK_SELF=%~2"
set "HELK_ARGS=%~3 %~4 %~5 %~6"
set "HELK_TEMPCOPY=%~f0"
set "HELK_PS=%TEMP%\Hel-K_Update_%RANDOM%.ps1"
rem  Copy the PowerShell code (everything from the marker line to the end of
rem  this file) into a .ps1 file. The marker is built from several pieces so
rem  that the line below cannot match itself.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:HELK_TEMPCOPY); $m='#'+'#PSCODEBELOW'+'#'+'#'; $i=$t.IndexOf($m,[StringComparison]::Ordinal); if($i -lt 0){exit 9}; [IO.File]::WriteAllText($env:HELK_PS,$t.Substring($i),(New-Object Text.UTF8Encoding($true)))"
if errorlevel 1 (
    echo.
    echo Could not prepare the update code. Nothing was changed.
    del "%HELK_PS%" >nul 2>&1
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%HELK_PS%"
set "RC=%errorlevel%"
del "%HELK_PS%" >nul 2>&1
rem  Code 77 = a newer version of this script was installed: run it instead.
if "%RC%"=="77" goto :restart
echo.
pause
exit /b %RC%

:restart
echo.
call "%HELK_ORIG%" --self-updated %HELK_ARGS%
exit /b %errorlevel%
##PSCODEBELOW##
# =====================================================================
#  Hel-K updater: PowerShell part (extracted and run by the batch part)
#  Written for Windows PowerShell 5.1 and later. Keep it ASCII only.
# =====================================================================

# ---------------------------------------------------------------------
#  SETTINGS
# ---------------------------------------------------------------------
$RepoOwner        = 'Helwor'
$RepoName         = 'New-Hel-K'
$Branch           = 'main'
$ZipUrl           = "https://github.com/$RepoOwner/$RepoName/archive/$Branch.zip"

$LauncherRel      = '-helk_launcher.lua'                  # where the launcher is inside the package
$LauncherDestRel  = 'LuaUI/Widgets/-helk_launcher.lua'    # where it must go in the game folder
$ManifestName     = 'helk_manifest.txt'                   # list of installed files, kept in the Hel-K folder
$ExcludeFiles     = @('.gitignore', '.gitattributes')     # package files that are never installed
$RequiredFiles    = @('helk_core.lua', 'Core/lib_funcs.lua', $LauncherRel)   # the package is refused without them
$HashAlgo         = 'SHA512'
# Text files with these extensions (and these exact names) are written with Windows
# line endings (CRLF), because the repository stores them with LF. A file that contains
# a zero byte is never converted. '.sh' is left out on purpose: a shell script needs LF.
$CrlfExtensions   = @('.lua', '.glsl', '.bat', '.cmd', '.ps1', '.md', '.txt', '.json', '.vert', '.frag', '.geom', '.cfg', '.ini', '.xml', '.csv')
$CrlfFileNames    = @('LICENSE')
$MaxCommitLookups = 30        # GitHub allows only 60 anonymous requests per hour
$AskConfirmation  = $false    # $true = ask "Continue? (Y/N)" before changing anything

# ---------------------------------------------------------------------
#  OPTIONS AND COUNTERS
# ---------------------------------------------------------------------
$ArgList = @()
if ($env:HELK_ARGS) { $ArgList = @($env:HELK_ARGS -split '\s+' | Where-Object { $_ -ne '' }) }
$DryRun = ($ArgList -contains '--dry-run')

$Latin1 = [Text.Encoding]::GetEncoding(28591)   # one character per byte: nothing is lost
$script:Counts        = @{ New = 0; Updated = 0; Same = 0; Removed = 0; Fixed = 0 }
$script:CommitLookups = 0
$script:ApiDown       = $false
$script:CapNotified   = $false
$script:ExitCode      = 0

# ---------------------------------------------------------------------
#  SMALL HELPERS
# ---------------------------------------------------------------------
function Say($text, $color) {
    if ($color) { Write-Host $text -ForegroundColor $color } else { Write-Host $text }
}

function Fail($text) {
    # Stops everything. The message is displayed by the handler at the very bottom.
    throw $text
}

function ToNative($rel) {
    # 'a/b/c.lua' -> path separators of the current system
    return $rel.Replace('/', [string][IO.Path]::DirectorySeparatorChar)
}

function Manifest-Line($rel, $src) {
    # Measured on the package file, i.e. before any CRLF conversion.
    $hash = (Get-FileHash -LiteralPath $src -Algorithm $HashAlgo).Hash.ToLowerInvariant()
    $size = (Get-Item -LiteralPath $src).Length
    return "$rel`t$hash`t$size"
}

function ToRel($full, $baseLen) {
    # full path -> path relative to a base folder, always written with '/'
    return $full.Substring($baseLen).TrimStart('\', '/').Replace('\', '/')
}

function Read-Normalized($path) {
    # Reads a file as Latin-1 (one character per byte, nothing is lost) and
    # unifies the line endings, so that CRLF versus LF is not seen as a change.
    $bytes = [IO.File]::ReadAllBytes($path)
    $text  = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
    return $text.Replace("`r`n", "`n")
}

function Same-Content($a, $b) {
    # Exact comparison (upper and lower case count).
    return [string]::Equals((Read-Normalized $a), (Read-Normalized $b), [StringComparison]::Ordinal)
}

function To-CrlfText($bytes) {
    # The text of a file with CRLF line endings (Latin-1, lossless),
    # or $null when the file looks binary (it contains a zero byte).
    $text = $Latin1.GetString($bytes)
    if ($text.IndexOf([char]0) -ge 0) { return $null }
    return $text.Replace("`r`n", "`n").Replace("`n", "`r`n")
}
function Wants-Crlf($path) {
    $name = [IO.Path]::GetFileName($path)
    if ($CrlfFileNames -contains $name) { return $true }
    return ($CrlfExtensions -contains [IO.Path]::GetExtension($path).ToLowerInvariant())
}
function Needs-Crlf-Fix($path) {
    # True when the file must have CRLF line endings but does not (completely).
    if (-not (Wants-Crlf $path)) { return $false }
    $bytes = [IO.File]::ReadAllBytes($path)
    $want  = To-CrlfText $bytes
    if ($null -eq $want) { return $false }
    return (-not [string]::Equals($Latin1.GetString($bytes), $want, [StringComparison]::Ordinal))
}
function Fix-Crlf($path) {
    # Rewrites a file with CRLF line endings, keeping its modification date.
    $time = (Get-Item -LiteralPath $path).LastWriteTime
    $want = To-CrlfText ([IO.File]::ReadAllBytes($path))
    if ($null -eq $want) { return }
    [IO.File]::WriteAllBytes($path, $Latin1.GetBytes($want))
    [IO.File]::SetLastWriteTime($path, $time)
}

function To-Utc($value) {
    if ($value -is [datetime]) { return $value.ToUniversalTime() }
    $styles = [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal
    return [datetime]::Parse([string]$value, [Globalization.CultureInfo]::InvariantCulture, $styles)
}

function Fmt-Date($value) { return (To-Utc $value).ToString('yyyy-MM-dd HH:mm') }

function First-Line($msg) { return ([string]$msg -split "`n")[0].Trim() }

function Short-Commit($c) {
    return (Fmt-Date $c.commit.author.date) + ' - ' + (First-Line $c.commit.message) + ' (' + ([string]$c.sha).Substring(0, 7) + ')'
}

# ---------------------------------------------------------------------
#  GITHUB COMMIT INFORMATION (only informative, never required)
# ---------------------------------------------------------------------
function Get-FileCommits($rel, $count) {
    # Returns @{ Items = ... } or $null when no answer is available.
    if ($env:HELK_NO_API -or $script:ApiDown) { return $null }
    if ($script:CommitLookups -ge $MaxCommitLookups) {
        if (-not $script:CapNotified) {
            $script:CapNotified = $true
            Say '    (commit info skipped for the next files: GitHub limits anonymous requests)' 'DarkGray'
        }
        return $null
    }
    $script:CommitLookups++
    $uri = "https://api.github.com/repos/$RepoOwner/$RepoName/commits?path=" + [uri]::EscapeDataString($rel) + "&per_page=$count&sha=$Branch"
    $headers = @{ 'User-Agent' = 'Hel-K-Updater' }
    if ($env:GITHUB_TOKEN) { $headers['Authorization'] = "Bearer $($env:GITHUB_TOKEN)" }
    try {
        $raw = Invoke-RestMethod -Uri $uri -Headers $headers
        if ($null -eq $raw) { $items = @() } else { $items = @($raw) }
        return @{ Items = $items }
    } catch {
        $script:ApiDown = $true
        Say '    (commit info unavailable: rate limit or network problem, not asking again)' 'DarkGray'
        return $null
    }
}

function Show-LastCommit($rel) {
    $r = Get-FileCommits $rel 1
    if ($null -eq $r) { return }
    if ($r.Items.Count -eq 0) { Say '    no commit found for this file' 'DarkGray'; return }
    Say ('    last commit: ' + (Short-Commit $r.Items[0])) 'Cyan'
}

function Show-CommitsSince($rel, $localDate) {
    $r = Get-FileCommits $rel 30
    if ($null -eq $r) { return }
    if ($r.Items.Count -eq 0) { Say '    no commit found for this file' 'DarkGray'; return }
    $localUtc = $localDate.ToUniversalTime()
    $newer = @($r.Items | Where-Object { (To-Utc $_.commit.author.date) -gt $localUtc })
    if ($newer.Count -gt 0) {
        Say ("    $($newer.Count) commit(s) since your local version:") 'Cyan'
        foreach ($c in $newer) { Say ('      ' + (Short-Commit $c)) 'Cyan' }
    } else {
        Say '    your local file is newer than the last commit; it was set back to:' 'Cyan'
        Say ('      ' + (Short-Commit $r.Items[0])) 'Cyan'
    }
}

# ---------------------------------------------------------------------
#  FILE OPERATIONS (nothing is ever deleted: files are renamed)
# ---------------------------------------------------------------------
function Retire-File($path) {
    # Renames a file to name.removedN
    $n = 1
    while (Test-Path -LiteralPath ($path + '.removed' + $n)) { $n++ }
    if (-not $DryRun) { [IO.File]::Move($path, ($path + '.removed' + $n)) }
}

function Retire-Listed($lines, $baseDir) {
    # Retires every file named in a manifest. Returns how many files were found.
    $count = 0
    foreach ($line in $lines) {
        $rel = ([string]$line).Split("`t")[0].Trim().Replace('\', '/')
        if ($rel -match '^#') { continue }
        if ($rel -eq '') { continue }
        if ($rel -match '(^|/)\.\.(/|$)') { continue }       # never leave the base folder
        $p = Join-Path $baseDir (ToNative $rel)
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            Retire-File $p
            Say "REMOVED: $rel" 'Red'
            $count++
        }
    }
    return $count
}

function Copy-File($src, $dst) {
    # Text files listed in the settings are written with CRLF line endings,
    # whatever the repository stores. Every other file is copied exactly as it is.
    if (Wants-Crlf $dst) {
        $text = To-CrlfText ([IO.File]::ReadAllBytes($src))
        if ($null -ne $text) {
            [IO.File]::WriteAllBytes($dst, $Latin1.GetBytes($text))
            return
        }
    }
    [IO.File]::Copy($src, $dst, $true)
}

function Install-File($src, $dst, $label, $repoRel, $showCommits) {
    # Copies src to dst. Returns 'NEW', 'UPDATED' or 'SAME'.
    # A different existing file is first renamed to name.backupN.
    if (-not (Test-Path -LiteralPath $dst)) {
        if (-not $DryRun) {
            [IO.Directory]::CreateDirectory((Split-Path -Parent $dst)) | Out-Null
            Copy-File $src $dst
        }
        Say "NEW:     $label" 'Green'
        if ($showCommits) { Show-LastCommit $repoRel }
        return 'NEW'
    }
    if (Same-Content $src $dst) {
        # same text: only the line endings may need fixing (files must be CRLF on Windows)
        if (Needs-Crlf-Fix $dst) {
            if (-not $DryRun) { Fix-Crlf $dst }
            Say "EOL:     $label (converted to CRLF)" 'DarkCyan'
            return 'FIXED'
        }
        return 'SAME'
    }
    $localDate = (Get-Item -LiteralPath $dst).LastWriteTime
    $n = 1
    while (Test-Path -LiteralPath ($dst + '.backup' + $n)) { $n++ }
    if (-not $DryRun) {
        [IO.File]::Move($dst, ($dst + '.backup' + $n))
        Copy-File $src $dst
    }
    Say "UPDATED: $label (backup $n)" 'Yellow'
    if ($showCommits) { Show-CommitsSince $repoRel $localDate }
    return 'UPDATED'
}

# ---------------------------------------------------------------------
#  LOCATING THINGS
# ---------------------------------------------------------------------
function Find-GameRoot($start) {
    # The game folder is the first parent folder that contains a LuaUI folder.
    # We start from the PARENT of the Hel-K folder, because the Hel-K folder
    # contains its own LuaUI folder.
    $d = (New-Object IO.DirectoryInfo($start)).Parent
    while ($null -ne $d) {
        if (Test-Path -LiteralPath (Join-Path $d.FullName 'LuaUI') -PathType Container) { return $d.FullName }
        $d = $d.Parent
    }
    return $null
}

function Is-GameNamedDir($start) {
    # Avoid letting the Hel-k folder being in a game named folder.
    $d = (New-Object IO.DirectoryInfo($start))

    $validNames = @('LuaUI', 'Widgets', 'Utilities', 'LuaMenu', 'Include', 'Configs', 'Config')

    if ($d.Name -in $validNames) { return $d.Name }

    return $null
}

function Expand-Zip($zip, $dest) {
    [IO.Directory]::CreateDirectory($dest) | Out-Null
    $done = $false
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $dest)
        $done = $true
    } catch { }
    if (-not $done) {
        if (Get-Command Expand-Archive -ErrorAction SilentlyContinue) {
            Expand-Archive -LiteralPath $zip -DestinationPath $dest -Force
        } else {
            Fail 'Cannot extract the package: this PowerShell has neither the .NET ZipFile class nor Expand-Archive.'
        }
    }
}

# ---------------------------------------------------------------------
#  MAIN
# ---------------------------------------------------------------------
function Main {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference    = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

    Say ''
    Say '=== Hel-K installation / update ===' 'White'
    if ($DryRun) { Say 'DRY RUN: nothing will be changed in your folders (only a temporary download is made).' 'Magenta' }

    # ---- 1. Where are we? ------------------------------------------------
    $X    = [Environment]::CurrentDirectory.TrimEnd('\', '/')
    $badfolder = Is-GameNamedDir $X
    if ($badfolder) {
        if ($DryRun) {
            Say "WARN: Update Script has been launched in a game named folder: $badfolder and should not proceed install." 'Yellow'
        } else {
            Fail ("Hel-K is now stand alone and script must be launched from a own user folder to avoid confusion, $badfolder is belonging to game system ." + "`n" + 'Put this script in a NEW CUSTOM EMPTY folder inside your game install and run it again.')
        }
    }

    $root = Find-GameRoot $X
    if (-not $root) {
        if ($DryRun) {
            Say 'WARN: no parent folder contains LuaUI, so this is not inside a game install. The migration and launcher steps are skipped in this dry run.' 'Yellow'
        } else {
            Fail ('This folder is not inside a game install (no parent folder contains LuaUI).' + "`n" + 'Put this script in a NEW EMPTY folder inside your game install and run it again.')
        }
    }

    $manifestPath = Join-Path $X $ManifestName
    $firstInstall = -not (Test-Path -LiteralPath $manifestPath)
    if ($firstInstall) {
        $others        = @(Get-ChildItem -LiteralPath $X -Force | Where-Object { ($_.Name -ne $env:HELK_SELF) -and (-not $_.Name.StartsWith($env:HELK_SELF + '.backup')) })
        $looksLikeHelk = Test-Path -LiteralPath (Join-Path $X 'helk_core.lua')
        if (($others.Count -gt 0) -and (-not $looksLikeHelk)) {
            Fail ('A first installation needs a NEW EMPTY folder, and this folder already contains other files.' + "`n" + 'Create a new empty folder inside your game install, put this script in it and run it again.')
        }
    }

    $oldManifest = $null
    $legacyCore  = $null
    if ($root) {
        $p = Join-Path $root $ManifestName
        if (Test-Path -LiteralPath $p) { $oldManifest = $p }
        $lc = Join-Path $root (ToNative 'LuaUI/Widgets/Include/helk_core.lua')
        if (Test-Path -LiteralPath $lc) { $legacyCore = $lc }
    }

    Say "Hel-K folder : $X"
    if ($root) { Say "Game folder  : $root" }
    if ($firstInstall) { Say 'Mode         : first installation' } else { Say 'Mode         : update' }
    if ($oldManifest) { Say 'Old install  : found in the game folder (it will be retired)' 'Yellow' }

    if ($AskConfirmation -and $firstInstall -and (-not $DryRun)) {
        $answer = Read-Host 'Continue? (Y/N)'
        if ($answer -notmatch '^[yYoO]') { Say 'Cancelled, nothing was changed.'; return }
    }

    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('Hel-K_' + [Guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($tmp) | Out-Null
    try {
        # ---- 2. Download and check the package BEFORE touching anything -----
        $zip = Join-Path $tmp 'helk.zip'
        if ($env:HELK_TEST_ZIP) {
            [IO.File]::Copy($env:HELK_TEST_ZIP, $zip, $true)         # for tests only
        } else {
            Say ''
            Say 'Downloading Hel-K ...'
            $web = New-Object Net.WebClient
            $web.DownloadFile($ZipUrl, $zip)
        }
        $extract = Join-Path $tmp 'unzipped'
        Expand-Zip $zip $extract
        $pkgDirs = @(Get-ChildItem -LiteralPath $extract -Directory)
        if ($pkgDirs.Count -ne 1) { Fail 'The downloaded package has an unexpected content. Nothing was changed.' }
        $pkg = $pkgDirs[0].FullName

        foreach ($r in $RequiredFiles) {
            if (-not (Test-Path -LiteralPath (Join-Path $pkg (ToNative $r)))) {
                Fail "The downloaded package is incomplete or has an unexpected layout (missing $r). Nothing was changed."
            }
        }

        # # ---- 2b. A newer version of this very script? --------------------------
        # # If the package holds a different Hel-K_Update.bat than the one running,
        # # install it and restart with it (exit code 77 tells the .bat part to do so).
        # # '--self-updated', given to the restarted copy, prevents any loop.
        # if (($env:HELK_SELF) -and (-not ($ArgList -contains '--self-updated'))) {
        #     $newSelf = Join-Path $pkg 'Hel-K_Update.bat'
        #     $mySelf  = Join-Path $X $env:HELK_SELF
        #     if ((Test-Path -LiteralPath $newSelf) -and (Test-Path -LiteralPath $mySelf) -and (-not (Same-Content $newSelf $mySelf))) {
        #         Say ''
        #         Say 'A new version of this script is available.' 'Yellow'
        #         if ($DryRun) {
        #             Say 'DRY RUN: a real run would install it and restart with it. Stopping here, nothing was changed.' 'Magenta'
        #             return
        #         }
        #         [void](Install-File $newSelf $mySelf $env:HELK_SELF 'Hel-K_Update.bat' $false)
        #         Say 'Restarting with the new version ...' 'Yellow'
        #         $script:ExitCode = 77
        #         return
        #     }
        # }

        $files = @{}
        $pkgLen = $pkg.Length
        foreach ($f in (Get-ChildItem -LiteralPath $pkg -Recurse -File -Force)) {
            $rel = ToRel $f.FullName $pkgLen
            if ($ExcludeFiles -notcontains $rel) { $files[$rel] = $f.FullName }
        }
        $relList = @($files.Keys | Sort-Object)
        Say ("Package ready: " + $relList.Count + " files.")

        # ---- 3. Retire the old installation (old layout, game folder) -------
        if ($oldManifest) {
            Say ''
            Say 'Retiring the files of the old Hel-K installation found in the game folder ...' 'Yellow'
            $n = Retire-Listed @(Get-Content -LiteralPath $oldManifest) $root
            $script:Counts.Removed += $n
            if (-not $DryRun) {
                $k = 1
                while (Test-Path -LiteralPath ($oldManifest + '.old' + $k)) { $k++ }
                [IO.File]::Move($oldManifest, ($oldManifest + '.old' + $k))
            }
            Say "$n old file(s) renamed to .removedN (nothing was deleted)." 'Yellow'
        } elseif ($legacyCore) {
            Say ''
            Say 'WARN: an old Hel-K core file was found in the game folder but no old file list:' 'Yellow'
            Say "      $legacyCore" 'Yellow'
            Say '      Old Hel-K files may still sit in LuaUI/Widgets and could start Hel-K by themselves.' 'Yellow'
            Say '      Please remove them by hand.' 'Yellow'
        }

        # ---- 4. Files that no longer exist in the package --------------------
        if (-not $firstInstall) {
            foreach ($line in @(Get-Content -LiteralPath $manifestPath)) {
                $rel = ([string]$line).Split("`t")[0].Trim().Replace('\', '/')
                if ($rel -eq '') { continue }
                if ($rel -match '^#') { continue }
                if ($rel -match '(^|/)\.\.(/|$)') { continue }
                if (-not $files.ContainsKey($rel)) {
                    $p = Join-Path $X (ToNative $rel)
                    if (Test-Path -LiteralPath $p -PathType Leaf) {
                        Retire-File $p
                        Say "REMOVED: $rel" 'Red'
                        $script:Counts.Removed++
                    }
                }
            }
        }

        # ---- 5. Install / update the Hel-K folder -----------------------------
        Say ''
        $showCommits = (-not $firstInstall)
        foreach ($rel in $relList) {
            $dst = Join-Path $X (ToNative $rel)
            $res = Install-File ($files[$rel]) $dst $rel $rel $showCommits
            switch ($res) {
                'NEW'     { $script:Counts.New++ }
                'UPDATED' { $script:Counts.Updated++ }
                'SAME'    { $script:Counts.Same++ }
                'FIXED'   { $script:Counts.Fixed++ }
            }
        }

        # ---- 6. The launcher goes OUTSIDE the Hel-K folder ---------------------
        Say ''
        if ($root) {
            $ldst = Join-Path $root (ToNative $LauncherDestRel)
            $lres = Install-File (Join-Path $pkg (ToNative $LauncherRel)) $ldst ("launcher -> " + $LauncherDestRel) $LauncherRel $showCommits
            if ($lres -eq 'SAME') { Say 'Launcher is up to date.' }
        } else {
            Say 'Launcher step skipped (no game folder found).' 'Yellow'
        }

        # ---- 7. Remember what was installed ------------------------------------
        if (-not $DryRun) {
            $entries = @(foreach ($rel in $relList) { Manifest-Line $rel $files[$rel] })
            [IO.File]::WriteAllLines($manifestPath, [string[]]$entries, (New-Object Text.UTF8Encoding($false)))
        }
        # ---- 8. Summary -------------------------------------------------------
        Say ''
        Say ("Summary: {0} new, {1} updated, {2} unchanged, {3} removed." -f $script:Counts.New, $script:Counts.Updated, $script:Counts.Same, $script:Counts.Removed) 'White'
        if ($script:Counts.Fixed -gt 0) { Say ("{0} existing file(s) had their line endings converted to CRLF." -f $script:Counts.Fixed) 'DarkCyan' }
        if ($DryRun) {
            Say 'DRY RUN finished: nothing was changed.' 'Magenta'
        } else {
            Say 'Done! Start the game and look for [Hel-K Launcher] in the infolog.' 'Green'
        }
    }
    finally {
        try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { }
    }
}

# ---------------------------------------------------------------------
#  OPTIONAL, DISABLED: uninstall (renames only the launcher, so Hel-K no
#  longer starts; the Hel-K folder is left untouched). To enable it,
#  remove the leading '# ' of the lines below and run:  Hel-K_Update.bat --uninstall
# ---------------------------------------------------------------------
# if ($ArgList -contains '--uninstall') {
#     $r = Find-GameRoot ([Environment]::CurrentDirectory)
#     if (-not $r) { Write-Host 'No game folder found.' -ForegroundColor Red; exit 1 }
#     $l = Join-Path $r (ToNative $LauncherDestRel)
#     if (Test-Path -LiteralPath $l) { Retire-File $l; Say 'Launcher disabled (renamed). Hel-K will not start.' 'Yellow' }
#     else { Say 'Launcher not found: nothing to do.' }
#     exit 0
# }

# ---------------------------------------------------------------------
#  START
# ---------------------------------------------------------------------
try {
    Main | Out-Null
} catch {
    Write-Host ''
    Write-Host ('ERROR: ' + $_.Exception.Message) -ForegroundColor Red
    $script:ExitCode = 1
}
exit $script:ExitCode