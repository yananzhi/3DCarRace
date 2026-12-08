<#
.SYNOPSIS
  一键打出 Dusk Ridge 的 Windows 版（工程化编译入口）。
.DESCRIPTION
  依赖全部收归在仓库的 DEPS/ 下（gitignore，不入库）：
    DEPS/godot-<version>/Godot_v<version>-stable_win64.exe
  缺什么自动下什么：编辑器走 GitHub Releases，导出模板走同一来源的 .tpz。
  编译过程不调用 Blender（见 README 的构建说明）。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
  tools/build_windows.ps1 -Preset Windows -GodotVersion 4.6.3
#>
param(
  [string]$GodotVersion = "4.6.3",
  [string]$Preset = "Windows",
  [string]$Output = "builds/DuskRidge-Windows.exe"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$DepsDir = Join-Path $RepoRoot "DEPS"
$GodotDir = Join-Path $DepsDir "godot-$GodotVersion"
$GodotExe = Join-Path $GodotDir "Godot_v${GodotVersion}-stable_win64.exe"
$GodotConsole = Join-Path $GodotDir "Godot_v${GodotVersion}-stable_win64_console.exe"
$BaseUrl = "https://github.com/godotengine/godot/releases/download/${GodotVersion}-stable"

function Get-ProxyArg {
  $proxy = $env:GODOT_PROXY
  if ([string]::IsNullOrEmpty($proxy)) { $proxy = $env:HTTPS_PROXY }
  if ([string]::IsNullOrEmpty($proxy)) { $proxy = $env:HTTP_PROXY }
  if ([string]::IsNullOrEmpty($proxy)) { return @() }
  return @("-x", $proxy)
}

function Download-File([string]$Url, [string]$Dest) {
  Write-Host "[deps] 下载 $Url"
  $proxyArgs = Get-ProxyArg
  & curl.exe -L --retry 3 @proxyArgs -o $Dest $Url
  if ($LASTEXITCODE -ne 0) { throw "下载失败: $Url" }
}

function Ensure-Godot {
  if ((Test-Path $GodotExe) -and (Test-Path $GodotConsole)) {
    Write-Host "[deps] 编辑器已就绪: $GodotExe"
    return
  }
  New-Item -ItemType Directory -Force -Path $GodotDir | Out-Null
  $zip = Join-Path $GodotDir "Godot_v${GodotVersion}-stable_win64.exe.zip"
  Download-File "$BaseUrl/Godot_v${GodotVersion}-stable_win64.exe.zip" $zip
  Write-Host "[deps] 解压编辑器..."
  Expand-Archive -Path $zip -DestinationPath $GodotDir -Force
  if (-not (Test-Path $GodotExe)) { throw "解压后仍找不到 $GodotExe" }
}

function Ensure-Templates {
  $tplDir = Join-Path $env:APPDATA "Godot/export_templates/${GodotVersion}.stable"
  $need = switch ($Preset) {
    "Windows" { "windows_release_x86_64.exe" }
    "Linux"   { "linux_release.x86_64" }
    default   { throw "未知预设: $Preset（期望 Windows 或 Linux）" }
  }
  if (Test-Path (Join-Path $tplDir $need)) {
    Write-Host "[deps] 导出模板已就绪: $tplDir"
    return
  }
  New-Item -ItemType Directory -Force -Path $tplDir | Out-Null
  $tpz = Join-Path $tplDir "templates.tpz"
  # .tpz 本质是 zip，体积约 1GB，只在缺模板时下一次
  Download-File "$BaseUrl/Godot_v${GodotVersion}-stable_export_templates.tpz" $tpz
  Write-Host "[deps] 解压导出模板..."
  Expand-Archive -Path $tpz -DestinationPath $tplDir -Force
  Remove-Item $tpz -Force -ErrorAction SilentlyContinue
  if (-not (Test-Path (Join-Path $tplDir $need))) { throw "模板解压后仍缺 $need" }
}

Ensure-Godot
Ensure-Templates

$ver = (& $GodotConsole --version 2>&1 | Out-String).Trim()
Write-Host "[build] Godot 版本: $ver"
if (-not $ver.StartsWith($GodotVersion)) { throw "版本不符: 期望 $GodotVersion，实际 $ver" }

$outPath = Join-Path $RepoRoot $Output
Write-Host "[build] 导出预设 $Preset -> $outPath"
& $GodotConsole --headless --path $RepoRoot --export-release $Preset $outPath
if ($LASTEXITCODE -ne 0) { throw "导出失败，退出码 $LASTEXITCODE" }
Get-Item $outPath | Select-Object Name, Length, LastWriteTime
Write-Host "[build] 成功"
