--[[
    PUKEY PvP Mod  v0.6 (100% 便携路径 · GameThread 单线程安全 · Steam 远程联机无缝交接)
    ---------------------------------------------------------------
    流程：
      1. 标题页点击「联机模式」（或接受 Steam 好友邀请）→ C++ PukeyPvPMod.dll 立刻铺全屏纯黑 + 居中「欢迎来到67酒馆」→ OpenLevel。
      2. 本脚本检测到进入 LV_Sandbox_MainGame 后，第一时间在沙盒里续上同一张「欢迎来到67酒馆」纯黑幕布，
         并静音女神语音，直到 pvp_stage.lua 把油画墙大厅 100% 构建完毕后再平滑淡出揭幕！
--]]

local function detectModRoot()
    local function okRoot(r)
        local f = io.open(r .. "Scripts\\main.lua", "rb")
        if f then f:close(); return true end
        return false
    end
    local src = ""
    pcall(function() src = debug.getinfo(1, "S").source or "" end)
    if src:sub(1, 1) == "@" then src = src:sub(2) end
    src = src:gsub("/", "\\")
    local dir = src:match("^(.*\\)[^\\]+$") or ""
    local parent = dir:match("^(.*\\)Scripts\\$") or dir
    if parent ~= "" and okRoot(parent) then return parent end
    -- 兼容中文/日文等非 ASCII 游戏安装路径（Lua io.open 使用相对路径绕过 ANSI 编码限制！）
    for _, rel in ipairs({ "Mods\\PUKEYPvP\\", "ue4ss\\Mods\\PUKEYPvP\\" }) do
        if okRoot(rel) then return rel end
    end
    return parent
end

local MOD_ROOT       = detectModRoot()
local RUNTIME_DIR    = MOD_ROOT .. "runtime\\"
local LOGPATH        = RUNTIME_DIR .. "pvp.log"
local STAGE_FILE_MOD = MOD_ROOT .. "Scripts\\pvp_stage.lua"
local STAGE_FILE_DEV = ""
local RELOAD_FLAG    = ""
local ENTERED_MOD    = RUNTIME_DIR .. "pvp_entered.txt"
local ENTERED_DEV    = ""

local function fileExists(p)
    local f = io.open(p, "rb")
    if f then f:close(); return true end
    return false
end

local function L(s)
    local line = os.date("%H:%M:%S") .. " " .. tostring(s):gsub("\n", " | ") .. "\n"
    local f = io.open(LOGPATH, "a")
    if f then f:write(line); f:close() end
end

local function isValid(o)
    if not o then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function nm(o)
    local ok, n = pcall(function() return o:GetFName():ToString() end)
    return ok and tostring(n) or "?"
end

local function loadObj(path)
    if type(path) ~= "string" or path == "" then return nil end
    local o = StaticFindObject(path)
    if isValid(o) then return o end
    local ok, r = pcall(function() return LoadAsset(path) end)
    return (ok and isValid(r)) and r or nil
end

local function findNamed(node, want, depth)
    if not node or depth > 8 then return nil end
    if nm(node) == want then return node end
    local n = nil pcall(function() n = node:GetChildrenCount() end)
    if n then
        for i = 0, n - 1 do
            local ch = nil pcall(function() ch = node:GetChildAt(i) end)
            local r = findNamed(ch, want, depth + 1)
            if r then return r end
        end
    end
    return nil
end

local function instOf(cn)
    for _, v in ipairs(FindAllOf(cn) or {}) do
        if nm(v) ~= cn and isValid(v) then return v end
    end
    return nil
end

local function activeTitle()
    for _, v in ipairs(FindAllOf("WB_Title_C") or {}) do
        if nm(v) ~= "WB_Title_C" and isValid(v) then
            local oki, inv = pcall(function() return v:IsInViewport() end)
            if oki and inv then return v end
        end
    end
    return nil
end

local function consumeFlag(path)
    local h = io.open(path, "r")
    if not h then return false end
    local body = h:read("*a") or ""
    h:close()
    os.remove(path)
    return true, body
end

local function isInSandboxWorld()
    local pc = FindFirstOf("PlayerController")
    if not isValid(pc) then return false end
    local wn = ""
    pcall(function() wn = pc:GetWorld():GetFullName() end)
    return wn:find("LV_Sandbox_MainGame", 1, true) ~= nil
end

local function restoreGlobalAudioAndDialogue()
    local saved = _G.PvpSavedAudioVols
    local pc = FindFirstOf("PlayerController")
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local smix = loadObj("/Game/Bacchus/Audio/SMix_UserSettings.SMix_UserSettings")
    local scv  = loadObj("/Game/Bacchus/Audio/SC_Voice.SC_Voice")
    local scb  = loadObj("/Game/Bacchus/Audio/SC_BGM.SC_BGM")
    if isValid(scv) and saved and saved.voice ~= nil then
        pcall(function() scv.Properties.Volume = saved.voice end)
    end
    if isValid(scb) and saved and saved.bgm ~= nil then
        pcall(function() scb.Properties.Volume = saved.bgm end)
    end
    if isValid(pc) and isValid(gs) and isValid(smix) then
        if isValid(scv) then pcall(function() gs:ClearSoundMixClassOverride(pc, smix, scv, 0.0) end) end
        if isValid(scb) then pcall(function() gs:ClearSoundMixClassOverride(pc, smix, scb, 0.0) end) end
    end
    local sub = instOf("BCS_MainGameSubsystem")
    if sub then pcall(function() sub:SetDialogueVisible(true) end) end
    local uss = instOf("BCS_UserSettingsSubsystem")
    if uss then pcall(function() uss:RemoveGameMenuBlock(FName("PUKEYPvP")) end) end
    local uinav = instOf("UINavPCComponent")
    if uinav then
        if _G.PvpSavedUINavAutoHide ~= nil then
            pcall(function() uinav.AutoHideMouse = _G.PvpSavedUINavAutoHide end)
        end
        pcall(function() uinav:SetAllowAllMenuInput(true) end)
    end
    local lls = instOf("BCS_LevelLookSubsystem")
    if lls then
        pcall(function() lls:SetPresentationLevelOverride(0) end)
        local ppc = nil pcall(function() ppc = lls.PostProcessComponent end)
        if isValid(ppc) then
            pcall(function() ppc.bEnabled = true end)
            pcall(function() ppc.BlendWeight = 1.0 end)
        end
        pcall(function() lls:Refresh() end)
    end
end

-- 在沙盒加载瞬间立即启用 UE5 全屏纯黑 CameraFade + 居中「欢迎来到67酒馆」，100% 遮住单机酒馆与女神，零穿帮！
local function ensureSandboxLoadingCurtain()
    if not isInSandboxWorld() then return end
    if _G.PvpLoadingCurtain and isValid(_G.PvpLoadingCurtain.lbl) then return end
    local pc = FindFirstOf("PlayerController")
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local ktl = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
    if not (isValid(pc) and isValid(lib) and isValid(ktl)) then return end

    -- 静音单机女神语音（先完整备份用户原始音量，返标题/进单机时 100% 原样复原！）
    _G.PvpSavedAudioVols = _G.PvpSavedAudioVols or {}
    local scv = loadObj("/Game/Bacchus/Audio/SC_Voice.SC_Voice")
    if isValid(scv) then
        if _G.PvpSavedAudioVols.voice == nil then
            local origV = 1.0
            pcall(function() origV = scv.Properties.Volume end)
            _G.PvpSavedAudioVols.voice = origV
        end
        pcall(function() scv.Properties.Volume = 0.0 end)
    end
    for _, v in ipairs(FindAllOf("BP_BT0000_C") or {}) do
        if nm(v) ~= "BP_BT0000_C" and isValid(v) then pcall(function() v:SetActorHiddenInGame(true); v:SetActorTickEnabled(false) end) end
    end
    for _, cn in ipairs({
        "WB_MainGame_C", "WB_SharedDialogue_C", "WB_MainGame_DialogueText_C",
        "WB_Choise_C", "WB_MainGame_DrinkDeckBonus_C",
        "WB_TutorialDialog_C", "WB_TutorialDialogButton_C", "WB_TipsList_C",
        "WB_MainGame_FamTrickHelpDialog_C", "WB_SoulTrickHelpDialog_C",
        "WB_MainGame_BeforeStart_C", "WB_MainGame_BeforeStart_V2_C",
    }) do
        for _, v in ipairs(FindAllOf(cn) or {}) do
            if nm(v) ~= cn and isValid(v) then
                pcall(function() v:SetVisibility(1) end)
                if cn == "WB_TutorialDialog_C" or cn == "WB_TutorialDialogButton_C" then
                    pcall(function() v:RemoveFromParent() end)
                end
            end
        end
    end

    -- 1. 100% 全屏纯黑 UMG 幕布（SetRenderScale 10×20 把 Image_23 拉满全屏，无视单机相机渐变，绝不漏一点画面！）
    local bg = nil
    local beltCls = loadObj("/Game/Bacchus/Art/UI/Common/WB_MessageBlackBelt.WB_MessageBlackBelt_C")
    if isValid(beltCls) then
        local ok, w = pcall(function() return lib:Create(pc, beltCls, pc) end)
        if ok and isValid(w) then
            bg = w
            pcall(function() bg:AddToViewport(9990) end)
            pcall(function() bg:SetVisibility(0) end)
            pcall(function() bg:SetRenderOpacity(1.0) end)
            pcall(function() bg:SetPositionInViewport({ X = 0, Y = 0 }, false) end)
            pcall(function() bg:SetDesiredSizeInViewport({ X = 1920, Y = 1200 }) end)
            local root = nil pcall(function() root = bg.WidgetTree and bg.WidgetTree.RootWidget end)
            if isValid(root) then
                local img = findNamed(root, "Image_23", 0)
                if isValid(img) then
                    pcall(function() img:SetColorAndOpacity({ R = 0, G = 0, B = 0, A = 1 }) end)
                    pcall(function() img:SetRenderScale({ X = 10.0, Y = 25.0 }) end)
                end
                local tb = findNamed(root, "TextBlock_38", 0)
                if isValid(tb) then pcall(function() tb:SetVisibility(1) end) end
            end
        end
    end

    -- 2. 屏幕正中居中显示一行暖白字：「欢迎来到67酒馆」
    local lbl = nil
    local btnCls = loadObj("/Game/Bacchus/Art/UI/UINav/WB_UINavButton_Text.WB_UINavButton_Text_C")
    if isValid(btnCls) then
        local ok, w = pcall(function() return lib:Create(pc, btnCls, pc) end)
        if ok and isValid(w) then
            lbl = w
            pcall(function() lbl:AddToViewport(9999) end)
            pcall(function() lbl:SetVisibility(0) end)
            pcall(function() lbl:SetRenderOpacity(1.0) end)
            pcall(function() lbl:SetPositionInViewport({ X = 560, Y = 560 }, false) end)
            pcall(function() lbl:SetDesiredSizeInViewport({ X = 800, Y = 80 }) end)
            local ft = nil pcall(function() ft = ktl:Conv_StringToText("欢迎来到67酒馆") end)
            if ft then pcall(function() lbl:SetText(ft) end) end
            local root = nil pcall(function() root = lbl.WidgetTree and lbl.WidgetTree.RootWidget end)
            if isValid(root) then
                local nb = findNamed(root, "NavButton", 0)
                if isValid(nb) then
                    pcall(function() nb:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }) end)
                    pcall(function() nb.WidgetStyle.Normal.DrawAs = 0; nb.WidgetStyle.Hovered.DrawAs = 0; nb.WidgetStyle.Pressed.DrawAs = 0 end)
                end
                local nt = findNamed(root, "NavText", 0)
                if isValid(nt) then
                    if ft then pcall(function() nt:SetText(ft) end) end
                    pcall(function() nt:SetColorAndOpacity({ SpecifiedColor = { R = 1.0, G = 0.96, B = 0.90, A = 1.0 }, ColorUseRule = 0 }) end)
                    pcall(function() nt:SetShadowOffset({ X = 2.0, Y = 2.0 }) end)
                    pcall(function() nt:SetShadowColorAndOpacity({ R = 0.0, G = 0.0, B = 0.0, A = 0.95 }) end)
                end
            end
        end
    end

    if isValid(bg) or isValid(lbl) then
        _G.PvpLoadingCurtain = { bg = bg, lbl = lbl, createdAt = os.clock() }
        L("Sandbox full-screen black loading curtain mounted: 欢迎来到67酒馆")
    end
end

local PVP = {
    version   = "0.6-steam-p2p",
    state     = "title",
    takenOver = false,
    t0        = 0,
}
_G.PVP = PVP

function PVP.loadLogic(reinit)
    local stagePath = fileExists(STAGE_FILE_MOD) and STAGE_FILE_MOD or STAGE_FILE_DEV
    local f, err = loadfile(stagePath)
    if not f then L("stage: loadfile failed (" .. tostring(stagePath) .. ") " .. tostring(err)) return false end
    local ok, e = pcall(f)
    if not ok then L("stage: exec err " .. tostring(e)) return false end
    if reinit and _G.PvpStage and _G.PvpStage.start then
        local ok2, e2 = pcall(_G.PvpStage.start)
        if not ok2 then L("stage: start err " .. tostring(e2)) end
    end
    L("stage: loaded from " .. tostring(stagePath))
    return true
end

function PVP.takeOverStage()
    if PVP.takenOver then return end
    PVP.takenOver = true
    L("=== takeOverStage (v0.5 Loading67 -> Sandbox Stage) ===")
    PVP.loadLogic(true)
end

local function checkReload()
    if consumeFlag(RELOAD_FLAG) then
        L("logic: reload requested")
        PVP.loadLogic(true)
    end
end

function PVP.tick()
    local nextDelay = 300
    if PVP.state == "title" then
        local hit, src = consumeFlag(ENTERED_MOD)
        if not hit then hit, src = consumeFlag(ENTERED_DEV) end
        if hit then
            -- 若双处同时写入，清理另一处避免二次触发
            os.remove(ENTERED_MOD); os.remove(ENTERED_DEV)
            L("=== C++ PukeyPvPMod triggered multiplayer entry (" .. tostring(src) .. ") ===")
            PVP.takenOver = false
            PVP.state = "starting"
            PVP.t0 = os.time()
            _G.PvpLoadingCurtain = nil
            nextDelay = 120
        end

    elseif PVP.state == "starting" then
        nextDelay = 120
        -- 严格限定只在 LV_Sandbox_MainGame 中接管，绝不误伤任何单机关卡！
        if isInSandboxWorld() and instOf("BP_PlayerController_MainGame_C") then
            pcall(ensureSandboxLoadingCurtain)
            if os.time() - PVP.t0 >= 2 and (instOf("BP_DrinkBoard_C") or instOf("BP_Drink_C")) then
                L("sandbox stage ready behind curtain -> launching PvpStage")
                PVP.state = "stage"
            end
        elseif os.time() - PVP.t0 > 30 then
            L("start timeout, back to title idle")
            pcall(restoreGlobalAudioAndDialogue)
            PVP.state = "title"
        end

    elseif PVP.state == "stage" then
        if isInSandboxWorld() then
            PVP.takeOverStage()
            PVP.state = "playing"
        else
            pcall(restoreGlobalAudioAndDialogue)
            PVP.state = "title"
        end

    elseif PVP.state == "playing" then
        pcall(checkReload)
        if activeTitle() or not isInSandboxWorld() then
            L("left LV_Sandbox_MainGame / returned to Title -> cleaning up & restoring singleplayer state")
            if _G.PvpStage then
                _G.PvpStage.active = false
                if _G.PvpStage.restoreGlobalAudio then pcall(_G.PvpStage.restoreGlobalAudio) end
            end
            pcall(restoreGlobalAudioAndDialogue)
            PVP.takenOver = false
            PVP.state = "title"
        end
    end

    ExecuteInGameThreadWithDelay(nextDelay, function() pcall(PVP.tick) end)
end

-- 启动时先清掉任何历史残留入口标记，防止旧标记误入单机！
os.remove(ENTERED_MOD)
os.remove(ENTERED_DEV)
L("PUKEYPvP v" .. PVP.version .. " loaded (100% GameThread serialized, strict sandbox isolation)")
ExecuteInGameThreadWithDelay(1500, function() pcall(PVP.tick) end)
