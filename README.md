# 67 Tavern — Steam Online Multiplayer PvP Mod for *PUKEY: GODDESS SHOT TRICK*

> **Download Pre-Built Release**: Grab `PUKEY_67Tavern_PvP_Public_v1.0.zip` from the [**Releases Page**](https://github.com/lilideshang/pukey-67tavern-pvp-mod/releases/latest) (or on [Nexus Mods](https://www.nexusmods.com/games/drunkengoddessreflux/mods/44)).

An open-source UE4SS C++ + Lua multiplayer mod for **PUKEY: GODDESS SHOT TRICK** (Unreal Engine 5.8.4 Shipping, Steam AppID `4150720`), enabling 2–3 player online Steam Lobby PvP drinking battles, built-in Push-to-Talk voice chat, living framed portraits, and 8 custom trick cards — with strict singleplayer & save-file isolation.

## Repository Structure

```text
├── src/
│   ├── cpp/
│   │   ├── main.cpp           # UE4SS C++ native mod: WB_Title_C button injection & sandbox transition
│   │   ├── steam_net.hpp      # Header-only Steamworks v164 Lobby, P2P messaging & Win32 waveIn/waveOut PTT voice bridge
│   │   ├── ue4ss.def          # Export definitions used to generate UE4SS.lib
│   │   └── build.cmd          # MSVC x64 build script producing PukeyPvPMod.dll (installed as main.dll)
│   └── lua/
│       ├── main.lua           # UE4SS Lua bootstrap, sandbox loading curtain & singleplayer state restoration
│       ├── pvp_stage.lua      # 3D tavern stage controller, living portraits, UI, flicker-free ESC menu & network sync
│       ├── pvp_rules.lua      # Pure deterministic 2P/3P game rule engine & 8-card pool
│       └── pvp_net.lua        # Portable asset resolver & Lua <-> C++ file-IPC bridge
├── config/
│   ├── UE4SS-settings.ini     # Minimal UE4SS runtime settings (console disabled for Shipping builds)
│   └── mods.txt               # Mod load order (enables PukeyPvPMod & PUKEYPvP)
└── tools/
    └── check_install.bat      # Windows installation self-check & Mark-of-the-Web unblocker script
```

## Security & Architecture Overview (For Reviewers)

The distributed release archive (`PUKEY_67Tavern_PvP_Public_v1.0.zip`) contains **only one custom compiled binary**, built directly from this repository:

- **`ue4ss/Mods/PukeyPvPMod/dlls/main.dll`** — Compiled from [`src/cpp/main.cpp`](src/cpp/main.cpp) + [`src/cpp/steam_net.hpp`](src/cpp/steam_net.hpp).
  - Hooks `WB_Title_C::Construct` (with a fallback viewport scan) via RE-UE4SS to mount a native `WB_UINavButton_UseImage_C` button on the title screen.
  - Dynamically resolves Steamworks flat C API exports from the game's own already-loaded `steam_api64.dll` (`ISteamMatchmaking`, `ISteamFriends`, `ISteamNetworkingMessages`) — makes **zero** direct sockets, HTTP requests, or external network connections outside Steamworks.
  - Uses standard Win32 `winmm.dll` (`waveIn*` / `waveOut*`) for Push-to-Talk (`T` key) voice chat encoded with IMA-ADPCM and sent over Steam Lobby/P2P channels only while inside the multiplayer sandbox.
  - Never modifies singleplayer DataAssets, save files, registry keys, or system files.

All other binaries in the release archive are unmodified upstream third-party dependencies:
- **`dwmapi.dll` & `ue4ss/UE4SS.dll`**: Official [RE-UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) proxy loader and runtime for UE 5.8.
- **`msvcp140.dll`, `msvcp140_atomic_wait.dll`, `msvcp140_codecvt_ids.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`**: Official digitally signed Microsoft Visual C++ 2022 Redistributable (`14.44.35112`) runtime DLLs bundled so users without an updated VC++ runtime can load UE4SS cleanly.

## How to Build `PukeyPvPMod.dll` From Source

### Prerequisites
- Windows 10/11 (x64)
- **Visual Studio 2022** (or Visual Studio 2022 Build Tools) with the **Desktop development with C++** workload (MSVC v143)
- A local checkout of [RE-UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) (with its `deps/first/Unreal` headers and third-party headers `fmt`, `imgui`, `zydis`, `zycore`)

### Build Steps
1. Open **x64 Native Tools Command Prompt for VS 2022**.
2. Point `UE4SS_DIR` to your RE-UE4SS checkout (and optionally `THIRD_PARTY_DIR` if third-party headers live outside `RE-UE4SS\build\_deps`):
   ```bat
   set UE4SS_DIR=C:\path\to\RE-UE4SS
   ```
3. Run the build script:
   ```bat
   cd src\cpp
   build.cmd
   ```
4. The script generates `UE4SS.lib` from `src\cpp\ue4ss.def` via `lib.exe` and compiles `src\cpp\PukeyPvPMod.dll` using:
   ```bat
   cl /nologo /std:c++latest /EHsc /MD /O2 /DNDEBUG /utf-8 ^
      /DUE_BUILD_SHIPPING=1 /DPLATFORM_WINDOWS /DPLATFORM_MICROSOFT ^
      /DOVERRIDE_PLATFORM_HEADER_NAME=Windows /DUBT_COMPILED_PLATFORM=Win64 ^
      /D_WIN32_WINNT=0x0A00 /DWINVER=0x0A00 /D_UNICODE /DUNICODE ^
      /DFMT_HEADER_ONLY /DZYCORE_STATIC_BUILD /DZYDIS_STATIC_BUILD ^
      <include paths> /LD main.cpp /Fe:PukeyPvPMod.dll /link UE4SS.lib
   ```
5. Copy `src\cpp\PukeyPvPMod.dll` to:
   ```text
   <GameRoot>\PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\ue4ss\Mods\PukeyPvPMod\dlls\main.dll
   ```
6. Copy `src\lua\*.lua` to:
   ```text
   <GameRoot>\PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\ue4ss\Mods\PUKEYPvP\Scripts\
   ```

## Installation (Pre-Built Release)

1. In Steam, right-click **PUKEY: GODDESS SHOT TRICK** → **Manage** → **Browse local files**.
2. Extract the release ZIP directly into the game root folder (the directory containing `Engine/` and `PUKEY_GODDESS_SHOT_TRICK/`).
3. Launch via Steam and click **联机模式 (Multiplayer)** below *Exit* on the title screen.
4. *(Steam Deck / Linux)* Add `WINEDLLOVERRIDES="dwmapi=n,b" %command%` to Steam Launch Options.

## License

This mod's original source code (`src/`, `config/`, `tools/`) is released under the [MIT License](LICENSE).
RE-UE4SS is copyright its respective authors; *PUKEY: GODDESS SHOT TRICK* and its game assets belong to their respective creators.
