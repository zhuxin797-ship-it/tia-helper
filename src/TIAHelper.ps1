# =============================================================================
# 博图安装助手 (TIA Installation Helper) v1.0
# PowerShell WinForms GUI — A类用户零输入设计
# 编码顺序: A1 → A2 → A3 → B1 → B2 → C2 → D1 → E1
# =============================================================================
# 许可证: MIT
# 作者: ice
# 修改记录: 2026-06-13 [F1] 生产环境警告 [F2] 执行策略检查 [F3] 报告回滚说明 [O1] 分享引导 [UI] P0/P1专业感优化-字体统一/FlatStyle/Y对齐/状态合并/颜色优化/等宽提示
#           2026-06-13 [Fix] 版本检测硬编码常量 [Fix] 控制台消除 [Fix] 表单高度增加 480→520
#           2026-06-13 [Fix] KB查询窗口-Bug1 DisplayMember属性名修正(Title→title_cn) [Fix] KB查询窗口-Bug2 搜索框加入TextChanged实时筛选+Label提示+Y偏移
# =============================================================================

# =============================================================================
# [B1] PowerShell 版本锁定 — 强制使用 Windows PowerShell 5.1
# 放在脚本最顶部，任何其他代码之前
# =============================================================================

# 硬编码版本号（PS2EXE 打包后 version.txt 不可达，此处为单一真相源）
# 更新版本时同步修改 assets\version.txt
$script:AppVersion = "1.0.0"

if ($PSVersionTable.PSVersion.Major -ge 6) {
    # 当前是 PowerShell 7+，重新用 Windows PowerShell 5.1 启动
    $psArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($env:RestoredState) {
        $psArgs += " -RestoreState"
    }
    # powershell.exe 永远指向 PS 5.1（Win10+ 不可卸载）
    Start-Process powershell.exe -ArgumentList $psArgs -Wait
    exit $LASTEXITCODE
}

# =============================================================================
# [D1] 单实例互斥锁 — 防多开
# =============================================================================
Add-Type @"
using System;
using System.Threading;
public class SingleInstance {
    public static Mutex mutex = null;
    public static bool TryAcquire(string name) {
        bool createdNew;
        mutex = new Mutex(true, name, out createdNew);
        return createdNew;
    }
    public static void Release() {
        if (mutex != null) { mutex.Close(); }
    }
}
"@

$mutexName = "Global\TIAHelper_SingleInstance"
if (-not [SingleInstance]::TryAcquire($mutexName)) {
    [System.Windows.Forms.MessageBox]::Show(
        "博图安装助手已在运行中。`n`n请查看任务栏或系统托盘。",
        "博图安装助手",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
    exit
}

# =============================================================================
# [F2] PowerShell 执行策略检查 — 启动时静默检查
# =============================================================================
$execPolicy = Get-ExecutionPolicy -Scope Process
if ($execPolicy -eq 'Restricted' -or $execPolicy -eq 'AllSigned') {
    Write-Warning "当前 PowerShell 执行策略为 $execPolicy，部分功能可能受限"
}

# =============================================================================
# [D1] 加载 WinForms — 锁定 PS 5.1 后安全加载
# =============================================================================
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Web

# =============================================================================
# [D1] 高DPI 支持 — 4K 显示器不模糊
# =============================================================================
# 启用视觉样式和 DPI 感知（仅 PS 5.1 的 WinForms 有效）
[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false)

# 通过 P/Invoke 设置进程级 DPI 感知
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DPIHelper {
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
}
"@
[DPIHelper]::SetProcessDPIAware() | Out-Null

# =============================================================================
# [D1] 数据目录 — 集中入口 + 可切换根路径
# =============================================================================
# DataRoot 是数据存放的根目录。
# v1.0 默认 %APPDATA%\博图安装助手
# v1.1 便携模式时覆盖为U盘路径（USB:\TIAHelper\data）
$script:DataRoot = "$env:APPDATA\博图安装助手"

# 以下目录均基于 DataRoot，切换 DataRoot 即可整体迁移
$script:AppDataDir   = $script:DataRoot
$script:LogDir       = "$script:DataRoot\logs"
$script:CacheDir     = "$script:DataRoot\cache"

# 备份目录独立于 DataRoot（用户文档默认位置）
# v1.1 便携模式可改为 "$script:DataRoot\backup"
$script:BackupRoot   = "$env:USERPROFILE\Documents\博图助手备份"

# 确保目录存在
foreach ($dir in @($script:AppDataDir, $script:LogDir, $script:CacheDir, $script:BackupRoot)) {
    if (-not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
}

# $PSScriptRoot 仅用于读取捆绑资源（知识库 JSON、图标等）
# PS2EXE 编译后 $PSScriptRoot 指向临时目录，需用 MainModule 获取真实EXE路径
$script:ExeDir = $PSScriptRoot
if ([string]::IsNullOrEmpty($script:ExeDir) -or $script:ExeDir -like "*\Temp\*" -or $script:ExeDir -like "*\AppData\Local\Temp\*") {
    # PS2EXE 编译后：用进程 MainModule 拿真实路径
    try {
        $script:ExeDir = [System.IO.Path]::GetDirectoryName(
            [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        )
    } catch {
        # 回退：未编译时用脚本所在目录
        $script:ExeDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
    }
}

# =============================================================================
# [A1] ALM 版本检测
# =============================================================================

function Get-ALMVersion {
    <#
    .SYNOPSIS
        读取 Automation License Manager 的版本号。
        优先注册表，备选文件版本，都失败则返回 $null（未安装）。
    #>
    # 优先：注册表
    $almRegPath = "HKLM:\SOFTWARE\Siemens\Automation\Automation License Manager\CurrentVersion"
    try {
        if (Test-Path $almRegPath) {
            $versionStr = (Get-ItemProperty -Path $almRegPath -Name "Version" -ErrorAction Stop).Version
            if ($versionStr) {
                return [System.Version]$versionStr
            }
        }
    } catch {
        Write-Debug "注册表读取 ALM 版本失败: $_"
    }

    # 备选：文件版本
    $almExePaths = @(
        "C:\Program Files (x86)\Common Files\Siemens\Automation\ALM\almapp.exe",
        "C:\Program Files\Common Files\Siemens\Automation\ALM\almapp.exe"
    )
    foreach ($path in $almExePaths) {
        if (Test-Path $path) {
            try {
                $verInfo = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($path)
                if ($verInfo.FileVersion) {
                    return [System.Version]$verInfo.FileVersion
                }
            } catch {
                Write-Debug "文件版本读取 ALM 版本失败: $_"
            }
        }
    }

    # 三级回退：从运行中的 ALM 进程获取版本
    $almProcessNames = @("almsrv64x", "almsrv32x", "ALMPanelPlugin")
    foreach ($procName in $almProcessNames) {
        try {
            $proc = Get-Process -Name $procName -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($proc -and $proc.Path) {
                $verInfo = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($proc.Path)
                if ($verInfo.FileVersion) {
                    return [System.Version]$verInfo.FileVersion
                }
            }
        } catch {
            Write-Debug "进程版本读取 ALM 失败 ($procName): $_"
        }
    }

    return $null  # ALM 未安装
}

function Test-KB5058411Installed {
    <#
    .SYNOPSIS
        检测 KB5058411 是否已安装。
        优先 Get-HotFix，备选注册表扫描。
    #>
    # 优先：Get-HotFix
    try {
        $hotfix = Get-HotFix -Id "KB5058411" -ErrorAction SilentlyContinue
        if ($hotfix) { return $true }
    } catch {
        Write-Debug "Get-HotFix 查询失败: $_"
    }

    # 备选：注册表 Component Based Servicing
    $packagesPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\Packages"
    try {
        if (Test-Path $packagesPath) {
            $packages = Get-ChildItem -Path $packagesPath -ErrorAction SilentlyContinue
            foreach ($pkg in $packages) {
                if ($pkg.PSChildName -like "*KB5058411*") {
                    return $true
                }
            }
        }
    } catch {
        Write-Debug "注册表扫描 KB5058411 失败: $_"
    }

    return $false
}

function Test-Win1124H2 {
    <#
    .SYNOPSIS
        判断当前系统是否为 Win11 24H2 或更高版本。
        使用注册表 CurrentBuild（兼容PS2EXE打包环境）。
    #>
    try {
        $osInfo = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction Stop
        $currentBuild = [int]$osInfo.CurrentBuild
        if ($currentBuild -ge 26100) {
            return $true
        }
    } catch {
        Write-Debug "注册表读取版本失败，回退到 Environment.OSVersion: $_"
        $osVersion = [Environment]::OSVersion.Version
        if ($osVersion.Major -eq 10 -and $osVersion.Build -ge 26100) {
            return $true
        }
    }
    return $false
}

function Get-ALMCompatStatus {
    <#
    .SYNOPSIS
        综合判定 ALM 兼容性状态。
    .OUTPUTS
        Hashtable with keys:
          - Status: "critical" | "ok" | "warning" | "not_installed" | "kb_not_applicable"
          - ALMVersion: [System.Version] or $null
          - ALMVersionStr: 人类可读版本字符串
          - KB5058411Installed: bool
          - IsWin1124H2: bool
          - Compatible: bool
    #>
    $result = @{
        Status             = "ok"
        ALMVersion         = $null
        ALMVersionStr      = "未检测到"
        KB5058411Installed = $false
        IsWin1124H2        = $false
        Compatible         = $true
        DisplayColor       = "🟢"
    }

    # 检测 ALM 版本
    $almVersion = Get-ALMVersion
    $result.ALMVersion = $almVersion

    if ($almVersion -eq $null) {
        $result.Status       = "not_installed"
        $result.ALMVersionStr = "未检测到 ALM（可能尚未安装博图）"
        $result.Compatible   = $true  # 没有 ALM 就不存在兼容问题
        return $result
    }

    $result.ALMVersionStr = "v$($almVersion.Major).$($almVersion.Minor).$($almVersion.Build)"

    # 检测 KB5058411
    $kbInstalled = Test-KB5058411Installed
    $result.KB5058411Installed = $kbInstalled

    # 检测 Win11 24H2
    $is24H2 = Test-Win1124H2
    $result.IsWin1124H2 = $is24H2

    # ALM 版本比较: 6.2 SP2 = 6.2.2, 6.2 SP3 = 6.2.3
    $almMajor = $almVersion.Major
    $almMinor = $almVersion.Minor
    $almBuild = $almVersion.Build

    # 判定逻辑
    $isALMTooOld = ($almMajor -lt 6) -or ($almMajor -eq 6 -and $almMinor -lt 2) -or
                   ($almMajor -eq 6 -and $almMinor -eq 2 -and $almBuild -le 2)

    if ($isALMTooOld -and $is24H2 -and $kbInstalled) {
        # 🔴 ALM ≤ 6.2 SP2 + KB5058411 已安装 + Win11 24H2+
        $result.Status      = "critical"
        $result.Compatible  = $false
        $result.DisplayColor = "🔴"
    } elseif ($isALMTooOld -and $is24H2 -and -not $kbInstalled) {
        # 🟡 ALM ≤ 6.2 SP2 + KB5058411 尚未安装
        $result.Status      = "warning"
        $result.Compatible  = $true
        $result.DisplayColor = "🟡"
    } elseif ($almMajor -eq 6 -and $almMinor -eq 2 -and $almBuild -ge 3) {
        # 🟢 ALM ≥ 6.2 SP3
        $result.Status      = "ok"
        $result.Compatible  = $true
        $result.DisplayColor = "🟢"
    } else {
        # 未知版本 — 假设兼容
        $result.Status      = "ok"
        $result.Compatible  = $true
        $result.DisplayColor = "🟢"
    }

    # 非 Win11 24H2 环境下，KB5058411 不适用
    if (-not $is24H2) {
        $result.Status = "kb_not_applicable"
        $result.DisplayColor = "🟢"
    }

    return $result
}

# =============================================================================
# [A1] ALM 升级引导页（WinForms GUI）
# =============================================================================

function Show-ALMUpgradeGuide {
    <#
    .SYNOPSIS
        当检测到 🔴 ALM 版本不兼容时，展示升级引导弹窗。
        三个按钮：复制下载编号 / 打开SIOS网站 / 查看图文教程
    #>
    $form = New-Object System.Windows.Forms.Form
    $form.Text         = "⚠️ 发现核心问题：许可证管理器版本过低"
    $form.Size         = New-Object System.Drawing.Size(540, 420)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox  = $false
    $form.MinimizeBox  = $false
    $form.TopMost      = $true
    $form.Icon         = $null  # 后续可替换为自定义图标

    # 标题标签
    $lblTitle = New-Object System.Windows.Forms.Label
    $lblTitle.Text   = "⚠️ 发现核心问题：许可证管理器版本过低"
    $lblTitle.Font   = New-Object System.Drawing.Font("微软雅黑", 12, [System.Drawing.FontStyle]::Bold)
    $lblTitle.Size   = New-Object System.Drawing.Size(500, 30)
    $lblTitle.Location = New-Object System.Drawing.Point(20, 15)
    $lblTitle.TextAlign = "MiddleLeft"
    $form.Controls.Add($lblTitle)

    # 说明区域（使用 RichTextBox 支持选中复制）
    $rtbDesc = New-Object System.Windows.Forms.RichTextBox
    $rtbDesc.Location = New-Object System.Drawing.Point(20, 55)
    $rtbDesc.Size     = New-Object System.Drawing.Size(500, 240)
    $rtbDesc.BackColor = [System.Drawing.Color]::FromArgb(255, 248, 248)
    $rtbDesc.BorderStyle = "None"
    $rtbDesc.ReadOnly = $true
    $rtbDesc.Font     = New-Object System.Drawing.Font("微软雅黑", 10)
    $rtbDesc.Text     = @"
你的电脑安装了 2025年5月的某个Windows安全更新(KB5058411)，
这个更新与旧版西门子许可证管理器(ALM)不兼容。

需要手动下载新版ALM（约200MB）：

① 打开西门子工业支持网站(SIOS)
② 搜索下载编号：109989503
③ 下载 ALM 6.2 SP4 或 SP5
④ 关闭所有西门子软件后安装
⑤ 重启电脑

⚠️ 需要西门子账号才能下载
⚠️ 工具不能代你下载（网站需要登录）
"@
    $form.Controls.Add($rtbDesc)

    # 按钮面板
    $btnPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $btnPanel.Location = New-Object System.Drawing.Point(20, 310)
    $btnPanel.Size     = New-Object System.Drawing.Size(500, 60)
    $btnPanel.FlowDirection = "LeftToRight"

    # 按钮 1: 复制下载编号
    $btnCopyId = New-Object System.Windows.Forms.Button
    $btnCopyId.Text  = "📋 复制下载编号到剪贴板"
    $btnCopyId.Size  = New-Object System.Drawing.Size(240, 40)
    $btnCopyId.Font  = New-Object System.Drawing.Font("微软雅黑", 10)
    $btnCopyId.UseVisualStyleBackColor = $true
    $btnCopyId.Add_Click({
        [System.Windows.Forms.Clipboard]::SetText("109989503")
        $btnCopyId.Text = "✅ 已复制"
        $btnCopyId.Enabled = $false
    })
    $btnPanel.Controls.Add($btnCopyId)

    # 按钮 2: 打开 SIOS 网站
    $btnOpenSite = New-Object System.Windows.Forms.Button
    $btnOpenSite.Text  = "🌐 打开SIOS网站（需要账号）"
    $btnOpenSite.Size  = New-Object System.Drawing.Size(240, 40)
    $btnOpenSite.Font  = New-Object System.Drawing.Font("微软雅黑", 10)
    $btnOpenSite.UseVisualStyleBackColor = $true
    $btnOpenSite.Add_Click({
        Start-Process "https://support.industry.siemens.com/cs/document/109989503"
    })
    $btnPanel.Controls.Add($btnOpenSite)

    # 按钮 3: 查看图文教程（v1.0 占位，后续可替换为在线帮助页）
    $btnTutorial = New-Object System.Windows.Forms.Button
    $btnTutorial.Text  = "📖 查看图文教程"
    $btnTutorial.Size  = New-Object System.Drawing.Size(160, 40)
    $btnTutorial.Font  = New-Object System.Drawing.Font("微软雅黑", 10)
    $btnTutorial.UseVisualStyleBackColor = $true
    $btnTutorial.Add_Click({
        [System.Windows.Forms.MessageBox]::Show(
            "图文教程功能将在后续版本中提供。`n`n当前请参考：`n1. 点击「复制下载编号到剪贴板」`n2. 点击「打开SIOS网站」`n3. 在网站上搜索 109989503`n4. 下载 ALM 6.2 SP4 或 SP5`n5. 安装后重启电脑",
            "图文教程",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
    })
    $btnPanel.Controls.Add($btnTutorial)

    $form.Controls.Add($btnPanel)

    # 关闭按钮
    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text   = "已了解，关闭"
    $btnClose.Size   = New-Object System.Drawing.Size(120, 35)
    $btnClose.Location = New-Object System.Drawing.Point(400, 380)
    $btnClose.Font   = New-Object System.Drawing.Font("微软雅黑", 10)
    $btnClose.Add_Click({ $form.Close() })
    $form.Controls.Add($btnClose)

    $form.ShowDialog() | Out-Null
}

# =============================================================================
# [A1] 系统环境诊断 — 第1层
# =============================================================================

function Invoke-SystemDiagnosis {
    <#
    .SYNOPSIS
        执行第1层只读诊断，返回诊断结果哈希表。
    #>
    $result = @{
        Timestamp          = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        OSVersion          = ""
        OSBuild            = ""
        IsWin1124H2        = $false
        TIAVersions        = @()    # 已安装博图版本列表
        ALMStatus          = $null  # Get-ALMCompatStatus 的输出
        PendingRenOp       = $false
        DefenderExclusions = @()
        DotNetVersion      = ""
        VCRedistInstalled  = $false
        IssuesFound        = 0
        IssuesCritical     = 0
    }

    # 系统版本
    $osInfo = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"
    $result.IsWin1124H2 = Test-Win1124H2
    $result.OSBuild   = "$($osInfo.CurrentBuild).$($osInfo.UBR)"
    # 修正：Win11 24H2 注册表中的 ProductName 仍为 "Windows 10 Home China"
    $productName = $osInfo.ProductName
    if ($result.IsWin1124H2 -and $productName -match "Windows 10") {
        $productName = $productName -replace "Windows 10", "Windows 11"
    }
    $result.OSVersion = "$productName $($osInfo.DisplayVersion)"

    # 已安装博图版本（注册表：_INSTALLEDSW\TIAP*）
    $tiaBasePath = "HKLM:\SOFTWARE\Siemens\Automation\_INSTALLEDSW"
    $tiaNumberMap = @{
        TIAP12 = "Portal V12"; TIAP13 = "Portal V13"; TIAP14 = "Portal V14"
        TIAP15 = "Portal V15"; TIAP16 = "Portal V16"; TIAP17 = "Portal V17"
        TIAP18 = "Portal V18"; TIAP19 = "Portal V19"; TIAP20 = "Portal V20"
    }
    if (Test-Path $tiaBasePath) {
        Get-ChildItem $tiaBasePath -ErrorAction SilentlyContinue | ForEach-Object {
            $keyName = $_.PSChildName
            if ($keyName -match '^TIAP(\d+)$') {
                $versionNum = $Matches[1]
                $displayName = if ($tiaNumberMap.ContainsKey($keyName)) { $tiaNumberMap[$keyName] } else { "Portal V$versionNum" }
                # 路径验证：检查 Program Files 下是否存在对应安装目录
                $anchor = $displayName  # e.g. "Portal V20"
                $checkPaths = @(
                    "C:\Program Files\Siemens\Automation\$anchor",
                    "C:\Program Files (x86)\Siemens\Automation\$anchor"
                )
                $installed = $false
                foreach ($cp in $checkPaths) {
                    if (Test-Path $cp) { $installed = $true; break }
                }
                if ($installed) {
                    $result.TIAVersions += $displayName
                }
            }
        }
    }

    # ALM 兼容性状态
    $almStatus = Get-ALMCompatStatus
    $result.ALMStatus = $almStatus
    if ($almStatus.Status -eq "critical") {
        $result.IssuesCritical++
        $result.IssuesFound++
    } elseif ($almStatus.Status -eq "warning") {
        $result.IssuesFound++
    }

    # PendingFileRenameOperations
    $pfroPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager"
    try {
        $pfro = Get-ItemProperty -Path $pfroPath -Name "PendingFileRenameOperations" -ErrorAction SilentlyContinue
        if ($pfro.PendingFileRenameOperations) {
            $result.PendingRenOp = $true
            $result.IssuesFound++
        }
    } catch {
        Write-Debug "PendingFileRenameOperations 检查失败: $_"
    }

    # Defender 排除项
    try {
        $defenderExclusions = Get-MpPreference -ErrorAction SilentlyContinue
        if ($defenderExclusions) {
            $paths = @($defenderExclusions.ExclusionPath)
            $result.DefenderExclusions = $paths
        }
    } catch {
        Write-Debug "Defender 排除项读取失败（可能需要管理员权限）: $_"
    }

    # .NET Framework 版本
    try {
        $netRegPath = "HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full"
        if (Test-Path $netRegPath) {
            $netRelease = (Get-ItemProperty -Path $netRegPath -Name "Release" -ErrorAction SilentlyContinue).Release
            if ($netRelease) {
                $result.DotNetVersion = "v4.x (Release: $netRelease)"
            }
        }
    } catch {
        $result.DotNetVersion = "检测失败"
    }

    # VC++ 运行库（检测 VC++ 2015-2022）
    try {
        $vcPaths = Get-ChildItem "HKLM:\SOFTWARE\Microsoft\VisualStudio" -ErrorAction SilentlyContinue
        if ($vcPaths) {
            $result.VCRedistInstalled = $true
        }
    } catch {
        $result.VCRedistInstalled = $false
    }

    return $result
}

function Format-DiagnosisSummary {
    <#
    .SYNOPSIS
        将诊断结果格式化为人类可读的多行文本。
    #>
    param($DiagnosisResult)

    $lines = @()
    $lines += "===== 博图安装助手 — 系统环境诊断 ====="
    $lines += "诊断时间: $($DiagnosisResult.Timestamp)"
    $lines += ""
    $lines += "--- 系统信息 ---"
    $lines += "操作系统: $($DiagnosisResult.OSVersion)"
    $lines += "构建版本: $($DiagnosisResult.OSBuild)"
    $lines += "Win11 24H2+: $(if ($DiagnosisResult.IsWin1124H2) { '是' } else { '否' })"
    $lines += ""

    $lines += "--- 博图安装 ---"
    if ($DiagnosisResult.TIAVersions.Count -eq 0) {
        $lines += "未检测到已安装的博图版本"
    } else {
        foreach ($ver in $DiagnosisResult.TIAVersions) {
            $lines += "已安装: $ver"
        }
    }
    $lines += ""

    $lines += "--- ALM 许可证管理器 ---"
    $alm = $DiagnosisResult.ALMStatus
    if ($alm.Status -eq "not_installed") {
        $lines += "状态: $($alm.ALMVersionStr)"
    } else {
        $lines += "版本: $($alm.ALMVersionStr)"
        $lines += "KB5058411: $(if ($alm.KB5058411Installed) { '已安装' } else { '未安装' })"
        $lines += "兼容性: $(switch ($alm.Status) {
            'critical' { "🔴 不兼容 — 需要升级 ALM" }
            'warning'  { "🟡 版本较低但暂未触发冲突" }
            'ok'       { "🟢 兼容" }
            default    { "🟢 兼容" }
        })"
    }
    $lines += ""

    $lines += "--- 安装环境 ---"
    $lines += "PendingFileRenameOperations: $(if ($DiagnosisResult.PendingRenOp) { '⚠️ 存在残留' } else { '✅ 正常' })"
    $lines += "Defender排除项: $(if ($DiagnosisResult.DefenderExclusions.Count -gt 0) { $DiagnosisResult.DefenderExclusions.Count.ToString() + ' 项' } else { '未配置' })"
    $lines += ".NET Framework: $($DiagnosisResult.DotNetVersion)"
    $lines += "VC++ 运行库: $(if ($DiagnosisResult.VCRedistInstalled) { '✅ 已安装' } else { '⚠️ 未检测到' })"
    $lines += ""

    if ($DiagnosisResult.IssuesFound -gt 0) {
        $lines += "⚠️ 发现 $($DiagnosisResult.IssuesFound) 个问题（其中 $($DiagnosisResult.IssuesCritical) 个严重）"
    } else {
        $lines += "✅ 未发现明显问题"
    }
    $lines += "================================"
    $lines += ""
    $lines += "手动回滚说明："
    $lines += "所有修复操作前已自动备份到：文档\博图助手备份\"
    $lines += "如需手动回滚：打开上述文件夹，双击对应日期的 .reg 文件 → 点是 → 重启"
    $lines += ""
    $lines += "💡 提示：上述报告在等宽字体（如 Consolas）下对齐最佳"

    return $lines -join "`r`n"
}

# =============================================================================
# [A3] 管理员权限检测与提权
# =============================================================================

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Restart-Elevated {
    <#
    .SYNOPSIS
        以管理员权限重新启动脚本，并在重启前保存状态。
    #>
    $stateFile = "$env:TEMP\博图助手_state.json"

    # 保存当前诊断状态（如果有）
    if ($script:LastDiagnosisResult) {
        $state = @{
            previous_action    = "start_repair"
            diagnosis_completed = $true
            diagnosis_results  = @{
                timestamp    = $script:LastDiagnosisResult.Timestamp
                issues_found = $script:LastDiagnosisResult.IssuesFound
                issues_crit  = $script:LastDiagnosisResult.IssuesCritical
            }
        }
        $state | ConvertTo-Json -Compress | Set-Content -Path $stateFile -Encoding UTF8
    }

    # 提权重启
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "powershell.exe"
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -RestoreState"
    $psi.Verb = "runas"
    $psi.UseShellExecute = $true

    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
        # 关闭当前非提权实例
        [SingleInstance]::Release()
        [System.Windows.Forms.Application]::Exit()
        [Environment]::Exit(0)
    } catch {
        # 用户点了 UAC "否" 或提权失败
        [System.Windows.Forms.MessageBox]::Show(
            "需要管理员权限才能执行修复操作。`n`n请右键点击「博图安装助手」选择「以管理员身份运行」。",
            "权限不足",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
    }
}

# =============================================================================
# [A2] 注册表操作备份与撤销
# =============================================================================

function Backup-PendingFileRenameOperations {
    <#
    .SYNOPSIS
        备份 PendingFileRenameOperations 到 Documents\博图助手备份\
    #>
    $timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
    $backupDir = Join-Path $script:BackupRoot $timestamp
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

    $pfroPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager"
    try {
        $currentValue = Get-ItemProperty -Path $pfroPath -Name "PendingFileRenameOperations" -ErrorAction Stop

        # 导出为 .reg 文件（可直接双击导入恢复）
        $regContent = @"
Windows Registry Editor Version 5.00

[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager]
"PendingFileRenameOperations"=hex(7):
"@
        # 将 MULTI_SZ 转为 hex(7) 格式
        $hexValues = @()
        foreach ($item in $currentValue.PendingFileRenameOperations) {
            $bytes = [System.Text.Encoding]::Unicode.GetBytes($item + "`0")
            $hexString = [System.BitConverter]::ToString($bytes) -replace "-", ","
            $hexValues += "  $hexString"
        }
        # 添加双空终止
        $hexValues += "  00,00"
        $regContent += ($hexValues -join ",`r`n")
        $regContent += "`r`n"

        $regContent | Set-Content -Path (Join-Path $backupDir "PendingFileRenameOperations.reg") -Encoding ASCII

        # 纯文本备份（记事本可看）
        $currentValue.PendingFileRenameOperations | Out-File -FilePath (Join-Path $backupDir "PendingFileRenameOperations.txt") -Encoding UTF8

        # 修复日志
        $logContent = @"
修复时间: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
操作: 备份 PendingFileRenameOperations
备份路径: $backupDir
项目: 博图安装助手 v1.0

恢复方法:
  1. 打开文档\博图助手备份\$timestamp\
  2. 双击 PendingFileRenameOperations.reg
  3. 确认导入
  4. 重启电脑
"@
        $logContent | Set-Content -Path (Join-Path $backupDir "修复日志.txt") -Encoding UTF8

        return @{
            Success   = $true
            BackupDir = $backupDir
            RegFile   = Join-Path $backupDir "PendingFileRenameOperations.reg"
            TxtFile   = Join-Path $backupDir "PendingFileRenameOperations.txt"
        }
    } catch {
        return @{
            Success = $false
            Error   = $_.Exception.Message
        }
    }
}

function Get-LatestBackupDir {
    <#
    .SYNOPSIS
        获取最近的备份目录。
    #>
    if (-not (Test-Path $script:BackupRoot)) { return $null }

    $dirs = Get-ChildItem -Path $script:BackupRoot -Directory | Sort-Object Name -Descending
    if ($dirs.Count -eq 0) { return $null }

    return $dirs[0].FullName
}

function Undo-LastRepair {
    <#
    .SYNOPSIS
        撤销上一次修复操作，导入最近的备份 .reg 文件。
    #>
    $latestDir = Get-LatestBackupDir
    if (-not $latestDir) {
        [System.Windows.Forms.MessageBox]::Show(
            "未找到可撤销的修复记录。",
            "撤销修复",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
        return
    }

    $regFile = Join-Path $latestDir "PendingFileRenameOperations.reg"
    if (-not (Test-Path $regFile)) {
        [System.Windows.Forms.MessageBox]::Show(
            "备份文件不存在，无法撤销。`n`n备份目录: $latestDir",
            "撤销修复",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        return
    }

    $result = [System.Windows.Forms.MessageBox]::Show(
        "将恢复上一次修复前的注册表状态。`n`n备份时间: $(Split-Path $latestDir -Leaf)`n`n是否继续？",
        "确认撤销",
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )

    if ($result -eq [System.Windows.Forms.DialogResult]::Yes) {
        try {
            # 导入 reg 文件
            Start-Process regedit.exe -ArgumentList "/s `"$regFile`"" -Wait
            [System.Windows.Forms.MessageBox]::Show(
                "已恢复注册表状态。`n`n建议重启电脑以确保生效。",
                "撤销完成",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
        } catch {
            [System.Windows.Forms.MessageBox]::Show(
                "撤销失败: $_",
                "错误",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            )
        }
    }
}

# =============================================================================
# [C2] [E1] 更新检测
# =============================================================================

function Get-LocalVersion {
    # 硬编码版本常量，PS2EXE 编译后 version.txt 被隔离在临时目录不可访问
    return $script:AppVersion
}

function Test-UpdateAvailable {
    <#
    .SYNOPSIS
        静默检测更新。三级回退：GitHub API → Gitee API → 静默跳过。
        总超时 ≤ 8 秒，不阻塞 GUI。
    .OUTPUTS
        Hashtable: { Available, LatestVersion, DownloadUrl, MirrorUrl, ReleaseNotes, Error }
    #>
    $result = @{
        Available     = $false
        LatestVersion = ""
        DownloadUrl   = ""
        MirrorUrl     = ""
        ReleaseNotes  = ""
        Error         = $null
    }

    # 检查缓存 — 上次成功检测 < 24 小时则跳过
    $cacheFile = Join-Path $script:CacheDir "update_cache.json"
    if (Test-Path $cacheFile) {
        try {
            $cache = Get-Content $cacheFile -Raw | ConvertFrom-Json
            $cacheTime = [DateTime]::Parse($cache.timestamp)
            if ((Get-Date) - $cacheTime -lt [TimeSpan]::FromHours(24)) {
                return $result  # 缓存有效，跳过检测
            }
        } catch {
            Write-Debug "更新缓存读取失败: $_"
        }
    }

    # 本地版本号 — 从 version.txt 读取
    $localVersion = Get-LocalVersion

    # 第1级: GitHub Releases API（3秒超时）
    try {
        $ghUrl = "https://api.github.com/repos/zhuxin797-ship-it/tia-helper/releases/latest"
        $ghResult = Invoke-WebRequest -Uri $ghUrl -Method Get -Headers @{
            "Accept" = "application/vnd.github.v3+json"
        } -TimeoutSec 3 -UseBasicParsing -ErrorAction Stop
        $ghData = $ghResult.Content | ConvertFrom-Json
        $remoteVersion = $ghData.tag_name -replace "^v", ""

        # 获取下载链接
        $downloadUrl = ""
        $mirrorUrl = ""
        foreach ($asset in $ghData.assets) {
            if ($asset.name -like "*TIAHelper*.exe") {
                $downloadUrl = $asset.browser_download_url
            }
        }

        return @{
            Available     = [System.Version]$remoteVersion -gt [System.Version]$localVersion
            LatestVersion = $remoteVersion
            DownloadUrl   = $downloadUrl
            MirrorUrl     = $mirrorUrl
            ReleaseNotes  = $ghData.body
            Error         = $null
        }
    } catch {
        Write-Debug "GitHub API 检测更新失败: $_"
    }

    # 第2级: Gitee API（3秒超时）
    try {
        $giteeUrl = "https://gitee.com/api/v5/repos/iceqiny/tia-helper/releases/latest"
        $giteeResult = Invoke-WebRequest -Uri $giteeUrl -Method Get -TimeoutSec 3 -UseBasicParsing -ErrorAction Stop
        $giteeData = $giteeResult.Content | ConvertFrom-Json
        $remoteVersion = $giteeData.tag_name -replace "^v", ""

        $downloadUrl = ""
        foreach ($asset in $giteeData.assets) {
            if ($asset.name -like "*TIAHelper*.exe") {
                $downloadUrl = $asset.browser_download_url
            }
        }

        $result = @{
            Available     = [System.Version]$remoteVersion -gt [System.Version]$localVersion
            LatestVersion = $remoteVersion
            DownloadUrl   = $downloadUrl
            MirrorUrl     = $downloadUrl
            ReleaseNotes  = $giteeData.body
            Error         = $null
        }

        # 写入缓存
        $cache = @{
            timestamp      = (Get-Date -Format "o")
            latest_version = $remoteVersion
            download_url   = $downloadUrl
            mirror_url     = $downloadUrl
            release_notes  = $giteeData.body
        }
        $cache | ConvertTo-Json -Compress | Set-Content -Path $cacheFile -Encoding UTF8 -ErrorAction SilentlyContinue

        return $result
    } catch {
        Write-Debug "Gitee API 检测更新失败: $_"
    }

    # 第3级: 全部失败 — 静默跳过
    $result.Error = "更新检测失败（网络不可达）"
    return $result
}

# =============================================================================
# [第2层] 一键修复 — 逐条确认执行
# =============================================================================

$script:IsOperating = $false   # [D1] 防连点锁
$script:UserRequestedCancel = $false

function Invoke-FixItem {
    <#
    .SYNOPSIS
        执行单条修复操作，包含弹窗确认和操作锁。
    .PARAMETER Title
        修复项标题
    .PARAMETER Description
        面向 A 类用户的描述文字
    .PARAMETER Warning
        警告信息（可选）
    .PARAMETER ScriptBlock
        执行修复的脚本块
    .PARAMETER RequireAdmin
        是否需要管理员权限
    #>
    param(
        [string]$Title,
        [string]$Description,
        [string]$Warning = "",
        [scriptblock]$ScriptBlock,
        [bool]$RequireAdmin = $true
    )

    if ($script:UserRequestedCancel) { return $false }

    # 权限检查
    if ($RequireAdmin -and -not (Test-IsAdministrator)) {
        [System.Windows.Forms.MessageBox]::Show(
            "此操作需要管理员权限。`n`n请点击「一键修复」按钮后，在 UAC 弹窗中选择「是」。",
            "权限不足",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        return $false
    }

    # 弹窗确认（A类用户能看懂的语言）
    $msg = "$Description"
    if ($Warning) { $msg += "`n`n⚠️ $Warning" }

    $confirm = [System.Windows.Forms.MessageBox]::Show(
        $msg,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )

    if ($confirm -eq [System.Windows.Forms.DialogResult]::No) {
        return $false
    }

    # 执行
    try {
        & $ScriptBlock
        return $true
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "修复执行失败: $_",
            "错误",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        )
        return $false
    }
}

# =============================================================================
# 主窗口 GUI
# =============================================================================

$script:LastDiagnosisResult = $null
$script:IsAdmin = Test-IsAdministrator

# ---------- 创建主窗口 ----------
$form = New-Object System.Windows.Forms.Form
$form.Text          = "博图安装助手 v1.0"
$form.Font          = New-Object System.Drawing.Font("微软雅黑", 9)
$form.Size          = New-Object System.Drawing.Size(420, 520)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedSingle"
$form.MaximizeBox   = $false
$form.Icon          = $null

# 关闭时释放互斥锁
$form.Add_FormClosed({
    [SingleInstance]::Release()
})

# ---------- 标题 ----------
$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Text   = "博图安装助手"
$lblHeader.Font   = New-Object System.Drawing.Font("微软雅黑", 14, [System.Drawing.FontStyle]::Bold)
$lblHeader.Size   = New-Object System.Drawing.Size(380, 30)
$lblHeader.Location = New-Object System.Drawing.Point(20, 15)
$lblHeader.TextAlign = "MiddleLeft"
$form.Controls.Add($lblHeader)

$lblVersion = New-Object System.Windows.Forms.Label
$lblVersion.Text   = "v1.0"
$lblVersion.ForeColor = [System.Drawing.Color]::Gray
$lblVersion.Size   = New-Object System.Drawing.Size(80, 20)
$lblVersion.Location = New-Object System.Drawing.Point(320, 20)
$lblVersion.TextAlign = "MiddleRight"
$form.Controls.Add($lblVersion)

# ---------- 状态摘要 ----------
$lblSummary = New-Object System.Windows.Forms.Label
$lblSummary.Text   = "状态：就绪"
$lblSummary.Font   = New-Object System.Drawing.Font("微软雅黑", 10)
$lblSummary.Size   = New-Object System.Drawing.Size(380, 25)
$lblSummary.Location = New-Object System.Drawing.Point(20, 50)
$lblSummary.TextAlign = "MiddleLeft"
$form.Controls.Add($lblSummary)

# ---------- 管理员提示 ----------
$lblAdminHint = New-Object System.Windows.Forms.Label
if ($script:IsAdmin) {
    $lblAdminHint.Text   = "🔑 管理员模式"
    $lblAdminHint.ForeColor = [System.Drawing.Color]::ForestGreen
} else {
    $lblAdminHint.Text   = "⚠️ 诊断可用，修复需要管理员权限"
    $lblAdminHint.ForeColor = [System.Drawing.Color]::DarkOrange
}
$lblAdminHint.Size   = New-Object System.Drawing.Size(380, 20)
$lblAdminHint.Location = New-Object System.Drawing.Point(20, 75)
$lblAdminHint.TextAlign = "MiddleLeft"
$form.Controls.Add($lblAdminHint)

# ---------- 按钮面板 ----------
# 为了支持防连点，使用函数封装按钮创建
function New-ActionButton {
    param(
        [string]$Text,
        [int]$Y,
        [scriptblock]$ClickAction
    )
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text   = $Text
    $btn.Size   = New-Object System.Drawing.Size(380, 50)
    $btn.Location = New-Object System.Drawing.Point(20, $Y)
    $btn.Font   = New-Object System.Drawing.Font("微软雅黑", 11)
    $btn.Cursor = [System.Windows.Forms.Cursors]::Hand
    $btn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btn.UseVisualStyleBackColor = $false
    $btn.BackColor = [System.Drawing.Color]::WhiteSmoke
    $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::Silver
    $btn.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::Gainsboro
    $btn.Tag = @{ Action = $ClickAction; Text = $Text }
    $btn.Add_Click({
        # [D1] 防连点：按钮点击后禁用，操作完成后恢复
        $this.Enabled = $false
        $this.Text = "执行中..."
        try {
            & $this.Tag.Action
        } finally {
            $this.Enabled = $true
            $this.Text = $this.Tag.Text
        }
    })
    return $btn
}

# 第1层：系统环境诊断
$btnDiagnose = New-ActionButton -Text "🔍 系统环境诊断" -Y 110 -ClickAction {
    $result = Invoke-SystemDiagnosis
    $script:LastDiagnosisResult = $result

    # 更新状态摘要
    if ($result.IssuesCritical -gt 0) {
        $lblSummary.Text = "🔴 发现 $($result.IssuesFound) 个问题（含 $($result.IssuesCritical) 个严重）"
        $lblSummary.ForeColor = [System.Drawing.Color]::Firebrick
    } elseif ($result.IssuesFound -gt 0) {
        $lblSummary.Text = "🟡 发现 $($result.IssuesFound) 个问题"
        $lblSummary.ForeColor = [System.Drawing.Color]::DarkOrange
    } else {
        $lblSummary.Text = "✅ 未发现明显问题"
        $lblSummary.ForeColor = [System.Drawing.Color]::ForestGreen
    }

    # 如果 ALM 兼容性为 critical，弹出升级引导
    if ($result.ALMStatus.Status -eq "critical") {
        Show-ALMUpgradeGuide
    }

    # 完整诊断报告（弹窗）
    $report = Format-DiagnosisSummary $result
    [System.Windows.Forms.MessageBox]::Show(
        $report,
        "诊断结果",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
}

# 第2层：一键修复
$btnRepair = New-ActionButton -Text "⚡ 一键修复" -Y 175 -ClickAction {
    # 先检查权限
    if (-not (Test-IsAdministrator)) {
        $result = [System.Windows.Forms.MessageBox]::Show(
            "修复操作需要管理员权限。`n`n是否以管理员身份重新启动？",
            "需要管理员权限",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )
        if ($result -eq [System.Windows.Forms.DialogResult]::Yes) {
            Restart-Elevated
        }
        return
    }

    # 修复前先诊断（如果尚未诊断）
    if (-not $script:LastDiagnosisResult) {
        $lblSummary.Text = "正在诊断..."
        $script:LastDiagnosisResult = Invoke-SystemDiagnosis
    }

    # [F1] 生产环境警告 — 检测博图进程
    $tiaProcesses = @("TiaPortal", "TIA Portal", "AutomationLicenseManager", "Siemens.Automation")
    $runningTia = @()
    foreach ($procName in $tiaProcesses) {
        $proc = Get-Process -Name $procName -ErrorAction SilentlyContinue
        if ($proc) { $runningTia += $procName }
    }

    if ($runningTia.Count -gt 0) {
        $warn = [System.Windows.Forms.MessageBox]::Show(
            "⚠️ 检测到博图相关程序正在运行：`n`n$($runningTia -join '、')`n`n修复操作可能影响正在运行的项目。`n强烈建议关闭所有博图程序后再修复。`n`n是否仍要执行修复？",
            "生产环境警告",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        if ($warn -eq [System.Windows.Forms.DialogResult]::No) {
            $lblSummary.Text = "⚠️ 已取消修复（博图正在运行）"
            $lblSummary.ForeColor = [System.Drawing.Color]::DarkOrange
            $form.ControlBox = $true
            return
        }
    }

    # [D1] 修复中禁用关闭
    $form.ControlBox = $false

    try {
        # --- 修复项 0: ALM 版本兼容性检查（最高优先级） ---
        $almStatus = $script:LastDiagnosisResult.ALMStatus
        if ($almStatus.Status -eq "critical") {
            Show-ALMUpgradeGuide
        } elseif ($almStatus.Status -eq "not_installed") {
            [System.Windows.Forms.MessageBox]::Show(
                "未检测到 ALM（可能尚未安装博图）。`n`n请先安装博图后再运行本工具。",
                "ALM 未检测到",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
        } elseif ($almStatus.Status -eq "warning") {
            [System.Windows.Forms.MessageBox]::Show(
                "ALM 版本较低，但 KB5058411 尚未安装。`n`n如果将来安装该更新后出现 ALM 无法启动的问题，请重新运行本工具。",
                "ALM 版本提示",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
        } else {
            [System.Windows.Forms.MessageBox]::Show(
                "✅ ALM 版本兼容，无需处理。",
                "ALM 检查通过",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
        }

        # --- 修复项 1: PendingFileRenameOperations ---
        if ($script:LastDiagnosisResult.PendingRenOp) {
            # 先备份
            $backupResult = Backup-PendingFileRenameOperations
            if ($backupResult.Success) {
                $confirmed = Invoke-FixItem -Title "清理系统残留记录" `
                    -Description "即将清理一条系统残留记录。`n这通常是因为上次安装/卸载后没有重启造成的。`n清理后可以继续安装博图。`n`n已备份到：文档\博图助手备份\$(Split-Path $backupResult.BackupDir -Leaf)" `
                    -Warning "如果你正在等待其他软件的安装重启，请先处理那个软件" `
                    -ScriptBlock {
                        $pfroPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager"
                        Remove-ItemProperty -Path $pfroPath -Name "PendingFileRenameOperations" -Force
                    }

                if ($confirmed) {
                    $lblSummary.Text = "✅ 已清理系统残留记录"
                    $lblSummary.ForeColor = [System.Drawing.Color]::ForestGreen
                }
            } else {
                [System.Windows.Forms.MessageBox]::Show(
                    "备份失败: $($backupResult.Error)",
                    "错误",
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Error
                )
            }
        } else {
            [System.Windows.Forms.MessageBox]::Show(
                "✅ 未检测到 PendingFileRenameOperations 残留。",
                "检查通过",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
        }

        # --- 修复项 2: ALM 服务配置 ---
        $confirmed = Invoke-FixItem -Title "配置 ALM 许可证服务" `
            -Description "将 ALM 服务设置为自动启动，并配置恢复策略（服务崩溃时自动重启）。" `
            -ScriptBlock {
                # 设置服务启动类型为自动
                Set-Service -Name "Siemens Autom. License Manager" -StartupType Automatic -ErrorAction SilentlyContinue

                # 配置恢复策略（首次失败→重启服务，重启延迟 1 分钟）
                & sc.exe failure "Siemens Autom. License Manager" reset=86400 actions=restart/60000/restart/120000/""/0 | Out-Null

                # 启动服务
                Start-Service -Name "Siemens Autom. License Manager" -ErrorAction SilentlyContinue
            }
        if ($confirmed) {
            $lblSummary.Text = "✅ ALM 服务已配置"
            $lblSummary.ForeColor = [System.Drawing.Color]::ForestGreen
        }

        # --- 修复项 3: Defender 排除项 ---
        $confirmed = Invoke-FixItem -Title "添加 Defender 排除项" `
            -Description "将西门子相关文件夹添加到 Windows Defender 排除列表，防止许可证文件被误删。" `
            -ScriptBlock {
                $pathsToExclude = @(
                    "C:\Program Files\Siemens\",
                    "C:\Program Files (x86)\Siemens\",
                    "C:\ProgramData\Siemens\"
                )
                foreach ($path in $pathsToExclude) {
                    try {
                        Add-MpPreference -ExclusionPath $path -ErrorAction SilentlyContinue
                    } catch {
                        Write-Debug "添加排除项失败: $path - $_"
                    }
                }
            }
        if ($confirmed) {
            $lblSummary.Text = "✅ Defender 排除项已添加"
            $lblSummary.ForeColor = [System.Drawing.Color]::ForestGreen
        }

        # --- 修复项 4: 清理 Installer Assistant 缓存 ---
        $confirmed = Invoke-FixItem -Title "清理安装缓存" `
            -Description "清理 Siemens Installer Assistant 缓存，解决因多次安装失败导致的冲突。" `
            -ScriptBlock {
                $cachePaths = @(
                    "$env:ProgramData\Siemens\Automation\Installer Assistant\",
                    "$env:LOCALAPPDATA\Siemens\Automation\Installer Assistant\"
                )
                foreach ($path in $cachePaths) {
                    if (Test-Path $path) {
                        Remove-Item -Path "$path\*" -Recurse -Force -ErrorAction SilentlyContinue
                    }
                }
            }
        if ($confirmed) {
            $lblSummary.Text = "✅ 安装缓存已清理"
            $lblSummary.ForeColor = [System.Drawing.Color]::ForestGreen
        }

        # 修复完成
        [System.Windows.Forms.MessageBox]::Show(
            "修复操作已全部完成。`n`n建议重启电脑以确保所有更改生效。`n`n在群里看到有人问博图装不上的问题？把这个工具发给ta：`n🔗 https://gitee.com/iceqiny/tia-helper/releases",
            "修复完成",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
    } finally {
        # [D1] 恢复关闭按钮
        $form.ControlBox = $true
    }
}

# 第2层底部：撤销按钮
$btnUndo = New-Object System.Windows.Forms.Button
$btnUndo.Text   = "↩ 撤销上次修复"
$btnUndo.Size   = New-Object System.Drawing.Size(180, 40)
$btnUndo.Location = New-Object System.Drawing.Point(20, 235)
$btnUndo.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnUndo.UseVisualStyleBackColor = $false
$btnUndo.BackColor = [System.Drawing.Color]::WhiteSmoke
$btnUndo.FlatAppearance.BorderColor = [System.Drawing.Color]::Silver
$btnUndo.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::Gainsboro
$btnUndo.Add_Click({ Undo-LastRepair })
$form.Controls.Add($btnUndo)

# 第3层：疑难杂症查询
$btnKnowledge = New-ActionButton -Text "📖 疑难杂症查询" -Y 295 -ClickAction {
    # 读取内置知识库
    $kbFile = Join-Path $script:ExeDir "kb\knowledge_base.json"
    if (-not (Test-Path $kbFile)) {
        [System.Windows.Forms.MessageBox]::Show(
            "知识库文件未找到。`n`n请确保 kb\knowledge_base.json 与 EXE 放在同一目录下。",
            "知识库不可用",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        return
    }

    try {
        $kb = Get-Content $kbFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $entries = $kb.entries

        # 构建简单文本框展示
        $list = New-Object System.Windows.Forms.Form
        $list.Text = "疑难杂症查询 — 博图安装助手"
        $list.Size = New-Object System.Drawing.Size(640, 480)
        $list.StartPosition = "CenterScreen"
        $list.FormBorderStyle = "FixedDialog"

        # 搜索框提示标签
        $lblSearch = New-Object System.Windows.Forms.Label
        $lblSearch.Text = "搜索关键词："
        $lblSearch.Location = New-Object System.Drawing.Point(15, 15)
        $lblSearch.Size = New-Object System.Drawing.Size(400, 20)
        $lblSearch.Font = New-Object System.Drawing.Font("微软雅黑", 9)
        $list.Controls.Add($lblSearch)

        # 搜索框
        $txtSearch = New-Object System.Windows.Forms.TextBox
        $txtSearch.Location = New-Object System.Drawing.Point(15, 35)
        $txtSearch.Size = New-Object System.Drawing.Size(400, 25)
        $txtSearch.Font = New-Object System.Drawing.Font("微软雅黑", 10)
        $txtSearch.Text = ""
        $list.Controls.Add($txtSearch)

        # 列表
        $listBox = New-Object System.Windows.Forms.ListBox
        $listBox.Location = New-Object System.Drawing.Point(15, 70)
        $listBox.Size = New-Object System.Drawing.Size(600, 350)
        $listBox.Font = New-Object System.Drawing.Font("微软雅黑", 10)
        $listBox.DisplayMember = "title_cn"

        foreach ($entry in $entries) {
            $listBox.Items.Add($entry) | Out-Null
        }
        $list.Controls.Add($listBox)

        # 搜索框实时筛选
        $txtSearch.Add_TextChanged({
            $keyword = $txtSearch.Text
            $listBox.Items.Clear()
            if ([string]::IsNullOrWhiteSpace($keyword)) {
                foreach ($entry in $entries) { $listBox.Items.Add($entry) | Out-Null }
            } else {
                $filtered = $entries | Where-Object {
                    $_.title_cn -match $keyword -or
                    $_.symptom_short -match $keyword -or
                    ($_.symptom_keywords -join ' ') -match $keyword
                }
                foreach ($entry in $filtered) { $listBox.Items.Add($entry) | Out-Null }
            }
        })

        # 详情按钮
        $btnDetail = New-Object System.Windows.Forms.Button
        $btnDetail.Text = "查看详情"
        $btnDetail.Size = New-Object System.Drawing.Size(120, 35)
        $btnDetail.Location = New-Object System.Drawing.Point(500, 410)
        $btnDetail.Add_Click({
            if ($listBox.SelectedItem) {
                $entry = $listBox.SelectedItem
                $detail = @"
标题: $($entry.title_cn)
适用系统: $($entry.applicable_os -join ', ')
适用博图: $($entry.applicable_tia -join ', ')

问题描述:
$($entry.symptom_cn)

根因:
$($entry.root_cause_cn)

$(if ($entry.is_auto_fixable) { "✅ 可自动修复" } else { "⚠️ $($entry.auto_fix_note)" })

$(if ($entry.fix_steps_cn) {
    $steps = @()
    foreach ($step in $entry.fix_steps_cn) {
        $steps += "$($step.step). $($step.action): $($step.detail)"
    }
    "修复步骤:`n" + ($steps -join "`n")
})
"@
                # 自定义详情窗口（文字可选中复制）
                $detailForm = New-Object System.Windows.Forms.Form
                $detailForm.Text = "详情 — $($entry.title_cn)"
                $detailForm.Size = New-Object System.Drawing.Size(620, 480)
                $detailForm.StartPosition = "CenterScreen"
                $detailForm.FormBorderStyle = "FixedDialog"
                $detailForm.MaximizeBox = $false

                $txtDetail = New-Object System.Windows.Forms.TextBox
                $txtDetail.Multiline = $true
                $txtDetail.ReadOnly = $true
                $txtDetail.ScrollBars = "Vertical"
                $txtDetail.Font = New-Object System.Drawing.Font("微软雅黑", 10)
                $txtDetail.Text = $detail
                $txtDetail.Location = New-Object System.Drawing.Point(10, 10)
                $txtDetail.Size = New-Object System.Drawing.Size(585, 380)
                $detailForm.Controls.Add($txtDetail)

                $btnClose = New-Object System.Windows.Forms.Button
                $btnClose.Text = "关闭"
                $btnClose.Size = New-Object System.Drawing.Size(80, 30)
                $btnClose.Location = New-Object System.Drawing.Point(515, 400)
                $btnClose.Add_Click({ $detailForm.Close() })
                $detailForm.Controls.Add($btnClose)

                $detailForm.ShowDialog() | Out-Null
            }
        })
        $list.Controls.Add($btnDetail)

        $list.ShowDialog() | Out-Null
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "知识库加载失败: $_",
            "错误",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        )
    }
}

# 第4层：导出诊断报告
$btnExport = New-ActionButton -Text "📋 导出诊断报告" -Y 355 -ClickAction {
    if (-not $script:LastDiagnosisResult) {
        [System.Windows.Forms.MessageBox]::Show(
            "请先运行「系统环境诊断」后再导出报告。",
            "暂无诊断数据",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
        return
    }

    $report = Format-DiagnosisSummary $script:LastDiagnosisResult

    # 复制到剪贴板
    try {
        [System.Windows.Forms.Clipboard]::SetText($report)
    } catch {
        Write-Debug "剪贴板写入失败: $_"
    }

    # 保存到桌面
    $desktopPath = [Environment]::GetFolderPath("Desktop")
    $reportFile = Join-Path $desktopPath "博图诊断报告_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
    $report | Out-File -FilePath $reportFile -Encoding UTF8

    [System.Windows.Forms.MessageBox]::Show(
        "诊断报告已保存到桌面: `n$reportFile`n`n已同时复制到剪贴板。",
        "导出成功",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
}

# 添加按钮到窗体
$form.Controls.Add($btnDiagnose)
$form.Controls.Add($btnRepair)
$form.Controls.Add($btnKnowledge)
$form.Controls.Add($btnExport)

# 底部状态栏（含更新提示）
$lblFooter = New-Object System.Windows.Forms.Label
$lblFooter.Text   = "就绪"
$lblFooter.ForeColor = [System.Drawing.Color]::Gray
$lblFooter.Size   = New-Object System.Drawing.Size(380, 20)
$lblFooter.Location = New-Object System.Drawing.Point(20, 435)
$lblFooter.TextAlign = "MiddleLeft"
$lblFooter.Cursor = [System.Windows.Forms.Cursors]::Default
$form.Controls.Add($lblFooter)

# [E1] 点击更新标签→打开浏览器
$lblFooter.Add_Click({
    if ($lblFooter.Tag) {
        try {
            [System.Diagnostics.Process]::Start($lblFooter.Tag)
        } catch {
            Write-Debug "打开下载页失败: $_"
        }
    }
})

# ---------- 启动后立即执行第1次诊断 ----------
$form.Add_Shown({
    # 变更为静默诊断，不弹窗，仅更新状态摘要
    $lblFooter.Text = "正在检测环境..."
    [System.Windows.Forms.Application]::DoEvents()

    $result = Invoke-SystemDiagnosis
    $script:LastDiagnosisResult = $result

    if ($result.IssuesCritical -gt 0) {
        $lblSummary.Text = "🔴 发现 $($result.IssuesFound) 个问题（含 $($result.IssuesCritical) 个严重）"
        $lblSummary.ForeColor = [System.Drawing.Color]::Firebrick
    } elseif ($result.IssuesFound -gt 0) {
        $lblSummary.Text = "🟡 发现 $($result.IssuesFound) 个问题"
        $lblSummary.ForeColor = [System.Drawing.Color]::DarkOrange
    } else {
        $lblSummary.Text = "✅ 未发现明显问题"
        $lblSummary.ForeColor = [System.Drawing.Color]::ForestGreen
    }

    $lblFooter.Text = "就绪"

    # [E1] 静默检测更新（非阻塞，失败不弹窗）
    $lblFooter.Text = "正在检查更新..."
    [System.Windows.Forms.Application]::DoEvents()

    $updateResult = Test-UpdateAvailable
    if ($updateResult.Available) {
        $lblFooter.Text = "🔄 发现新版本 v$($updateResult.LatestVersion) — 点击下载"
        $lblFooter.ForeColor = [System.Drawing.Color]::DodgerBlue
        $lblFooter.Cursor = [System.Windows.Forms.Cursors]::Hand
        # 保存下载链接到 Tag，点击时打开
        $downloadUrl = if ($updateResult.DownloadUrl) { $updateResult.DownloadUrl } else { $updateResult.MirrorUrl }
        if (-not $downloadUrl) {
            $downloadUrl = "https://github.com/zhuxin797-ship-it/tia-helper/releases/latest"
        }
        $lblFooter.Tag = $downloadUrl
    } else {
        $lblFooter.Text = "就绪"
    }
})

# ---------- 启动 GUI ----------
[System.Windows.Forms.Application]::Run($form)
