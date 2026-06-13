<#
.SYNOPSIS
  博图安装助手 构建脚本
.DESCRIPTION
  将 src\TIAHelper.ps1 编译为单文件 EXE，生成 SHA256 校验值。
  使用方法: .\tools\build.ps1               # 发布模式（无 Console）
             .\tools\build.ps1 -Debug       # 调试模式（有 Console）
.NOTES
  依赖: PS2EXE (Install-Module -Name ps2exe -Scope CurrentUser)
#>

param(
    [switch]$Release
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$SrcPath     = Join-Path $ProjectRoot "src\TIAHelper.ps1"
$OutDir      = Join-Path $ProjectRoot "releases"
$VersionFile = Join-Path $ProjectRoot "assets\version.txt"

# 读取版本号
if (Test-Path $VersionFile) {
    $versionLine = (Get-Content $VersionFile | Where-Object { $_ -match "^VERSION=" }) | Select-Object -First 1
    if ($versionLine) {
        $Version = $versionLine -replace "^VERSION=", ""
    }
}
if (-not $Version) { $Version = "0.0.0" }
$Version = $Version.Trim()

# 输出文件名
$OutputExe  = Join-Path $OutDir "TIAHelper-$Version.exe"
$Sha256File = Join-Path $OutDir "TIAHelper-$Version.exe.sha256"

# 确保输出目录存在
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  博图安装助手 构建脚本 v1.0" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "版本:      $Version" -ForegroundColor White
Write-Host "源码:      $SrcPath" -ForegroundColor White
Write-Host "输出:      $OutputExe" -ForegroundColor White
Write-Host ""

# 检查源码是否存在
if (-not (Test-Path $SrcPath)) {
    Write-Error "源码文件不存在: $SrcPath"
    exit 1
}

# 检查 PS2EXE 是否安装
$ps2exeAvailable = Get-Command ps2exe -ErrorAction SilentlyContinue
if (-not $ps2exeAvailable) {
    Write-Host "[!] PS2EXE 未安装。正在安装..." -ForegroundColor Yellow
    try {
        Install-Module -Name ps2exe -Scope CurrentUser -Force -AllowClobber
        Import-Module -Name ps2exe -Force
    }
    catch {
        Write-Error "PS2EXE 安装失败: $_"
        Write-Host "请手动执行: Install-Module -Name ps2exe -Scope CurrentUser" -ForegroundColor Yellow
        exit 1
    }
}

# 编译 EXE
Write-Host "[1/5] 编译 EXE ..." -ForegroundColor Green
try {
    $ps2exeArgs = @{
        inputFile    = $SrcPath
        outputFile   = $OutputExe
        requireAdmin = $true
        DPI          = $true
    }
    if ($Release) {
        $ps2exeArgs.noConsole = $true
    }
    ps2exe @ps2exeArgs `
           -title "博图安装助手 v$Version" `
           -description "西门子博图安装问题一键诊断修复工具 v$Version" `
           -product "博图安装助手" `
           -company "博图安装助手" `
           -version $Version
    Write-Host "      EXE 生成成功: $OutputExe" -ForegroundColor Green
}
catch {
    Write-Error "编译失败: $_"
    exit 1
}

# 复制 version.txt
Write-Host "[2/5] 复制版本文件 ..." -ForegroundColor Green
try {
    Copy-Item -Path (Join-Path $ProjectRoot "assets\version.txt") `
              -Destination (Join-Path $OutDir "version.txt") `
              -Force
    Write-Host "      version.txt -> $OutDir" -ForegroundColor Green
}
catch {
    Write-Error "版本文件复制失败: $_"
    exit 1
}

# 复制知识库
Write-Host "[3/5] 复制知识库 ..." -ForegroundColor Green
try {
    $KbOutDir = Join-Path $OutDir "kb"
    New-Item -ItemType Directory -Force -Path $KbOutDir | Out-Null
    Copy-Item -Path (Join-Path $ProjectRoot "kb\knowledge_base.json") `
              -Destination (Join-Path $KbOutDir "knowledge_base.json") `
              -Force
    Write-Host "      kb\knowledge_base.json -> $KbOutDir" -ForegroundColor Green
}
catch {
    Write-Error "知识库复制失败: $_"
    exit 1
}

# 生成 SHA256
Write-Host "[4/5] 生成 SHA256 ..." -ForegroundColor Green
try {
    $hash = (Get-FileHash -Path $OutputExe -Algorithm SHA256).Hash.ToLower()
    Set-Content -Path $Sha256File -Value "$hash  $OutputExe"
    Write-Host "      SHA256: $hash" -ForegroundColor Green
    Write-Host "      校验文件: $Sha256File" -ForegroundColor Green
}
catch {
    Write-Error "SHA256 生成失败: $_"
    exit 1
}

Write-Host ""
Write-Host "--------------------------------------------" -ForegroundColor Cyan
Write-Host "  输出: $OutputExe" -ForegroundColor White
Write-Host "  SHA256: $Sha256File" -ForegroundColor White
Write-Host "  文件大小: $((Get-Item $OutputExe).Length / 1MB) MB" -ForegroundColor White
Write-Host "--------------------------------------------" -ForegroundColor Cyan

Write-Host ""
Write-Host "[5/5] 完成" -ForegroundColor Green

Write-Host ""
Write-Host "发布目录结构:" -ForegroundColor Cyan
Write-Host "  $OutDir" -ForegroundColor Gray
Write-Host "  |-- TIAHelper-$Version.exe" -ForegroundColor Gray
Write-Host "  |-- TIAHelper-$Version.exe.sha256" -ForegroundColor Gray
Write-Host "  |-- version.txt" -ForegroundColor Gray
Write-Host "  |-- kb\" -ForegroundColor Gray
Write-Host "       |-- knowledge_base.json" -ForegroundColor Gray
Write-Host ""
Write-Host "下一步: 手动发布到 GitHub Releases" -ForegroundColor Yellow
Write-Host "  gh release create v$Version $OutDir\* --title v$Version --notes ..." -ForegroundColor Gray
Write-Host ""
Write-Host "提示: 发布后同步上传 kb\knowledge_base.json 到 Gitee Release 镜像" -ForegroundColor Yellow
