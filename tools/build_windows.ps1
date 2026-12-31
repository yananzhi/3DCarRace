<#
.SYNOPSIS
  打出 Dusk Ridge 的 Windows 版或 Android 调试 APK，可选 macOS 通用版 ZIP。
.DESCRIPTION
  依赖全部收归在仓库的 DEPS/ 下（gitignore，不入库）：
    DEPS/godot-<version>/Godot_v<version>-stable_win64.exe
  缺什么自动下什么：编辑器走 GitHub Releases，导出模板走同一来源的 .tpz。
  编译过程不调用 Blender（见 README 的构建说明）。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
  tools/build_windows.ps1 -Preset Windows -GodotVersion 4.6.3
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1 -MacZip
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1 -Preset Android
#>
param(
  [string]$GodotVersion = "4.6.3",
  [string]$Preset = "Windows",
  [string]$Output = "",
  [switch]$MacZip
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$DepsDir = Join-Path $RepoRoot "DEPS"
$GodotDir = Join-Path $DepsDir "godot-$GodotVersion"
$OnMac = $IsMacOS -eq $true
if ($OnMac) {
  $GodotExe = Join-Path $GodotDir "Godot.app/Contents/MacOS/Godot"
  $GodotConsole = $GodotExe
  $EditorArchive = "Godot_v${GodotVersion}-stable_macos.universal.zip"
  $TemplateRoot = Join-Path $env:HOME "Library/Application Support/Godot/export_templates"
  $Curl = "/usr/bin/curl"
} else {
  $GodotExe = Join-Path $GodotDir "Godot_v${GodotVersion}-stable_win64.exe"
  $GodotConsole = Join-Path $GodotDir "Godot_v${GodotVersion}-stable_win64_console.exe"
  $EditorArchive = "Godot_v${GodotVersion}-stable_win64.exe.zip"
  $TemplateRoot = Join-Path $env:APPDATA "Godot/export_templates"
  $Curl = "curl.exe"
}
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
  & $Curl --fail -L --retry 3 @proxyArgs -o $Dest $Url
  if ($LASTEXITCODE -ne 0) { throw "下载失败: $Url" }
}

function Ensure-Godot {
  if ((Test-Path $GodotExe) -and (Test-Path $GodotConsole)) {
    Write-Host "[deps] 编辑器已就绪: $GodotExe"
    return
  }
  New-Item -ItemType Directory -Force -Path $GodotDir | Out-Null
  $zip = Join-Path $GodotDir $EditorArchive
  Download-File "$BaseUrl/$EditorArchive" $zip
  Write-Host "[deps] 解压编辑器..."
  if ($OnMac) {
    & /usr/bin/ditto -x -k $zip $GodotDir
    if ($LASTEXITCODE -ne 0) { throw "解压 macOS 编辑器失败" }
  } else {
    Expand-Archive -Path $zip -DestinationPath $GodotDir -Force
  }
  if (-not (Test-Path $GodotConsole)) { throw "解压后仍找不到 $GodotConsole" }
}

function Ensure-Templates([string[]]$Names) {
  $tplDir = Join-Path $TemplateRoot "${GodotVersion}.stable"
  $missing = @($Names | Where-Object { -not (Test-Path -LiteralPath (Join-Path $tplDir $_) -PathType Leaf) })
  if ($missing.Count -eq 0) {
    Write-Host "[deps] 导出模板已就绪: $tplDir"
    return
  }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  New-Item -ItemType Directory -Force -Path $tplDir | Out-Null
  $downloadId = [Guid]::NewGuid().ToString("N")
  $tpz = Join-Path $tplDir "templates-$downloadId.tpz"
  $staged = Join-Path $tplDir "template-$downloadId.tmp"
  $archive = $null
  try {
    Download-File "$BaseUrl/Godot_v${GodotVersion}-stable_export_templates.tpz" $tpz
    $archive = [System.IO.Compression.ZipFile]::OpenRead($tpz)
    foreach ($name in $missing) {
      Write-Host "[deps] 解压导出模板: $name"
      $entry = $archive.GetEntry("templates/$name")
      if ($null -eq $entry -or $entry.Length -eq 0) { throw "模板包缺少 $name" }
      [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $staged)
      Move-Item -LiteralPath $staged -Destination (Join-Path $tplDir $name) -Force
    }
  } finally {
    if ($null -ne $archive) { $archive.Dispose() }
    Remove-Item -LiteralPath $tpz, $staged -Force -ErrorAction SilentlyContinue
  }
}

function Export-Game([string]$ExportPreset, [string]$Path, [switch]$DebugExport) {
  $outPath = Join-Path $RepoRoot $Path
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outPath) | Out-Null
  Write-Host "[build] 导出预设 $ExportPreset -> $outPath"
  $mode = if ($DebugExport) { "--export-debug" } else { "--export-release" }
  & $GodotConsole --headless --path $RepoRoot $mode $ExportPreset $outPath
  if ($LASTEXITCODE -ne 0) { throw "导出 $ExportPreset 失败，退出码 $LASTEXITCODE" }
  Get-Item -LiteralPath $outPath | Select-Object Name, Length, LastWriteTime
}

function Package-Windows([string]$Path) {
  $exePath = Join-Path $RepoRoot $Path
  $sqlitePath = Join-Path (Split-Path -Parent $exePath) "libgdsqlite.windows.template_release.x86_64.dll"
  if (-not (Test-Path -LiteralPath $sqlitePath -PathType Leaf)) { throw "Windows 发布包缺少 SQLite DLL: $sqlitePath" }
  $packageDir = Join-Path $RepoRoot "builds"
  $tempDir = Join-Path $packageDir "Temp"
  New-Item -ItemType Directory -Force -Path $packageDir | Out-Null
  New-Item -ItemType Directory -Force -Path $tempDir | Out-Null
  $packagePath = Join-Path $packageDir ([System.IO.Path]::GetFileNameWithoutExtension($exePath) + ".zip")
  $staged = Join-Path $tempDir ("windows-" + [Guid]::NewGuid().ToString("N") + ".zip")
  try {
    Compress-Archive -LiteralPath $exePath, $sqlitePath -DestinationPath $staged -CompressionLevel Optimal
    Move-Item -LiteralPath $staged -Destination $packagePath -Force
  } finally {
    Remove-Item -LiteralPath $staged -Force -ErrorAction SilentlyContinue
  }
  Write-Host "[build] Windows 发布包（含 EXE 和 SQLite DLL）: $packagePath"
  Get-Item -LiteralPath $packagePath | Select-Object Name, Length, LastWriteTime
}

$projectConfig = Get-Content -LiteralPath (Join-Path $RepoRoot "project.godot") -Raw
if ($projectConfig -notmatch '(?m)^config/version="([^"]+)"') { throw "project.godot 缺少 config/version" }
$ProjectVersion = $Matches[1]
$ArtifactPrefix = "DuskRidge-$ProjectVersion"

$templates = @(switch ($Preset) {
  "Windows" { "windows_release_x86_64.exe" }
  "Linux"   { "linux_release.x86_64" }
  "Android" { "android_debug.apk" }
  default   { throw "未知预设: $Preset（期望 Windows、Linux 或 Android）" }
})
if (-not $Output) {
  $Output = switch ($Preset) {
    "Windows" { "builds/$ArtifactPrefix-Windows-x64.exe" }
    "Linux"   { "builds/Temp/$ArtifactPrefix-Linux-x86_64" }
    "Android" { "builds/$ArtifactPrefix-Android-arm64.apk" }
  }
}
if ($MacZip) {
  $templates += "macos.zip"
  $macOutput = "builds/$ArtifactPrefix-macOS-universal.zip"
}

Ensure-Godot
Ensure-Templates $templates
# SDK 和下载缓存可能包含可导入的示例资源。
$depsIgnore = Join-Path $DepsDir ".gdignore"
if (-not (Test-Path -LiteralPath $depsIgnore)) {
  New-Item -ItemType File -Path $depsIgnore | Out-Null
}

$ver = (& $GodotConsole --version 2>&1 | Out-String).Trim()
Write-Host "[build] Godot 版本: $ver"
if (-not $ver.StartsWith($GodotVersion)) { throw "版本不符: 期望 $GodotVersion，实际 $ver" }

Write-Host "[build] 导入项目资源"
& $GodotConsole --headless --path $RepoRoot --editor --import
if ($LASTEXITCODE -ne 0) { throw "导入资源失败，退出码 $LASTEXITCODE" }

Export-Game $Preset $Output -DebugExport:($Preset -eq "Android")
if ($Preset -eq "Windows") { Package-Windows $Output }
if ($MacZip) { Export-Game "macOS" $macOutput }
Write-Host "[build] 成功"
