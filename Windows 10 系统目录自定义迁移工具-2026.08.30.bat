@echo off
chcp 936 >nul
title Windows 10 系统目录与 Chrome 迁移及精细化还原工具
cd /d "%~dp0"

:: ==============================================================================
:: 1. 自动请求管理员权限 (UAC)
:: ==============================================================================
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo 正在请求管理员权限...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process cmd -ArgumentList '/k \"\"%~f0\"\"' -Verb RunAs"
    exit /b
)

:: ==============================================================================
:: 2. 安全提取核心引擎
:: ==============================================================================
set "ps_file=%temp%\migrate_tool_engine.ps1"

powershell -NoProfile -ExecutionPolicy Bypass -Command "$raw = [System.IO.File]::ReadAllLines('%~f0', [System.Text.Encoding]::GetEncoding(936)); $idx = [array]::IndexOf($raw, ':: ___START_PAYLOAD___'); if ($idx -ge 0) { [System.IO.File]::WriteAllLines('%ps_file%', $raw[($idx+1)..($raw.Count-1)], [System.Text.Encoding]::UTF8) }"

if not exist "%ps_file%" (
    echo [错误] 无法提取核心代码，请确认脚本文件未损坏！
    pause
    exit /b
)

:: 执行 PowerShell 核心引擎
powershell -NoProfile -ExecutionPolicy Bypass -File "%ps_file%"

:: 执行结束后的安全清理与保底驻留
if exist "%ps_file%" del "%ps_file%" >nul 2>&1
echo.
echo 脚本进程已结束。
pause
exit /b

:: ___START_PAYLOAD___
$OutputEncoding = [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::Title = "Windows 10 系统目录与 Chrome 迁移及精细化还原工具"

Clear-Host
Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host "             Windows 10 系统目录与 Chrome 迁移及精细化还原工具         " -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host "【迁移到目标盘】" -ForegroundColor Green
Write-Host " [1] 仅迁移个人文件夹 (桌面、文档、下载、图片、音乐、收藏夹)" -ForegroundColor Green
Write-Host " [2] 仅迁移 AppData 漫游配置 (AppData\Roaming)" -ForegroundColor Green
Write-Host " [3] 仅迁移 Chrome 用户数据 (书签/扩展/缓存 -> 软链接)" -ForegroundColor Green
Write-Host " [4] 全量迁移 (包含 1、2、3 全部迁移)" -ForegroundColor Green
Write-Host "-----------------------------------------------------------------------"
Write-Host "【还原到 C 盘 (自动读取当前迁移路径，无需选盘)】" -ForegroundColor Yellow
Write-Host " [5] 仅还原个人文件夹 (桌面/文档/下载/图片/音乐/收藏夹 回迁并复原注册表)" -ForegroundColor Yellow
Write-Host " [6] 仅还原 AppData 漫游配置 (AppData\Roaming 回迁并复原注册表)" -ForegroundColor Yellow
Write-Host " [7] 仅还原 Chrome 用户数据 (解除软链接并回迁书签/缓存至C盘)" -ForegroundColor Yellow
Write-Host " [8] 全量一键还原 (将 5、6、7 全部项目完整回迁至 C 盘)" -ForegroundColor Yellow
Write-Host "-----------------------------------------------------------------------"
Write-Host " [9] 退出脚本"
Write-Host "======================================================================="

# 1. 优先选择操作模式
$mode = 0
while ($true) {
    $inputMode = Read-Host "请先输入对应功能数字 [1-9]"
    if ($inputMode -in @('1','2','3','4','5','6','7','8','9')) {
        $mode = [int]$inputMode
        break
    }
    Write-Host "输入无效，请仅输入数字 1 到 9。" -ForegroundColor Red
}

if ($mode -eq 9) {
    Write-Host "用户已取消，脚本退出。"
    exit
}

$regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
$chromeSrc = Join-Path $env:LOCALAPPDATA "Google\Chrome\User Data"

# 文件夹通用定义表
$folderDefs = @(
    @{ Key = "Desktop";                                 Sub = "Desktop";   Name = "桌面";   Dll = "@shell32.dll,-21769"; CTarget = "%USERPROFILE%\Desktop";   CReal = (Join-Path $env:USERPROFILE "Desktop") },
    @{ Key = "Personal";                                Sub = "Documents"; Name = "文档";   Dll = "@shell32.dll,-21770"; CTarget = "%USERPROFILE%\Documents"; CReal = (Join-Path $env:USERPROFILE "Documents") },
    @{ Key = "My Pictures";                             Sub = "Pictures";  Name = "图片";   Dll = "@shell32.dll,-21779"; CTarget = "%USERPROFILE%\Pictures";  CReal = (Join-Path $env:USERPROFILE "Pictures") },
    @{ Key = "My Music";                                Sub = "Music";     Name = "音乐";   Dll = "@shell32.dll,-21790"; CTarget = "%USERPROFILE%\Music";     CReal = (Join-Path $env:USERPROFILE "Music") },
    @{ Key = "Favorites";                              Sub = "Favorites"; Name = "收藏夹"; Dll = "@shell32.dll,-21796"; CTarget = "%USERPROFILE%\Favorites"; CReal = (Join-Path $env:USERPROFILE "Favorites") },
    @{ Key = "{374DE290-123F-4565-9164-39C4925E467B}"; Sub = "Downloads"; Name = "下载";   Dll = "@shell32.dll,-21832"; CTarget = "%USERPROFILE%\Downloads"; CReal = (Join-Path $env:USERPROFILE "Downloads") }
)

# ==============================================================================
# 2. 还原模式分支 (模式 5, 6, 7, 8) —— 自动探测路径，绝不弹盘符
# ==============================================================================
if ($mode -in @(5, 6, 7, 8)) {
    Write-Host "`n>>> 正在智能探测系统当前的迁移路径与数据..." -ForegroundColor Yellow

    # 自动探测注册表与 Chrome 软链接中记录的当前实际路径
    $currentPathsToRestore = @()
    
    # 探测个人文件夹
    if ($mode -in @(5, 8)) {
        foreach ($f in $folderDefs) {
            $curVal = (Get-ItemProperty -Path $regPath -Name $f.Key -ErrorAction SilentlyContinue).($f.Key)
            if ($curVal -and !( $curVal -like "%USERPROFILE%*" ) -and !( $curVal -like "C:\*" ) -and (Test-Path $curVal)) {
                $currentPathsToRestore += @{ Type = 'Folder'; Def = $f; Source = $curVal }
            }
        }
    }

    # 探测 AppData
    if ($mode -in @(6, 8)) {
        $curAppData = (Get-ItemProperty -Path $regPath -Name "AppData" -ErrorAction SilentlyContinue).AppData
        if ($curAppData -and !( $curAppData -like "%USERPROFILE%*" ) -and !( $curAppData -like "C:\*" ) -and (Test-Path $curAppData)) {
            $currentPathsToRestore += @{ Type = 'AppData'; Source = $curAppData }
        }
    }

    # 探测 Chrome 软链接
    if ($mode -in @(7, 8)) {
        if (Test-Path $chromeSrc) {
            $item = Get-Item $chromeSrc -Force
            if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                $target = $item.Target
                if ($target -and (Test-Path $target)) {
                    $currentPathsToRestore += @{ Type = 'Chrome'; Source = $target }
                }
            }
        }
    }

    if ($currentPathsToRestore.Count -eq 0) {
        Write-Host "`n[提示] 系统当前未检测到处于已迁移状态的相关数据（或数据已在 C 盘默认位置），无需还原！" -ForegroundColor Yellow
        Write-Host "按任意键退出..."
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        exit
    }

    Write-Host "检测到以下已迁移项目：" -ForegroundColor Gray
    foreach ($item in $currentPathsToRestore) {
        Write-Host "  - 来源路径: $($item.Source)" -ForegroundColor White
    }

    # 计算待回迁数据体积与 C 盘剩余空间
    Write-Host "`n正在计算待回迁数据体积与 C 盘可用空间..." -ForegroundColor Gray
    $restoreBytes = 0
    foreach ($item in $currentPathsToRestore) {
        $measure = Get-ChildItem -Path $item.Source -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
        if ($measure.Sum) { $restoreBytes += $measure.Sum }
    }

    $cDrive = Get-PSDrive -Name C
    $cFreeBytes = $cDrive.Free
    $restGB = [math]::Round($restoreBytes / 1GB, 2)
    $cFreeGB = [math]::Round($cFreeBytes / 1GB, 2)

    Write-Host " - 待还原数据总量: $restGB GB" -ForegroundColor White
    Write-Host " - C 盘当前可用空间: $cFreeGB GB" -ForegroundColor White
    Write-Host "-------------------------------------------------------"

    if ($cFreeBytes -lt ($restoreBytes + 1GB)) {
        Write-Host "[警报] C 盘剩余空间不足以容纳回迁数据（需至少预留待回迁大小 + 1GB）！" -ForegroundColor Red
        Write-Host "按任意键退出..."
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        exit
    }

    $confirmRestore = Read-Host "确认要将上述数据自动回迁还原至 C 盘吗？[ Y 确认 / N 取消 ]"
    if ($confirmRestore -notmatch '^[Yy]$') {
        Write-Host "还原操作已取消。按任意键退出..."
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        exit
    }

    # 执行还原个人文件夹
    $folderItems = $currentPathsToRestore | Where-Object { $_.Type -eq 'Folder' }
    if ($folderItems) {
        Write-Host "`n>>> 正在还原个人文件夹并复原注册表..." -ForegroundColor Cyan
        foreach ($it in $folderItems) {
            $f = $it.Def
            Set-ItemProperty -Path $regPath -Name $f.Key -Value $f.CTarget -Force
            if (!(Test-Path $f.CReal)) { New-Item -Path $f.CReal -ItemType Directory -Force | Out-Null }
            robocopy "$($it.Source)" "$($f.CReal)" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null
            Remove-Item -Path "$($it.Source)" -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # 执行还原 AppData
    $appDataItems = $currentPathsToRestore | Where-Object { $_.Type -eq 'AppData' }
    if ($appDataItems) {
        Write-Host "`n>>> 正在还原 AppData(Roaming) 并复原注册表..." -ForegroundColor Cyan
        Set-ItemProperty -Path $regPath -Name "AppData" -Value "%USERPROFILE%\AppData\Roaming" -Force
        foreach ($it in $appDataItems) {
            robocopy "$($it.Source)" "$env:APPDATA" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null
            Remove-Item -Path "$($it.Source)" -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # 执行还原 Chrome
    $chromeItems = $currentPathsToRestore | Where-Object { $_.Type -eq 'Chrome' }
    if ($chromeItems) {
        Write-Host "`n>>> 正在解除 Chrome 软链接并回迁用户数据..." -ForegroundColor Cyan
        $chromeProcs = Get-Process -Name chrome -ErrorAction SilentlyContinue
        if ($chromeProcs) {
            Write-Host "检测到 Chrome 正在运行，正在自动安全关闭..." -ForegroundColor Yellow
            Stop-Process -Name chrome -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 2
        }

        # 删除 C 盘软链接
        if (Test-Path $chromeSrc) {
            cmd /c rmdir /q "`"$chromeSrc`"" | Out-Null
        }

        if (!(Test-Path $chromeSrc)) { New-Item -Path $chromeSrc -ItemType Directory -Force | Out-Null }
        foreach ($it in $chromeItems) {
            robocopy "$($it.Source)" "$chromeSrc" /E /MOVE /R:2 /W:1 > $null
            Remove-Item -Path "$($it.Source)" -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    # 刷新 Shell 缓存
    $code = '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int wEventId, int uFlags, IntPtr dwItem1, IntPtr dwItem2);'
    Add-Type -MemberDefinition $code -Namespace Win32 -Name Shell32 -ErrorAction SilentlyContinue
    [Win32.Shell32]::SHChangeNotify(0x08000000, 0x0000, [IntPtr]::Zero, [IntPtr]::Zero)

    Write-Host "`n=======================================================================" -ForegroundColor Green
    Write-Host "                    [成功] 所选还原操作已全部完成！                      " -ForegroundColor Green
    Write-Host "=======================================================================" -ForegroundColor Green
    Write-Host ""

    while ($true) {
        $rb = Read-Host "还原完成！是否立即重启电脑以彻底刷新生效？[ Y 立即重启 / N 稍后手动重启 ]"
        if ($rb -match '^[Yy]$') {
            Write-Host "系统将在 10 秒内安全重启..." -ForegroundColor Yellow
            Start-Sleep -Seconds 2
            Restart-Computer -Force
            break
        }
        if ($rb -match '^[Nn]$') {
            Write-Host "请务必记得手动重启电脑以应用更改。按任意键退出..." -ForegroundColor Yellow
            $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
            break
        }
        Write-Host "输入无效，请输入 Y 或 N。" -ForegroundColor Yellow
    }
    exit
}

# ==============================================================================
# 3. 迁移模式分支 (模式 1, 2, 3, 4) —— 只有迁移时才配置目标盘
# ==============================================================================
# 扫描可用非系统磁盘
$rawDrives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -ne 'C' -and $_.Free -gt 0 }

if (!$rawDrives) {
    Write-Host "`n[错误] 系统中未检测到除 C 盘以外的其他可用磁盘分区！" -ForegroundColor Red
    Write-Host "按任意键退出..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    exit
}

# 排序：优先将 D 盘置于第一位，其余按字母排序
$availableDrives = @()
$dDriveObj = $rawDrives | Where-Object { $_.Name -eq 'D' }
if ($dDriveObj) { $availableDrives += $dDriveObj }
$availableDrives += ($rawDrives | Where-Object { $_.Name -ne 'D' } | Sort-Object Name)

Write-Host "`n-----------------------------------------------------------------------"
Write-Host ">>> 【目标存储路径配置】" -ForegroundColor Yellow
Write-Host "检测到以下可用非系统磁盘分区：" -ForegroundColor Gray

for ($i = 0; $i -lt $availableDrives.Count; $i++) {
    $d = $availableDrives[$i]
    $freeGB = [math]::Round($d.Free / 1GB, 2)
    $numTag = $i + 1
    $isDefTag = if ($i -eq 0) { " (默认)" } else { "" }
    Write-Host "  [$numTag] 盘符 [$($d.Name):\]  (可用空间: $freeGB GB)$isDefTag" -ForegroundColor White
}
Write-Host ""

# 数字选择目标盘
$targetDrive = $availableDrives[0].Name
while ($true) {
    $inNum = Read-Host "1. 请选择目标盘对应的数字编号 [1-$($availableDrives.Count)] (直接回车默认 [1])"
    if ([string]::IsNullOrWhiteSpace($inNum)) {
        $targetDrive = $availableDrives[0].Name
        break
    }
    if ($inNum -match '^\d+$') {
        $idx = [int]$inNum - 1
        if ($idx -ge 0 -and $idx -lt $availableDrives.Count) {
            $targetDrive = $availableDrives[$idx].Name
            break
        }
    }
    Write-Host "输入无效，请输入 1 到 $($availableDrives.Count) 之间的数字编号！" -ForegroundColor Red
}

# 用户选择目标主文件夹名 (默认 systemdata)
$targetFolder = "systemdata"
$inFolder = Read-Host "2. 请输入根目录文件夹名称 (直接按回车默认使用 [systemdata])"
if (![string]::IsNullOrWhiteSpace($inFolder)) {
    $cleanFolder = $inFolder.Trim() -replace '[\/\\:\*\?"<>|]', ''
    if (![string]::IsNullOrWhiteSpace($cleanFolder)) {
        $targetFolder = $cleanFolder
    }
}

$destBase = "$($targetDrive):\$targetFolder"
Write-Host "`n>>> 最终目标存储路径已锁定为: " -NoNewline -ForegroundColor Gray
Write-Host "$destBase" -ForegroundColor Green
Write-Host "=======================================================================" -ForegroundColor Cyan

$chromeDest = Join-Path $destBase "ChromeUserData"

# 扫描待迁移文件
$scanPaths = @()
if ($mode -in @(1, 4)) {
    foreach ($f in $folderDefs) {
        if (Test-Path $f.CReal) { $scanPaths += $f.CReal }
    }
}
if ($mode -in @(2, 4)) {
    $scanPaths += $env:APPDATA
}
if ($mode -in @(3, 4)) {
    if (Test-Path $chromeSrc) {
        $item = Get-Item $chromeSrc -Force -ErrorAction SilentlyContinue
        if (!($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            $scanPaths += $chromeSrc
        }
    }
}

Write-Host "`n正在计算待迁移文件体积与目标盘 [$($targetDrive):\] 剩余空间，请稍候..." -ForegroundColor Gray
$totalBytes = 0
foreach ($p in $scanPaths) {
    if (Test-Path $p) {
        $measure = Get-ChildItem -Path $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
        if ($measure.Sum) { $totalBytes += $measure.Sum }
    }
}

$chosenDrive = Get-PSDrive -Name $targetDrive
$tFreeBytes = $chosenDrive.Free

$totalGB = [math]::Round($totalBytes / 1GB, 2)
$tFreeGB = [math]::Round($tFreeBytes / 1GB, 2)

Write-Host " - 待迁移数据总量: $totalGB GB" -ForegroundColor White
Write-Host " - [$($targetDrive):\] 盘剩余可用空间: $tFreeGB GB" -ForegroundColor White
Write-Host "-------------------------------------------------------"

if ($tFreeBytes -lt ($totalBytes + 1GB)) {
    Write-Host "[警报] 目标盘 [$($targetDrive):\] 剩余空间不足（需至少预留待迁移大小 + 1GB），操作终止！" -ForegroundColor Red
    Write-Host "按任意键退出..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    exit
}
Write-Host "[正常] 磁盘与空间检测通过！`n" -ForegroundColor Green

$confirm = Read-Host "确认开始迁移选定项目至 [$destBase]？[ Y 确认 / N 取消 ]"
if ($confirm -notmatch '^[Yy]$') {
    Write-Host "操作已取消。按任意键退出..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    exit
}

if (!(Test-Path $destBase)) { New-Item -Path $destBase -ItemType Directory -Force | Out-Null }

if ($mode -in @(1, 4)) {
    Write-Host "`n>>> 正在处理个人文件夹 (创建、汉化、改注、搬运)..." -ForegroundColor Cyan
    foreach ($f in $folderDefs) {
        $dir = Join-Path $destBase $f.Sub
        if (!(Test-Path $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
        
        $ini = Join-Path $dir "desktop.ini"
        if (Test-Path $ini) { Set-ItemProperty -Path $ini -Name Attributes -Value Normal -ErrorAction SilentlyContinue }
        $iniContent = "[.ShellClassInfo]`r`nLocalizedResourceName=$($f.Name)`r`nInfoTip=$($f.Name)`r`nIconResource=$($f.Dll)`r`n"
        [System.IO.File]::WriteAllText($ini, $iniContent, [System.Text.Encoding]::Default)
        (Get-Item $ini).Attributes = 'Hidden, System'
        (Get-Item $dir).Attributes = 'ReadOnly'

        Set-ItemProperty -Path $regPath -Name $f.Key -Value $dir -Force

        if (Test-Path $f.CReal) {
            robocopy "$($f.CReal)" "$dir" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null
        }
    }
}

if ($mode -in @(2, 4)) {
    Write-Host "`n>>> 正在处理 AppData(Roaming) 及任务栏保护..." -ForegroundColor Cyan
    $appDataDest = Join-Path $destBase "AppData\Roaming"
    if (!(Test-Path $appDataDest)) { New-Item -Path $appDataDest -ItemType Directory -Force | Out-Null }

    Set-ItemProperty -Path $regPath -Name "AppData" -Value $appDataDest -Force
    robocopy "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch" "$destBase\AppData\Roaming\Microsoft\Internet Explorer\Quick Launch" /E /COPY:DAT > $null
    robocopy "$env:APPDATA" "$appDataDest" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null
}

if ($mode -in @(3, 4)) {
    Write-Host "`n>>> 正在处理 Google Chrome 用户数据与软链接..." -ForegroundColor Cyan
    if (!(Test-Path $chromeSrc)) {
        Write-Host "未在默认路径检测到 Chrome 用户数据，跳过该项。" -ForegroundColor Yellow
    } else {
        $item = Get-Item $chromeSrc -Force
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            Write-Host "Chrome 用户数据已处于软链接状态，无需重复处理。" -ForegroundColor Yellow
        } else {
            $chromeProcs = Get-Process -Name chrome -ErrorAction SilentlyContinue
            if ($chromeProcs) {
                Write-Host "检测到 Chrome 正在运行，正在自动退出..." -ForegroundColor Yellow
                Stop-Process -Name chrome -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 2
            }

            if (!(Test-Path $chromeDest)) { New-Item -Path $chromeDest -ItemType Directory -Force | Out-Null }
            
            Write-Host "正在将 Chrome 数据搬运至 $chromeDest..." -ForegroundColor Gray
            robocopy "$chromeSrc" "$chromeDest" /E /MOVE /R:2 /W:1 > $null
            
            if (Test-Path $chromeSrc) {
                Remove-Item -Path $chromeSrc -Recurse -Force -ErrorAction SilentlyContinue
            }
            
            Write-Host "正在建立目录软链接 (Junction)..." -ForegroundColor Gray
            cmd /c mklink /J "`"$chromeSrc`"" "`"$chromeDest`"" | Out-Null
            
            if (Test-Path $chromeSrc) {
                Write-Host "[成功] Chrome 软链接创建完成！" -ForegroundColor Green
            } else {
                Write-Host "[警告] 软链接创建失败，请手动检查路径权限。" -ForegroundColor Red
            }
        }
    }
}

$code = '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int wEventId, int uFlags, IntPtr dwItem1, IntPtr dwItem2);'
Add-Type -MemberDefinition $code -Namespace Win32 -Name Shell32 -ErrorAction SilentlyContinue
[Win32.Shell32]::SHChangeNotify(0x08000000, 0x0000, [IntPtr]::Zero, [IntPtr]::Zero)

Write-Host "`n=======================================================================" -ForegroundColor Green
Write-Host "                      [成功] 所选操作已全部执行完毕！                   " -ForegroundColor Green
Write-Host "=======================================================================" -ForegroundColor Green
Write-Host ""

while ($true) {
    $rb = Read-Host "是否立即重启电脑以彻底刷新生效？[ Y 立即重启 / N 稍后手动重启 ]"
    if ($rb -match '^[Yy]$') {
        Write-Host "系统将在 10 秒内安全重启，请保存其他工作..." -ForegroundColor Yellow
        Start-Sleep -Seconds 2
        Restart-Computer -Force
        break
    }
    if ($rb -match '^[Nn]$') {
        Write-Host "您选择了稍后重启。请务必手动重启电脑以应用更改。" -ForegroundColor Yellow
        Write-Host "按任意键退出..."
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        break
    }
    Write-Host "输入无效，请输入 Y 或 N。" -ForegroundColor Yellow
}