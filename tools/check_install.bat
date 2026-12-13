@echo off
chcp 936 >nul
title PUKEY 67酒馆联机 Mod - 一键安装自检
echo ============================================================
echo   PUKEY 67酒馆联机 Mod - 一键安装自检工具 v1.1
echo ============================================================
echo.
echo [目录] %~dp0
set "BIN=%~dp0PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64"
set "OK=1"

if exist "%BIN%\PUKEY_GODDESS_SHOT_TRICK-Win64-Shipping.exe" goto :root_ok
if exist "%~dp0PUKEY_GODDESS_SHOT_TRICK-Win64-Shipping.exe" goto :wrong_win64
echo [错误] 找不到游戏主程序!
echo        请把压缩包直接解压到 Steam 游戏根目录 (包含 Engine 文件夹的那一层), 不要多套一层文件夹!
set "OK=0"
goto :check_files

:wrong_win64
echo [错误] 你把压缩包解压到了 Binaries\Win64 里面!
echo        请退回上两层, 直接解压到包含 Engine 文件夹的 PUKEY_GODDESS_SHOT_TRICK 根目录!
set "OK=0"
goto :check_files

:root_ok
echo [通过] 已解压到正确的游戏根目录!

:check_files
echo.
echo --- 1. 检查并解除 Windows 下载锁定 ---
if not exist "%BIN%" goto :skip_unblock
powershell -NoProfile -ExecutionPolicy Bypass -Command "$b=$env:BIN; $fs=Get-ChildItem -LiteralPath $b -Recurse -Filter '*.dll' -ErrorAction SilentlyContinue; $n=0; foreach($f in $fs){ if(Get-Item -LiteralPath $f.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue){ Unblock-File -LiteralPath $f.FullName -ErrorAction SilentlyContinue; $n++ } }; if($n -gt 0){ Write-Host ('[修复] 已自动解除 ' + $n + ' 个 DLL 的 Windows 下载锁定, 请重新启动游戏试试!') } else { Write-Host '[正常] 所有 DLL 均未被 Windows 下载锁定' }"
:skip_unblock

echo.
echo --- 2. 关键文件完整性检查 ---
call :chk "dwmapi.dll"
call :chk "msvcp140.dll"
call :chk "msvcp140_atomic_wait.dll"
call :chk "msvcp140_codecvt_ids.dll"
call :chk "vcruntime140.dll"
call :chk "vcruntime140_1.dll"
call :chk "ue4ss\UE4SS.dll"
call :chk "ue4ss\UE4SS-settings.ini"
call :chk "ue4ss\Mods\mods.txt"
call :chk "ue4ss\Mods\PukeyPvPMod\dlls\main.dll"
call :chk "ue4ss\Mods\PUKEYPvP\Scripts\main.lua"
call :chk "ue4ss\Mods\PUKEYPvP\Scripts\pvp_stage.lua"
call :chk "ue4ss\Mods\PUKEYPvP\Scripts\pvp_net.lua"
call :chk "ue4ss\Mods\PUKEYPvP\Scripts\pvp_rules.lua"

echo.
echo --- 3. 运行日志状态 ---
if exist "%BIN%\ue4ss\UE4SS.log" goto :has_ue4ss_log
echo [提示] 尚未生成 ue4ss\UE4SS.log
echo        如果已经启动过游戏仍没有此文件, 常见原因:
echo        1. 杀毒软件 (Defender / 360 / 火绒) 静默拦截了 dwmapi.dll 或 UE4SS.dll
echo        2. Steam Deck / Linux 需在启动项加: WINEDLLOVERRIDES="dwmapi=n,b" %%command%%
goto :check_cpp_log

:has_ue4ss_log
for %%I in ("%BIN%\ue4ss\UE4SS.log") do echo [状态] 已检测到 UE4SS.log (大小 %%~zI 字节, 修改时间 %%~tI)
echo        UE4SS.log 末尾摘要:
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=Join-Path $env:BIN 'ue4ss\UE4SS.log'; Get-Content -LiteralPath $p -Tail 5 -ErrorAction SilentlyContinue | ForEach-Object { '        ' + $_ }"

:check_cpp_log
if exist "%BIN%\ue4ss\Mods\PUKEYPvP\runtime\cppmod.log" goto :has_cpp_log
echo [提示] 尚未生成 cppmod.log (首次进入游戏标题界面后才会生成)
goto :summary

:has_cpp_log
for %%I in ("%BIN%\ue4ss\Mods\PUKEYPvP\runtime\cppmod.log") do echo [状态] 已检测到 cppmod.log (大小 %%~zI 字节, 修改时间 %%~tI)
echo        cppmod.log 末尾摘要:
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=Join-Path $env:BIN 'ue4ss\Mods\PUKEYPvP\runtime\cppmod.log'; Get-Content -LiteralPath $p -Tail 4 -ErrorAction SilentlyContinue | ForEach-Object { '        ' + $_ }"

:summary
echo.
echo ============================================================
if "%OK%"=="1" goto :all_ok
echo   结果: 检测到上述缺失或路径错误, 请按提示修复后重启游戏!
goto :done

:all_ok
echo   结果: 全部关键文件完整! 请把本窗口截图发给房主排查。

:done
echo ============================================================
echo.
pause
exit /b 0

:chk
set "REL=%~1"
if not exist "%BIN%\%REL%" goto :chk_miss
for %%I in ("%BIN%\%REL%") do echo [通过] %REL% (%%~zI B)
exit /b 0

:chk_miss
echo [缺失] %REL%  ^<-- 可能解压不全或被杀毒软件隔离!
set "OK=0"
exit /b 0