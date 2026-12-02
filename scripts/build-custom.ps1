[CmdletBinding()]
param(
    [switch]$SkipAssets,
    [switch]$Install
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$ModelsDir = Join-Path $RootDir "src-tauri\resources\models"
$FfmpegDir = Join-Path $RootDir "src-tauri\resources\ffmpeg"
$CustomConfig = Join-Path $RootDir "src-tauri\tauri.custom.conf.json"

Push-Location $RootDir
try {
    foreach ($tool in @("cmake", "nasm", "pnpm")) {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
            throw "$tool not found on PATH. Install it before building."
        }
    }

    if (-not $SkipAssets) {
        if (-not (Test-Path -LiteralPath $ModelsDir)) {
            & (Join-Path $ScriptDir "download_models.ps1")
        }
        if (-not (Test-Path -LiteralPath $FfmpegDir)) {
            & (Join-Path $ScriptDir "download_ffmpeg_sidecar.ps1")
        }
    }

    if (-not (Test-Path -LiteralPath (Join-Path $RootDir "src-vite\node_modules"))) {
        pnpm --dir src-vite install
        if ($LASTEXITCODE -ne 0) { throw "pnpm install failed." }
    }

    # The frontend hides and skips the official updater when this is set.
    $env:VITE_LAP_CUSTOM = "1"

    if (Get-Command cargo-tauri -ErrorAction SilentlyContinue) {
        cargo tauri build --config $CustomConfig
    }
    elseif (Get-Command tauri -ErrorAction SilentlyContinue) {
        tauri build --config $CustomConfig
    }
    else {
        throw "Tauri CLI not found. Install @tauri-apps/cli@2.12.0 or cargo install tauri-cli --version '^2.0.0' --locked."
    }
    if ($LASTEXITCODE -ne 0) { throw "Tauri build failed." }

    if ($Install) {
        $msi = Get-ChildItem -Path (Join-Path $RootDir "src-tauri\target\release\bundle\msi") -Filter "Lap_*.msi" -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if (-not $msi) { throw "No MSI bundle found. The build may not have produced an installer." }

        $targetVersion = (Get-Content -LiteralPath (Join-Path $RootDir "src-tauri\tauri.conf.json") -Raw | ConvertFrom-Json).version
        $installed = Get-ItemProperty @(
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
            "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
            "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
        ) -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq "Lap" } | Select-Object -First 1

        $arguments = @("/i", "`"$($msi.FullName)`"", "/qn", "/norestart")
        if ($installed -and $installed.DisplayVersion -eq $targetVersion) {
            # Same version is already installed; force a reinstall of the files.
            $arguments += @("REINSTALL=ALL", "REINSTALLMODE=amus")
        }

        Write-Host "Installing $($msi.Name) over the existing Lap install..."
        $process = Start-Process -FilePath "msiexec.exe" -ArgumentList $arguments -Verb RunAs -Wait -PassThru
        if ($process.ExitCode -notin @(0, 3010)) {
            throw "MSI install failed with exit code $($process.ExitCode)."
        }
        Write-Host "Lap was replaced with the custom build."
    }
}
finally {
    Remove-Item Env:VITE_LAP_CUSTOM -ErrorAction SilentlyContinue
    Pop-Location
}
