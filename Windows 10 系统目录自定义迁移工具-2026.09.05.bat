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
Write-Host " [2] 仅迁移 AppData 漫游配置 (AppData\Roaming，包含完整中文发送到菜单)" -ForegroundColor Green
Write-Host " [3] 仅迁移 Chrome 用户数据 (书签/扩展/缓存 -> 软链接)" -ForegroundColor Green
Write-Host " [4] 全量迁移 (包含 1、2、3 全部迁移)" -ForegroundColor Green
Write-Host "-----------------------------------------------------------------------"
Write-Host "【还原到 C 盘 (自动读取当前迁移路径，无需选盘)】" -ForegroundColor Yellow
Write-Host " [5] 仅还原个人文件夹 (回迁并复原官方注册表与汉化)" -ForegroundColor Yellow
Write-Host " [6] 仅还原 AppData 漫游配置 (回迁并复原中文发送到菜单及注册表)" -ForegroundColor Yellow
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

$uRegPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
$sRegPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders"
$chromeSrc = Join-Path $env:LOCALAPPDATA "Google\Chrome\User Data"

# 文件夹定义表（含 Windows 10/11 核心 KnownFolder GUID）
$folderDefs = @(
    @{ Key = "Desktop";                                 Guid = "{754AC886-DF64-4CBA-86B5-F7FBF4FBCEF5}"; Sub = "Desktop";   Name = "桌面";   Dll = "@%SystemRoot%\system32\shell32.dll,-21769"; Icon = "%SystemRoot%\system32\imageres.dll,-183"; CTarget = "%USERPROFILE%\Desktop";   CReal = (Join-Path $env:USERPROFILE "Desktop") },
    @{ Key = "Personal";                                Guid = "{F42EE2D3-909F-4907-8871-4C22FC0BF756}"; Sub = "Documents"; Name = "文档";   Dll = "@%SystemRoot%\system32\shell32.dll,-21770"; Icon = "%SystemRoot%\system32\imageres.dll,-112"; CTarget = "%USERPROFILE%\Documents"; CReal = (Join-Path $env:USERPROFILE "Documents") },
    @{ Key = "My Pictures";                             Guid = "{0DDD015D-B06C-45D5-8C4C-F59713854639}"; Sub = "Pictures";  Name = "图片";   Dll = "@%SystemRoot%\system32\shell32.dll,-21779"; Icon = "%SystemRoot%\system32\imageres.dll,-113"; CTarget = "%USERPROFILE%\Pictures";  CReal = (Join-Path $env:USERPROFILE "Pictures") },
    @{ Key = "My Music";                                Guid = "{A0C69A78-0424-4277-B9C0-52FF80860A79}"; Sub = "Music";     Name = "音乐";   Dll = "@%SystemRoot%\system32\shell32.dll,-21790"; Icon = "%SystemRoot%\system32\imageres.dll,-108"; CTarget = "%USERPROFILE%\Music";     CReal = (Join-Path $env:USERPROFILE "Music") },
    @{ Key = "Favorites";                              Guid = "";                                        Sub = "Favorites"; Name = "收藏夹"; Dll = "@%SystemRoot%\system32\shell32.dll,-21796"; Icon = "%SystemRoot%\system32\shell32.dll,-21796"; CTarget = "%USERPROFILE%\Favorites"; CReal = (Join-Path $env:USERPROFILE "Favorites") },
    @{ Key = "{374DE290-123F-4565-9164-39C4925E467B}"; Guid = "{7D83EE9B-2244-4E70-B1F5-5393042AF1E4}"; Sub = "Downloads"; Name = "下载";   Dll = "@%SystemRoot%\system32\shell32.dll,-21832"; Icon = "%SystemRoot%\system32\imageres.dll,-184"; CTarget = "%USERPROFILE%\Downloads"; CReal = (Join-Path $env:USERPROFILE "Downloads") }
)

# 写入绝对标准 desktop.ini 并设置只读+系统属性（双保险汉化）
function Set-FolderChineseLocalization($folderPath, $folderName, $dllResource, $iconResource) {
    if (!(Test-Path $folderPath)) { New-Item -Path $folderPath -ItemType Directory -Force | Out-Null }
    
    $ini = Join-Path $folderPath "desktop.ini"
    if (Test-Path $ini) {
        cmd /c attrib -h -s -r "`"$ini`"" 2>$null
        Remove-Item -Path $ini -Force -ErrorAction SilentlyContinue
    }
    
    $lines = @(
        "[.ShellClassInfo]",
        "LocalizedResourceName=$folderName",
        "InfoTip=$folderName",
        "IconResource=$iconResource",
        "[ViewState]",
        "Mode=",
        "Vid=",
        "FolderType=Generic"
    )
    [System.IO.File]::WriteAllLines($ini, $lines, [System.Text.Encoding]::Unicode)
    
    cmd /c attrib +h +s "`"$ini`"" 2>$null
    cmd /c attrib +r +s "`"$folderPath`"" 2>$null
}

# 彻底修复“发送到”菜单生态并注入官方中文翻译字典
function Repair-SendToMenuAndLocalization($roamingPath) {
    $sendToDir = Join-Path $roamingPath "Microsoft\Windows\SendTo"
    if (!(Test-Path $sendToDir)) { New-Item -Path $sendToDir -ItemType Directory -Force | Out-Null }
    
    # 补齐关键系统文件
    $desklink = Join-Path $sendToDir "Desktop (create shortcut).DeskLink"
    if (!(Test-Path $desklink)) { [System.IO.File]::WriteAllBytes($desklink, @()) }
    
    $mail = Join-Path $sendToDir "Mail Recipient.MAPIMail"
    if (!(Test-Path $mail)) { [System.IO.File]::WriteAllBytes($mail, @()) }
    
    $zip = Join-Path $sendToDir "Compressed (zipped) Folder.ZFSendToTarget"
    if (!(Test-Path $zip)) { [System.IO.File]::WriteAllBytes($zip, @()) }

    $docs = Join-Path $sendToDir "Documents.mydocs"
    if (!(Test-Path $docs)) { [System.IO.File]::WriteAllBytes($docs, @()) }

    # 关键：为 SendTo 目录注入官方中文本地化字典 desktop.ini
    $sendToIni = Join-Path $sendToDir "desktop.ini"
    if (Test-Path $sendToIni) {
        cmd /c attrib -h -s -r "`"$sendToIni`"" 2>$null
        Remove-Item -Path $sendToIni -Force -ErrorAction SilentlyContinue
    }

    $iniLines = @(
        "[.ShellClassInfo]",
        "LocalizedResourceName=@%SystemRoot%\system32\shell32.dll,-21787",
        "IconResource=%SystemRoot%\system32\shell32.dll,-21787",
        "[LocalizedFileNames]",
        "Desktop (create shortcut).DeskLink=@sendmail.dll,-21",
        "Mail Recipient.MAPIMail=@sendmail.dll,-4",
        "Compressed (zipped) Folder.ZFSendToTarget=@zipfldr.dll,-10148",
        "Documents.mydocs=@shell32.dll,-34575",
        "Fax Recipient.lnk=@%SystemRoot%\system32\FXSRESM.dll,-120"
    )
    [System.IO.File]::WriteAllLines($sendToIni, $iniLines, [System.Text.Encoding]::Unicode)

    cmd /c attrib +h +s "`"$sendToIni`"" 2>$null
    cmd /c attrib +r +s "`"$sendToDir`"" 2>$null
}

# ==============================================================================
# 2. 还原模式分支 (模式 5, 6, 7, 8) —— 自动探测路径，无需选盘
# ==============================================================================
if ($mode -in @(5, 6, 7, 8)) {
    Write-Host "`n>>> 正在智能探测系统当前的迁移路径与数据..." -ForegroundColor Yellow

    $currentPathsToRestore = @()
    
    if ($mode -in @(5, 8)) {
        foreach ($f in $folderDefs) {
            $curVal = (Get-ItemProperty -Path $uRegPath -Name $f.Key -ErrorAction SilentlyContinue).($f.Key)
            if ($curVal -and !( $curVal -like "%USERPROFILE%*" ) -and !( $curVal -like "C:\*" ) -and (Test-Path $curVal)) {
                $currentPathsToRestore += @{ Type = 'Folder'; Def = $f; Source = $curVal }
            }
        }
    }

    if ($mode -in @(6, 8)) {
        $curAppData = (Get-ItemProperty -Path $uRegPath -Name "AppData" -ErrorAction SilentlyContinue).AppData
        if ($curAppData -and !( $curAppData -like "%USERPROFILE%*" ) -and !( $curAppData -like "C:\*" ) -and (Test-Path $curAppData)) {
            $currentPathsToRestore += @{ Type = 'AppData'; Source = $curAppData }
        }
    }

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
        Write-Host "`n[提示] 系统当前未检测到处于已迁移状态的相关数据，无需还原！" -ForegroundColor Yellow
        Write-Host "按任意键退出..."
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        exit
    }

    Write-Host "检测到以下已迁移项目：" -ForegroundColor Gray
    foreach ($item in $currentPathsToRestore) {
        Write-Host "  - 来源路径: $($item.Source)" -ForegroundColor White
    }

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

    $folderItems = $currentPathsToRestore | Where-Object { $_.Type -eq 'Folder' }
    if ($folderItems) {
        Write-Host "`n>>> 正在还原个人文件夹并复原注册表与汉化..." -ForegroundColor Cyan
        foreach ($it in $folderItems) {
            $f = $it.Def
            Set-ItemProperty -Path $uRegPath -Name $f.Key -Value $f.CTarget -Force
            Set-ItemProperty -Path $sRegPath -Name $f.Key -Value $f.CReal -Force -ErrorAction SilentlyContinue
            if (![string]::IsNullOrWhiteSpace($f.Guid)) {
                Set-ItemProperty -Path $uRegPath -Name $f.Guid -Value $f.CTarget -Force -ErrorAction SilentlyContinue
            }

            if (!(Test-Path $f.CReal)) { New-Item -Path $f.CReal -ItemType Directory -Force | Out-Null }
            robocopy "$($it.Source)" "$($f.CReal)" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null
            Set-FolderChineseLocalization $f.CReal $f.Name $f.Dll $f.Icon
            Remove-Item -Path "$($it.Source)" -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $appDataItems = $currentPathsToRestore | Where-Object { $_.Type -eq 'AppData' }
    if ($appDataItems) {
        Write-Host "`n>>> 正在还原 AppData 漫游配置与发送到菜单..." -ForegroundColor Cyan
        Set-ItemProperty -Path $uRegPath -Name "AppData" -Value "%USERPROFILE%\AppData\Roaming" -Force
        Set-ItemProperty -Path $sRegPath -Name "AppData" -Value "$env:APPDATA" -Force -ErrorAction SilentlyContinue
        
        Set-ItemProperty -Path $uRegPath -Name "SendTo" -Value "%USERPROFILE%\AppData\Roaming\Microsoft\Windows\SendTo" -Force
        Set-ItemProperty -Path $sRegPath -Name "SendTo" -Value "$env:APPDATA\Microsoft\Windows\SendTo" -Force -ErrorAction SilentlyContinue

        foreach ($it in $appDataItems) {
            robocopy "$($it.Source)" "$env:APPDATA" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null
            Remove-Item -Path "$($it.Source)" -Recurse -Force -ErrorAction SilentlyContinue
        }
        Repair-SendToMenuAndLocalization "$env:APPDATA"
    }

    $chromeItems = $currentPathsToRestore | Where-Object { $_.Type -eq 'Chrome' }
    if ($chromeItems) {
        Write-Host "`n>>> 正在解除 Chrome 软链接并回迁用户数据..." -ForegroundColor Cyan
        $chromeProcs = Get-Process -Name chrome -ErrorAction SilentlyContinue
        if ($chromeProcs) {
            Write-Host "检测到 Chrome 正在运行，正在自动安全关闭..." -ForegroundColor Yellow
            Stop-Process -Name chrome -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 2
        }

        if (Test-Path $chromeSrc) {
            cmd /c rmdir /q "`"$chromeSrc`"" | Out-Null
        }

        if (!(Test-Path $chromeSrc)) { New-Item -Path $chromeSrc -ItemType Directory -Force | Out-Null }
        foreach ($it in $chromeItems) {
            robocopy "$($it.Source)" "$chromeSrc" /E /MOVE /R:2 /W:1 > $null
            Remove-Item -Path "$($it.Source)" -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host "`n>>> 正在重启 Windows 资源管理器以实时刷新生效..." -ForegroundColor Yellow
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1

    Write-Host "`n=======================================================================" -ForegroundColor Green
    Write-Host "                    [成功] 所选还原操作已全部完成！                      " -ForegroundColor Green
    Write-Host "=======================================================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "已自动重载资源管理器，桌面中文与发送到菜单已即刻恢复正常。" -ForegroundColor Green
    Write-Host "按任意键退出..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    exit
}

# ==============================================================================
# 3. 迁移模式分支 (模式 1, 2, 3, 4)
# ==============================================================================
$rawDrives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -ne 'C' -and $_.Free -gt 0 }

if (!$rawDrives) {
    Write-Host "`n[错误] 系统中未检测到除 C 盘以外的其他可用磁盘分区！" -ForegroundColor Red
    Write-Host "按任意键退出..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
    exit
}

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

# 1. 迁移个人文件夹
if ($mode -in @(1, 4)) {
    Write-Host "`n>>> 正在处理个人文件夹 (创建、双保险汉化、注册表重定向、搬运)..." -ForegroundColor Cyan
    foreach ($f in $folderDefs) {
        $dir = Join-Path $destBase $f.Sub
        if (!(Test-Path $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
        
        Set-ItemProperty -Path $uRegPath -Name $f.Key -Value $dir -Force
        Set-ItemProperty -Path $sRegPath -Name $f.Key -Value $dir -Force -ErrorAction SilentlyContinue
        if (![string]::IsNullOrWhiteSpace($f.Guid)) {
            Set-ItemProperty -Path $uRegPath -Name $f.Guid -Value $dir -Force -ErrorAction SilentlyContinue
        }

        if (Test-Path $f.CReal) {
            robocopy "$($f.CReal)" "$dir" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null
        }

        Set-FolderChineseLocalization $dir $f.Name $f.Dll $f.Icon
    }
}

# 2. 迁移 AppData 并全面贯通“发送到”中文生态
if ($mode -in @(2, 4)) {
    Write-Host "`n>>> 正在处理 AppData 漫游配置并激活发送到中文本地化..." -ForegroundColor Cyan
    $appDataDest = Join-Path $destBase "AppData\Roaming"
    $sendToDest = Join-Path $appDataDest "Microsoft\Windows\SendTo"
    if (!(Test-Path $appDataDest)) { New-Item -Path $appDataDest -ItemType Directory -Force | Out-Null }

    Set-ItemProperty -Path $uRegPath -Name "AppData" -Value $appDataDest -Force
    Set-ItemProperty -Path $sRegPath -Name "AppData" -Value $appDataDest -Force -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $uRegPath -Name "SendTo" -Value $sendToDest -Force
    Set-ItemProperty -Path $sRegPath -Name "SendTo" -Value $sendToDest -Force -ErrorAction SilentlyContinue

    robocopy "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch" "$destBase\AppData\Roaming\Microsoft\Internet Explorer\Quick Launch" /E /COPY:DAT > $null
    robocopy "$env:APPDATA" "$appDataDest" /E /MOVE /XF desktop.ini /R:1 /W:1 > $null

    # 注入官方字典并修复中文展示
    Repair-SendToMenuAndLocalization $appDataDest
}

# 3. 迁移 Chrome 用户数据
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

Write-Host "`n>>> 正在重启 Windows 资源管理器以实时刷新生效..." -ForegroundColor Yellow
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

Write-Host "`n=======================================================================" -ForegroundColor Green
Write-Host "                      [成功] 所选操作已全部执行完毕！                   " -ForegroundColor Green
Write-Host "=======================================================================" -ForegroundColor Green
Write-Host ""
Write-Host "已自动重载资源管理器，中文目录外观与发送到(桌面快捷方式)已即刻生效！" -ForegroundColor Green
Write-Host "按任意键退出..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
exit