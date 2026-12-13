@echo off
setlocal EnableDelayedExpansion
REM Build script for PukeyPvPMod.dll (UE4SS C++ Native Mod for PUKEY: GODDESS SHOT TRICK)
REM Usage:
REM   1. Clone RE-UE4SS (https://github.com/UE4SS-RE/RE-UE4SS) and set UE4SS_DIR to its root.
REM   2. Optionally set THIRD_PARTY_DIR if fmt/imgui/zydis headers are outside RE-UE4SS.
REM   3. Run this script from Visual Studio 2022 x64 Native Tools Command Prompt (or let it auto-detect vcvars64.bat).

if "%UE4SS_DIR%"=="" (
    echo [ERROR] Please set UE4SS_DIR to your local RE-UE4SS repository path.
    echo         Example: set UE4SS_DIR=C:\dev\RE-UE4SS
    exit /b 1
)

if "%VSCMD_VER%"=="" (
    if exist "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" (
        call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
    ) else if exist "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" (
        call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
    )
)

set "SCRIPT_DIR=%~dp0"
set "R=%UE4SS_DIR%"
set "U=%R%\deps\first\Unreal"

REM Generate UE4SS.lib import library from ue4ss.def if not already present
if not exist "%SCRIPT_DIR%UE4SS.lib" (
    lib /nologo /def:"%SCRIPT_DIR%ue4ss.def" /out:"%SCRIPT_DIR%UE4SS.lib" /machine:x64
    if errorlevel 1 exit /b 1
)

set "INC=/I"%R%\UE4SS\include" /I"%U%\include" /I"%U%\generated_include""
if not "%THIRD_PARTY_DIR%"=="" (
    set "INC=!INC! /I"%THIRD_PARTY_DIR%\imgui" /I"%THIRD_PARTY_DIR%\imgui\misc\cpp" /I"%THIRD_PARTY_DIR%\ImGuiColorTextEdit" /I"%THIRD_PARTY_DIR%\IconFontCppHeaders" /I"%THIRD_PARTY_DIR%\fmt\include" /I"%THIRD_PARTY_DIR%\zydis\include" /I"%THIRD_PARTY_DIR%\zycore\include""
) else (
    for /d %%d in ("%R%\build\_deps\*") do (
        if exist "%%d\include" set "INC=!INC! /I"%%d\include""
    )
)
for /d %%d in ("%R%\deps\first\*") do (
    if not "%%~nxd"=="Unreal" if exist "%%d\include" set "INC=!INC! /I"%%d\include""
)
for /d /r "%U%\include" %%d in (*) do set "INC=!INC! /I"%%d""

set "DEFS=/DUE_BUILD_SHIPPING=1 /DPLATFORM_WINDOWS /DPLATFORM_MICROSOFT /DOVERRIDE_PLATFORM_HEADER_NAME=Windows /DUBT_COMPILED_PLATFORM=Win64 /D_WIN32_WINNT=0x0A00 /DWINVER=0x0A00 /D_UNICODE /DUNICODE /DFMT_HEADER_ONLY /DZYCORE_STATIC_BUILD /DZYDIS_STATIC_BUILD"

cl /nologo /std:c++latest /EHsc /MD /O2 /DNDEBUG /utf-8 %DEFS% !INC! /LD "%SCRIPT_DIR%main.cpp" /Fo:"%SCRIPT_DIR%main.obj" /Fe:"%SCRIPT_DIR%PukeyPvPMod.dll" /link /LIBPATH:"%SCRIPT_DIR%" UE4SS.lib
exit /b %ERRORLEVEL%
