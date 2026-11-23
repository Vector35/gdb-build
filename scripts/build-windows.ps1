$ErrorActionPreference = "Stop"

if ($env:GDB_WINDOWS_SIGN -eq "1") {
    # MSYS2's login shell may replace the native Windows PATH.
    $env:GDB_JAVA_EXE = (Get-Command java.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $env:GDB_POWERSHELL_EXE = (Get-Process -Id $PID).Path
}

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Versions = @{}
Get-Content (Join-Path $RepoRoot "versions.env") | ForEach-Object {
    if ($_ -match '^([^#=]+)=(.+)$') { $Versions[$Matches[1]] = $Matches[2] }
}
$Candidates = @(
    $env:MSYS2_ROOT,
    "C:\msys64",
    "C:\tools\msys64"
) | Where-Object { $_ }

$MsysRoot = $Candidates | Where-Object { Test-Path (Join-Path $_ "usr\bin\bash.exe") } | Select-Object -First 1
if (-not $MsysRoot) {
    $BootstrapParent = Join-Path $RepoRoot "build"
    $MsysRoot = Join-Path $BootstrapParent "msys64"
    $DownloadDir = Join-Path $RepoRoot "downloads"
    $ReleaseCompact = $Versions.MSYS2_RELEASE.Replace("-", "")
    $ArchiveName = "msys2-base-x86_64-$ReleaseCompact.sfx.exe"
    $Archive = Join-Path $DownloadDir $ArchiveName
    New-Item -ItemType Directory -Force -Path $BootstrapParent, $DownloadDir | Out-Null
    if (-not (Test-Path $Archive)) {
        $Url = "https://github.com/msys2/msys2-installer/releases/download/$($Versions.MSYS2_RELEASE)/$ArchiveName"
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Archive
    }
    $ActualSha = (Get-FileHash -Algorithm SHA256 $Archive).Hash.ToLowerInvariant()
    if ($ActualSha -ne $Versions.MSYS2_SHA256) {
        throw "MSYS2 archive SHA-256 mismatch: expected $($Versions.MSYS2_SHA256), got $ActualSha"
    }
    & $Archive -y "-o$BootstrapParent"
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $MsysRoot "usr\bin\bash.exe"))) {
        throw "Failed to extract the pinned MSYS2 environment."
    }
}

$Bash = Join-Path $MsysRoot "usr\bin\bash.exe"
# A freshly extracted MSYS2 environment emits its first-run setup messages on
# stdout before running the requested command.  Complete that setup separately
# so its output cannot become part of the translated workspace path.
& $Bash -lc "true" | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Failed to initialize the MSYS2 environment." }

$RepoForMsys = ((& $Bash -lc 'cygpath -u "$1"' -- $RepoRoot) | Select-Object -Last 1).Trim()
if ($LASTEXITCODE -ne 0) { throw "Failed to translate the workspace path for MSYS2." }
if (-not $RepoForMsys.StartsWith("/")) { throw "MSYS2 returned an invalid workspace path: $RepoForMsys" }

& $Bash -lc "cd '$RepoForMsys' && exec ./scripts/build-windows-msys2.sh"
if ($LASTEXITCODE -ne 0) { throw "GDB build failed with exit code $LASTEXITCODE." }
