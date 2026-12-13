--[[
    PUKEY 联机模式 · 游戏内原生舞台 v5.1（原版取杯 · 单击看效/双击出牌 · 原版单机 ESC 菜单）
    ==========================================================================
    本版升级：
      1. 【原版盲选拿杯】彻底去除 3 个灰底「选 1/2/3号杯」按钮与多余介绍；直接点击桌上 3D 盲杯，
         谁选走哪一杯，那个 3D 杯子立刻从桌垫上被拿走（开杯结算时再全数摆回翻开）！
      2. 【直观手牌操作】去除「查看手牌」按钮与 Tab 牌库弹窗；直接操作底部手牌：
         - 单击未选中的牌 → 上抬放大并直接显示完整效果说明；
         - 选中状态下再单击 → 取消选中；
         - 选中状态下双击 → 直接打出该牌（无醉酒度限制、无张数限制，支持一口气出完并触发飞牌演出）！
      3. 【复用单机原版 ESC 菜单】左上角挂载原版 [≡ ESC] 图标（WB_GameMenu_OpenButton_C），
         按 ESC 或点击图标呼出单机同款原生 WB_GameMenu_C（复古画框 + 模糊背景 + 继续/大厅/设置/返回标题/退出）！
      4. 【单线程安全】唯一 30fps ExecuteInGameThreadWithDelay 循环 + 材质实例缓存，零竞态零闪退。
--]]

local function detectScriptDir()
    local src = ""
    pcall(function() src = debug.getinfo(1, "S").source or "" end)
    if src:sub(1, 1) == "@" then src = src:sub(2) end
    src = src:gsub("/", "\\")
    return src:match("^(.*\\)[^\\]+$") or ""
end

local SCRIPT_DIR = detectScriptDir()
local function loadSibling(fname, devFallback)
    local p1 = SCRIPT_DIR .. fname
    local f = io.open(p1, "rb")
    if f then f:close(); return dofile(p1) end
    return dofile(devFallback)
end

local Rules = loadSibling("pvp_rules.lua", "")
local Net   = loadSibling("pvp_net.lua",   "")

local LOG = Net.runtimeDir .. "pvp_stage.log"
local function L(s)
    local line = os.date("%H:%M:%S") .. " [Pub1.0] " .. tostring(s) .. "\n"
    local f = io.open(LOG, "a")
    if f then f:write(line) f:close() end
end

local function isValid(o)
    if not o then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function nm(o)
    if not o then return "nil" end
    local ok, n = pcall(function() return o:GetFName():ToString() end)
    return ok and tostring(n) or "?"
end

local function instOf(cn)
    for _, v in ipairs(FindAllOf(cn) or {}) do
        if nm(v) ~= cn and isValid(v) then return v end
    end
end

local function findNamed(node, want, depth)
    if not node or depth > 8 then return nil end
    if nm(node) == want then return node end
    local n
    pcall(function() n = node:GetChildrenCount() end)
    if n then
        for i = 0, n - 1 do
            local ch
            pcall(function() ch = node:GetChildAt(i) end)
            local r = findNamed(ch, want, depth + 1)
            if r then return r end
        end
    end
    return nil
end

local function loadObj(path)
    if type(path) ~= "string" or path == "" then return nil end
    local full = path
    if not path:find("%.") then
        local base = path:match("([^/]+)$")
        if base then full = path .. "." .. base end
    end
    local o = StaticFindObject(full)
    if isValid(o) then return o end
    local ok, loaded = pcall(function() return LoadAsset(full) end)
    if ok and isValid(loaded) then return loaded end
    return nil
end

local function makeFT(s)
    local ktl = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
    if not isValid(ktl) then return nil end
    local ok, v = pcall(function() return ktl:Conv_StringToText(tostring(s)) end)
    return ok and v or nil
end

local function setVis(w, show) if isValid(w) then pcall(function() w:SetVisibility(show and 0 or 1) end) end end
local function setLabelVis(w, show) if isValid(w) then pcall(function() w:SetVisibility(show and 3 or 1) end) end end
local function setOpacity(w, op) if isValid(w) then pcall(function() w:SetRenderOpacity(op) end) end end
local function setBtnText(btn, text)
    if not isValid(btn) then return end
    local t = makeFT(text)
    if t then
        pcall(function() btn:SetText(t) end)
        local root = nil pcall(function() root = btn.WidgetTree and btn.WidgetTree.RootWidget end)
        if isValid(root) then
            local nt = findNamed(root, "NavText", 0)
            if isValid(nt) then pcall(function() nt:SetText(t) end) end
        end
    end
end

local function playSE(path, vol)
    local pc = FindFirstOf("PlayerController")
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local snd = loadObj(path)
    if isValid(pc) and isValid(gs) and isValid(snd) then
        pcall(function() gs:PlaySound2D(pc, snd, vol or 0.9, 1.0, 0.0, nil, nil, true) end)
    end
end

-- ============================================================
--  3 款真 3D 复古画框 + 画库 + 1~11 原版酒瓶映射
-- ============================================================
local ENV = "/Game/Bacchus/Maps/Sandbox/MainGame/LV_Sandbox_MainGame_Env.LV_Sandbox_MainGame_Env:PersistentLevel."

local FRAME_STYLES = {
    {
        id = 1,
        mesh = "/Game/Bacchus/Art/Enviroment/Prop/Mesh/SM_Picture05.SM_Picture05",
        mat  = "/Game/Bacchus/Art/Enviroment/Prop/Material/MI_Picture03.MI_Picture03",
        baseScale = 0.82, innerX = 0.79, innerZ = 0.74, frontOff = 3.2,
    },
    {
        id = 2,
        mesh = "/Game/Bacchus/Art/Enviroment/Prop/Mesh/SM_Picture08.SM_Picture08",
        mat  = "/Game/Bacchus/Art/Enviroment/Prop/Material/MI_Picture05.MI_Picture05",
        baseScale = 0.68, innerX = 0.77, innerZ = 0.74, frontOff = 4.6,
    },
    {
        id = 3,
        mesh = "/Game/Bacchus/Art/Enviroment/Prop/Mesh/SM_Picture01.SM_Picture01",
        mat  = "/Game/Bacchus/Art/Enviroment/Prop/Material/MI_Picture01.MI_Picture01",
        baseScale = 0.92, innerX = 0.78, innerZ = 0.76, frontOff = 3.2,
    },
}

local BUILTIN_SKILL_DAS = {
    { name = "烈焰酒杯", da = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0001.DA_SkillItemV2_0001" },
    { name = "双杯共饮", da = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0002.DA_SkillItemV2_0002" },
    { name = "暗夜寒锋", da = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0003.DA_SkillItemV2_0003" },
    { name = "恶魔秘酿", da = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0004.DA_SkillItemV2_0004" },
    { name = "疯狂酒铃", da = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0005.DA_SkillItemV2_0005" },
    { name = "天堂地狱", da = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0008.DA_SkillItemV2_0008" },
    { name = "女神之吻", da = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0009.DA_SkillItemV2_0009" },
}

local POOL_3D = {
    wall = ENV .. "StaticMeshActor_21",
    slots = {
        { frame = ENV .. "StaticMeshActor_29", canvas = ENV .. "StaticMeshActor_30" },
        { frame = ENV .. "StaticMeshActor_33", canvas = ENV .. "StaticMeshActor_31" },
        { frame = ENV .. "StaticMeshActor_19", canvas = ENV .. "StaticMeshActor_24" },
    },
}

local DRINK_SLOTS = {
    "/Game/Bacchus/Gameplay/MainGame/Drink/DA_Drink_0010.DA_Drink_0010",
    "/Game/Bacchus/Gameplay/MainGame/Drink/DA_Drink_0020.DA_Drink_0020",
    "/Game/Bacchus/Gameplay/MainGame/Drink/DA_Drink_0040.DA_Drink_0040",
}

local BOTTLE_BY_VALUE = {
    [1]  = { id = "0010", name = "地狱味美思",     tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_00_Hellmouth_010.T_BOTTLE_I_00_Hellmouth_010" },
    [2]  = { id = "0060", name = "贝尔芬格蜂蜜酒", tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Belphemead_060.T_BOTTLE_I_01_Belphemead_060" },
    [3]  = { id = "0050", name = "路西法苦艾酒",   tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Lucifabsinthe_050.T_BOTTLE_I_01_Lucifabsinthe_050" },
    [4]  = { id = "0070", name = "阿斯莫德杏仁酒", tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Asmoretto_070.T_BOTTLE_I_01_Asmoretto_070" },
    [5]  = { id = "0020", name = "地狱龙舌兰",     tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_00_Hellquila_020.T_BOTTLE_I_00_Hellquila_020" },
    [6]  = { id = "0110", name = "别西卜波本",     tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Beelzebourbon_110.T_BOTTLE_I_01_Beelzebourbon_110" },
    [7]  = { id = "0120", name = "阿斯塔龙舌兰",   tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Astarquila_120.T_BOTTLE_I_01_Astarquila_120" },
    [8]  = { id = "0080", name = "撒旦伏特加",     tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Satavodka_080.T_BOTTLE_I_01_Satavodka_080" },
    [9]  = { id = "0100", name = "利维坦阿夸维特", tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Leviavit_100.T_BOTTLE_I_01_Leviavit_100" },
    [10] = { id = "0090", name = "玛门君度",       tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Mamontreau_090.T_BOTTLE_I_01_Mamontreau_090" },
    [11] = { id = "0040", name = "地狱生命之水",   tex = "/Game/Bacchus/Art/Prop/Drink/Texture/T_BOTTLE_I_01_Hellspiritus_040.T_BOTTLE_I_01_Hellspiritus_040" },
}

local Stage = {
    Rules = Rules,
    S = nil,
    mode = "lobby",
    seatProfiles = {
        { seat = 1, name = "你 (Steam)", isAI = false, frameId = 1, artIdx = 1 },
        { seat = 2, name = "好友 A",     isAI = true,  frameId = 2, artIdx = 2 },
        { seat = 3, name = "好友 B",     isAI = true,  frameId = 3, artIdx = 4 },
    },
    artGallery = {},
    ui = {},
    clickZones = {},
    pending = {},
    keysBound = false,
    built = false,
    dirty = false,
    active = false,
    glasses3D = {},
    slotMids = {},
    lastVisualPhase = "",
    -- 原版单机 ESC 菜单状态
    escOpen = false,
    nativeMenu = nil,       -- 原版 WB_GameMenu_C 实例
    nativeMenuBtns = {},    -- { back, lobby, setting, title, quit }
    -- 底部手牌：单击选中显示效果 / 再单击取消选中 / 直接双击或选中双击立刻出牌！
    selectedHandIdx = nil,
    selectedAt = -10,
    pendingDeselect = nil,  -- { idx, waitSec }（用于区分「再单击取消」与「选中后双击出牌」）
    pendingClientRemovedUids = {}, -- 客机出牌后即时隐藏对应 uid（0ms 无粘手），等待主机快照确认
    clientOptimisticAnim = nil,    -- { cardId, untilClk } 防止主机事件回传时重复播一次飞牌动画
    clientActSeq = 0,              -- 客机动作包序号（支持丢包自动重试 & 主机幂等去重！）
    pendingClientAct = nil,        -- { hostSid, pkt, nextRetryClk, retriesLeft }
    hostLastActIdBySeat = {},      -- 主机按席位记录已执行的最后 actId
    lobbyInputBlockUntil = 0,      -- 返回大厅后的 0.55s 防误触保护期（根治 AI 退出反复重进！）
    -- 单一 GameThread 30fps 循环
    loopGen = 0,
    frameCount = 0,
    animTime = 0,
    livingSlots = {},
    trayReapplyVals = nil,
    trayReapplyFrames = 0,
    aiWaitSec = 0,
    cardAnim = nil,
    -- 精准原生鼠标/ESC检测（防漏点 + 防多次按 ESC 失效 + 3D 盲杯悬停微浮）
    lmbWasDown = false,
    escWasDown = false,
    lastClickTime = -10,
    lastEscTime = -10,
    escOpenedAt = -10,
    lastNetEscSeq = nil,
    hasCppEscBridge = false,
    wasSettingOpen = false,
    hoveredCupIdx = nil,
    -- 局内自动倒计时（彻底去掉「跳过出牌」等局内灰框按钮！）
    phaseTimerKey = "",
    phaseTimerSec = 0,
    lastTimerInt = -1,
    -- 3D 画框状态缓存 & 325 冠军杯数字平面原始变换缓存
    placedSlotSig = {},
    glassOrigDigits = {},
    winnerCelebrated = false,
    -- 加载幕布平滑淡出状态 & 顶部字幕锁定 & 新卡面贴图缓存 & 曼波30s暂停状态
    curtainFade = nil,
    desiredDialogue = "",
    voiceMuted = false,
    bgmMuted = false,
    bgmDucked = false,
    cardTexById = {},
    mamboPause = nil,
    mamboSoundComp = nil,
    btnPressedPrev = {},
    lastBtnActTime = -10,
    lastFrameClock = nil,
    slotDrop = {},          -- { [slotIdx] = { state="up"|"falling"|"down"|"rising", zOff=0, vz=0, rot=0, t=0 } }
    winnerDrinkSeq = nil,   -- { elapsed=0, drank=false, winnerSeat=1 }
    selfDrunkActive = false,
    drinkNumMids = {},      -- 缓存吊台酒瓶数字 MID，绝不丢贴图也不泄漏！
    -- Steam 远程多人联机状态（支持 2人/3人真人对局 · 3→2 掉线无缝降级 · 单人AI练习）
    mySeat = 1,
    netRole = "solo",       -- "solo" | "host" | "client"
    matchHostSteamId = "",  -- 开局时的房主 SteamID（3人局房主掉线触发 Steam 房主迁移时精准识别！）
    lobbyReady = false,
    lobbyAutoHosted = false,
    lobbyToast = "",
    lobbyToastLeft = 0,
    lobbyStartCountdown = nil,
    lastLobbySig = "",
    netEventSeq = 0,
    netEvents = {},
    lastClientEventSeq = 0,
    netSnapDirty = false,
    lastNetPollClk = 0,
    lastSnapPushClk = 0,
    lastSnapRecvClk = 0,
    peerMissingSec = {},
    hostMissingSec = 0,
    abortedReturnTimer = nil,
}

_G.PvpStageWidgets = _G.PvpStageWidgets or {}
if _G.PvpStage then
    Stage.keysBound = _G.PvpStage.keysBound
    Stage.glasses3D = _G.PvpStage.glasses3D or {}
    Stage.loopGen   = (_G.PvpStage.loopGen or 0) + 1
    _G.PvpStage.active = false
end
_G.PvpStage = Stage
local resetBtnState

-- 联机专属肖像画清单（严格按顺序，不再混入原版单机画作！）
local CUSTOM_PORTRAITS = {
    { file = "01_hemei.jpg",      name = "喝美了" },
    { file = "02_nailong.jpg",    name = "奶龙" },
    { file = "03_kunchongji.jpg", name = "昆虫记" },
    { file = "04_daxianzhe.jpg",  name = "大贤者" },
    { file = "05_cadage.jpg",     name = "嚓，大哥！" },
}

-- ============================================================
--  加载画库（联机模式仅使用自定义肖像画；目录为空时才兜底原版）
-- ============================================================
function Stage.loadArtGallery()
    Stage.artGallery = {}
    local pc = FindFirstOf("PlayerController")
    local krl = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    local loadedFiles = {}
    if isValid(pc) and isValid(krl) then
        -- 1. 先按预设顺序加载 5 张联机肖像画（使用 Mod 内置便携 assets\portraits\ 目录）
        for _, item in ipairs(CUSTOM_PORTRAITS) do
            local full = Net.resolveAsset("portraits\\" .. item.file, "")
            local f = io.open(full, "rb")
            if f then
                f:close()
                local ok, tex = pcall(function() return krl:ImportFileAsTexture2D(pc, full) end)
                if ok and isValid(tex) then
                    Stage.artGallery[#Stage.artGallery + 1] = { name = item.name, tex = tex, file = full }
                    loadedFiles[item.file:lower()] = true
                end
            end
        end
        -- 2. 若玩家后续额外放入其他肖像画，自动追加到画廊末尾
        if io and io.popen then
            local p = nil
            if p then
                for fname in p:lines() do
                    if fname and fname ~= "" and not loadedFiles[fname:lower()] then
                        local full = Net.resolveAsset("portraits\\" .. fname, "")
                        local ok, tex = pcall(function() return krl:ImportFileAsTexture2D(pc, full) end)
                        if ok and isValid(tex) then
                            local short = fname:gsub("%.[^%.]+$", "")
                            Stage.artGallery[#Stage.artGallery + 1] = { name = short, tex = tex, file = full }
                            loadedFiles[fname:lower()] = true
                        end
                    end
                end
                p:close()
            end
        end
    end
    -- 仅当自定义目录为空时才兜底加载原版素材
    if #Stage.artGallery == 0 then
        for _, item in ipairs(BUILTIN_SKILL_DAS) do
            local da = loadObj(item.da)
            if isValid(da) then
                local ok, icon = pcall(function() return da.Icon end)
                if ok and isValid(icon) then
                    Stage.artGallery[#Stage.artGallery + 1] = { name = item.name, tex = icon }
                end
            end
        end
    end
    -- 确保当前选中的索引在画库范围内
    local n = math.max(1, #Stage.artGallery)
    for _, prof in ipairs(Stage.seatProfiles) do
        if prof.artIdx < 1 or prof.artIdx > n then prof.artIdx = 1 end
    end
    L("Art gallery ready (custom portraits), total=" .. #Stage.artGallery)
end

-- ============================================================
--  加载 8 张 4 玫瑰自定义高清卡面（底部手牌与出牌飞行特写共用！）
-- ============================================================
function Stage.loadCardTextures()
    Stage.cardTexById = {}
    local pc = FindFirstOf("PlayerController")
    local krl = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    if not (isValid(pc) and isValid(krl)) then return end
    local cnt = 0
    for _, def in ipairs(Rules.CARD_POOL) do
        local cardPath = def.imgFile and Net.resolveAsset("cards\\" .. def.imgFile, def.img) or def.img
        if cardPath and cardPath ~= "" then
            local f = io.open(cardPath, "rb")
            if f then
                f:close()
                local ok, tex = pcall(function() return krl:ImportFileAsTexture2D(pc, cardPath) end)
                if ok and isValid(tex) then
                    Stage.cardTexById[def.id] = tex
                    cnt = cnt + 1
                end
            end
        end
    end
    L("Custom card textures loaded: " .. cnt .. "/" .. #Rules.CARD_POOL)
end

local function ensureArtTex(art)
    if not art then return nil end
    if isValid(art.tex) then return art.tex end
    if art.file and art.file ~= "" then
        local pc = FindFirstOf("PlayerController")
        local krl = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
        if isValid(pc) and isValid(krl) then
            local ok, tex = pcall(function() return krl:ImportFileAsTexture2D(pc, art.file) end)
            if ok and isValid(tex) then
                art.tex = tex
                return tex
            end
        end
    end
    return nil
end

local function ensureCardTex(cardDef)
    if not cardDef then return nil end
    local tex = Stage.cardTexById and Stage.cardTexById[cardDef.id] or nil
    if isValid(tex) then return tex end
    local cardPath = cardDef.imgFile and Net.resolveAsset("cards\\" .. cardDef.imgFile, cardDef.img) or cardDef.img
    if cardPath and cardPath ~= "" then
        local pc = FindFirstOf("PlayerController")
        local krl = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
        if isValid(pc) and isValid(krl) then
            local ok, t = pcall(function() return krl:ImportFileAsTexture2D(pc, cardPath) end)
            if ok and isValid(t) then
                Stage.cardTexById[cardDef.id] = t
                return t
            end
        end
    end
    return nil
end

local function applyCardWidgetVisual(cw, cardDef)
    if not (isValid(cw) and cardDef) then return end
    local da = loadObj(cardDef.da)
    if isValid(da) then
        pcall(function() cw["Change SkillData"](cw, da) end)
    end
    local tex = ensureCardTex(cardDef)
    if isValid(tex) then
        local img = nil
        pcall(function() img = cw.Image end)
        if not isValid(img) then
            local root = nil pcall(function() root = cw.WidgetTree and cw.WidgetTree.RootWidget end)
            if isValid(root) then img = findNamed(root, "Image", 0) end
        end
        if isValid(img) then
            pcall(function() img:SetBrushFromTexture(tex, false) end)
        end
    end
end

-- ============================================================
--  「曼波音乐」30s 强制暂停演出（播放从游戏 OP 截取的 30s 主题曲《DEMON'S SHOT》高潮段！）
-- ============================================================
local THEME_BGM_FALLBACK_PATH = "/Game/Bacchus/Audio/BGM/bgm210.bgm210"

local function findMamboAudioFile()
    local cands = {
        Net.resolveAsset("audio\\mambo.mp3", ""),
        Net.resolveAsset("audio\\mambo.wav", ""),
        Net.resolveAsset("audio\\demons_shot_30s.wav", ""),
    }
    for _, p in ipairs(cands) do
        if Net.fileExists(p) then return p end
    end
    return nil
end

local function writeMamboAudioCmd(cmd)
    Net.writeMamboAudio(cmd)
end

_G.PvpSavedAudioVols = _G.PvpSavedAudioVols or {}

local function isInSandboxWorld()
    local pc = FindFirstOf("PlayerController")
    if not isValid(pc) then return false end
    local wn = ""
    pcall(function() wn = pc:GetWorld():GetFullName() end)
    return wn:find("LV_Sandbox_MainGame", 1, true) ~= nil
end

local function snapshotOriginalAudioVols()
    local scv = loadObj("/Game/Bacchus/Audio/SC_Voice.SC_Voice")
    local scb = loadObj("/Game/Bacchus/Audio/SC_BGM.SC_BGM")
    if isValid(scv) and _G.PvpSavedAudioVols.voice == nil then
        local v = 1.0 pcall(function() v = scv.Properties.Volume end)
        _G.PvpSavedAudioVols.voice = v
    end
    if isValid(scb) and _G.PvpSavedAudioVols.bgm == nil then
        local v = 1.0 pcall(function() v = scb.Properties.Volume end)
        _G.PvpSavedAudioVols.bgm = v
    end
end

function Stage.setGameBgmVolume(vol)
    snapshotOriginalAudioVols()
    local base = (_G.PvpSavedAudioVols.bgm ~= nil) and _G.PvpSavedAudioVols.bgm or 1.0
    local targetVol = base * vol
    local scBgm = loadObj("/Game/Bacchus/Audio/SC_BGM.SC_BGM")
    local smix  = loadObj("/Game/Bacchus/Audio/SMix_UserSettings.SMix_UserSettings")
    if isValid(scBgm) then pcall(function() scBgm.Properties.Volume = targetVol end) end
    local pc = FindFirstOf("PlayerController")
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    if isValid(pc) and isValid(gs) and isValid(scBgm) and isValid(smix) then
        if vol >= 0.99 then
            pcall(function() gs:ClearSoundMixClassOverride(pc, smix, scBgm, 0.12) end)
        else
            pcall(function() gs:SetSoundMixClassOverride(pc, smix, scBgm, targetVol, 1.0, 0.12, true) end)
        end
    end
end

function Stage.restoreGlobalAudio()
    Stage.bgmDucked = false
    Stage.bgmMuted  = false
    Stage.voiceMuted = false
    local pc = FindFirstOf("PlayerController")
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local smix = loadObj("/Game/Bacchus/Audio/SMix_UserSettings.SMix_UserSettings")
    local scv  = loadObj("/Game/Bacchus/Audio/SC_Voice.SC_Voice")
    local scb  = loadObj("/Game/Bacchus/Audio/SC_BGM.SC_BGM")
    if isValid(scv) and _G.PvpSavedAudioVols.voice ~= nil then
        pcall(function() scv.Properties.Volume = _G.PvpSavedAudioVols.voice end)
    end
    if isValid(scb) and _G.PvpSavedAudioVols.bgm ~= nil then
        pcall(function() scb.Properties.Volume = _G.PvpSavedAudioVols.bgm end)
    end
    if isValid(pc) and isValid(gs) and isValid(smix) then
        if isValid(scv) then pcall(function() gs:ClearSoundMixClassOverride(pc, smix, scv, 0.0) end) end
        if isValid(scb) then pcall(function() gs:ClearSoundMixClassOverride(pc, smix, scb, 0.0) end) end
    end
    local aud = FindFirstOf("BCS_AudioSubsystem")
    if isValid(aud) then pcall(function() aud:SetBGMPaused(false) end) end
    local sub = instOf("BCS_MainGameSubsystem")
    if sub then pcall(function() sub:SetDialogueVisible(true) end) end
end

function Stage.setGameBgmMuted(mute)
    local aud = FindFirstOf("BCS_AudioSubsystem")
    if isValid(aud) then
        pcall(function() aud:SetBGMPaused(mute and true or false) end)
    end
    local vol = mute and 0.0 or (Stage.bgmDucked and 0.25 or 1.0)
    Stage.setGameBgmVolume(vol)
    Stage.bgmMuted = mute
end

function Stage.setVoiceBgmDucking(duck)
    local want = (duck == true)
    if Stage.bgmDucked == want then return end
    Stage.bgmDucked = want
    if not Stage.bgmMuted then
        Stage.setGameBgmVolume(want and 0.25 or 1.0)
    end
end

function Stage.stopMamboPause()
    writeMamboAudioCmd("stop")
    if Stage.mamboPause then
        Stage.mamboPause = nil
        local aud = FindFirstOf("BCS_AudioSubsystem")
        local pc  = FindFirstOf("PlayerController")
        if isValid(aud) and isValid(pc) then
            pcall(function() aud:ClearBGM(1, 0.35, pc) end)
        end
        if isValid(Stage.mamboSoundComp) then
            pcall(function() Stage.mamboSoundComp:Stop() end)
            Stage.mamboSoundComp = nil
        end
        if Stage.bgmMuted then Stage.setGameBgmMuted(false) end
        if isValid(Stage.ui.castCard) and Stage.cardAnim == nil then
            setVis(Stage.ui.castCard, false)
        end
        Stage.dirty = true
    end
end

function Stage.startMamboPause(casterName, duration)
    local dur = duration or 30.0
    Stage.cardAnim = nil
    Stage.mamboPause = {
        caster = casterName or "玩家",
        left = dur,
        t = 0.0,
        lastInt = math.ceil(dur),
    }

    local audioPath = findMamboAudioFile()
    if audioPath then
        -- 暂停酒馆原 BGM，通过 C++ Mod 原生播放器精准播放 30 秒《DEMON'S SHOT》主题曲高潮剪辑
        Stage.setGameBgmMuted(true)
        writeMamboAudioCmd("play|" .. audioPath)
        L("Mambo 30s pause started with Demon's Shot clip: " .. audioPath)
    else
        -- 兜底：直接播放游戏自带结尾主题曲 bgm210（Game Size 2:19）
        local themeSnd = loadObj(THEME_BGM_FALLBACK_PATH)
        local aud = FindFirstOf("BCS_AudioSubsystem")
        local pc  = FindFirstOf("PlayerController")
        local playedViaSub = false
        if isValid(themeSnd) and isValid(aud) and isValid(pc) then
            local okSet = pcall(function()
                aud:SetBGM(1, themeSnd, { FadeInTime = 0.20, FadeOutTime = 0.25, bKeepPlaybackPosition = false, VolumeMultiplier = 1.15 }, pc)
            end)
            playedViaSub = (okSet == true)
        end
        if not playedViaSub and isValid(themeSnd) and isValid(pc) then
            local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
            if isValid(gs) then
                local okSp, ac = pcall(function() return gs:SpawnSound2D(pc, themeSnd, 1.0, 1.0, 0.0, nil, false, false) end)
                if okSp and isValid(ac) then Stage.mamboSoundComp = ac end
            end
        end
        L("Mambo 30s pause started with fallback bgm210 (viaAudioSub=" .. tostring(playedViaSub) .. ")")
    end

    local mamboDef = Rules.CARD_POOL[1]
    if isValid(Stage.ui.castCard) and mamboDef then
        applyCardWidgetVisual(Stage.ui.castCard, mamboDef)
        setVis(Stage.ui.castCard, true)
        setOpacity(Stage.ui.castCard, 1.0)
    end
    if isValid(Stage.ui.cardHint) then setVis(Stage.ui.cardHint, false) end
    Stage.dirty = true
end

function Stage.stepMamboPause(dt)
    local mp = Stage.mamboPause
    if not mp then return end
    mp.t = mp.t + dt
    mp.left = mp.left - dt

    -- 在画面正中随节拍律动展示「曼波音乐」4玫瑰卡面（彻底无底部提示字！）
    local cw = Stage.ui.castCard
    if isValid(cw) then
        local showCard = not Stage.escOpen
        setVis(cw, showCard)
        if showCard then
            local beat = math.abs(math.sin(mp.t * 4.6))
            local w = 248 + beat * 18
            local h = w * 1.74
            local swayX = math.sin(mp.t * 2.3) * 14
            local bobY  = -beat * 14
            pcall(function() cw:SetPositionInViewport({ X = 960 - w * 0.5 + swayX, Y = 510 - h * 0.5 + bobY }, false) end)
            pcall(function() cw:SetDesiredSizeInViewport({ X = w, Y = h }) end)
            setOpacity(cw, 1.0)
        end
    end
    if isValid(Stage.ui.cardHint) then setVis(Stage.ui.cardHint, false) end

    local secInt = math.max(0, math.ceil(mp.left))
    if secInt ~= mp.lastInt then
        mp.lastInt = secInt
        Stage.updateMatchSubtitle()
    end

    if mp.left <= 0 then
        Stage.stopMamboPause()
        L("Mambo 30s pause finished, resuming match")
    end
end

-- ============================================================
--  主视角原版单机迷幻醉酒后处理特效（BP_DrunkEffectPostProcess_C）
-- ============================================================
local function findDrunkPostProcess()
    for _, o in ipairs(FindAllOf("BCS_DrunkEffectPostProcess") or {}) do
        if isValid(o) then
            local fn = "" pcall(function() fn = o:GetFullName() end)
            if not fn:find("Default__", 1, true) then return o end
        end
    end
    return nil
end

function Stage.setSelfDrunkEffect(enabled, level)
    local want = (enabled == true)
    local lvl = want and (level or 3) or 0
    if Stage.selfDrunkActive == want and not want then return end
    local pp = findDrunkPostProcess()
    if isValid(pp) then
        pcall(function() pp:ChobiSetDrunkEnabled(want) end)
        pcall(function() pp:ChobiSetDrunkLevel(lvl) end)
        Stage.selfDrunkActive = want
        L("SelfDrunkEffect -> enabled=" .. tostring(want) .. " level=" .. tostring(lvl) .. " via " .. tostring(pp:GetFName():ToString()))
    else
        Stage.selfDrunkActive = false
        if want then L("SelfDrunkEffect WARN: no BCS_DrunkEffectPostProcess found in level") end
    end
end

function Stage.getSelfPlayer()
    if not Stage.S then return nil end
    return Rules.bySeat(Stage.S, Stage.mySeat or 1)
end

-- 返回当前可展示/可交互的己方手牌列表（客机打出后 0ms 乐观移除，彻底根除粘手感！）
function Stage.getVisibleSelfHand(pSelf)
    if not (pSelf and pSelf.hand) then return {} end
    if Stage.netRole ~= "client" then return pSelf.hand end
    local now = os.clock()
    local pend = Stage.pendingClientRemovedUids or {}
    local out = {}
    for _, hc in ipairs(pSelf.hand) do
        local exp = hc.uid and pend[hc.uid] or nil
        if not (exp and exp > now) then
            out[#out + 1] = hc
        end
    end
    return out
end

-- 按顺时针顺序返回除自己以外的对手（支持 2人局 返回 {opp1}，3人局 返回 {oppLeft, oppRight}）
function Stage.getOpponentPlayers()
    local S = Stage.S
    if not S or not S.players or #S.players == 0 then return nil, nil end
    local n = #S.players
    local my = Stage.mySeat or 1
    local opps = {}
    for off = 1, n - 1 do
        local s = ((my - 1 + off) % n) + 1
        local p = Rules.bySeat(S, s)
        if p then opps[#opps + 1] = p end
    end
    return opps[1], opps[2]
end

function Stage.showLobbyToast(msg, sec)
    Stage.lobbyToast = msg or ""
    Stage.lobbyToastLeft = sec or 2.8
    Stage.dirty = true
end

-- 紧凑音效短码表（压缩 3 人局快照体积，确保满手牌+多事件也远低于 3900B 上限！）
local NET_SE_BY_CODE = {
    click = "/Game/Bacchus/Audio/SE/ClickButton.ClickButton",
    imp   = "/Game/Bacchus/Audio/SE/ClickButton_Important.ClickButton_Important",
    put   = "/Game/Bacchus/Audio/SE/PutGlass.PutGlass",
    sel   = "/Game/Bacchus/Audio/SE/SelectGlass.SelectGlass",
    drink = "/Game/Bacchus/Audio/SE/Drinking.Drinking",
    water = "/Game/Bacchus/Audio/SE/Trick_HeavenHell_Water.Trick_HeavenHell_Water",
}
local NET_CODE_BY_SE = {}
for code, path in pairs(NET_SE_BY_CODE) do NET_CODE_BY_SE[path] = code end

function Stage.pushNetEvent(kind, extra)
    if Stage.netRole ~= "host" then return end
    Stage.netEventSeq = (Stage.netEventSeq or 0) + 1
    local ev = { seq = Stage.netEventSeq, kind = kind }
    if extra then
        if kind == "se" and extra.path and NET_CODE_BY_SE[extra.path] then
            ev.c = NET_CODE_BY_SE[extra.path]
            if extra.vol and extra.vol ~= 0.9 then ev.vol = extra.vol end
        else
            for k, v in pairs(extra) do ev[k] = v end
        end
    end
    Stage.netEvents[#Stage.netEvents + 1] = ev
    if #Stage.netEvents > 8 then table.remove(Stage.netEvents, 1) end
    Stage.netSnapDirty = true
end

function Stage.hostBroadcastSnapshots()
    if Stage.netRole ~= "host" or Stage.mode ~= "match" or not Stage.S then return end
    local mySid = Net.state.steamId or ""
    for _, p in ipairs(Stage.S.players) do
        if (not p.isAI) and (not p.disconnected) and p.steamId and p.steamId ~= "" and p.steamId ~= mySid then
            local snap = Net.buildFilteredSnapshot(Stage.S, p.seat, Stage.phaseTimerSec or 0, Stage.netEvents)
            Net.sendPacket(p.steamId, snap)
        end
    end
    Stage.lastSnapPushClk = os.clock()
    Stage.netSnapDirty = false
end

function Stage.consumeRuleEvents()
    local S = Stage.S
    if not S then return end
    if S.pendingMamboEvent then
        local ev = S.pendingMamboEvent
        S.pendingMamboEvent = nil
        Stage.startMamboPause(ev.name, ev.duration or 30.0)
        Stage.pushNetEvent("mambo", { caster = ev.name, duration = ev.duration or 30.0 })
    end
end

local getActiveTableGlasses -- 前置声明（供 stepLivingAnimation 中 325 冠军杯演出调用！）

-- ============================================================
--  3D 复古画框 + 明亮 3D Unlit 画芯（缓存 MID）
-- ============================================================
local function apply3DPaintingTransform(slotIdx, x, y, z, yawDeg, tiltPitch, scaleFrame, sxCanvas, szCanvas, frontOff)
    local slot = POOL_3D.slots[slotIdx]
    if not slot then return end
    local aFrame  = StaticFindObject(slot.frame)
    local aCanvas = StaticFindObject(slot.canvas)
    if not isValid(aFrame) then return end

    local rad = math.rad(yawDeg)
    local nx = -math.sin(rad)
    local ny =  math.cos(rad)

    pcall(function() aFrame:K2_SetActorLocation({ X = x, Y = y, Z = z }, false, {}, true) end)
    pcall(function() aFrame:K2_SetActorRotation({ Pitch = tiltPitch, Yaw = yawDeg, Roll = 0 }, true) end)
    pcall(function() aFrame:SetActorScale3D({ X = scaleFrame, Y = scaleFrame, Z = scaleFrame }) end)

    if isValid(aCanvas) then
        local cx, cy, cz = x + nx * frontOff, y + ny * frontOff, z
        local cc = aCanvas.StaticMeshComponent
        if isValid(cc) then
            pcall(function() cc:K2_SetWorldLocationAndRotation({ X = cx, Y = cy, Z = cz }, { Pitch = tiltPitch, Yaw = yawDeg, Roll = 90 }, false, {}, true) end)
            pcall(function() cc:SetWorldScale3D({ X = sxCanvas, Y = szCanvas, Z = 1.0 }) end)
        end
    end
end

function Stage.place3DPainting(slotIdx, frameId, artIdx, x, y, z, yawDeg, scaleMult, brightMult, tiltPitch)
    local slot = POOL_3D.slots[slotIdx]
    local fStyle = FRAME_STYLES[frameId] or FRAME_STYLES[1]
    local art = Stage.artGallery[artIdx] or Stage.artGallery[1]
    if not (slot and fStyle) then return nil end

    local aFrame  = StaticFindObject(slot.frame)
    local aCanvas = StaticFindObject(slot.canvas)
    local mFrame  = loadObj(fStyle.mesh)
    local fmMat   = loadObj(fStyle.mat)
    local mPlane  = loadObj("/Engine/BasicShapes/Plane.Plane")
    local matBright = loadObj("/Game/Bacchus/Art/Shared/BaseMaterial/BaseM_UnLitMasked_RemovePostProcess.BaseM_UnLitMasked_RemovePostProcess")
    if not isValid(matBright) then
        matBright = loadObj("/Game/Bacchus/Art/Shared/BaseMaterial/BaseM_Widget3DPassThrough_RemovePostProcess.BaseM_Widget3DPassThrough_RemovePostProcess")
    end

    local sc = (fStyle.baseScale or 0.8) * (scaleMult or 1.0)
    local bright = brightMult or 1.0
    local yaw = yawDeg or 0
    local tilt = tiltPitch or 0
    local sx, sz, frontOff = 0.5, 0.4, fStyle.frontOff or 3.5

    Stage.slotMids[slotIdx] = Stage.slotMids[slotIdx] or {}
    local cache = Stage.slotMids[slotIdx]

    if isValid(aFrame) and isValid(mFrame) then
        local c = aFrame.StaticMeshComponent
        if isValid(c) then
            pcall(function() c:SetMobility(2) end)
            pcall(function() c:SetRenderCustomDepth(false) end)
            pcall(function() c:SetStaticMesh(mFrame) end)
            if isValid(fmMat) then
                if cache.frameMatPath ~= fStyle.mat or not isValid(cache.frameDmi) then
                    local okD, dmiF = pcall(function() return c:CreateDynamicMaterialInstance(0, fmMat, FName("Frm51_" .. slotIdx)) end)
                    if okD and isValid(dmiF) then cache.frameDmi = dmiF; cache.frameMatPath = fStyle.mat end
                end
                if isValid(cache.frameDmi) then
                    local fb = 2.6 * bright
                    pcall(function() cache.frameDmi:SetVectorParameterValue(FName("Color"), { R = fb, G = fb * 0.92, B = fb * 0.86, A = 1.0 }) end)
                    pcall(function() cache.frameDmi:SetVectorParameterValue(FName("Tint"),  { R = fb, G = fb * 0.92, B = fb * 0.86, A = 1.0 }) end)
                    pcall(function() c:SetMaterial(0, cache.frameDmi) end)
                else
                    pcall(function() c:SetMaterial(0, fmMat) end)
                end
            end
            pcall(function() aFrame:K2_SetActorLocation({ X = x, Y = y, Z = z }, false, {}, true) end)
            pcall(function() aFrame:K2_SetActorRotation({ Pitch = 0, Yaw = 0, Roll = 0 }, true) end)
            pcall(function() aFrame:SetActorScale3D({ X = sc, Y = sc, Z = sc }) end)
            pcall(function() aFrame:SetActorHiddenInGame(false) end)

            local orig, ext = {}, {}
            pcall(function() aFrame:GetActorBounds(false, orig, ext, false) end)
            sx = math.max(0.22, ((ext.X or 28) * 2 * (fStyle.innerX + 0.05)) / 100.0)
            sz = math.max(0.22, ((ext.Z or 28) * 2 * (fStyle.innerZ + 0.05)) / 100.0)
            frontOff = (ext.Y or 2.0) + (fStyle.frontOff or 3.0)
            if isValid(aCanvas) and isValid(aCanvas.StaticMeshComponent) then
                pcall(function() aCanvas.StaticMeshComponent:SetVisibility(true, true) end)
                pcall(function() aCanvas.StaticMeshComponent:SetHiddenInGame(false, true) end)
            end
        end

        local artTex = ensureArtTex(art)
        if isValid(aCanvas) and isValid(mPlane) and isValid(matBright) and isValid(artTex) then
            local cc = aCanvas.StaticMeshComponent
            if isValid(cc) then
                pcall(function() cc:SetMobility(2) end)
                pcall(function() cc:SetRenderCustomDepth(false) end)
                pcall(function() cc:SetStaticMesh(mPlane) end)
                if not isValid(cache.canvasDmi) then
                    local okD, dmi = pcall(function() return cc:CreateDynamicMaterialInstance(0, matBright, FName("Cnv51_" .. slotIdx)) end)
                    if okD and isValid(dmi) then cache.canvasDmi = dmi end
                end
                if isValid(cache.canvasDmi) then
                    pcall(function() cache.canvasDmi:SetTextureParameterValue(FName("Texture"), artTex) end)
                    pcall(function() cache.canvasDmi:SetTextureParameterValue(FName("SlateUI"), artTex) end)
                    pcall(function() cache.canvasDmi:SetScalarParameterValue(FName("EmissiveRate"), 1.05 * bright) end)
                    pcall(function() cache.canvasDmi:SetVectorParameterValue(FName("Color"), { R = 0.95 * bright, G = 0.92 * bright, B = 0.90 * bright, A = 1.0 }) end)
                    pcall(function() cache.canvasDmi:SetVectorParameterValue(FName("TintColorAndOpacity"), { R = 1.05 * bright, G = 1.02 * bright, B = 1.0 * bright, A = 1.0 }) end)
                    pcall(function() cc:SetMaterial(0, cache.canvasDmi) end)
                end
                pcall(function() aCanvas:SetActorHiddenInGame(false) end)
            end
        end

        apply3DPaintingTransform(slotIdx, x, y, z, yaw, tilt, sc, sx, sz, frontOff)
    end

    return { slotIdx = slotIdx, x = x, y = y, z = z, yaw = yaw, tilt = tilt, sc = sc, sx = sx, sz = sz, frontOff = frontOff }
end

function Stage.hide3DPainting(slotIdx)
    local slot = POOL_3D.slots[slotIdx]
    if not slot then return end
    for _, p in ipairs({ slot.frame, slot.canvas }) do
        local a = StaticFindObject(p)
        if isValid(a) then pcall(function() a:SetActorHiddenInGame(true) end) end
    end
end

local function set3DPaintingVisible(slotIdx, show)
    local slot = POOL_3D.slots[slotIdx]
    if not slot then return end
    for _, p in ipairs({ slot.frame, slot.canvas }) do
        local a = StaticFindObject(p)
        if isValid(a) then pcall(function() a:SetActorHiddenInGame(not show) end) end
    end
end

function Stage.triggerPaintingDrop(slotIdx, dirSign)
    local st = Stage.slotDrop[slotIdx]
    if st and (st.state == "falling" or st.state == "down") then return end
    Stage.slotDrop[slotIdx] = {
        state = "falling",
        zOff = 0.0,
        vz = 26.0, -- 先轻轻一颤再加速砸落桌底！
        rot = 0.0,
        dir = dirSign or 1,
        t = 0.0,
    }
    playSE("/Game/Bacchus/Audio/SE/Trick_Breakthrough_Shatter.Trick_Breakthrough_Shatter", 0.72)
    L("Painting slot " .. tostring(slotIdx) .. " dropping beneath table!")
end

function Stage.triggerPaintingRise(slotIdx)
    local st = Stage.slotDrop[slotIdx]
    if not st or st.state == "up" or st.state == "rising" then return end
    set3DPaintingVisible(slotIdx, true)
    Stage.slotDrop[slotIdx] = {
        state = "rising",
        zOff = -125.0,
        vz = 0.0,
        rot = (st.dir or 1) * 28.0,
        dir = st.dir or 1,
        t = 0.0,
    }
    playSE("/Game/Bacchus/Audio/SE/PutGlass.PutGlass", 0.75)
    L("Painting slot " .. tostring(slotIdx) .. " flying back up for new round!")
end

function Stage.stepLivingAnimation(dt)
    if not (Stage.active and Stage.mode == "match" and Stage.S) then return end
    if Stage.escOpen then return end
    Stage.animTime = Stage.animTime + dt
    local t = Stage.animTime
    for slotIdx, info in pairs(Stage.livingSlots) do
        if info then
            local st = Stage.slotDrop[slotIdx]
            if st and st.state == "falling" then
                st.t = st.t + dt
                st.vz = st.vz - 460.0 * dt
                st.zOff = st.zOff + st.vz * dt
                st.rot = math.min(42.0, st.t * 78.0) * (st.dir or 1)
                apply3DPaintingTransform(
                    info.slotIdx,
                    info.x, info.y + math.min(18.0, st.t * 28.0), info.z + st.zOff,
                    info.yaw + st.rot * 0.45, st.rot,
                    info.sc, info.sx, info.sz, info.frontOff
                )
                if st.zOff <= -125.0 then
                    st.state = "down"
                    st.zOff = -125.0
                    set3DPaintingVisible(slotIdx, false)
                end
            elseif st and st.state == "down" then
                -- 已掉到桌底，保持隐藏等待下一轮飞回
            elseif st and st.state == "rising" then
                st.t = st.t + dt
                local dur = 0.65
                local u = math.min(1.0, st.t / dur)
                -- 弹性缓出（纯乘法兼容 Lua 5.4，绝不调用已废弃的 math.pow！）
                local c1 = 1.70158
                local c3 = c1 + 1.0
                local um1 = u - 1.0
                local ease = 1.0 + c3 * (um1 * um1 * um1) + c1 * (um1 * um1)
                local curZOff = -125.0 * (1.0 - ease)
                local curRot  = (st.dir or 1) * 28.0 * (1.0 - u)
                set3DPaintingVisible(slotIdx, true)
                apply3DPaintingTransform(
                    info.slotIdx,
                    info.x, info.y, info.z + curZOff,
                    info.yaw, curRot,
                    info.sc, info.sx, info.sz, info.frontOff
                )
                if u >= 1.0 then
                    st.state = "up"
                    st.zOff = 0.0
                    st.rot = 0.0
                end
            else
                local ph = info.phase or 0
                local amp = info.isTalking and 1.65 or (info.isTurn and 1.45 or 1.0)
                local talkBob = info.isTalking and (math.abs(math.sin(t * 14.0 + ph)) * 3.8) or 0.0
                local dx = math.sin(t * 1.15 + ph * 1.3) * 2.4 * amp
                local dy = math.sin(t * 1.45 + ph * 0.7) * 3.0 * amp
                local dz = math.sin(t * 1.85 + ph)       * 3.2 * amp + talkBob
                local dYaw   = math.sin(t * 1.05 + ph * 1.7) * 3.0 * amp
                local dPitch = math.sin(t * 0.90 + ph * 0.5) * 2.2 * amp + (info.isTalking and (math.sin(t * 11.0) * 1.8) or 0.0)
                apply3DPaintingTransform(
                    info.slotIdx,
                    info.x + dx, info.y + dy, info.z + dz,
                    info.yaw + dYaw, info.tilt + dPitch,
                    info.sc, info.sx, info.sz, info.frontOff
                )
            end
        end
    end

    -- 整场结束演出：亮出 325 盲杯 2.2 秒后，胜者一口喝下 325！
    --   · 若胜者是对面 AI → 对应画框直接掉到桌底！
    --   · 若胜者是主视角自己 → 触发单机同款迷幻醉酒特效！
    local ws = Stage.winnerDrinkSeq
    if ws and not ws.drank and Stage.S and Stage.S.phase == "matchend" then
        ws.elapsed = ws.elapsed + dt
        if ws.elapsed >= 2.2 then
            ws.drank = true
            playSE("/Game/Bacchus/Audio/SE/Drinking.Drinking", 1.0)
            for _, g in ipairs(getActiveTableGlasses()) do
                if isValid(g) then pcall(function() g:SetActorHiddenInGame(true) end) end
            end
            local oppL, oppR = Stage.getOpponentPlayers()
            if ws.winnerSeat == Stage.mySeat then
                Stage.setSelfDrunkEffect(true, 3)
            elseif oppL and ws.winnerSeat == oppL.seat then
                Stage.triggerPaintingDrop(1, 1)
                setVis(Stage.ui.opp2Name, false)
            elseif oppR and ws.winnerSeat == oppR.seat then
                Stage.triggerPaintingDrop(2, -1)
                setVis(Stage.ui.opp3Name, false)
            end
        end
    end
end

function Stage.setLobbyWallVisible(show)
    local w = StaticFindObject(POOL_3D.wall)
    if not isValid(w) then return end
    if show then
        local c = w.StaticMeshComponent
        local mPlane = loadObj("/Engine/BasicShapes/Plane.Plane")
        local matWall = loadObj("/Game/Bacchus/Art/Enviroment/Prop/Material/MI_ConcreteWall02.MI_ConcreteWall02")
        if isValid(c) then
            pcall(function() c:SetMobility(2) end)
            if isValid(mPlane) then pcall(function() c:SetStaticMesh(mPlane) end) end
            if isValid(matWall) then pcall(function() c:SetMaterial(0, matWall) end) end
            pcall(function() w:K2_SetActorLocation({ X = 0, Y = -212, Z = 185 }, false, {}, true) end)
            pcall(function() w:K2_SetActorRotation({ Pitch = 0, Yaw = 0, Roll = 90 }, true) end)
            pcall(function() w:SetActorScale3D({ X = 7.0, Y = 4.5, Z = 1.0 }) end)
            pcall(function() w:SetActorHiddenInGame(false) end)
        end
    else
        pcall(function() w:SetActorHiddenInGame(true) end)
    end
end

-- ============================================================
--  清场 & 原版无底框顶部字幕
-- ============================================================
function Stage.destroyWidgets()
    local function rm(w) if isValid(w) then pcall(function() w:RemoveFromParent() end) end end
    for _, list in ipairs({ _G.PvpStageWidgets, Stage.ui.all }) do
        if list then for _, w in ipairs(list) do rm(w) end end
    end
    rm(Stage.nativeMenu)
    Stage.nativeMenu = nil
    Stage.nativeMenuBtns = {}
    _G.PvpStageWidgets = {}
    Stage.ui = { all = {} }
    Stage.clickZones = {}
    Stage.slotMids = {}
    Stage.placedSlotSig = {}
    Stage.built = false
end

-- ============================================================
--  彻底静音单机女神语音（SC_Voice = 0）& 恢复（返标题时复原，不影响单机！）
-- ============================================================
function Stage.setGoddessVoiceMuted(mute)
    snapshotOriginalAudioVols()
    local pc = FindFirstOf("PlayerController")
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local scv = loadObj("/Game/Bacchus/Audio/SC_Voice.SC_Voice")
    local smix = loadObj("/Game/Bacchus/Audio/SMix_UserSettings.SMix_UserSettings")
    local origVol = (_G.PvpSavedAudioVols.voice ~= nil) and _G.PvpSavedAudioVols.voice or 1.0
    local vol = mute and 0.0 or origVol
    if isValid(scv) then
        pcall(function() scv.Properties.Volume = vol end)
    end
    if isValid(pc) and isValid(gs) and isValid(smix) and isValid(scv) then
        if mute then
            pcall(function() gs:PushSoundMixModifier(pc, smix) end)
            pcall(function() gs:SetSoundMixClassOverride(pc, smix, scv, 0.0, 1.0, 0.0, true) end)
        else
            pcall(function() gs:ClearSoundMixClassOverride(pc, smix, scv, 0.0) end)
        end
    end
    if mute then
        -- 停掉当前正在播放的任何女神语音 AudioComponent
        for _, ac in ipairs(FindAllOf("AudioComponent") or {}) do
            if isValid(ac) and nm(ac) ~= "AudioComponent" then
                local snd = nil pcall(function() snd = ac.Sound end)
                if isValid(snd) then
                    local fn = "" pcall(function() fn = snd:GetFullName() end)
                    if fn:find("/Voice/", 1, true) or fn:find("BAR_F_", 1, true) or fn:find("BT0000", 1, true) then
                        pcall(function() ac:Stop() end)
                    end
                end
            end
        end
    end
    Stage.voiceMuted = mute
end

function Stage.prepareNative3DStage()
    if not isInSandboxWorld() then return end
    local pc = FindFirstOf("PlayerController")
    if isValid(pc) then
        pcall(function() pc.bShowMouseCursor = true end)
        pcall(function() pc.bEnableClickEvents = true end)
        pcall(function() pc.bEnableMouseOverEvents = true end)
    end
    local hideList = {
        "WB_MainGame_C", "WB_MainGame_Board_Back_C",
        "WB_MainGame_HandCheck_C", "WB_MainGame_HandCheckButton_C",
        "WB_Choise_C", "WB_ChoiseSimple_C", "WB_MainGame_DrinkDeckBonus_C", "WB_PlayerAnimation_C",
        "WB_CommonDialogue_C", "WB_CommonDialogue_ForSearch_C", "WB_ApproachMessage_C",
        "WB_Common_OperateGuide_C", "WB_AutoSaveToast_C", "WB_RewardAcceptDialogue_C", "WB_ItemGet_C",
        -- 彻底屏蔽新号单机首次教学弹窗（「俄罗斯轮盘赌豪饮生存战」等）与单机规则提示！
        "WB_TutorialDialog_C", "WB_TutorialDialogButton_C", "WB_TipsList_C",
        "WB_MainGame_FamTrickHelpDialog_C", "WB_SoulTrickHelpDialog_C",
        "WB_MainGame_SelectGlassGuide_C", "WB_MainGame_CurrentFamRule_C", "WB_MainGame_SuggestFamRule_C",
        "WB_MainGame_BeforeStart_C", "WB_MainGame_BeforeStart_V2_C",
        "WB_MainGame_RountTurnCount_C", "WB_MainGame_StatusCheck_C", "WB_MainGame_StatusCheckButton_C",
        -- 彻底隐藏单机顶部字幕控件与单机自带 ESC 菜单（由联机专属零闪烁菜单接管！）
        "WB_SharedDialogue_C", "WB_MainGame_DialogueText_C", "WB_GameMenu_C",
    }
    if not Stage.escOpen then
        hideList[#hideList + 1] = "WB_Setting_C"
    end
    local removedModal = false
    for _, cn in ipairs(hideList) do
        local isPopup = (cn == "WB_TutorialDialog_C" or cn == "WB_TutorialDialogButton_C"
            or cn == "WB_TipsList_C" or cn == "WB_MainGame_FamTrickHelpDialog_C"
            or cn == "WB_SoulTrickHelpDialog_C" or cn == "WB_RewardAcceptDialogue_C"
            or cn == "WB_MainGame_BeforeStart_C" or cn == "WB_MainGame_BeforeStart_V2_C"
            or cn == "WB_GameMenu_C")
        for _, v in ipairs(FindAllOf(cn) or {}) do
            if nm(v) ~= cn and isValid(v) then
                pcall(function() v:SetVisibility(1) end)
                if isPopup then
                    local inv = false pcall(function() inv = v:IsInViewport() end)
                    if inv then removedModal = true end
                    pcall(function() v:RemoveFromParent() end)
                end
            end
        end
    end
    if removedModal and not Stage.escOpen then
        pcall(restoreGameAndUIInputMode)
    end
    for _, cn in ipairs({ "BP_BT0000_C", "BP_Drinker_Player_C" }) do
        for _, v in ipairs(FindAllOf(cn) or {}) do
            if nm(v) ~= cn and isValid(v) then
                pcall(function() v:SetActorHiddenInGame(true) end)
                pcall(function() v:SetActorTickEnabled(false) end)
            end
        end
    end
    -- 在选画大厅期间持续压制单机延迟刷出的 3 瓶酒、吊台与盲杯，彻底防止酒瓶冒进选画界面！
    if Stage.mode == "lobby" then
        for _, cn in ipairs({ "BP_DrinkBoard_C", "BP_Drink_C", "BP_Glass_C" }) do
            for _, v in ipairs(FindAllOf(cn) or {}) do
                if nm(v) ~= cn and isValid(v) then pcall(function() v:SetActorHiddenInGame(true) end) end
            end
        end
    end
    Stage.setGoddessVoiceMuted(true)
    Stage.setNativeGameMenuBlocked(true)
    Stage.setStageLevelLookSuppressed(true)
    local sub = instOf("BCS_MainGameSubsystem")
    if sub then pcall(function() sub:SetDialogueVisible(false) end) end
end

-- 联机模式专属无边框顶部字幕（彻底与单机女神台词隔离，永远不会被女神字幕劫持！）
function Stage.setDialogue(text)
    Stage.desiredDialogue = text or ""
    if isValid(Stage.ui.topSubtitle) then
        setLabelVis(Stage.ui.topSubtitle, (not Stage.escOpen) and Stage.desiredDialogue ~= "")
        setBtnText(Stage.ui.topSubtitle, Stage.desiredDialogue)
    end
end

function Stage.enforceDialogueLock()
    -- 保持单机女神字幕始终隐藏
    for _, cn in ipairs({ "WB_SharedDialogue_C", "WB_MainGame_DialogueText_C" }) do
        for _, v in ipairs(FindAllOf(cn) or {}) do
            if nm(v) ~= cn and isValid(v) then pcall(function() v:SetVisibility(1) end) end
        end
    end
    -- 压制任何由单机蓝图擅自弹出的原生 WB_GameMenu_C（杜绝与联机零闪烁菜单抢焦点/闪屏！）
    for _, gm in ipairs(FindAllOf("WB_GameMenu_C") or {}) do
        if nm(gm) ~= "WB_GameMenu_C" and isValid(gm) then
            pcall(function() gm:StopAllAnimations() end)
            pcall(function() gm:SetVisibility(1) end)
            pcall(function() gm:RemoveFromParent() end)
        end
    end
end

-- ============================================================
--  原版 3D 铁链小吊台（1~11 酒瓶） & 3D 盲杯（选走即拿离桌垫！） & 迷你 3D 黑板
-- ============================================================
getActiveTableGlasses = function()
    local list = {}
    for _, g in ipairs(FindAllOf("BP_Glass_C") or {}) do
        if nm(g) ~= "BP_Glass_C" and isValid(g) then
            local loc = nil pcall(function() loc = g:K2_GetActorLocation() end)
            if loc and loc.Z > 50 then list[#list + 1] = { g = g, x = loc.X } end
        end
    end
    table.sort(list, function(a, b) return a.x < b.x end)
    local res = {}
    for _, it in ipairs(list) do res[#res + 1] = it.g end
    return res
end

local function ensureThreeGlassesOnMat()
    local existing = getActiveTableGlasses()
    if #existing >= 3 then
        Stage.glasses3D = { existing[1], existing[2], existing[3] }
        return Stage.glasses3D
    end
    local gph = instOf("BP_GrassPlacementHandler_C")
    local sub = instOf("BCS_MainGameSubsystem")
    local placer = sub and sub.Bartender or nil
    if gph then
        for i = #existing + 1, 3 do
            local da = loadObj(DRINK_SLOTS[i])
            if da then pcall(function() gph:AddGlassToBoard(da, placer) end) end
        end
    end
    existing = getActiveTableGlasses()
    Stage.glasses3D = { existing[1], existing[2], existing[3] }
    return Stage.glasses3D
end

-- 严禁修改任何全局持久化 DA_Drink_* DataAsset 的 Alcohol / DefaultAlcohol！
-- （修改共享 UDataAsset 会常驻内存并污染同一进程内的单机模式酒度数！）
-- 吊台酒瓶直接覆写贴图与数字材质实例，盲杯保持扣盖(?)，325 冠军杯直接用 Update Text V2(325) 与数字材质实例，全程 0 写入原版数据资产！

local function getActiveTrayDrinks()
    local function scan()
        local list = {}
        for _, d in ipairs(FindAllOf("BP_Drink_C") or {}) do
            if isValid(d) and nm(d) ~= "BP_Drink_C" then
                local fn = "" pcall(function() fn = d:GetFullName() end)
                if not fn:find("Default__", 1, true) then
                    local loc = nil pcall(function() loc = d:K2_GetActorLocation() end)
                    if loc and loc.Z > 100 then list[#list + 1] = { d = d, x = loc.X } end
                end
            end
        end
        return list
    end
    local list = scan()
    if #list < 3 then
        local dph = instOf("BP_DrinkPlacementHandler_C")
        if isValid(dph) then pcall(function() dph:Place() end) end
        list = scan()
    end
    table.sort(list, function(a, b) return a.x < b.x end)
    local res = {}
    for _, it in ipairs(list) do res[#res + 1] = it.d end
    return res
end

local function applyDrinkNumberVisual(d, num)
    local matBase = loadObj("/Game/Bacchus/Art/Shared/BaseMaterial/BaseM_T2DArrayAnimation_RemovePostProcess_CustomDepth.BaseM_T2DArrayAnimation_RemovePostProcess_CustomDepth")
    local t2da = loadObj("/Game/Bacchus/Art/UI/Common/Number/T2DA_Number.T2DA_Number")
    local pSingle, pTens, pOnes = nil, nil, nil
    pcall(function() pSingle = d.SM_DrinkPlane end)
    pcall(function() pTens   = d.SM_DrinkPlane0 end)
    pcall(function() pOnes   = d.SM_DrinkPlane1 end)
    local dKey = nm(d)

    local function setDigitOnComp(comp, digit, tag, rx, scaleXZ)
        if not isValid(comp) then return end
        pcall(function() comp:SetVisibility(true, false) end)
        pcall(function() comp:SetHiddenInGame(false, false) end)
        if rx ~= nil then pcall(function() comp:K2_SetRelativeLocation({ X = rx, Y = 1.0, Z = 10.0 }, false, {}, true) end) end
        if scaleXZ ~= nil then pcall(function() comp:SetRelativeScale3D({ X = scaleXZ, Y = 0.10, Z = scaleXZ }) end) end
        local ck = dKey .. "_" .. tag
        local dmi = Stage.drinkNumMids[ck]
        if not isValid(dmi) and isValid(matBase) then
            local okD, created = pcall(function() return comp:CreateDynamicMaterialInstance(0, matBase, FName(tag)) end)
            if okD and isValid(created) then
                dmi = created
                Stage.drinkNumMids[ck] = dmi
            end
        end
        if isValid(dmi) then
            if isValid(t2da) then pcall(function() dmi:SetTextureParameterValue(FName("TextureArray"), t2da) end) end
            pcall(function() dmi:SetScalarParameterValue(FName("Index"), digit) end)
            pcall(function() comp:SetMaterial(0, dmi) end)
        end
    end

    if num < 10 then
        if isValid(pTens) then pcall(function() pTens:SetVisibility(false, false); pTens:SetHiddenInGame(true, false) end) end
        if isValid(pOnes) then pcall(function() pOnes:SetVisibility(false, false); pOnes:SetHiddenInGame(true, false) end) end
        setDigitOnComp(pSingle, num, "DrinkNum1", 0.0, 0.07)
    else
        if isValid(pSingle) then pcall(function() pSingle:SetVisibility(false, false); pSingle:SetHiddenInGame(true, false) end) end
        setDigitOnComp(pTens, math.floor(num / 10), "DrinkNumTens", -2.7, 0.058)
        setDigitOnComp(pOnes, num % 10,             "DrinkNumOnes",  2.7, 0.058)
    end
end

local function applyTrayBottleVisual(d, val)
    if not isValid(d) then return end
    local v = math.max(1, math.min(11, math.floor(tonumber(val) or 1)))
    local cfg = BOTTLE_BY_VALUE[v] or BOTTLE_BY_VALUE[1]
    local tex = loadObj(cfg.tex)

    pcall(function() d:SetActorHiddenInGame(false) end)
    -- 仅关闭本关卡临时酒瓶 Actor 的碰撞（防悬停重置数字），绝不修改共享 d.DrinkData (DA_Drink_*)，彻底避免污染单机酒度数！
    pcall(function() d:SetActorEnableCollision(false) end)
    local plane = nil pcall(function() plane = d.Plane end)
    if isValid(plane) and isValid(tex) then
        pcall(function() plane:SetVisibility(true, false); plane:SetHiddenInGame(false, false) end)
        local m = nil pcall(function() m = plane:GetMaterial(0) end)
        local okSet = false
        if isValid(m) then okSet = pcall(function() m:SetTextureParameterValue(FName("Texture"), tex) end) end
        if not okSet then
            local baseMat = loadObj("/Game/Bacchus/Art/Shared/BaseMaterial/BaseM_UnLitMasked_RemovePostProcess.BaseM_UnLitMasked_RemovePostProcess")
            if isValid(baseMat) then
                local okD, dmi = pcall(function() return plane:CreateDynamicMaterialInstance(0, baseMat, FName("BottleTex_" .. v)) end)
                if okD and isValid(dmi) then
                    pcall(function() dmi:SetTextureParameterValue(FName("Texture"), tex) end)
                    pcall(function() plane:SetMaterial(0, dmi) end)
                end
            end
        end
    end
    local aura = nil pcall(function() aura = d.Plane1 end)
    if isValid(aura) then pcall(function() aura:SetVisibility(false, false) end) end
    applyDrinkNumberVisual(d, v)
end

local function hideAllDrinksAndTray()
    Stage.trayReapplyVals = nil
    Stage.trayReapplyFrames = 0
    local db = instOf("BP_DrinkBoard_C")
    if db then pcall(function() db:Hide() end) end
    for _, d in ipairs(FindAllOf("BP_Drink_C") or {}) do
        if nm(d) ~= "BP_Drink_C" and isValid(d) then pcall(function() d:SetActorHiddenInGame(true) end) end
    end
end

function Stage.show3DBottlesOnTray(values)
    for _, g in ipairs(getActiveTableGlasses()) do
        if isValid(g) then pcall(function() g:SetActorHiddenInGame(true) end) end
    end
    local db = instOf("BP_DrinkBoard_C")
    if db then
        pcall(function() db:SetActorHiddenInGame(false) end)
        pcall(function() db:Show() end)
    end
    local snapVals = { values[1], values[2], values[3] }
    local ds = getActiveTrayDrinks()
    for i = 1, math.min(3, #ds) do applyTrayBottleVisual(ds[i], snapVals[i]) end
    Stage.trayReapplyVals = snapVals
    Stage.trayReapplyFrames = 16
end

-- 实时 3D 投影计算 3 个盲杯在视口中的精准命中框（兼容任意分辨率与 DPI 缩放！）
local CUP_WORLD_XS = { -26, 0, 26 }
local function getLogicalViewportWH()
    local pc = FindFirstOf("PlayerController")
    local wll = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    if isValid(pc) and isValid(wll) then
        local okS, sz = pcall(function() return wll:GetViewportSize(pc) end)
        local okD, dpi = pcall(function() return wll:GetViewportScale(pc) end)
        if not (okD and dpi and dpi > 0.1) then dpi = 1.0 end
        if okS and sz and sz.X and sz.Y and sz.X > 300 and sz.Y > 200 then
            local lw = math.max(1280, math.min(3840, sz.X / dpi))
            local lh = math.max(720,  math.min(1600, sz.Y / dpi))
            return lw, lh
        end
    end
    return 1920, 1080
end

local function getMouseViewportXY()
    local pc = FindFirstOf("PlayerController")
    local wll = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    if not (isValid(pc) and isValid(wll)) then return nil, nil, nil, 1.0 end
    local okM, pos = pcall(function() return wll:GetMousePositionOnViewport(pc) end)
    local okD, dpi = pcall(function() return wll:GetViewportScale(pc) end)
    if not (okD and dpi and dpi > 0.1) then dpi = 1.0 end
    if okM and pos and pos.X and pos.Y then return pos.X, pos.Y, pc, dpi end
    return nil, nil, pc, dpi
end

local function findHoveredCupIdx()
    local S = Stage.S
    if not (Stage.active and Stage.mode == "match" and S and not Stage.escOpen and not Stage.mamboPause) then return nil end
    if S.activeSeat ~= Stage.mySeat or (S.phase ~= "pick" and S.phase ~= "man_cup") then return nil end
    local mx, my, pc, dpi = getMouseViewportXY()
    if not (mx and my and isValid(pc)) then return nil end

    local bestIdx, bestDist = nil, 99999
    for i = 1, 3 do
        local cup = S.cups[i]
        local eligible = cup and (S.phase == "man_cup" or cup.takenBy == nil)
        if eligible then
            local spTop, spBot = { X = 0, Y = 0 }, { X = 0, Y = 0 }
            local ok1 = pcall(function() pc:ProjectWorldLocationToScreen({ X = CUP_WORLD_XS[i], Y = -140, Z = 164 }, spTop, false) end)
            local ok2 = pcall(function() pc:ProjectWorldLocationToScreen({ X = CUP_WORLD_XS[i], Y = -140, Z = 138 }, spBot, false) end)
            if ok1 and ok2 and spTop.X and spBot.Y and spTop.X > 0 and spBot.Y > 0 then
                local cx = ((spTop.X + spBot.X) * 0.5) / dpi
                local y1 = (spTop.Y / dpi) - 36
                local y2 = (spBot.Y / dpi) + 32
                local dx = math.abs(mx - cx)
                if dx <= 92 and my >= y1 and my <= y2 then
                    if dx < bestDist then bestDist = dx; bestIdx = i end
                end
            end
        end
    end
    return bestIdx
end

-- 选杯阶段悬停 3D 盲杯时微微浮起（Z=141 → 145.5），给出即时的单机手感反馈！
function Stage.stepCupHover()
    if not (Stage.active and Stage.mode == "match" and Stage.S and not Stage.escOpen and not Stage.mamboPause) then return end
    local S = Stage.S
    if S.phase ~= "pick" and S.phase ~= "man_cup" then
        Stage.hoveredCupIdx = nil
        return
    end
    local hIdx = findHoveredCupIdx()
    if hIdx == Stage.hoveredCupIdx then return end
    Stage.hoveredCupIdx = hIdx
    local gs = Stage.glasses3D
    if not (gs and #gs >= 3) then return end
    for i = 1, 3 do
        local g = gs[i]
        local cup = S.cups[i]
        if isValid(g) and cup and not (S.phase == "pick" and cup.takenBy ~= nil) then
            local targetZ = (i == hIdx) and 145.5 or 141.0
            pcall(function() g:K2_SetActorLocation({ X = CUP_WORLD_XS[i], Y = -140, Z = targetZ }, false, {}, true) end)
        end
    end
end

-- hideTaken: 选杯阶段为 true → 只要杯子被任何人选走，该 3D 杯子立刻从桌垫拿走消失（对齐单机！）
function Stage.sync3DGlasses(cups, peekedCups, revealAll, hideTaken)
    hideAllDrinksAndTray()
    local gs = ensureThreeGlassesOnMat()
    for i = 1, 3 do
        local g = gs[i]
        local cup = cups[i]
        if isValid(g) and cup then
            -- 若之前展示过 325 冠军杯，隐藏第三位数平面并恢复原始局部变换！
            local wp = nil pcall(function() wp = g.WideNumberTensPlane end)
            if isValid(wp) then
                pcall(function() wp:SetVisibility(false, false); wp:SetHiddenInGame(true, false) end)
            end
            local orig = Stage.glassOrigDigits[i]
            if orig then
                for _, pn in ipairs({ "SM_DrinkPlane0", "SM_DrinkPlane1" }) do
                    local ok, c = pcall(function() return g[pn] end)
                    if ok and isValid(c) and orig[pn] then
                        pcall(function() c:K2_SetRelativeLocation(orig[pn].loc, false, {}, true) end)
                        pcall(function() c:SetRelativeScale3D(orig[pn].sc) end)
                    end
                end
            end

            local takenAway = (hideTaken == true) and (cup.takenBy ~= nil)
            if takenAway then
                pcall(function() g:SetActorHiddenInGame(true) end)
            else
                pcall(function() g:SetActorHiddenInGame(false) end)
                local targetZ = (Stage.hoveredCupIdx == i and (Stage.S and (Stage.S.phase == "pick" or Stage.S.phase == "man_cup"))) and 145.5 or 141.0
                pcall(function() g:K2_SetActorLocation({ X = CUP_WORLD_XS[i], Y = -140, Z = targetZ }, false, {}, true) end)
                -- 绝不篡改任何共享 DA_Drink_* 资产；联机盲杯保持扣盖显示「?」！
                pcall(function() g:CloseFromPlayer() end)
            end
        end
    end
end

-- 整场结束演出：场上正中央只留 1 只盲酒杯，上方以原版金色手绘数字向所有人亮出「325」！
function Stage.showWinner325Glass()
    hideAllDrinksAndTray()
    local gs = ensureThreeGlassesOnMat()
    if #gs < 2 then return end

    -- 隐藏左右两杯，只留正中 1 只酒杯
    if isValid(gs[1]) then pcall(function() gs[1]:SetActorHiddenInGame(true) end) end
    if isValid(gs[3]) then pcall(function() gs[3]:SetActorHiddenInGame(true) end) end

    local g = gs[2]
    if not isValid(g) then return end
    pcall(function() g:SetActorHiddenInGame(false) end)
    pcall(function() g:K2_SetActorLocation({ X = 0.0, Y = -140.0, Z = 141.0 }, false, {}, true) end)

    -- 首次保存该杯数字平面的原始位置和缩放，以便下一局恢复
    if not Stage.glassOrigDigits[2] then
        Stage.glassOrigDigits[2] = {}
        for _, pn in ipairs({ "SM_DrinkPlane0", "SM_DrinkPlane1" }) do
            local ok, c = pcall(function() return g[pn] end)
            if ok and isValid(c) then
                local rl, rs = nil, nil
                pcall(function() rl = c.RelativeLocation end)
                pcall(function() rs = c.RelativeScale3D end)
                if rl and rs then
                    Stage.glassOrigDigits[2][pn] = {
                        loc = { X = rl.X, Y = rl.Y, Z = rl.Z },
                        sc  = { X = rs.X, Y = rs.Y, Z = rs.Z },
                    }
                end
            end
        end
    end

    -- 1. 直接调用原版 OpenToPlayer + Update Text V2(325)（0 写入任何 DA_Drink_* 全局资产！）
    pcall(function() g:OpenToPlayer(false, nil) end)
    pcall(function() g["Update Text V2"](g, 325) end)

    -- 2. 若原生 Update Text V2(325) 未自动创建第 3 位数平面 WideNumberTensPlane，则调用原生 C++ ApplyWideNumber 生成之！
    local p0, p1, pm, m0, m1, mm = nil, nil, nil, nil, nil, nil
    pcall(function() p0 = g.SM_DrinkPlane0; p1 = g.SM_DrinkPlane1 end)
    pcall(function() m0 = g["NumberMaterial 0"]; m1 = g["NumberMaterial 1"] end)
    pcall(function() pm = g.WideNumberTensPlane; mm = g.WideNumberTensMaterial end)
    if not isValid(pm) and isValid(p0) and isValid(p1) then
        pcall(function() g:ApplyWideNumber(p0, p1, m0, m1, 325, false) end)
        pcall(function() pm = g.WideNumberTensPlane; mm = g.WideNumberTensMaterial end)
    end
    if not isValid(pm) and isValid(p0) and isValid(p1) then
        -- 兜底：若 ApplyWideNumber 仅对负数两位（-XX）动态创建第三位数平面，则先用 -25 生成再覆写数字索引为 3 / 2 / 5！
        pcall(function() g:ApplyWideNumber(p0, p1, m0, m1, -25, false) end)
        pcall(function() pm = g.WideNumberTensPlane; mm = g.WideNumberTensMaterial end)
    end

    -- 3. 确保 3 个原版金色数字平面精准显示「3」「2」「5」并水平居中对齐！
    if isValid(p0) and isValid(pm) and isValid(p1) then
        local refLoc = nil pcall(function() refLoc = pm.RelativeLocation end)
        local baseY = refLoc and refLoc.Y or 0.0
        local baseZ = refLoc and refLoc.Z or 22.0
        local spacing = 7.0
        local l0, l1 = nil, nil
        pcall(function() l0 = p0.RelativeLocation end)
        pcall(function() l1 = p1.RelativeLocation end)
        if l0 and l1 and math.abs(l1.X - l0.X) > 4.0 then
            spacing = math.abs(l1.X - l0.X) * 0.5
        end
        local slots = {
            { comp = p0, mat = m0, digit = 3, x = -spacing },
            { comp = pm, mat = mm, digit = 2, x =  0.0     },
            { comp = p1, mat = m1, digit = 5, x =  spacing },
        }
        for _, it in ipairs(slots) do
            pcall(function() it.comp:SetVisibility(true, false); it.comp:SetHiddenInGame(false, false) end)
            pcall(function() it.comp:K2_SetRelativeLocation({ X = it.x, Y = baseY, Z = baseZ }, false, {}, true) end)
            local dm = isValid(it.mat) and it.mat or nil
            if not dm then pcall(function() dm = it.comp:GetMaterial(0) end) end
            if isValid(dm) then pcall(function() dm:SetScalarParameterValue(FName("Index"), it.digit) end) end
        end
        L(string.format("showWinner325Glass OK: 3 planes aligned (spacing=%.2f, Y=%.2f, Z=%.2f)", spacing, baseY, baseZ))
    else
        L("showWinner325Glass WARN: missing plane p0=" .. tostring(isValid(p0)) .. " pm=" .. tostring(isValid(pm)) .. " p1=" .. tostring(isValid(p1)))
    end
end

-- 原版单机醉酒度 3D 黑板（缩小放右下角，只记录当前玩家）
local function findRealBoard()
    for _, v in ipairs(FindAllOf("BP_Board_C") or {}) do
        if isValid(v) and nm(v) ~= "BP_Board_C" then
            local fn = "" pcall(function() fn = v:GetFullName() end)
            if not fn:find("Default__", 1, true) then return v end
        end
    end
    return nil
end

function Stage.hideSelfScoreBoard()
    local b = findRealBoard()
    if isValid(b) then pcall(function() b:SetActorHiddenInGame(true) end) end
end

function Stage.syncSelfScoreBoard(p)
    local b = findRealBoard()
    if not isValid(b) then return end
    if not p then pcall(function() b:SetActorHiddenInGame(true) end); return end

    pcall(function() b:SetActorHiddenInGame(false) end)
    for _, cn in ipairs({
        "LabelWidget", "LiquidMesh_Left", "LiquidMesh_Right",
        "SM_BoardTube_Left", "SM_BoardTube_Right",
        "EyeMesh_Left", "EyeMesh_Center", "EyeMesh_Right",
        "EyeHalo_Left", "EyeHalo_Center", "EyeHalo_Right",
    }) do
        local ok, c = pcall(function() return b[cn] end)
        if ok and isValid(c) then
            pcall(function() c:SetVisibility(false, true); c:SetHiddenInGame(true, true) end)
        end
    end
    pcall(function() b:SetActorScale3D({ X = 0.47, Y = 0.47, Z = 0.47 }) end)
    pcall(function() b:K2_SetActorLocation({ X = 80.0, Y = -114.0, Z = 135.5 }, false, {}, true) end)
    pcall(function() b:K2_SetActorRotation({ Pitch = 0.0, Yaw = 16.0, Roll = 0.0 }, true) end)

    for _, bw in ipairs(FindAllOf("WB_MainGame_Board_C") or {}) do
        local fn = "" pcall(function() fn = bw:GetFullName() end)
        if isValid(bw) and not fn:find("Default__", 1, true) then
            pcall(function() bw:SetVisibility(0) end)
            local root = nil pcall(function() root = bw.WidgetTree and bw.WidgetTree.RootWidget end)
            if isValid(root) then
                for _, hideName in ipairs({ "SizeBox_0", "Spacer", "Image_55", "Spacer_1" }) do
                    local node = findNamed(root, hideName, 0)
                    if isValid(node) then pcall(function() node:SetVisibility(1) end) end
                end
            end
            local sp = nil pcall(function() sp = bw.Score_Player end)
            if isValid(sp) then
                pcall(function() sp:SetVisibility(0) end)
                local ftName  = makeFT("YOU")
                local ftScore = makeFT(tostring(p.score or 0))
                local ftMax   = makeFT(tostring(Rules.CFG.BustLimit))
                if ftName  then pcall(function() sp.TextBlock_Name:SetText(ftName) end) end
                if ftScore then pcall(function() sp.TextBlock_Score:SetText(ftScore) end) end
                if ftMax   then pcall(function() sp.TextBlock_MAX:SetText(ftMax) end) end
                local scCol = p.busted
                    and { SpecifiedColor = { R = 1.0, G = 0.25, B = 0.25, A = 1.0 }, ColorUseRule = 0 }
                    or  { SpecifiedColor = { R = 0.98, G = 0.95, B = 0.90, A = 1.0 }, ColorUseRule = 0 }
                pcall(function() sp.TextBlock_Score:SetColorAndOpacity(scCol) end)
            end
        end
    end
end

-- ============================================================
--  轻量 UMG 工具 + 出牌演出动画
-- ============================================================
local function spawnW(pc, lib, classPath, x, y, w, h, z)
    local c = loadObj(classPath)
    if not c then return nil end
    local ok, wid = pcall(function() return lib:Create(pc, c, pc) end)
    if not (ok and isValid(wid)) then return nil end
    Stage.ui.all[#Stage.ui.all + 1] = wid
    _G.PvpStageWidgets[#_G.PvpStageWidgets + 1] = wid
    pcall(function() wid:AddToViewport(z or 500) end)
    pcall(function() wid:SetVisibility(0) end)
    pcall(function() wid:SetRenderOpacity(1.0) end)
    if x and y then pcall(function() wid:SetPositionInViewport({ X = x, Y = y }, false) end) end
    if w and h then pcall(function() wid:SetDesiredSizeInViewport({ X = w, Y = h }) end) end
    return wid
end

-- （setBtnText / setVis / setOpacity 已前置定义在文件顶部）

local function makeBorderlessLabel(btn, keepInteractive)
    if not isValid(btn) then return end
    if not keepInteractive then
        pcall(function() btn:SetVisibility(3) end) -- 根控件一并设 HitTestInvisible，绝不遮挡手牌/按钮点击！
    end
    local root = nil pcall(function() root = btn.WidgetTree and btn.WidgetTree.RootWidget end)
    if not isValid(root) then return end
    local nb = findNamed(root, "NavButton", 0)
    if isValid(nb) then
        if not keepInteractive then
            pcall(function() nb:SetVisibility(3) end) -- HitTestInvisible：纯展示文字不拦截点击！
        end
        pcall(function() nb:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }) end)
        pcall(function()
            nb.WidgetStyle.Normal.DrawAs = 0
            nb.WidgetStyle.Hovered.DrawAs = 0
            nb.WidgetStyle.Pressed.DrawAs = 0
        end)
    end
    local nt = findNamed(root, "NavText", 0)
    if isValid(nt) then
        pcall(function() nt:SetColorAndOpacity({ SpecifiedColor = { R = 1.0, G = 0.96, B = 0.90, A = 1.0 }, ColorUseRule = 0 }) end)
        pcall(function() nt:SetShadowOffset({ X = 2.0, Y = 2.0 }) end)
        pcall(function() nt:SetShadowColorAndOpacity({ R = 0.0, G = 0.0, B = 0.0, A = 0.95 }) end)
    end
end

local function regZone(tag, x, y, w, h, layer, onClick)
    local z = { tag = tag, x = x, y = y, w = w, h = h, layer = layer or "main", visible = true, onClick = onClick }
    Stage.clickZones[#Stage.clickZones + 1] = z
    return z
end

-- ============================================================
--  复用单机原版 ESC 菜单（WB_GameMenu_C）—— 彻底修好多次按 ESC 失效！
-- ============================================================
local function setUINavMouseFreeMode(enable)
    local uinav = instOf("UINavPCComponent")
    if not uinav then return end
    if enable then
        if _G.PvpSavedUINavAutoHide == nil then
            local orig = 0
            pcall(function() orig = uinav.AutoHideMouse end)
            _G.PvpSavedUINavAutoHide = orig
        end
        pcall(function() uinav.AutoHideMouse = 0 end)       -- EAutoHideMouse::Never，禁止按键隐藏/居中锁鼠标！
        pcall(function() uinav.CurrentInputType = 2 end)    -- EInputType::Mouse
        pcall(function() uinav:SetAllowAllMenuInput(false) end)
        pcall(function() uinav:SetShowMouseCursor(true) end)
    else
        if _G.PvpSavedUINavAutoHide ~= nil then
            pcall(function() uinav.AutoHideMouse = _G.PvpSavedUINavAutoHide end)
        end
        pcall(function() uinav:SetAllowAllMenuInput(true) end)
    end
end

local function restoreGameAndUIInputMode()
    local pc = FindFirstOf("PlayerController")
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    if isValid(pc) then
        pcall(function() pc.bShowMouseCursor = true end)
        pcall(function() pc.bEnableClickEvents = true end)
        pcall(function() pc.bEnableMouseOverEvents = true end)
        if isValid(lib) then
            pcall(function() lib:SetInputMode_GameAndUIEx(pc, nil, 0, false) end)
        end
    end
    local uinav = instOf("UINavPCComponent")
    if uinav then
        pcall(function() uinav.AutoHideMouse = 0 end)
        pcall(function() uinav.CurrentInputType = 2 end)
        pcall(function() uinav:SetShowMouseCursor(true) end)
    end
end

-- ============================================================
--  零闪烁原生风格联机 ESC 菜单（引擎级屏蔽单机 WB_GameMenu_C，纯静态被动控件零动画冲突！）
-- ============================================================
function Stage.setNativeGameMenuBlocked(block)
    local uss = instOf("BCS_UserSettingsSubsystem")
    if not uss then return end
    if block then
        pcall(function() uss:AddGameMenuBlock(FName("PUKEYPvP")) end)
    else
        pcall(function() uss:RemoveGameMenuBlock(FName("PUKEYPvP")) end)
    end
end

-- 屏蔽单机存档进度继承过来的阶段后处理（如第四阶段屏幕边缘马赛克/噪点），退出联机时 100% 复原不影响单机！
function Stage.setStageLevelLookSuppressed(suppress)
    local lls = instOf("BCS_LevelLookSubsystem")
    if lls then
        if suppress then
            pcall(function() lls:SetPresentationLevelOverride(1) end)
            local ppc = nil pcall(function() ppc = lls.PostProcessComponent end)
            if isValid(ppc) then
                pcall(function() ppc.bEnabled = false end)
                pcall(function() ppc.BlendWeight = 0.0 end)
            end
        else
            pcall(function() lls:SetPresentationLevelOverride(0) end)
            local ppc = nil pcall(function() ppc = lls.PostProcessComponent end)
            if isValid(ppc) then
                pcall(function() ppc.bEnabled = true end)
                pcall(function() ppc.BlendWeight = 1.0 end)
            end
            pcall(function() lls:Refresh() end)
        end
    end
    if suppress then
        local cse = instOf("BCS_ChobiScreenEffectSubsystem")
        if cse then
            local aw = nil pcall(function() aw = cse.ActiveWidget end)
            if isValid(aw) then pcall(function() aw:SetVisibility(1) end) end
        end
    end
end

function Stage.isNativeSettingOpen()
    local uss = instOf("BCS_UserSettingsSubsystem")
    if uss then
        local ok, open = pcall(function() return uss:IsSettingMenuOpen() end)
        if ok and open == true then return true end
    end
    for _, sw in ipairs(FindAllOf("WB_Setting_C") or {}) do
        if nm(sw) ~= "WB_Setting_C" and isValid(sw) then
            local vis = 1 pcall(function() vis = sw:GetVisibility() end)
            if vis == 0 or vis == 4 then return true end
        end
    end
    return false
end

function Stage.actionOpenSettings()
    local pc = FindFirstOf("PlayerController")
    local uss = instOf("BCS_UserSettingsSubsystem")
    if isValid(pc) and uss then
        setUINavMouseFreeMode(false)
        local ok = pcall(function() uss:OpenSettingMenu(pc, false) end)
        L("OpenSettingMenu invoked ok=" .. tostring(ok))
        Stage.wasSettingOpen = Stage.isNativeSettingOpen()
        Stage.renderEscMenu()
    end
end

function Stage.actionQuitGame()
    setUINavMouseFreeMode(false)
    Stage.setStageLevelLookSuppressed(false)
    Stage.setNativeGameMenuBlocked(false)
    Stage.setVoiceBgmDucking(false)
    Net.leave()
    Stage.stopMamboPause()
    Stage.restoreGlobalAudio()
    local pc = FindFirstOf("PlayerController")
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if isValid(pc) and isValid(ksl) then
        pcall(function() ksl:QuitGame(pc, pc, 0, false) end)
    end
end

function Stage.renderEscMenu()
    local settingOpen = Stage.escOpen and Stage.isNativeSettingOpen() or false
    local show = Stage.escOpen and (not settingOpen)
    local inMatch = (Stage.mode == "match")
    local logW, logH = getLogicalViewportWH()
    local cx = math.floor(logW * 0.5)
    local btnX = cx - 180

    setVis(Stage.ui.escDim, show)
    if show and isValid(Stage.ui.escTitle) then
        pcall(function() Stage.ui.escTitle:SetPositionInViewport({ X = cx - 200, Y = math.floor(logH * 0.5 - 265) }, false) end)
    end
    setLabelVis(Stage.ui.escTitle, show)

    local rows = {
        { w = Stage.ui.btnEscResume,  z = Stage.ui.zEscResume,  vis = show },
        { w = Stage.ui.btnEscLobby,   z = Stage.ui.zEscLobby,   vis = show and inMatch },
        { w = Stage.ui.btnEscSetting, z = Stage.ui.zEscSetting, vis = show },
        { w = Stage.ui.btnEscTitle,   z = Stage.ui.zEscTitle,   vis = show },
        { w = Stage.ui.btnEscQuit,    z = Stage.ui.zEscQuit,    vis = show },
    }
    local stepY = 76
    local visCnt = inMatch and 5 or 4
    local startY = math.floor(logH * 0.5 - (visCnt * stepY - 18) * 0.5 + 16)
    local idx = 0
    for _, r in ipairs(rows) do
        if r.vis then
            local y = startY + idx * stepY
            idx = idx + 1
            if isValid(r.w) then
                pcall(function() r.w:SetPositionInViewport({ X = btnX, Y = y }, false) end)
                setVis(r.w, true)
                setOpacity(r.w, 1.0)
            end
            if r.z then
                r.z.x = btnX; r.z.y = y; r.z.w = 360; r.z.h = 58
                r.z.visible = true
            end
        else
            setVis(r.w, false)
            if r.z then r.z.visible = false end
        end
    end
end

-- 处理按钮悬停检测（通过 Unreal 原生 Slate IsHovered 精准命中！）
local function isBtnHovered(btn)
    if not isValid(btn) then return false end
    local h = false
    pcall(function() h = btn:IsHovered() end)
    if h then return true end
    local root = nil pcall(function() root = btn.WidgetTree and btn.WidgetTree.RootWidget end)
    if isValid(root) then
        local nb = findNamed(root, "NavButton", 0)
        if isValid(nb) then pcall(function() h = nb:IsHovered() end) end
    end
    return h == true
end

function Stage.handleNativeEscMenuClick()
    if not Stage.escOpen then return false end
    if Stage.isNativeSettingOpen() then return true end
    if (os.clock() - (Stage.escOpenedAt or 0)) < 0.22 then return true end
    if isBtnHovered(Stage.ui.btnEscResume) then
        Stage.toggleEscMenu(false, "click_resume")
        return true
    elseif Stage.mode == "match" and isBtnHovered(Stage.ui.btnEscLobby) then
        Stage.toggleEscMenu(false, "click_lobby")
        Stage.actionRestart()
        return true
    elseif isBtnHovered(Stage.ui.btnEscSetting) then
        Stage.actionOpenSettings()
        return true
    elseif isBtnHovered(Stage.ui.btnEscTitle) then
        Stage.actionReturnTitle()
        return true
    elseif isBtnHovered(Stage.ui.btnEscQuit) then
        Stage.actionQuitGame()
        return true
    end
    return false
end

-- ============================================================
--  出牌演出动画（飞向桌中央放大定格再消散 + 原版 SE）
-- ============================================================
function Stage.triggerCardAnim(seat, cardDef)
    if not (cardDef and isValid(Stage.ui.castCard)) then return end
    if Stage.mamboPause then return end
    applyCardWidgetVisual(Stage.ui.castCard, cardDef)
    local sx, sy = 890, 960
    local oppL, oppR = Stage.getOpponentPlayers()
    if oppL and seat == oppL.seat then sx, sy = 320, 480
    elseif oppR and seat == oppR.seat then sx, sy = 1480, 480 end

    Stage.cardAnim = {
        seat = seat, def = cardDef,
        t = 0.0, dur = 0.78,
        sx = sx, sy = sy, ex = 855, ey = 320,
        vanished = false,
    }
    setVis(Stage.ui.castCard, true)
    setOpacity(Stage.ui.castCard, 1.0)
    playSE(cardDef.se or "/Game/Bacchus/Audio/SE/TakeTrickCard.TakeTrickCard", 0.95)
end

function Stage.stepCardAnim(dt)
    local a = Stage.cardAnim
    if not a then return end
    if Stage.mamboPause then Stage.cardAnim = nil; return end
    a.t = a.t + dt
    local cw = Stage.ui.castCard
    if not isValid(cw) then Stage.cardAnim = nil; return end
    if a.t >= a.dur then setVis(cw, false); Stage.cardAnim = nil; return end

    local x, y, w, h, op
    if a.t < 0.22 then
        local u = a.t / 0.22
        local e = 1.0 - (1.0 - u) * (1.0 - u) * (1.0 - u)
        x = a.sx + (a.ex - a.sx) * e; y = a.sy + (a.ey - a.sy) * e
        w = 104 + (204 - 104) * e; h = w * 1.74; op = 0.4 + 0.6 * e
    elseif a.t < 0.56 then
        local p = math.sin((a.t - 0.22) * 14.0) * 5.0
        w = 204 + p; h = w * 1.74; x = a.ex - p * 0.5; y = a.ey - p * 0.7; op = 1.0
    else
        if not a.vanished then
            a.vanished = true
            playSE("/Game/Bacchus/Audio/SE/TrickCardVanish.TrickCardVanish", 0.55)
        end
        local u = (a.t - 0.56) / (a.dur - 0.56)
        w = 204 + 24 * u; h = w * 1.74; x = a.ex - 12 * u; y = a.ey - 45 * u; op = math.max(0.0, 1.0 - u)
    end
    pcall(function() cw:SetPositionInViewport({ X = x, Y = y }, false) end)
    pcall(function() cw:SetDesiredSizeInViewport({ X = w, Y = h }) end)
    setOpacity(cw, op)
end

-- ============================================================
--  构建极简原生 UI（无选杯灰按钮、无查看手牌按钮、左上角挂载原版 [≡ ESC] 图标）
-- ============================================================
function Stage.buildUI()
    local pc = FindFirstOf("PlayerController")
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    if not (isValid(pc) and isValid(lib)) then return false end

    Stage.destroyWidgets()
    Stage.prepareNative3DStage()
    Stage.loadArtGallery()
    Stage.loadCardTextures()

    local BTN     = "/Game/Bacchus/Art/UI/UINav/WB_UINavButton_Text.WB_UINavButton_Text_C"
    local CARD    = "/Game/Bacchus/Art/UI/MainGame/BeforeStart/WB_MainGame_SkillCard.WB_MainGame_SkillCard_C"
    local ESC_ICO = "/Game/Bacchus/Art/UI/GameMenu/WB_GameMenu_OpenButton.WB_GameMenu_OpenButton_C"

    -- 左上角：原版单机同款 [≡ ESC] 菜单图标（点击或按 ESC 呼出原版菜单）
    Stage.ui.btnEscIcon = spawnW(pc, lib, ESC_ICO, 28, 22, 118, 56, 650)
    Stage.ui.zEscIcon = regZone("esc_icon", 22, 16, 132, 68, "main", function() Stage.toggleEscMenu() end)

    -- 顶部联机专属无边框字幕（彻底与单机女神字幕解耦，绝不串台词！）
    Stage.ui.topSubtitle = spawnW(pc, lib, BTN, 180, 62, 1560, 56, 650)
    makeBorderlessLabel(Stage.ui.topSubtitle)
    setVis(Stage.ui.topSubtitle, false)

    -- ========== 大厅 UI ==========
    Stage.ui.lobbyFrameZones = {}
    local fZoneXs = { 170, 725, 1280 }
    for i = 1, 3 do
        Stage.ui.lobbyFrameZones[i] = regZone("lobby_frame_" .. i, fZoneXs[i], 230, 470, 480, "main", function() Stage.lobbyPickFrame(i) end)
    end
    Stage.ui.btnPrevArt = spawnW(pc, lib, BTN, 46, 445, 92, 92, 630)
    setBtnText(Stage.ui.btnPrevArt, "◀")
    Stage.ui.zPrevArt = regZone("prev_art", 46, 445, 92, 92, "main", function() Stage.lobbyStepArt(-1) end)

    Stage.ui.btnNextArt = spawnW(pc, lib, BTN, 1782, 445, 92, 92, 630)
    setBtnText(Stage.ui.btnNextArt, "▶")
    Stage.ui.zNextArt = regZone("next_art", 1782, 445, 92, 92, "main", function() Stage.lobbyStepArt(1) end)

    -- 选画界面中央下方的无边框肖像介绍（显示当前画作名称）
    Stage.ui.lobbyArtTitle = spawnW(pc, lib, BTN, 560, 742, 800, 52, 630)
    makeBorderlessLabel(Stage.ui.lobbyArtTitle)
    setVis(Stage.ui.lobbyArtTitle, false)

    -- 大厅底部操作条：邀请好友 | 准备 / 单人练习 | 粘贴进房
    Stage.ui.btnInvite = spawnW(pc, lib, BTN, 470, 815, 250, 62, 630)
    setBtnText(Stage.ui.btnInvite, "邀请好友")
    -- 注：btnInvite 仅由真实 Unreal Slate UButton::IsPressed() 触发，不走全局 RegisterKeyBind/clickZones，
    -- 彻底避免 Steam 邀请覆盖层打开时左键点「邀请/×」穿透触发游戏底层点击导致邀请界面反复弹出！
    Stage.ui.zInvite = { visible = false }

    Stage.ui.btnReady = spawnW(pc, lib, BTN, 760, 815, 400, 62, 630)
    setBtnText(Stage.ui.btnReady, "单人练习 (AI)")
    Stage.ui.zReady = regZone("lobby_ready", 760, 815, 400, 62, "main", function() Stage.lobbyStartMatch() end)

    Stage.ui.btnJoinClip = spawnW(pc, lib, BTN, 1200, 815, 250, 62, 630)
    setBtnText(Stage.ui.btnJoinClip, "粘贴进房")
    Stage.ui.zJoinClip = regZone("lobby_join_clip", 1200, 815, 250, 62, "main", function() Stage.lobbyJoinClipboard() end)

    -- ========== 对局 UI：无边框玩家名 + 3 个隐形 3D 盲杯热区（无灰按钮！） ==========
    Stage.ui.opp2Name = spawnW(pc, lib, BTN, 220, 266, 320, 48, 560)
    makeBorderlessLabel(Stage.ui.opp2Name)

    Stage.ui.opp3Name = spawnW(pc, lib, BTN, 1380, 266, 320, 48, 560)
    makeBorderlessLabel(Stage.ui.opp3Name)

    Stage.ui.cupZones = {}
    local cupCenterXs = { 762, 960, 1158 }
    for i = 1, 3 do
        local cx = cupCenterXs[i]
        local z = regZone("cup_" .. i, cx - 78, 650, 156, 310, "main", function() Stage.actionCup(i) end)
        z.visible = false
        Stage.ui.cupZones[i] = z
    end

    -- 选中手牌时在手牌上方显示的无边框卡牌效果说明（上移至 y=695 且全程 HitTestInvisible，1080p/1200p 均与上抬手牌留出清晰间距！）
    Stage.ui.cardHint = spawnW(pc, lib, BTN, 160, 695, 1600, 88, 625)
    makeBorderlessLabel(Stage.ui.cardHint)
    setLabelVis(Stage.ui.cardHint, false)

    -- 右下角：出牌阶段专属无边框「我出完了」选项（零灰框，点一下立刻结束出牌！）+ 无边框自己名字
    Stage.ui.btnDoneCard = spawnW(pc, lib, BTN, 1550, 962, 330, 48, 640)
    makeBorderlessLabel(Stage.ui.btnDoneCard, true)
    setBtnText(Stage.ui.btnDoneCard, "我出完了")
    setVis(Stage.ui.btnDoneCard, false)
    Stage.ui.zDoneCard = regZone("done_card", 1550, 962, 330, 48, "main", function() Stage.actionPrimary() end)
    Stage.ui.zDoneCard.visible = false

    Stage.ui.selfName = spawnW(pc, lib, BTN, 1550, 1020, 330, 46, 610)
    makeBorderlessLabel(Stage.ui.selfName)

    -- 底部手牌条（4玫瑰高竖卡面比例，单击选中看效 / 再单击取消 / 选中后双击出牌！）
    Stage.ui.hand = {}
    for i = 1, 9 do
        local cw = spawnW(pc, lib, CARD, -2000, 980, 118, 204, 580)
        setVis(cw, false)
        local z = regZone("hand_" .. i, -2000, 980, 118, 204, "main", function() Stage.onClickHandCard(i) end)
        z.visible = false
        Stage.ui.hand[i] = { card = cw, z = z, lastCardId = nil }
    end

    -- 出牌演出 & 曼波暂停特写卡（Z=750）
    Stage.ui.castCard = spawnW(pc, lib, CARD, -2000, -2000, 204, 355, 750)
    setVis(Stage.ui.castCard, false)

    -- 零闪烁原生风格 ESC 暂停菜单（全屏半透黑幕 + 5 枚纯被动原生按钮，彻底告别 WB_GameMenu_C 闪屏冲突！）
    local BELT = "/Game/Bacchus/Art/UI/Common/WB_MessageBlackBelt.WB_MessageBlackBelt_C"
    Stage.ui.escDim = spawnW(pc, lib, BELT, 0, 0, 1920, 1200, 880)
    if isValid(Stage.ui.escDim) then
        local dr = nil pcall(function() dr = Stage.ui.escDim.WidgetTree and Stage.ui.escDim.WidgetTree.RootWidget end)
        if isValid(dr) then
            local img = findNamed(dr, "Image_23", 0)
            if isValid(img) then
                pcall(function() img:SetColorAndOpacity({ R = 0.0, G = 0.0, B = 0.0, A = 0.78 }) end)
                pcall(function() img:SetRenderScale({ X = 10.0, Y = 25.0 }) end)
            end
            local tb = findNamed(dr, "TextBlock_38", 0)
            if isValid(tb) then pcall(function() tb:SetVisibility(1) end) end
        end
        setVis(Stage.ui.escDim, false)
    end

    Stage.ui.escTitle = spawnW(pc, lib, BTN, 760, 254, 400, 56, 910)
    makeBorderlessLabel(Stage.ui.escTitle); setBtnText(Stage.ui.escTitle, "— 67 酒馆 · 菜单 —"); setLabelVis(Stage.ui.escTitle, false)

    Stage.ui.btnEscResume = spawnW(pc, lib, BTN, 780, 340, 360, 58, 920)
    setBtnText(Stage.ui.btnEscResume, "继续游戏"); setVis(Stage.ui.btnEscResume, false)
    Stage.ui.zEscResume = regZone("esc_resume", 780, 340, 360, 58, "esc", function() Stage.toggleEscMenu(false, "zone_resume") end)
    Stage.ui.zEscResume.visible = false

    Stage.ui.btnEscLobby = spawnW(pc, lib, BTN, 780, 416, 360, 58, 920)
    setBtnText(Stage.ui.btnEscLobby, "返回大厅"); setVis(Stage.ui.btnEscLobby, false)
    Stage.ui.zEscLobby = regZone("esc_lobby", 780, 416, 360, 58, "esc", function() Stage.toggleEscMenu(false, "zone_lobby"); Stage.actionRestart() end)
    Stage.ui.zEscLobby.visible = false

    Stage.ui.btnEscSetting = spawnW(pc, lib, BTN, 780, 492, 360, 58, 920)
    setBtnText(Stage.ui.btnEscSetting, "游戏设置"); setVis(Stage.ui.btnEscSetting, false)
    Stage.ui.zEscSetting = regZone("esc_setting", 780, 492, 360, 58, "esc", function() Stage.actionOpenSettings() end)
    Stage.ui.zEscSetting.visible = false

    Stage.ui.btnEscTitle = spawnW(pc, lib, BTN, 780, 568, 360, 58, 920)
    setBtnText(Stage.ui.btnEscTitle, "返回标题"); setVis(Stage.ui.btnEscTitle, false)
    Stage.ui.zEscTitle = regZone("esc_title", 780, 568, 360, 58, "esc", function() Stage.actionReturnTitle() end)
    Stage.ui.zEscTitle.visible = false

    Stage.ui.btnEscQuit = spawnW(pc, lib, BTN, 780, 644, 360, 58, 920)
    setBtnText(Stage.ui.btnEscQuit, "退出游戏"); setVis(Stage.ui.btnEscQuit, false)
    Stage.ui.zEscQuit = regZone("esc_quit", 780, 644, 360, 58, "esc", function() Stage.actionQuitGame() end)
    Stage.ui.zEscQuit.visible = false

    Stage.built = true
    Stage.lastVisualPhase = ""
    L("buildUI v5.1 complete, widgets=" .. #Stage.ui.all)
    return true
end

-- ============================================================
--  渲染：油画墙大厅 & 联机酒桌
-- ============================================================
function Stage.renderLobby()
    Stage.livingSlots = {}
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil
    hideAllDrinksAndTray()
    Stage.hideSelfScoreBoard()
    for _, g in ipairs(getActiveTableGlasses()) do pcall(function() g:SetActorHiddenInGame(true) end) end
    for _, w in ipairs({ Stage.ui.opp2Name, Stage.ui.opp3Name, Stage.ui.selfName, Stage.ui.cardHint, Stage.ui.btnDoneCard }) do
        setVis(w, false)
    end
    if Stage.ui.zDoneCard then Stage.ui.zDoneCard.visible = false end
    Stage.placedSlotSig = {}
    for i = 1, 3 do Stage.ui.cupZones[i].visible = false end
    for i = 1, 9 do setVis(Stage.ui.hand[i].card, false); Stage.ui.hand[i].z.visible = false end

    setVis(Stage.ui.btnEscIcon, not Stage.escOpen)
    Stage.ui.zEscIcon.visible = not Stage.escOpen

    Stage.setLobbyWallVisible(true)
    local prof = Stage.seatProfiles[1]
    local lobbyXs = { -108, 0, 108 }
    for i = 1, 3 do
        local isSel = (prof.frameId == i)
        local y  = isSel and -172 or -192
        local sc = isSel and 1.12 or 0.90
        local br = isSel and 1.18 or 0.72
        Stage.place3DPainting(i, i, prof.artIdx, lobbyXs[i], y, 185, 0, sc, br, 0)
        Stage.ui.lobbyFrameZones[i].visible = not Stage.escOpen
    end

    setVis(Stage.ui.btnPrevArt, true); Stage.ui.zPrevArt.visible = not Stage.escOpen
    setVis(Stage.ui.btnNextArt, true); Stage.ui.zNextArt.visible = not Stage.escOpen
    local curArt = Stage.artGallery[prof.artIdx] or Stage.artGallery[1]
    if isValid(Stage.ui.lobbyArtTitle) then
        setLabelVis(Stage.ui.lobbyArtTitle, not Stage.escOpen)
        setBtnText(Stage.ui.lobbyArtTitle, curArt and string.format("「%s」（%d/%d）", curArt.name, prof.artIdx, #Stage.artGallery) or "")
    end

    -- Steam 大厅人数与成员状态实时展示
    local st = Net.state
    local mems = st.members or {}
    local nMem = #mems
    local hasSteamLobby = (st.ready and st.lobbyId ~= "")

    setVis(Stage.ui.btnInvite, hasSteamLobby)
    if Stage.ui.zInvite then Stage.ui.zInvite.visible = hasSteamLobby and (not Stage.escOpen) end
    setBtnText(Stage.ui.btnInvite, "邀请好友")

    setVis(Stage.ui.btnJoinClip, st.ready == true)
    if Stage.ui.zJoinClip then Stage.ui.zJoinClip.visible = (st.ready == true) and (not Stage.escOpen) end
    setBtnText(Stage.ui.btnJoinClip, "粘贴进房")

    setVis(Stage.ui.btnReady, true); Stage.ui.zReady.visible = not Stage.escOpen
    if nMem >= 2 then
        setBtnText(Stage.ui.btnReady, Stage.lobbyReady and "取消准备" or "准备开局")
    else
        setBtnText(Stage.ui.btnReady, "单人练习 (AI)")
    end

    if Stage.lobbyToastLeft and Stage.lobbyToastLeft > 0 and Stage.lobbyToast ~= "" then
        Stage.setDialogue(Stage.lobbyToast)
    elseif not st.ready then
        Stage.setDialogue("选好画框与肖像（未检测到 Steam，可点「单人练习」试玩）")
    elseif nMem >= 2 then
        local tags = {}
        local allRdy = true
        local spk = st.speakingIds or {}
        for _, m in ipairs(mems) do
            if not m.ready then allRdy = false end
            local mic = ((m.id == st.steamId and st.selfTalking) or (m.id and spk[m.id])) and " 🎤" or ""
            tags[#tags + 1] = string.format("%s[%s]%s", m.name or "玩家", m.ready and "已准备" or "选画中", mic)
        end
        local suffix = allRdy and " · 全员已准备！即将开局…" or " · 按住 T 语音"
        Stage.setDialogue(string.format("Steam 房间 (%d/3) | %s%s", nMem, table.concat(tags, " · "), suffix))
    elseif hasSteamLobby then
        Stage.setDialogue("Steam 房间 (1/3) | 点「邀请好友」拉人进房，或点「单人练习 (AI)」")
    else
        Stage.setDialogue("正在创建 Steam 好友房间…")
    end
    Stage.renderEscMenu()
end

-- 轻量刷新顶部倒计时字幕（不重绘 3D 画框，彻底根治每秒抽搐！）
function Stage.updateMatchSubtitle()
    local S = Stage.S
    if not (Stage.active and Stage.mode == "match" and S) then return end
    if Stage.mamboPause then
        local mp = Stage.mamboPause
        local leftSec = math.max(0, math.ceil(mp.left or 0))
        Stage.setDialogue(string.format("♪【%s】打出「曼波音乐」！强制暂停播放主题曲（%ds）", mp.caster, leftSec))
        return
    end
    local pSelf = Stage.getSelfPlayer()
    local cur = Rules.bySeat(S, S.activeSeat)
    local isMyTurn = (cur ~= nil and cur.seat == Stage.mySeat and not cur.isAI)
    local secLeft = math.max(0, math.ceil(Stage.phaseTimerSec or 0))
    local headline = S.lastHeadline or ""
    if S.aborted then
        Stage.setDialogue(headline ~= "" and headline or "其余玩家已掉线，即将返回大厅…")
        return
    end
    if S.phase == "preview" then
        headline = string.format("三瓶酒亮出：%d点 / %d点 / %d点（%ds 后自动装杯）",
            S.previewValues[1] or 1, S.previewValues[2] or 1, S.previewValues[3] or 1, secLeft)
    elseif S.phase == "card" then
        if isMyTurn then
            local pc = #(pSelf and pSelf.playedCards or {})
            headline = (pc > 0)
                and string.format("轮到你出牌（%ds · 已出 %d 张 · 双击手牌继续出牌）", secLeft, pc)
                or  string.format("轮到你出牌（%ds · 双击手牌出牌）", secLeft)
        else
            headline = string.format("【%s】正在思考…（%ds）", cur and cur.name or "对手", secLeft)
        end
    elseif S.phase == "discard" then
        headline = isMyTurn
            and string.format("【加时弃牌】（%ds · 双击手牌弃牌）", secLeft)
            or  string.format("【%s】正在弃牌…（%ds）", cur and cur.name or "对手", secLeft)
    elseif S.phase == "pick" then
        headline = isMyTurn and "请点击桌上的酒杯" or string.format("【%s】正在选酒…", cur and cur.name or "对手")
    elseif S.phase == "man_cup" then
        headline = isMyTurn
            and "MAN! 请点击 1 个盲杯将其变为冰红茶（-3点）"
            or  string.format("【%s】正在使用「MAN!」调制冰红茶…", cur and cur.name or "对手")
    elseif S.phase == "resolve" then
        -- 防剧透 & 爆点不文字提示（直接通过画框掉桌底 / 主视角迷幻特效呈现！）
        local rebirthNames = {}
        for _, ev in ipairs(S.lastRebirthEvents or {}) do rebirthNames[#rebirthNames + 1] = ev.name end
        if #rebirthNames > 0 then
            headline = string.format("↺ 死亡回归触发！%s 以 20 点重回酒桌！（%ds）", table.concat(rebirthNames, "、"), secLeft)
        elseif pSelf and pSelf.skipDrinkTurn then
            headline = string.format("轻松绷住！本轮未喝酒，当前醉酒度：%d 点（%ds）", pSelf.score or 0, secLeft)
        else
            headline = string.format("饮酒完成！你的当前醉酒度：%d 点（%ds）", pSelf and pSelf.score or 0, secLeft)
        end
    elseif S.phase == "roundend" then
        local rev = {}
        for _, p in ipairs(S.players) do
            if not p.disconnected then
                local tag = p.upsetTriggered and "(以下犯上→21!)" or ""
                rev[#rev + 1] = string.format("%s %d点%s", p.name, p.score or 0, tag)
            end
        end
        headline = string.format("%s\n【本轮揭晓】%s（%ds）", S.lastHeadline or "", table.concat(rev, "  |  "), secLeft)
    elseif S.phase == "matchend" then
        local wName = (S.winner and S.winner.name or "冠军"):gsub(" %(Steam%)", "")
        Stage.setDialogue(string.format("恭喜%s获得325！", wName))
        return
    end
    local roundTag = string.format("%s第%d/%d回合·第%d/%d动",
        S.extra and "加时 " or "", S.round, Rules.CFG.Rounds, S.turn, Rules.CFG.TurnsPerRound)
    Stage.setDialogue(roundTag .. " | " .. headline)
end

function Stage.renderMatch()
    Stage.setLobbyWallVisible(false)
    Stage.hide3DPainting(3)
    for i = 1, 3 do Stage.ui.lobbyFrameZones[i].visible = false end
    setVis(Stage.ui.btnPrevArt, false); Stage.ui.zPrevArt.visible = false
    setVis(Stage.ui.btnNextArt, false); Stage.ui.zNextArt.visible = false
    setVis(Stage.ui.lobbyArtTitle, false)
    setVis(Stage.ui.btnReady, false);   Stage.ui.zReady.visible = false
    setVis(Stage.ui.btnInvite, false);  if Stage.ui.zInvite then Stage.ui.zInvite.visible = false end
    setVis(Stage.ui.btnJoinClip, false); if Stage.ui.zJoinClip then Stage.ui.zJoinClip.visible = false end

    setVis(Stage.ui.btnEscIcon, not Stage.escOpen)
    Stage.ui.zEscIcon.visible = not Stage.escOpen

    local S = Stage.S
    if not S then return end
    local pSelf = Stage.getSelfPlayer()
    local oppL, oppR = Stage.getOpponentPlayers()
    local cur = Rules.bySeat(S, S.activeSeat)
    local isMyTurn = (cur ~= nil and cur.seat == Stage.mySeat and not cur.isAI)
    local revealAllScores = (S.phase == "roundend" or S.phase == "matchend")
    local modalOpen = Stage.escOpen

    -- 校验当前选中手牌索引是否仍有效
    local hand = Stage.getVisibleSelfHand(pSelf)
    if Stage.selectedHandIdx and (Stage.selectedHandIdx < 1 or Stage.selectedHandIdx > #hand) then
        Stage.selectedHandIdx = nil
        Stage.pendingDeselect = nil
    end

    -- 1. 中央 3D 铁链小吊台 ↔ 3D 盲杯（开酒后绝不显示酒杯数字防剧透；整场结束正中亮出「325」冠军杯！）
    if S.phase == "preview" then
        Stage.winnerCelebrated = false
        if Stage.lastVisualPhase ~= "preview" then
            Stage.show3DBottlesOnTray(S.previewValues)
            Stage.lastVisualPhase = "preview"
        end
    elseif S.phase == "card" or S.phase == "man_cup" then
        Stage.sync3DGlasses(S.cups, pSelf and pSelf.peekedCups or nil, false, false)
        Stage.lastVisualPhase = "glasses_closed"
    elseif S.phase == "pick" then
        Stage.sync3DGlasses(S.cups, pSelf and pSelf.peekedCups or nil, false, true)
        Stage.lastVisualPhase = "glasses_pick"
    elseif S.phase == "resolve" or S.phase == "roundend" then
        -- 关键：revealAll = false！开酒后绝不亮出三杯数字，防止剧透对手点数！
        Stage.sync3DGlasses(S.cups, nil, false, false)
        Stage.lastVisualPhase = "glasses_hidden_result"
    elseif S.phase == "matchend" and not S.aborted then
        if Stage.lastVisualPhase ~= "winner_325" then
            Stage.showWinner325Glass()
            Stage.lastVisualPhase = "winner_325"
            Stage.winnerDrinkSeq = { elapsed = 0.0, drank = false, winnerSeat = S.winner and S.winner.seat or 1 }
            if not Stage.winnerCelebrated then
                Stage.winnerCelebrated = true
                playSE("/Game/Bacchus/Audio/SE/ChallengeBonus.ChallengeBonus", 0.95)
            end
        end
    end

    -- 1.5 主视角迷幻特效同步：自己爆点（或夺冠喝下325）开启单机同款迷幻特效，下一轮醉酒清零自动复原！
    local selfWonAndDrank = (S.phase == "matchend" and not S.aborted and Stage.winnerDrinkSeq and Stage.winnerDrinkSeq.drank and Stage.winnerDrinkSeq.winnerSeat == Stage.mySeat)
    local wantSelfDrunk = (pSelf and pSelf.busted == true) or (selfWonAndDrank == true)
    if wantSelfDrunk and not Stage.selfDrunkActive then
        Stage.setSelfDrunkEffect(true, 3)
    elseif (not wantSelfDrunk) and Stage.selfDrunkActive then
        Stage.setSelfDrunkEffect(false, 0)
    end

    -- 2. 酒桌对面玩家的 3D 活物复古画（2人局仅展示1幅对手画；3人局掉线1人时掉线者画框掉落隐藏！）
    local function ensureOpponentPainting(slotIdx, p, x, y, z, yaw, phaseOff, dropDir)
        if not p then
            Stage.hide3DPainting(slotIdx)
            Stage.livingSlots[slotIdx] = nil
            Stage.placedSlotSig[slotIdx] = nil
            return
        end
        local st = Stage.slotDrop[slotIdx]
        -- 3→2 中途掉线后：画框一旦掉到底部，后续新回合永久保持隐藏，绝不闪烁复现！
        if p.disconnected and st and st.state == "down" then
            set3DPaintingVisible(slotIdx, false)
            return
        end
        local fid = p.frameId or slotIdx
        local aid = p.artIdx or slotIdx
        local isTurn = (not p.disconnected) and (S.activeSeat == p.seat and (S.phase == "card" or S.phase == "pick" or S.phase == "man_cup"))
        local br = isTurn and 1.18 or 0.98
        local sig = string.format("%d_%d_%.2f_%.0f", fid, aid, br, x)
        local curInfo = Stage.livingSlots[slotIdx]
        local spk = Net.state.speakingIds or {}
        local isTalk = (not p.disconnected) and (p.steamId ~= nil and p.steamId ~= "" and spk[p.steamId] == true)
        if Stage.placedSlotSig[slotIdx] == sig and curInfo then
            curInfo.busted = p.busted or p.disconnected
            curInfo.isTurn = isTurn
            curInfo.isTalking = isTalk
        else
            local info = Stage.place3DPainting(slotIdx, fid, aid, x, y, z, yaw, 1.16, br, 0)
            if info then
                info.phase = phaseOff; info.busted = p.busted or p.disconnected; info.isTurn = isTurn; info.isTalking = isTalk
                Stage.livingSlots[slotIdx] = info
                Stage.placedSlotSig[slotIdx] = sig
                if st and st.state == "down" then set3DPaintingVisible(slotIdx, false) end
            end
        end
        -- 根据爆点/掉线/夺冠喝325状态驱动掉落桌底与下一轮飞回！
        local wonDrank = (S.phase == "matchend" and not S.aborted and Stage.winnerDrinkSeq and Stage.winnerDrinkSeq.drank and Stage.winnerDrinkSeq.winnerSeat == p.seat)
        local shouldBeDown = p.disconnected or p.busted or wonDrank
        if shouldBeDown then
            Stage.triggerPaintingDrop(slotIdx, dropDir)
        elseif st and (st.state == "down" or st.state == "falling") then
            Stage.triggerPaintingRise(slotIdx)
        end
    end
    local is2P = (#S.players == 2)
    ensureOpponentPainting(1, oppL, is2P and -74 or -84, -175, 176, is2P and -26 or -32, 0.0,  1)
    ensureOpponentPainting(2, oppR, 84, -175, 176, 32, 2.4, -1)

    -- 3. 无边框玩家名字（含按住 T 语音 🎤 实时标识 + 爆点/掉线掉桌底后头顶名字同步隐藏！）+ 迷你黑板 + 我出完了
    local function tagOf(p)
        local acting = (not p.disconnected) and (S.activeSeat == p.seat and (S.phase == "card" or S.phase == "pick" or S.phase == "man_cup" or S.phase == "discard"))
        local arrow = acting and "▶ " or ""
        local stTag = p.skipDrinkTurn and " [绷住]" or ""
        local spk = Net.state.speakingIds or {}
        local isTalking = (p.seat == Stage.mySeat and Net.state.selfTalking == true)
                       or (p.steamId ~= nil and p.steamId ~= "" and spk[p.steamId] == true)
        local mic = isTalking and " 🎤" or ""
        if revealAllScores and p.seat ~= Stage.mySeat and not p.disconnected then
            local eff = p.upsetTriggered and "→21" or ""
            return string.format("%s%s (%d胜 · %d%s点)%s%s", arrow, p.name, p.won, p.score or 0, eff, stTag, mic)
        end
        return string.format("%s%s (%d胜)%s%s", arrow, p.name, p.won, stTag, mic)
    end

    local logW, logH = getLogicalViewportWH()
    local brX = math.floor(logW - 370)
    local selfY = math.floor(logH - 60)
    local doneY = math.floor(logH - 118)
    if isValid(Stage.ui.selfName) then
        pcall(function() Stage.ui.selfName:SetPositionInViewport({ X = brX, Y = selfY }, false) end)
    end
    if isValid(Stage.ui.btnDoneCard) then
        pcall(function() Stage.ui.btnDoneCard:SetPositionInViewport({ X = brX, Y = doneY }, false) end)
    end
    if Stage.ui.zDoneCard then
        Stage.ui.zDoneCard.x = brX
        Stage.ui.zDoneCard.y = doneY
    end

    Stage.syncSelfScoreBoard(pSelf)
    if pSelf then setLabelVis(Stage.ui.selfName, true); setBtnText(Stage.ui.selfName, tagOf(pSelf)) end
    local oppLDown = (not oppL) or oppL.disconnected or oppL.busted or (S.phase == "matchend" and not S.aborted and Stage.winnerDrinkSeq and Stage.winnerDrinkSeq.drank and Stage.winnerDrinkSeq.winnerSeat == oppL.seat)
    local oppRDown = (not oppR) or oppR.disconnected or oppR.busted or (S.phase == "matchend" and not S.aborted and Stage.winnerDrinkSeq and Stage.winnerDrinkSeq.drank and Stage.winnerDrinkSeq.winnerSeat == oppR.seat)
    if oppL and not oppL.disconnected then
        setLabelVis(Stage.ui.opp2Name, (not oppLDown) or revealAllScores)
        setBtnText(Stage.ui.opp2Name, tagOf(oppL))
    else
        setLabelVis(Stage.ui.opp2Name, false)
    end
    if oppR and not oppR.disconnected then
        setLabelVis(Stage.ui.opp3Name, (not oppRDown) or revealAllScores)
        setBtnText(Stage.ui.opp3Name, tagOf(oppR))
    else
        setLabelVis(Stage.ui.opp3Name, false)
    end

    local showDoneCard = (not modalOpen) and (not Stage.mamboPause) and isMyTurn and (S.phase == "card" or S.phase == "discard")
    setVis(Stage.ui.btnDoneCard, showDoneCard)
    if Stage.ui.zDoneCard then Stage.ui.zDoneCard.visible = showDoneCard end
    if showDoneCard then
        setBtnText(Stage.ui.btnDoneCard, (S.phase == "discard") and "我弃完了" or "我出完了")
    end

    -- 4. 顶部极简原版无底框字幕（含自动倒计时秒数提示）
    Stage.updateMatchSubtitle()

    -- 5. 3 个隐形 3D 盲杯点击热区（无任何灰按钮！）
    for i = 1, 3 do
        local z = Stage.ui.cupZones[i]
        local cup = S.cups[i]
        local clickable = false
        if not modalOpen and not Stage.mamboPause and isMyTurn and cup then
            if S.phase == "man_cup" then clickable = true
            elseif S.phase == "pick" and cup.takenBy == nil then clickable = true end
        end
        z.visible = clickable
    end

    -- 7. 底部手牌条（按当前真实视口逻辑分辨率 logW×logH 自适应贴底沉降，16:9 / 16:10 / 21:9 均不遮挡桌上 3 只酒杯！）
    local showHand = (not modalOpen) and (not Stage.mamboPause) and (S.phase ~= "matchend")
    local count = showHand and math.min(#hand, 9) or 0
    local cardW = (count <= 6) and 104 or 90
    local cardH = math.floor(cardW * 1.66)
    local gap   = (count <= 6) and 14 or 8
    local startX = math.floor(logW * 0.5 - (count * cardW + math.max(0, count - 1) * gap) / 2)
    local canPlayNow = isMyTurn and (S.phase == "card" or S.phase == "discard")
    -- 非自己出牌阶段（选杯/看酒/对手回合）手牌自然下沉贴边，完全让出中间 3 只酒杯；轮到出牌时稍抬起，选中时完整弹出！
    local restTuck = canPlayNow and 10 or 46

    for i = 1, 9 do
        local slot = Stage.ui.hand[i]
        local c = (i <= count) and hand[i] or nil
        if c then
            local isSel = (Stage.selectedHandIdx == i)
            local drawW = isSel and (cardW + 16) or cardW
            local drawH = isSel and (cardH + 26) or cardH
            local x = startX + (i - 1) * (cardW + gap) - (isSel and 8 or 0)
            local y = isSel and math.floor(logH - drawH - 18) or math.floor(logH - cardH + restTuck)
            pcall(function() slot.card:SetPositionInViewport({ X = x, Y = y }, false) end)
            pcall(function() slot.card:SetDesiredSizeInViewport({ X = drawW, Y = drawH }) end)
            if slot.lastCardId ~= c.def.id then
                applyCardWidgetVisual(slot.card, c.def)
                slot.lastCardId = c.def.id
            end
            setVis(slot.card, true)
            setOpacity(slot.card, isSel and 1.0 or (canPlayNow and 0.94 or 0.76))
            slot.z.x, slot.z.y, slot.z.w, slot.z.h = x, y, drawW, drawH
            slot.z.visible = true
        else
            setVis(slot.card, false)
            slot.z.visible = false
        end
    end

    -- 8. 选中手牌效果无边框浮现说明（自适应定位在弹出手牌正上方，HitTestInvisible 绝不拦截双击！）
    if showHand and Stage.selectedHandIdx and hand[Stage.selectedHandIdx] then
        local d = hand[Stage.selectedHandIdx].def
        local actionTip = d.passive and "被动生效·无需打出" or (canPlayNow and "双击打出 / 单击取消" or "单击取消")
        local tip = string.format("【%s】%s\n%s", d.name, actionTip, d.desc)
        local hintX = math.floor(logW * 0.5 - 800)
        local hintY = math.floor(logH - (cardH + 26) - 116)
        if isValid(Stage.ui.cardHint) then
            pcall(function() Stage.ui.cardHint:SetPositionInViewport({ X = hintX, Y = hintY }, false) end)
        end
        setLabelVis(Stage.ui.cardHint, true)
        setBtnText(Stage.ui.cardHint, tip)
    elseif not Stage.mamboPause then
        setLabelVis(Stage.ui.cardHint, false)
    end

    Stage.renderEscMenu()
end

function Stage.render()
    if not Stage.built then return end
    if Stage.mode == "lobby" then Stage.renderLobby() else Stage.renderMatch() end
end

-- ============================================================
--  局内自动倒计时推进（彻底替代「跳过出牌 / 打乱装杯 / 继续下一动」灰框按钮！）
-- ============================================================
function Stage.stepPhaseTimer(dt)
    if not (Stage.active and Stage.mode == "match" and Stage.S) then
        Stage.phaseTimerKey = ""
        Stage.phaseTimerSec = 0
        return
    end
    -- 客户端不本地推进状态机，仅跟随主机快照倒计时刷新字幕
    if Stage.netRole == "client" then
        if Stage.mamboPause == nil and (Stage.phaseTimerSec or 0) > 0 then
            Stage.phaseTimerSec = math.max(0, Stage.phaseTimerSec - dt)
            local secInt = math.max(0, math.ceil(Stage.phaseTimerSec))
            if secInt ~= Stage.lastTimerInt then
                Stage.lastTimerInt = secInt
                Stage.updateMatchSubtitle()
            end
        end
        return
    end
    if Stage.escOpen or Stage.cardAnim ~= nil or Stage.mamboPause ~= nil then return end

    local S = Stage.S
    if S.aborted then
        Stage.abortedReturnTimer = (Stage.abortedReturnTimer or 2.8) - dt
        if Stage.abortedReturnTimer <= 0 then
            Stage.abortedReturnTimer = nil
            Stage.actionRestart()
        end
        return
    end

    local cur = Rules.bySeat(S, S.activeSeat)
    local isHuman = (cur ~= nil and not cur.isAI)
    local wantDur = nil
    local key = string.format("%d_%d_%s_%d", S.round, S.turn, S.phase, S.activeSeat)

    local function hasPlayableHand(h)
        for _, hc in ipairs(h or {}) do
            if hc.def and not hc.def.passive then return true end
        end
        return false
    end

    if S.phase == "preview" then
        wantDur = 3.0
    elseif S.phase == "card" and isHuman then
        wantDur = hasPlayableHand(cur.hand) and 30.0 or 0.9
    elseif S.phase == "discard" and isHuman then
        wantDur = (#(cur.hand or {}) == 0) and 0.9 or 30.0
    elseif (S.phase == "pick" or S.phase == "man_cup") and isHuman and Stage.netRole == "host" then
        -- 联机防挂机超时兜底（25 秒未选杯则自动随机选 1 个可选盲杯，绝不卡死整局）
        wantDur = 25.0
    elseif S.phase == "resolve" then
        wantDur = 3.5
    elseif S.phase == "roundend" then
        wantDur = 4.5
    elseif S.phase == "matchend" then
        wantDur = 6.8
    end

    if not wantDur then
        Stage.phaseTimerKey = ""
        Stage.phaseTimerSec = 0
        Stage.lastTimerInt = -1
        return
    end

    if Stage.phaseTimerKey ~= key then
        Stage.phaseTimerKey = key
        Stage.phaseTimerSec = wantDur
        Stage.lastTimerInt = math.ceil(wantDur)
        Stage.updateMatchSubtitle()
        return
    end

    Stage.phaseTimerSec = Stage.phaseTimerSec - dt
    local secInt = math.max(0, math.ceil(Stage.phaseTimerSec))
    if secInt ~= Stage.lastTimerInt then
        Stage.lastTimerInt = secInt
        -- 关键修复：秒数变化只刷顶部字幕，绝不触发 renderMatch() 重摆 3D 画框，彻底根除每秒抽搐！
        Stage.updateMatchSubtitle()
    end

    if Stage.phaseTimerSec <= 0 then
        Stage.phaseTimerKey = ""
        Stage.phaseTimerSec = 0
        Stage.hostAdvancePhaseByTimer()
    end
end

-- 加载黑屏「欢迎来到67酒馆」平滑淡出揭幕
function Stage.stepLoadingCurtain(dt)
    local c = _G.PvpLoadingCurtain
    if not c then return end
    if not Stage.built then return end
    local elapsed = os.clock() - (c.createdAt or 0)
    if elapsed < 0.85 then return end

    Stage.curtainFade = (Stage.curtainFade or 0) + dt
    local u = math.min(1.0, Stage.curtainFade / 0.50)
    local op = 1.0 - u
    if isValid(c.bg)  then setOpacity(c.bg, op) end
    if isValid(c.lbl) then setOpacity(c.lbl, op) end
    if u >= 1.0 then
        if isValid(c.bg)  then pcall(function() c.bg:RemoveFromParent() end) end
        if isValid(c.lbl) then pcall(function() c.lbl:RemoveFromParent() end) end
        _G.PvpLoadingCurtain = nil
        Stage.curtainFade = nil
        L("Loading curtain faded out cleanly")
    end
end

-- ============================================================
--  AI 自动托管步进（仅单人练习模式运行，Steam 真人 2人/3人局绝不补 AI！）
-- ============================================================
function Stage.stepAI(dt)
    if Stage.netRole ~= "solo" then return end
    if not (Stage.active and Stage.mode == "match" and Stage.S) then return end
    if Stage.escOpen or Stage.mamboPause then return end
    local S = Stage.S
    local cur = Rules.bySeat(S, S.activeSeat)
    if not (cur and cur.isAI) then Stage.aiWaitSec = 0; return end
    if S.phase ~= "card" and S.phase ~= "man_cup" and S.phase ~= "pick" and S.phase ~= "discard" then
        Stage.aiWaitSec = 0
        return
    end
    if Stage.cardAnim ~= nil then return end

    Stage.aiWaitSec = Stage.aiWaitSec + dt
    if Stage.aiWaitSec < 0.72 then return end
    Stage.aiWaitSec = 0

    if S.phase == "card" then
        local idx = Rules.aiChooseCard(S, cur.seat)
        if idx then
            local ok, played = Rules.playCard(S, cur.seat, idx)
            if ok and played then
                Stage.consumeRuleEvents()
                if not Stage.mamboPause then Stage.triggerCardAnim(cur.seat, played.def) end
            end
        else
            Rules.finishCardTurn(S, cur.seat)
        end
    elseif S.phase == "man_cup" then
        Rules.applyManCup(S, cur.seat, Rules.aiChooseManCup(S, cur.seat))
        playSE("/Game/Bacchus/Audio/SE/Trick_HeavenHell_Water.Trick_HeavenHell_Water", 0.85)
    elseif S.phase == "pick" then
        local cidx = Rules.aiChoosePickCup(S, cur.seat)
        if cidx then
            Rules.pickCup(S, cur.seat, cidx)
            playSE("/Game/Bacchus/Audio/SE/SelectGlass.SelectGlass", 0.85)
            if S.phase == "resolve" then
                playSE("/Game/Bacchus/Audio/SE/Drinking.Drinking", 0.9)
                if S.lastRebirthEvents and #S.lastRebirthEvents > 0 then
                    Stage.triggerCardAnim(S.lastRebirthEvents[1].seat, S.lastRebirthEvents[1].def)
                end
            end
        end
    elseif S.phase == "discard" then
        if #cur.hand > 4 then Rules.discardCard(S, cur.seat, 1)
        else Rules.finishDiscard(S, cur.seat) end
    end
    Stage.dirty = true
end

-- ============================================================
--  Steam 远程联机：主机/客户端核心同步循环 + 掉线检测（3人掉线自动转2人局！）
-- ============================================================
function Stage.syncMyLobbyProfileToSteam()
    local p1 = Stage.seatProfiles[1]
    if Net.state.ready and Net.state.lobbyId ~= "" then
        Net.setProfile(p1.frameId, p1.artIdx, Stage.lobbyReady)
    end
end

function Stage.lobbyInviteFriend()
    if Stage.mode ~= "lobby" then return end
    local now = os.clock()
    if (now - (Stage.lastInviteTime or -10)) < 1.5 then return end
    Stage.lastInviteTime = now
    -- 立刻清空 Slate 按钮按压态，防止 Steam 覆盖层抢走焦点后按钮卡死在 Pressed 状态！
    resetBtnState(Stage.ui.btnInvite)
    Stage.btnPressedPrev.invite = true
    playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.85)
    if Net.state.ready and Net.state.lobbyId ~= "" then
        Net.copyLobby()
        Net.invite()
        Stage.showLobbyToast("已打开 Steam 好友邀请界面（房间码已复制到剪贴板！）", 3.5)
    else
        Stage.showLobbyToast("正在连接 Steam 房间，请稍候…", 2.0)
    end
end

function Stage.lobbyJoinClipboard()
    if Stage.mode ~= "lobby" then return end
    playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.85)
    if Net.state.ready then
        Stage.lobbyReady = false
        Net.joinClipboard()
        Stage.showLobbyToast("正在读取剪贴板房间码加入好友房间…", 3.0)
    else
        Stage.showLobbyToast("未检测到 Steam 在线状态", 2.5)
    end
end

function Stage.beginNetworkMatchAsHost(members)
    -- 按确定性顺序排列席位：房主固定为 1 号位，其余真人按 SteamID 升序排为 2/3 号位（2人或3人全真人，绝不补 AI！）
    local mySid = Net.state.steamId or ""
    local ordered = {}
    for _, m in ipairs(members or {}) do ordered[#ordered + 1] = m end
    table.sort(ordered, function(a, b)
        local aHost = (a.id == mySid)
        local bHost = (b.id == mySid)
        if aHost ~= bHost then return aHost end
        return tostring(a.id or "") < tostring(b.id or "")
    end)

    local names, ais, metas = {}, {}, {}
    Stage.mySeat = 1
    for i = 1, math.min(3, #ordered) do
        local m = ordered[i]
        names[i] = (m.name and m.name ~= "") and m.name or ("玩家" .. i)
        ais[i]   = false
        metas[i] = { steamId = m.id, frameId = m.frame or i, artIdx = m.art or i }
        if m.id == mySid then Stage.mySeat = i end
    end
    Stage.netRole = "host"
    Stage.matchHostSteamId = mySid
    Stage.mode = "match"
    Stage.escOpen = false
    Stage.wasSettingOpen = false
    Stage.setNativeGameMenuBlocked(true)
    Stage.setStageLevelLookSuppressed(true)
    setUINavMouseFreeMode(true)
    Stage.lobbyReady = false
    Stage.lobbyStartCountdown = nil
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil
    Stage.lastVisualPhase = ""
    Stage.aiWaitSec = 0
    Stage.slotDrop = {}
    Stage.winnerDrinkSeq = nil
    Stage.abortedReturnTimer = nil
    Stage.peerMissingSec = {}
    Stage.hostLastActIdBySeat = {}
    Stage.pendingClientAct = nil
    Stage.netEventSeq = 0
    Stage.netEvents = {}
    Stage.setSelfDrunkEffect(false, 0)

    Net.setJoinable(false)
    Net.setProfile(Stage.seatProfiles[1].frameId, Stage.seatProfiles[1].artIdx, false)

    Stage.S = Rules.newState()
    Rules.startMatch(Stage.S, names, ais, metas)

    -- 通知每位客户端进入对局并分配各自席位号
    for _, p in ipairs(Stage.S.players) do
        if p.steamId ~= "" and p.steamId ~= mySid then
            Net.sendPacket(p.steamId, { t = "start", mySeat = p.seat })
        end
    end
    Stage.hostBroadcastSnapshots()
    Stage.dirty = true
    L(string.format("=== Steam Host started %d-player match (NO AI): %s ===", #names, table.concat(names, " vs ")))
end

function Stage.beginNetworkMatchAsClient(mySeat, hostSteamId)
    Stage.netRole = "client"
    Stage.mySeat = mySeat or 2
    Stage.matchHostSteamId = (hostSteamId and hostSteamId ~= "") and hostSteamId or (Net.state.ownerId or "")
    Stage.mode = "match"
    Stage.escOpen = false
    Stage.wasSettingOpen = false
    Stage.setNativeGameMenuBlocked(true)
    Stage.setStageLevelLookSuppressed(true)
    setUINavMouseFreeMode(true)
    Stage.lobbyReady = false
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil
    Stage.pendingClientRemovedUids = {}
    Stage.clientOptimisticAnim = nil
    Stage.pendingClientAct = nil
    Stage.lastVisualPhase = ""
    Stage.aiWaitSec = 0
    Stage.slotDrop = {}
    Stage.winnerDrinkSeq = nil
    Stage.abortedReturnTimer = nil
    Stage.hostMissingSec = 0
    Stage.lastClientEventSeq = 0
    Stage.lastSnapRecvClk = os.clock()
    Stage.setSelfDrunkEffect(false, 0)
    Net.setProfile(Stage.seatProfiles[1].frameId, Stage.seatProfiles[1].artIdx, false)
    Stage.dirty = true
    L("=== Steam Client entered match as seat " .. tostring(Stage.mySeat) .. " ===")
end

function Stage.hostExecuteSeatAction(seat, kind, val, uid)
    local S = Stage.S
    if not S or S.activeSeat ~= seat then return false end
    local p = Rules.bySeat(S, seat)
    if not p or p.disconnected then return false end

    -- 优先按唯一 uid 定位手牌（客机连续快速出两张牌时绝不会因索引前移出成错牌！）
    local resolvedIdx = val
    if (kind == "play" or kind == "discard") and uid ~= nil then
        resolvedIdx = nil
        for i, hc in ipairs(p.hand or {}) do
            if hc.uid == uid then resolvedIdx = i; break end
        end
        if not resolvedIdx then return false end
    end

    local changed = false
    if kind == "play" and S.phase == "card" then
        local ok, played = Rules.playCard(S, seat, resolvedIdx)
        if ok and played then
            Stage.consumeRuleEvents()
            if not Stage.mamboPause then
                Stage.triggerCardAnim(seat, played.def)
                Stage.pushNetEvent("card", { seat = seat, cardId = played.def.id })
            end
            local hasPlayable = false
            for _, hc in ipairs(p.hand or {}) do
                if hc.def and not hc.def.passive then hasPlayable = true; break end
            end
            Stage.phaseTimerSec = hasPlayable and math.max(Stage.phaseTimerSec or 0, 15.0) or 0.9
            Stage.lastTimerInt = math.ceil(Stage.phaseTimerSec)
            changed = true
        end
    elseif kind == "done" and S.phase == "card" then
        if Rules.finishCardTurn(S, seat) then
            playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.8)
            Stage.pushNetEvent("se", { path = "/Game/Bacchus/Audio/SE/ClickButton.ClickButton", vol = 0.8 })
            changed = true
        end
    elseif kind == "discard" and S.phase == "discard" then
        if Rules.discardCard(S, seat, resolvedIdx) then
            playSE("/Game/Bacchus/Audio/SE/CancelSelected.CancelSelected", 0.8)
            local rem = #(p.hand or {})
            Stage.phaseTimerSec = (rem == 0) and 0.9 or math.max(Stage.phaseTimerSec or 0, 15.0)
            changed = true
        end
    elseif kind == "finish_discard" and S.phase == "discard" then
        if Rules.finishDiscard(S, seat) then
            playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.8)
            changed = true
        end
    elseif kind == "man_cup" and S.phase == "man_cup" then
        if Rules.applyManCup(S, seat, val) then
            playSE("/Game/Bacchus/Audio/SE/Trick_HeavenHell_Water.Trick_HeavenHell_Water", 0.9)
            Stage.pushNetEvent("se", { path = "/Game/Bacchus/Audio/SE/Trick_HeavenHell_Water.Trick_HeavenHell_Water", vol = 0.9 })
            changed = true
        end
    elseif kind == "pick" and S.phase == "pick" then
        if Rules.pickCup(S, seat, val) then
            playSE("/Game/Bacchus/Audio/SE/SelectGlass.SelectGlass", 0.9)
            Stage.pushNetEvent("se", { path = "/Game/Bacchus/Audio/SE/SelectGlass.SelectGlass", vol = 0.9 })
            if S.phase == "resolve" then
                playSE("/Game/Bacchus/Audio/SE/Drinking.Drinking", 0.9)
                Stage.pushNetEvent("se", { path = "/Game/Bacchus/Audio/SE/Drinking.Drinking", vol = 0.9 })
                if S.lastRebirthEvents and #S.lastRebirthEvents > 0 then
                    Stage.triggerCardAnim(S.lastRebirthEvents[1].seat, S.lastRebirthEvents[1].def)
                    for _, rb in ipairs(S.lastRebirthEvents) do
                        Stage.pushNetEvent("rebirth", { seat = rb.seat, name = rb.name })
                    end
                end
            end
            changed = true
        end
    end

    if changed then
        Stage.dirty = true
        Stage.hostBroadcastSnapshots()
    end
    return changed
end

function Stage.hostAdvancePhaseByTimer()
    local S = Stage.S
    if not S then return end
    local cur = Rules.bySeat(S, S.activeSeat)
    if S.phase == "preview" then
        Rules.confirmShuffle(S)
        playSE("/Game/Bacchus/Audio/SE/PutGlass.PutGlass", 0.9)
        Stage.pushNetEvent("se", { path = "/Game/Bacchus/Audio/SE/PutGlass.PutGlass", vol = 0.9 })
    elseif S.phase == "card" and cur and not cur.isAI then
        Rules.finishCardTurn(S, cur.seat)
        playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.8)
    elseif S.phase == "discard" and cur and not cur.isAI then
        Rules.finishDiscard(S, cur.seat)
        playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.8)
    elseif S.phase == "man_cup" and cur and not cur.isAI then
        Stage.hostExecuteSeatAction(cur.seat, "man_cup", Rules.aiChooseManCup(S, cur.seat))
        return
    elseif S.phase == "pick" and cur and not cur.isAI then
        local avail = nil
        for ci = 1, 3 do
            if S.cups[ci] and S.cups[ci].takenBy == nil then avail = ci; break end
        end
        if avail then
            Stage.hostExecuteSeatAction(cur.seat, "pick", avail)
            return
        end
    elseif S.phase == "resolve" then
        Rules.nextAfterResolve(S)
        playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.8)
    elseif S.phase == "roundend" then
        Rules.nextRoundOrEnd(S)
        playSE("/Game/Bacchus/Audio/SE/ClickButton_Important.ClickButton_Important", 0.85)
        Stage.pushNetEvent("round_reset", { round = S.round })
    elseif S.phase == "matchend" then
        Stage.actionRestart()
        return
    end
    Stage.dirty = true
    Stage.hostBroadcastSnapshots()
end

function Stage.applyClientEvent(ev)
    if not ev then return end
    if ev.kind == "card" then
        local opt = Stage.clientOptimisticAnim
        if ev.seat == Stage.mySeat and opt and opt.cardId == ev.cardId and os.clock() <= (opt.untilClk or 0) then
            Stage.clientOptimisticAnim = nil
            return
        end
        local def = Rules.cardDefById(ev.cardId)
        if def then Stage.triggerCardAnim(ev.seat, def) end
    elseif ev.kind == "mambo" then
        Stage.startMamboPause(ev.caster or "玩家", ev.duration or 30.0)
    elseif ev.kind == "rebirth" then
        local def = Rules.cardDefById("c_rebirth")
        if def then Stage.triggerCardAnim(ev.seat, def) end
    elseif ev.kind == "se" then
        local path = ev.path or (ev.c and NET_SE_BY_CODE[ev.c])
        if path then playSE(path, ev.vol or 0.9) end
    elseif ev.kind == "round_reset" then
        Stage.setSelfDrunkEffect(false, 0)
    end
end

function Stage.stepNetwork(dt)
    if Stage.lobbyToastLeft and Stage.lobbyToastLeft > 0 then
        Stage.lobbyToastLeft = Stage.lobbyToastLeft - dt
        if Stage.lobbyToastLeft <= 0 then
            Stage.lobbyToastLeft = 0
            Stage.lobbyToast = ""
            if Stage.mode == "lobby" then Stage.dirty = true end
        end
    end

    local now = os.clock()
    -- 1. 高频刷新 Steam 大厅与硬件按键状态 (~0.06s)，确保硬件 ESC 与语音状态零延迟响应！
    if (now - (Stage.lastNetPollClk or 0)) >= 0.06 then
        Stage.lastNetPollClk = now
        local st = Net.pollState()
        if st.ready and st.persona and st.persona ~= "" then
            Stage.seatProfiles[1].name = st.persona
        end

        -- 硬件级 VK_ESCAPE 单一权威源（彻底免疫 Slate 抢焦点 & 消除与 IsInputKeyDown 双源重复触发！）
        if st.escSeq ~= nil then
            Stage.hasCppEscBridge = true
            if Stage.lastNetEscSeq == nil then
                Stage.lastNetEscSeq = st.escSeq
            elseif st.escSeq ~= Stage.lastNetEscSeq then
                Stage.lastNetEscSeq = st.escSeq
                Stage.pending[#Stage.pending + 1] = { cmd = "esc", arg = "cpp_esc" }
            end
        end

        -- 语音发言状态变化检测 + 有人说话时自动压低酒馆 BGM 音量（让你听清朋友！）
        local vParts = { st.selfTalking and "1" or "0" }
        local anyoneSpeaking = false
        for sid, _ in pairs(st.speakingIds or {}) do
            vParts[#vParts + 1] = tostring(sid)
            anyoneSpeaking = true
        end
        Stage.setVoiceBgmDucking(anyoneSpeaking)
        table.sort(vParts)
        local vSig = table.concat(vParts, ",")
        if vSig ~= Stage.lastVoiceSig then
            Stage.lastVoiceSig = vSig
            Stage.dirty = true
        end

        if Stage.mode == "lobby" then
            -- 首次进大厅若尚无 Steam 房间且未在加入中，自动创建好友房间（最多 3 人）
            if st.ready and st.lobbyId == "" and st.status ~= "creating" and st.status ~= "joining" and not Stage.lobbyAutoHosted then
                Stage.lobbyAutoHosted = true
                Net.host()
            end
            if st.lastErr == "clipboard_no_lobby_id" then
                Stage.showLobbyToast("剪贴板里没有有效的房间码，请先让房主点「邀请好友」复制", 3.0)
            end

            -- 检测大厅成员/准备状态变化，自动重绘大厅顶部提示（仅房间号变化时同步一次自己的资料，不因他人改动反复写）
            local mems = st.members or {}
            local sigParts = { st.lobbyId or "", st.status or "", tostring(#mems) }
            local allReady = (#mems >= 2)
            for _, m in ipairs(mems) do
                sigParts[#sigParts + 1] = string.format("%s:%d:%d:%d", m.id or "", m.frame or 1, m.art or 1, m.ready and 1 or 0)
                if not m.ready then allReady = false end
            end
            local sig = table.concat(sigParts, "|")
            if st.lobbyId ~= "" and st.lobbyId ~= Stage.lastSyncedLobbyId then
                Stage.lastSyncedLobbyId = st.lobbyId
                Stage.syncMyLobbyProfileToSteam()
            end
            if sig ~= Stage.lastLobbySig then
                Stage.lastLobbySig = sig
                Stage.dirty = true
            end

            -- 房主逻辑：房间内 >=2 名真人且全员已准备 -> 0.6s 后自动以真实人数（2人或3人，不补AI）开局！
            if st.isHost and allReady then
                Stage.lobbyStartCountdown = (Stage.lobbyStartCountdown or 0.6) - 0.06
                if Stage.lobbyStartCountdown <= 0 then
                    Stage.lobbyStartCountdown = nil
                    Stage.beginNetworkMatchAsHost(mems)
                end
            else
                Stage.lobbyStartCountdown = nil
            end
        elseif Stage.mode == "match" then
            -- 2. 局内掉线监控（主机检测客户端掉线 -> 3人自动转2人继续；客户端检测房主掉线 -> 优雅回大厅）
            local inLobby = {}
            for _, m in ipairs(st.members or {}) do
                if m.id then inLobby[m.id] = true end
            end
            if Stage.netRole == "host" and Stage.S and not Stage.S.aborted then
                local mySid = st.steamId or ""
                for _, p in ipairs(Stage.S.players) do
                    if (not p.isAI) and (not p.disconnected) and p.steamId ~= "" and p.steamId ~= mySid then
                        if not inLobby[p.steamId] then
                            Stage.peerMissingSec[p.steamId] = (Stage.peerMissingSec[p.steamId] or 0) + 0.06
                            -- 放宽至 6.0s 容忍 Steam 房间短时抖动，避免 3 人局误踢掉线！
                            if Stage.peerMissingSec[p.steamId] >= 6.0 then
                                local res = Rules.disconnectSeat(Stage.S, p.seat)
                                L("Peer disconnected (lobby left): " .. tostring(p.name) .. " -> " .. tostring(res))
                                if res == "abort" then Stage.abortedReturnTimer = 2.8 end
                                Stage.dirty = true
                                Stage.hostBroadcastSnapshots()
                            end
                        else
                            Stage.peerMissingSec[p.steamId] = 0
                        end
                    end
                end
            elseif Stage.netRole == "client" then
                local hostSid = (Stage.matchHostSteamId and Stage.matchHostSteamId ~= "") and Stage.matchHostSteamId or (st.ownerId or "")
                -- 3人局房主掉线时 Steam 会瞬间将另一名客机提拔为新 ownerId，因此同时校验原房主是否在房内 & ownerId 是否已易主！
                local hostGone = (st.lobbyId == "")
                    or (hostSid ~= "" and not inLobby[hostSid])
                    or (hostSid ~= "" and st.ownerId ~= nil and st.ownerId ~= "" and st.ownerId ~= hostSid)
                local snapAge  = now - (Stage.lastSnapRecvClk or now)
                if hostGone or snapAge > 22.0 then
                    Stage.hostMissingSec = (Stage.hostMissingSec or 0) + 0.06
                    if Stage.hostMissingSec >= 4.5 or snapAge > 22.0 then
                        L("Host disconnected -> client returning to lobby (newHost=" .. tostring(st.isHost) .. ")")
                        Stage.netRole = "solo"
                        if st.isHost then Net.setJoinable(true) end
                        Stage.actionRestart()
                        Stage.showLobbyToast(st.isHost and "原房主已断开，你已成为新房主，全员准备即可重开！" or "房主已断开连接，已返回大厅", 3.8)
                        return
                    end
                else
                    Stage.hostMissingSec = 0
                end
            end
        end
    end

    -- 3. 消费所有收到的 Steam 联机消息（支持自愈：客户端即便错过首个 start 包，收到主机 snap 也能立刻进局！）
    local msgs = Net.pollMessages()
    for _, msg in ipairs(msgs) do
        local from = msg.from
        local pkt  = msg.pkt
        if pkt and pkt.t == "start" and Stage.mode == "lobby" then
            Stage.beginNetworkMatchAsClient(pkt.mySeat or 2, from)
        elseif pkt and pkt.t == "to_lobby" and Stage.netRole == "client" then
            Stage.netRole = "solo"
            Stage.actionRestart()
            Stage.showLobbyToast("房主已返回大厅，准备就绪可开下一局！", 3.0)
        elseif pkt and pkt.t == "snap" and (from == (Net.state.ownerId or "") or from == (Stage.matchHostSteamId or "") or Stage.netRole == "client") then
            if Stage.mode == "lobby" then
                local mySid = Net.state.steamId or ""
                local mySeat = 2
                for _, sp in ipairs(pkt.players or {}) do
                    if sp.steamId == mySid then mySeat = sp.seat; break end
                end
                Stage.beginNetworkMatchAsClient(mySeat, from)
            end
            if Stage.netRole == "client" and Stage.mode == "match" then
                Stage.lastSnapRecvClk = now
                Stage.S = Net.applySnapshot(pkt, Rules)
                -- 清理主机快照已确认移除的乐观出牌 uid，并确认/停止客机动作重传
                local pSelfNow = Stage.getSelfPlayer()
                local present = {}
                if pSelfNow then
                    for _, hc in ipairs(pSelfNow.hand or {}) do if hc.uid then present[hc.uid] = true end end
                end
                if Stage.pendingClientRemovedUids then
                    for uid, exp in pairs(Stage.pendingClientRemovedUids) do
                        if (not present[uid]) or now >= exp then Stage.pendingClientRemovedUids[uid] = nil end
                    end
                end
                local pa = Stage.pendingClientAct
                if pa and pa.pkt then
                    local k = pa.pkt.kind
                    local confirmed = false
                    if (k == "play" or k == "discard") and pa.pkt.uid then
                        confirmed = (not present[pa.pkt.uid]) or (Stage.S.activeSeat ~= Stage.mySeat) or (Stage.S.phase ~= "card" and Stage.S.phase ~= "discard")
                    else
                        confirmed = (Stage.S.activeSeat ~= Stage.mySeat) or (k == "done" and Stage.S.phase ~= "card") or (k == "pick" and Stage.S.phase ~= "pick") or (k == "man_cup" and Stage.S.phase ~= "man_cup")
                    end
                    if confirmed then Stage.pendingClientAct = nil end
                end
                Stage.phaseTimerSec = pkt.phaseTimer or 0
                Stage.lastTimerInt = math.ceil(Stage.phaseTimerSec)
                for _, ev in ipairs(pkt.events or {}) do
                    if (ev.seq or 0) > (Stage.lastClientEventSeq or 0) then
                        Stage.lastClientEventSeq = ev.seq
                        Stage.applyClientEvent(ev)
                    end
                end
                Stage.dirty = true
            end
        elseif pkt and pkt.t == "act" and Stage.netRole == "host" and Stage.mode == "match" and Stage.S then
            -- 按发送者 SteamID 精准匹配其席位 + aid 幂等去重（防止客机重传导致重复出牌！）
            for _, p in ipairs(Stage.S.players) do
                if p.steamId == from and not p.disconnected then
                    local aid = pkt.aid
                    local lastAid = Stage.hostLastActIdBySeat[p.seat] or 0
                    if aid == nil or aid > lastAid then
                        if aid ~= nil then Stage.hostLastActIdBySeat[p.seat] = aid end
                        Stage.hostExecuteSeatAction(p.seat, pkt.kind, pkt.v, pkt.uid)
                    end
                    break
                end
            end
        elseif pkt and pkt.t == "leave_match" and Stage.netRole == "host" and Stage.mode == "match" and Stage.S then
            for _, p in ipairs(Stage.S.players) do
                if p.steamId == from and not p.disconnected then
                    local res = Rules.disconnectSeat(Stage.S, p.seat)
                    L("Peer left match gracefully: " .. tostring(p.name) .. " -> " .. tostring(res))
                    if res == "abort" then Stage.abortedReturnTimer = 2.8 end
                    Stage.dirty = true
                    Stage.hostBroadcastSnapshots()
                    break
                end
            end
        end
    end

    -- 3.5 客机可靠动作重传（若 0.55s 未收到主机状态推进确认，自动重发最多 2 次，彻底消除丢包粘手！）
    if Stage.netRole == "client" and Stage.mode == "match" and Stage.pendingClientAct then
        local pa = Stage.pendingClientAct
        if now >= (pa.nextRetryClk or 0) then
            if (pa.retriesLeft or 0) > 0 then
                pa.retriesLeft = pa.retriesLeft - 1
                pa.nextRetryClk = now + 0.55
                Net.sendPacket(pa.hostSid, pa.pkt)
            else
                Stage.pendingClientAct = nil
            end
        end
    end

    -- 4. 主机定期广播心跳快照（每 3.5s 一次，状态变更则 0ms 立刻推送，为 3 人语音+同步留足 Steam 速率余量！）
    if Stage.netRole == "host" and Stage.mode == "match" and Stage.S then
        if Stage.netSnapDirty or (now - (Stage.lastSnapPushClk or 0)) >= 3.50 then
            Stage.hostBroadcastSnapshots()
        end
    end
end

-- ============================================================
--  交互动作：大厅 / 手牌（单击选效 · 再单击取消 · 选中双击出牌） / 拿杯 / ESC
-- ============================================================
function Stage.lobbyPickFrame(idx)
    if Stage.mode ~= "lobby" or idx < 1 or idx > 3 then return end
    Stage.seatProfiles[1].frameId = idx
    playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.8)
    Stage.syncMyLobbyProfileToSteam()
    Stage.dirty = true
end

local function isBtnPressed(btn)
    if not isValid(btn) then return false end
    local pr = false
    local root = nil pcall(function() root = btn.WidgetTree and btn.WidgetTree.RootWidget end)
    if isValid(root) then
        local nb = findNamed(root, "NavButton", 0)
        if isValid(nb) then pcall(function() pr = nb:IsPressed() end) end
    end
    return pr == true
end

local function pollButtonPressed(key, btn, fn, minGap)
    local down = isBtnPressed(btn)
    local was  = Stage.btnPressedPrev[key] == true
    Stage.btnPressedPrev[key] = down
    if down and not was then
        local now = os.clock()
        if (now - (Stage.lastBtnActTime or -10)) >= (minGap or 0.12) then
            Stage.lastBtnActTime = now
            Stage.lastClickTime  = now
            fn()
            return true
        end
    end
    return false
end

function Stage.lobbyStepArt(delta)
    if Stage.mode ~= "lobby" or #Stage.artGallery == 0 then return end
    local prof = Stage.seatProfiles[1]
    local n = #Stage.artGallery
    prof.artIdx = ((prof.artIdx - 1 + delta) % n) + 1
    local a = Stage.artGallery[prof.artIdx]
    L("lobbyStepArt -> " .. tostring(prof.artIdx) .. "/" .. tostring(n) .. " (" .. tostring(a and a.name or "?") .. ")")
    playSE("/Game/Bacchus/Audio/SE/ArtNext.ArtNext", 0.8)
    Stage.syncMyLobbyProfileToSteam()
    Stage.dirty = true
end

resetBtnState = function(btn)
    if not isValid(btn) then return end
    local root = nil pcall(function() root = btn.WidgetTree and btn.WidgetTree.RootWidget end)
    if isValid(root) then
        local nb = findNamed(root, "NavButton", 0)
        if isValid(nb) then
            -- 强制释放 UE5 Slate SButton 因隐藏前未收到 MouseUp 而卡死的 bIsPressed 状态！
            pcall(function() nb:SetIsEnabled(false); nb:SetIsEnabled(true) end)
        end
    end
end

local function sendClientActReliable(hostSid, pkt)
    Stage.clientActSeq = (Stage.clientActSeq or 0) + 1
    pkt.aid = Stage.clientActSeq
    Net.sendPacket(hostSid, pkt)
    Stage.pendingClientAct = {
        hostSid = hostSid,
        pkt = pkt,
        nextRetryClk = os.clock() + 0.55,
        retriesLeft = 2,
    }
end

function Stage.lobbyStartMatch()
    if Stage.mode ~= "lobby" or Stage.escOpen then return end
    if os.clock() < (Stage.lobbyInputBlockUntil or 0) then return end
    resetBtnState(Stage.ui.btnReady)
    Stage.btnPressedPrev.ready = true
    local mems = Net.state.members or {}
    -- Steam 房间内有 >=2 名真人时：切换准备状态，全员准备即以真人人数（2人或3人，不补AI）开局！
    if #mems >= 2 then
        Stage.lobbyReady = not Stage.lobbyReady
        playSE("/Game/Bacchus/Audio/SE/ClickButton_Important.ClickButton_Important", 0.85)
        Stage.syncMyLobbyProfileToSteam()
        Stage.dirty = true
        return
    end

    -- 仅 1 人时：进入本地单人 AI 练习局（方便随时自己试玩）
    local p1 = Stage.seatProfiles[1]
    local nArt = math.max(1, #Stage.artGallery)
    local f2 = (p1.frameId % 3) + 1
    local f3 = ((p1.frameId + 1) % 3) + 1
    local a2 = (p1.artIdx % nArt) + 1
    local a3 = ((p1.artIdx + 2) % nArt) + 1
    if a3 == a2 then a3 = (a2 % nArt) + 1 end
    Stage.seatProfiles[2].frameId, Stage.seatProfiles[2].artIdx = f2, a2
    Stage.seatProfiles[3].frameId, Stage.seatProfiles[3].artIdx = f3, a3

    playSE("/Game/Bacchus/Audio/SE/ClickButton_Important.ClickButton_Important", 0.9)
    Stage.beginMatchFromLobby()
end

function Stage.beginMatchFromLobby()
    Stage.netRole = "solo"
    Stage.mySeat = 1
    Stage.mode = "match"
    Stage.escOpen = false
    Stage.wasSettingOpen = false
    Stage.setNativeGameMenuBlocked(true)
    Stage.setStageLevelLookSuppressed(true)
    setUINavMouseFreeMode(true)
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil
    Stage.lastVisualPhase = ""
    Stage.aiWaitSec = 0
    Stage.slotDrop = {}
    Stage.winnerDrinkSeq = nil
    Stage.abortedReturnTimer = nil
    Stage.setSelfDrunkEffect(false, 0)
    local names = { Stage.seatProfiles[1].name, Stage.seatProfiles[2].name, Stage.seatProfiles[3].name }
    local metas = {
        { frameId = Stage.seatProfiles[1].frameId, artIdx = Stage.seatProfiles[1].artIdx },
        { frameId = Stage.seatProfiles[2].frameId, artIdx = Stage.seatProfiles[2].artIdx },
        { frameId = Stage.seatProfiles[3].frameId, artIdx = Stage.seatProfiles[3].artIdx },
    }
    Stage.S = Rules.newState()
    Rules.startMatch(Stage.S, names, { false, true, true }, metas)
    Stage.dirty = true
    L("=== Solo AI practice match started ===")
end

function Stage.toggleEscMenu(forceState, src)
    local now = os.clock()
    if forceState == nil and Stage.escOpen and Stage.isNativeSettingOpen() then
        -- 玩家正在原版「游戏设置」里按 ESC：放行给设置界面关闭，不连带关掉主菜单
        return
    end
    if forceState == nil and (now - (Stage.lastEscTime or -10)) < 0.40 then return end
    Stage.lastEscTime = now

    if forceState ~= nil then Stage.escOpen = forceState
    else Stage.escOpen = not Stage.escOpen end
    L("ESC menu -> open=" .. tostring(Stage.escOpen) .. " src=" .. tostring(src or (forceState ~= nil and "force" or "toggle")))

    -- 无论开/关均强制重置 5 枚菜单按钮的按压态，杜绝误触闪关！
    resetBtnState(Stage.ui.btnEscResume)
    resetBtnState(Stage.ui.btnEscLobby)
    resetBtnState(Stage.ui.btnEscSetting)
    resetBtnState(Stage.ui.btnEscTitle)
    resetBtnState(Stage.ui.btnEscQuit)
    Stage.btnPressedPrev.esc_resume  = true
    Stage.btnPressedPrev.esc_lobby   = true
    Stage.btnPressedPrev.esc_setting = true
    Stage.btnPressedPrev.esc_title   = true
    Stage.btnPressedPrev.esc_quit    = true

    if Stage.escOpen then
        Stage.escOpenedAt = now
        Stage.wasSettingOpen = Stage.isNativeSettingOpen()
        Stage.renderEscMenu()
        playSE("/Game/Bacchus/Audio/SE/OpenMenu.OpenMenu", 0.85)
    else
        Stage.wasSettingOpen = false
        for _, sw in ipairs(FindAllOf("WB_Setting_C") or {}) do
            if nm(sw) ~= "WB_Setting_C" and isValid(sw) then pcall(function() sw:SetVisibility(1) end) end
        end
        Stage.renderEscMenu()
        restoreGameAndUIInputMode()
        playSE("/Game/Bacchus/Audio/SE/CancelSelected.CancelSelected", 0.75)
    end
    Stage.dirty = true
end

-- 实际打出/弃掉手牌 visIdx（客机即时乐观出牌 + 按 uid 发送给主机，彻底消除粘手感！）
function Stage.executePlayHandCard(visIdx)
    local S = Stage.S
    if not S or S.activeSeat ~= Stage.mySeat or Stage.mamboPause then return false end
    local pSelf = Stage.getSelfPlayer()
    local visHand = Stage.getVisibleSelfHand(pSelf)
    local card = visHand[visIdx]
    if not card then return false end
    if S.phase == "card" and card.def and card.def.passive then
        playSE("/Game/Bacchus/Audio/SE/CancelSelected.CancelSelected", 0.75)
        Stage.selectedHandIdx = visIdx
        Stage.dirty = true
        return false
    end

    -- 找回该牌在 pSelf.hand 中的真实索引
    local realIdx = visIdx
    for i, hc in ipairs(pSelf.hand or {}) do
        if hc == card or (card.uid and hc.uid == card.uid) then realIdx = i; break end
    end

    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil

    if Stage.netRole == "client" then
        local hostSid = (Stage.matchHostSteamId and Stage.matchHostSteamId ~= "") and Stage.matchHostSteamId or (Net.state.ownerId or "")
        if hostSid ~= "" then
            local kind = (S.phase == "discard") and "discard" or "play"
            sendClientActReliable(hostSid, { t = "act", kind = kind, v = realIdx, uid = card.uid })
            -- 0ms 乐观离手：立刻从手牌隐藏并播放飞牌演出，再也不粘手！
            if card.uid then
                Stage.pendingClientRemovedUids[card.uid] = os.clock() + 2.2
            end
            if kind == "play" and card.def and card.def.id ~= "c_mambo" then
                Stage.triggerCardAnim(Stage.mySeat, card.def)
                Stage.clientOptimisticAnim = { cardId = card.def.id, untilClk = os.clock() + 1.5 }
            else
                playSE("/Game/Bacchus/Audio/SE/ClickHand.ClickHand", 0.8)
            end
            Stage.dirty = true
            return true
        end
        return false
    end

    return Stage.hostExecuteSeatAction(Stage.mySeat, (S.phase == "discard") and "discard" or "play", realIdx, card.uid)
end

-- 底部手牌点击逻辑（流畅兼顾「直接双击出牌」与「单击看效 → 再单击取消 / 选中双击出牌」）：
--   1) 未选中 → 单击立即选中（上抬放大 + 显示完整效果说明，记录 selectedAt）
--   2) 已选中同一张牌：
--      - 若刚选中 <=0.42s（玩家直接双击！）或处于 pendingDeselect 0.48s 窗口内 → 立即出牌！
--      - 否则（看完说明想操作）启动 0.48s 窗口：0.48s 内再点一下即出牌，不点则取消选中！
--   3) 已选中别的牌 → 切换选中到新点击的牌！
function Stage.onClickHandCard(idx)
    if Stage.escOpen or Stage.mode ~= "match" or not Stage.S then return end
    local pSelf = Stage.getSelfPlayer()
    local hand = Stage.getVisibleSelfHand(pSelf)
    if not hand[idx] then return end
    local now = os.clock()
    local S = Stage.S
    local canPlay = (S.activeSeat == Stage.mySeat and (S.phase == "card" or S.phase == "discard"))

    if Stage.selectedHandIdx ~= idx then
        Stage.selectedHandIdx = idx
        Stage.selectedAt = now
        Stage.pendingDeselect = nil
        playSE("/Game/Bacchus/Audio/SE/ClickHand.ClickHand", 0.75)
        Stage.dirty = true
        return
    end

    -- 已经是选中状态：直接双击（<=0.42s）或选中后再双击（pendingDeselect 0.48s 内）均立刻出牌！
    local isDirectDbl = (now - (Stage.selectedAt or -10)) <= 0.42
    local isSelDbl    = (Stage.pendingDeselect ~= nil and Stage.pendingDeselect.idx == idx)
    if isDirectDbl or isSelDbl then
        Stage.pendingDeselect = nil
        if canPlay then
            Stage.executePlayHandCard(idx)
        else
            Stage.selectedHandIdx = nil
            playSE("/Game/Bacchus/Audio/SE/CancelSelected.CancelSelected", 0.65)
            Stage.dirty = true
        end
    else
        -- 已选中且停顿看完了效果：再点 1 下启动 0.48s 窗口，紧接第 2 下即出牌，不点则取消选中！
        Stage.pendingDeselect = { idx = idx, waitSec = 0.48 }
    end
end

function Stage.actionPrimary()
    if Stage.escOpen then
        if (os.clock() - (Stage.escOpenedAt or 0)) >= 0.35 then Stage.toggleEscMenu(false, "space_close") end
        return
    end
    if Stage.mode == "lobby" then Stage.lobbyStartMatch(); return end
    local S = Stage.S
    if not S then return end
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil

    if Stage.netRole == "client" then
        if S.activeSeat == Stage.mySeat and (S.phase == "card" or S.phase == "discard") then
            local hostSid = (Stage.matchHostSteamId and Stage.matchHostSteamId ~= "") and Stage.matchHostSteamId or (Net.state.ownerId or "")
            if hostSid ~= "" then
                resetBtnState(Stage.ui.btnDoneCard)
                Stage.btnPressedPrev.done_card = true
                sendClientActReliable(hostSid, { t = "act", kind = (S.phase == "discard") and "finish_discard" or "done" })
                playSE("/Game/Bacchus/Audio/SE/ClickButton.ClickButton", 0.8)
            end
        end
        return
    end

    if S.activeSeat == Stage.mySeat and (S.phase == "card" or S.phase == "discard") then
        Stage.hostExecuteSeatAction(Stage.mySeat, (S.phase == "discard") and "finish_discard" or "done")
    else
        Stage.hostAdvancePhaseByTimer()
    end
end

function Stage.actionCup(idx)
    if Stage.escOpen or Stage.mamboPause or Stage.mode ~= "match" or not Stage.S then return end
    local S = Stage.S
    if S.activeSeat ~= Stage.mySeat then return end
    if S.phase ~= "man_cup" and S.phase ~= "pick" then return end
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil

    if Stage.netRole == "client" then
        local hostSid = (Stage.matchHostSteamId and Stage.matchHostSteamId ~= "") and Stage.matchHostSteamId or (Net.state.ownerId or "")
        if hostSid ~= "" then
            sendClientActReliable(hostSid, { t = "act", kind = S.phase, v = idx })
            playSE("/Game/Bacchus/Audio/SE/SelectGlass.SelectGlass", 0.85)
        end
        return
    end

    Stage.hostExecuteSeatAction(Stage.mySeat, S.phase, idx)
end

function Stage.actionDigit(n)
    if Stage.escOpen or Stage.mamboPause then return end
    if Stage.mode == "lobby" then
        if n >= 1 and n <= 3 then Stage.lobbyPickFrame(n) end
        return
    end
    local S = Stage.S
    if not S then return end
    if S.activeSeat == Stage.mySeat and (S.phase == "pick" or S.phase == "man_cup") then
        if n >= 1 and n <= 3 then Stage.actionCup(n) end
    else
        Stage.onClickHandCard(n)
    end
end

function Stage.actionRestart()
    local prevRole = Stage.netRole
    if prevRole == "host" and Stage.mode == "match" then
        Net.broadcastPacket({ t = "to_lobby" })
        Net.setJoinable(true)
    elseif prevRole == "client" and Stage.mode == "match" then
        local hostSid = (Stage.matchHostSteamId and Stage.matchHostSteamId ~= "") and Stage.matchHostSteamId or (Net.state.ownerId or "")
        if hostSid ~= "" then Net.sendPacket(hostSid, { t = "leave_match" }) end
        -- 客户端中途主动离开对局：退出旧房并新建自己的大厅
        Net.leave()
        Stage.lobbyAutoHosted = false
    end
    Stage.stopMamboPause()
    Stage.setSelfDrunkEffect(false, 0)
    Stage.slotDrop = {}
    Stage.winnerDrinkSeq = nil
    Stage.abortedReturnTimer = nil
    Stage.mode = "lobby"
    Stage.S = nil
    Stage.netRole = "solo"
    Stage.matchHostSteamId = ""
    Stage.mySeat = 1
    Stage.lobbyReady = false
    Stage.lobbyStartCountdown = nil
    Stage.escOpen = false
    Stage.wasSettingOpen = false
    Stage.setNativeGameMenuBlocked(true)
    Stage.setStageLevelLookSuppressed(true)
    setUINavMouseFreeMode(true)
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil
    Stage.pendingClientRemovedUids = {}
    Stage.clientOptimisticAnim = nil
    Stage.pendingClientAct = nil
    Stage.pending = {}
    Stage.lobbyInputBlockUntil = os.clock() + 0.55
    -- 强制释放全部按钮的 Slate 按压态并锁住上升沿，彻底根治退出 AI 对战后反复重进！
    resetBtnState(Stage.ui.btnReady)
    resetBtnState(Stage.ui.btnDoneCard)
    Stage.btnPressedPrev.ready = true
    Stage.btnPressedPrev.done_card = true
    Stage.btnPressedPrev.esc_lobby = true
    Stage.lastVisualPhase = ""
    Stage.livingSlots = {}
    Stage.cardAnim = nil
    Stage.aiWaitSec = 0
    Stage.syncMyLobbyProfileToSteam()
    Stage.dirty = true
end

function Stage.actionReturnTitle()
    if Stage.netRole == "client" and Stage.mode == "match" then
        local hostSid = (Stage.matchHostSteamId and Stage.matchHostSteamId ~= "") and Stage.matchHostSteamId or (Net.state.ownerId or "")
        if hostSid ~= "" then Net.sendPacket(hostSid, { t = "leave_match" }) end
    elseif Stage.netRole == "host" and Stage.mode == "match" then
        Net.broadcastPacket({ t = "to_lobby" })
    end
    Stage.matchHostSteamId = ""
    Stage.setVoiceBgmDucking(false)
    setUINavMouseFreeMode(false)
    Stage.setStageLevelLookSuppressed(false)
    Stage.setNativeGameMenuBlocked(false)
    Net.leave()
    Stage.stopMamboPause()
    Stage.setSelfDrunkEffect(false, 0)
    Stage.slotDrop = {}
    Stage.winnerDrinkSeq = nil
    Stage.active = false
    Stage.escOpen = false
    Stage.wasSettingOpen = false
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil
    Stage.livingSlots = {}
    Stage.cardAnim = nil
    -- 离开联机房时 100% 恢复用户原始单机音量、单机对话与输入模式，保证单机模式与存档零影响！
    Stage.restoreGlobalAudio()
    restoreGameAndUIInputMode()
    Stage.hideSelfScoreBoard()
    Stage.setLobbyWallVisible(false)
    Stage.destroyWidgets()
    if _G.PVP then
        _G.PVP.state = "title"
        _G.PVP.takenOver = false
    end
    local pc = FindFirstOf("PlayerController")
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    if isValid(pc) and isValid(gs) then
        pcall(function() gs:OpenLevel(pc, FName("/Game/Bacchus/Maps/Boot"), true, "") end)
    end
end

function Stage.handleMouseClick()
    if not (Stage.active and Stage.built) then return end
    local now = os.clock()
    if (now - (Stage.lastClickTime or -10)) < 0.035 then return end
    Stage.lastClickTime = now

    if Stage.escOpen then
        if Stage.handleNativeEscMenuClick() then return end
        -- 兜底矩形热区（仅限 esc 层，防止点击穿透到背后牌桌）
        local mx, my = getMouseViewportXY()
        if mx and my then
            for i = #Stage.clickZones, 1, -1 do
                local z = Stage.clickZones[i]
                if z.layer == "esc" and z.visible and mx >= z.x and mx <= (z.x + z.w) and my >= z.y and my <= (z.y + z.h) then
                    pcall(z.onClick)
                    return
                end
            end
        end
        return
    end

    -- 1. 优先用 Unreal 原生 Slate IsHovered() 精准命中所有可见 UMG 按钮与手牌
    if not Stage.escOpen then
        if isBtnHovered(Stage.ui.btnEscIcon) then Stage.toggleEscMenu(); return end
        if Stage.mamboPause then return end
        if Stage.mode == "lobby" then
            if isBtnHovered(Stage.ui.btnPrevArt)  then Stage.lobbyStepArt(-1); return end
            if isBtnHovered(Stage.ui.btnNextArt)  then Stage.lobbyStepArt(1); return end
            if Stage.ui.zInvite and Stage.ui.zInvite.visible and isBtnHovered(Stage.ui.btnInvite) then return end
            if Stage.ui.zJoinClip and Stage.ui.zJoinClip.visible and isBtnHovered(Stage.ui.btnJoinClip) then Stage.lobbyJoinClipboard(); return end
            if isBtnHovered(Stage.ui.btnReady)    then Stage.lobbyStartMatch(); return end
        elseif Stage.mode == "match" then
            if Stage.ui.zDoneCard and Stage.ui.zDoneCard.visible and isBtnHovered(Stage.ui.btnDoneCard) then
                Stage.actionPrimary(); return
            end
            for i = 1, 9 do
                local slot = Stage.ui.hand[i]
                if slot and slot.z and slot.z.visible and isBtnHovered(slot.card) then
                    Stage.onClickHandCard(i); return
                end
            end
            local cupHit = findHoveredCupIdx()
            if cupHit then
                Stage.actionCup(cupHit); return
            end
        end
    end

    -- 3. 兜底矩形热区检测（覆盖 3D 大厅画框与未命中 Slate Hover 的边缘情况）
    local mx, my = getMouseViewportXY()
    if not (mx and my) then return end
    local wantLayer = Stage.escOpen and "esc" or "main"
    for i = #Stage.clickZones, 1, -1 do
        local z = Stage.clickZones[i]
        if z.layer == wantLayer and z.visible and mx >= z.x and mx <= (z.x + z.w) and my >= z.y and my <= (z.y + z.h) then
            pcall(z.onClick)
            return
        end
    end
    if not Stage.escOpen and Stage.selectedHandIdx ~= nil then
        Stage.selectedHandIdx = nil
        Stage.pendingDeselect = nil
        Stage.dirty = true
    end
end

function Stage.bindInputs()
    if Stage.keysBound then return end
    Stage.keysBound = true
    -- 关键修复：永远通过 _G.PvpStage 投递输入，绝不捕获局部 Stage 上值，彻底根治热重载后点击失灵！
    local function push(cmd, arg)
        local cur = _G.PvpStage
        if not (cur and cur.active) then return end
        cur.pending[#cur.pending + 1] = { cmd = cmd, arg = arg }
    end
    local function bind(k, cmd, arg) if k then pcall(function() RegisterKeyBind(k, function() push(cmd, arg) end) end) end end
    bind(Key.LEFT_MOUSE_BUTTON, "click")
    bind(Key.SPACE_BAR or Key.SPACE, "primary")
    -- 注：ESC 改由 frameTick IsInputKeyDown + C++ 硬件 GetAsyncKeyState(VK_ESCAPE) 双纯上升沿触发，
    -- 不再用 RegisterKeyBind(ESCAPE)，彻底杜绝按住/OS 按键连发导致菜单闪一下立刻消失！
    bind(Key.A, "art_prev")
    bind(Key.D, "art_next")
    bind(Key.LEFT_ARROW or Key.LEFT, "art_prev")
    bind(Key.RIGHT_ARROW or Key.RIGHT, "art_next")
    for i, k in ipairs({ Key.ONE, Key.TWO, Key.THREE, Key.FOUR, Key.FIVE, Key.SIX, Key.SEVEN, Key.EIGHT, Key.NINE }) do
        bind(k, "digit", i)
    end
end

-- ============================================================
--  唯一 GameThread 30fps 串行主循环
-- ============================================================
function Stage.frameLoop(myGen)
    if not Stage.active or Stage.loopGen ~= myGen then return end
    -- 关键加固：永远先排程下一帧并保护单帧逻辑，绝不因任何单帧异常导致主循环停摆卡死！
    local okTick, errTick = pcall(Stage.frameTick)
    if not okTick then
        L("frameTick ERR (recovered): " .. tostring(errTick))
    end
    if Stage.active and Stage.loopGen == myGen then
        ExecuteInGameThreadWithDelay(33, function() pcall(Stage.frameLoop, myGen) end)
    end
end

function Stage.frameTick()
    Stage.frameCount = Stage.frameCount + 1
    -- 绝对安全锁：每 15 帧校验仍在 LV_Sandbox_MainGame，一旦玩家离开沙盒立刻自动停机并复原单机音频！
    if Stage.frameCount % 15 == 1 and not isInSandboxWorld() then
        Stage.active = false
        Stage.stopMamboPause()
        setUINavMouseFreeMode(false)
        Stage.setStageLevelLookSuppressed(false)
        Stage.setNativeGameMenuBlocked(false)
        Stage.restoreGlobalAudio()
        Stage.destroyWidgets()
        L("Safety guard: left LV_Sandbox_MainGame -> Stage shut down cleanly")
        return
    end
    local nowClk = os.clock()
    local dt = Stage.lastFrameClock and (nowClk - Stage.lastFrameClock) or 0.033
    Stage.lastFrameClock = nowClk
    if dt < 0.005 then dt = 0.005 elseif dt > 0.12 then dt = 0.12 end

    -- 0. 原生 GameThread 鼠标左键 & ESC 上升沿检测（彻底解决漏点 & 多次按 ESC 失效！）
    local pc = FindFirstOf("PlayerController")
    if isValid(pc) then
        local okK, lmbDown = pcall(function() return pc:IsInputKeyDown({ KeyName = FName("LeftMouseButton") }) end)
        if okK then
            local down = (lmbDown == true)
            if down and not Stage.lmbWasDown then
                Stage.pending[#Stage.pending + 1] = { cmd = "click" }
            end
            Stage.lmbWasDown = down
        end
        -- 仅当 C++ 硬件 ESC 桥未就绪时才启用 Lua IsInputKeyDown 兜底，避免双源在卡顿瞬间先后触发导致“闪一下就关”！
        if not Stage.hasCppEscBridge then
            local okE, escDown = pcall(function() return pc:IsInputKeyDown({ KeyName = FName("Escape") }) end)
            if okE then
                local down = (escDown == true)
                if down and not Stage.escWasDown then
                    Stage.pending[#Stage.pending + 1] = { cmd = "esc", arg = "lua_esc" }
                end
                Stage.escWasDown = down
            end
        end
    end

    -- 原版「游戏设置」开关状态切换时按需刷新一次 ESC 菜单显隐（绝不逐帧重绘，零闪烁！）
    local settingOpenNow = false
    if Stage.escOpen then
        settingOpenNow = Stage.isNativeSettingOpen()
        if settingOpenNow ~= Stage.wasSettingOpen then
            Stage.wasSettingOpen = settingOpenNow
            setUINavMouseFreeMode(not settingOpenNow)
            Stage.renderEscMenu()
        end
    end

    -- 防按 T 语音（或任何键盘按键）触发 UINav 切到键盘模式并把鼠标锁/藏在屏幕中央！
    if not settingOpenNow then
        local uinav = instOf("UINavPCComponent")
        local needRestore = false
        local shownVal, uinavType = true, 2
        if isValid(pc) then
            local okS, sv = pcall(function() return pc.bShowMouseCursor end)
            if okS and sv ~= true then shownVal = false; needRestore = true end
        end
        if isValid(uinav) then
            local okH, ah = pcall(function() return uinav.AutoHideMouse end)
            if okH and ah ~= 0 then pcall(function() uinav.AutoHideMouse = 0 end) end
            local okT, it = pcall(function() return uinav.CurrentInputType end)
            if okT and it ~= 2 then
                uinavType = it
                pcall(function() uinav.CurrentInputType = 2 end)
                needRestore = true
            end
        end
        if needRestore then
            restoreGameAndUIInputMode()
            if Net.state and Net.state.selfTalking and (nowClk - (Stage.lastMouseGuardLog or -10)) > 2.0 then
                Stage.lastMouseGuardLog = nowClk
                L("MouseGuard restored cursor during PTT (show=" .. tostring(shownVal) .. " uinavType=" .. tostring(uinavType) .. ")")
            end
        end
    end

    -- 0.5 原生 Slate UButton::IsPressed() 上升沿轮询
    -- 关键加固：按钮不可见/在 ESC 菜单中时将 btnPressedPrev 设为 true（而非 false！），
    -- 从而彻底杜绝任何因隐藏前未收到 MouseUp 导致卡死 bIsPressed=true 的按钮在重新显示瞬间自动误触发！
    if not Stage.escOpen then
        Stage.btnPressedPrev.esc_resume  = true
        Stage.btnPressedPrev.esc_lobby   = true
        Stage.btnPressedPrev.esc_setting = true
        Stage.btnPressedPrev.esc_title   = true
        Stage.btnPressedPrev.esc_quit    = true
        pollButtonPressed("esc_icon", Stage.ui.btnEscIcon, function() Stage.toggleEscMenu(nil, "esc_icon") end)
        if Stage.mode == "lobby" then
            Stage.btnPressedPrev.done_card = true
            for i = 1, 9 do Stage.btnPressedPrev["hand_" .. i] = true end
            if pollButtonPressed("prev_art",  Stage.ui.btnPrevArt,  function() Stage.lobbyStepArt(-1) end) then end
            if pollButtonPressed("next_art",  Stage.ui.btnNextArt,  function() Stage.lobbyStepArt(1) end) then end
            if Stage.ui.zInvite and Stage.ui.zInvite.visible then
                if pollButtonPressed("invite", Stage.ui.btnInvite, function() Stage.lobbyInviteFriend() end) then end
            else Stage.btnPressedPrev.invite = true end
            if Stage.ui.zJoinClip and Stage.ui.zJoinClip.visible then
                if pollButtonPressed("join_clip", Stage.ui.btnJoinClip, function() Stage.lobbyJoinClipboard() end) then end
            else Stage.btnPressedPrev.join_clip = true end
            if pollButtonPressed("ready",     Stage.ui.btnReady,    function() Stage.lobbyStartMatch() end) then end
        elseif Stage.mode == "match" and not Stage.mamboPause then
            Stage.btnPressedPrev.prev_art  = true
            Stage.btnPressedPrev.next_art  = true
            Stage.btnPressedPrev.invite    = true
            Stage.btnPressedPrev.join_clip = true
            Stage.btnPressedPrev.ready     = true
            if Stage.ui.zDoneCard and Stage.ui.zDoneCard.visible then
                pollButtonPressed("done_card", Stage.ui.btnDoneCard, function() Stage.actionPrimary() end)
            else Stage.btnPressedPrev.done_card = true end
            for i = 1, 9 do
                local slot = Stage.ui.hand[i]
                if slot and slot.z and slot.z.visible then
                    if pollButtonPressed("hand_" .. i, slot.card, function() Stage.onClickHandCard(i) end, 0.035) then break end
                else
                    Stage.btnPressedPrev["hand_" .. i] = true
                end
            end
        end
    else
        Stage.btnPressedPrev.esc_icon  = true
        Stage.btnPressedPrev.prev_art  = true
        Stage.btnPressedPrev.next_art  = true
        Stage.btnPressedPrev.invite    = true
        Stage.btnPressedPrev.join_clip = true
        Stage.btnPressedPrev.ready     = true
        Stage.btnPressedPrev.done_card = true
        for i = 1, 9 do Stage.btnPressedPrev["hand_" .. i] = true end
        if (not settingOpenNow) and (nowClk - (Stage.escOpenedAt or 0)) >= 0.22 then
            pollButtonPressed("esc_resume",  Stage.ui.btnEscResume,  function() Stage.toggleEscMenu(false, "poll_resume") end)
            if Stage.mode == "match" then
                pollButtonPressed("esc_lobby", Stage.ui.btnEscLobby, function() Stage.toggleEscMenu(false, "poll_lobby"); Stage.actionRestart() end)
            else
                Stage.btnPressedPrev.esc_lobby = true
            end
            pollButtonPressed("esc_setting", Stage.ui.btnEscSetting, function() Stage.actionOpenSettings() end)
            pollButtonPressed("esc_title",   Stage.ui.btnEscTitle,   function() Stage.actionReturnTitle() end)
            pollButtonPressed("esc_quit",    Stage.ui.btnEscQuit,    function() Stage.actionQuitGame() end)
        else
            Stage.btnPressedPrev.esc_resume  = true
            Stage.btnPressedPrev.esc_lobby   = true
            Stage.btnPressedPrev.esc_setting = true
            Stage.btnPressedPrev.esc_title   = true
            Stage.btnPressedPrev.esc_quit    = true
        end
    end

    -- 1. 消费同步按键/点击队列
    if #Stage.pending > 0 then
        local q = Stage.pending
        Stage.pending = {}
        for _, ev in ipairs(q) do
            if ev.cmd == "click" then Stage.handleMouseClick()
            elseif ev.cmd == "primary" then Stage.actionPrimary()
            elseif ev.cmd == "esc" then Stage.toggleEscMenu(nil, ev.arg)
            elseif ev.cmd == "digit" then Stage.actionDigit(ev.arg)
            elseif ev.cmd == "art_prev" then Stage.lobbyStepArt(-1)
            elseif ev.cmd == "art_next" then Stage.lobbyStepArt(1) end
        end
    end

    -- 2. 单击取消选中计时器（0.30s 内未双击则取消选中）
    if Stage.pendingDeselect then
        Stage.pendingDeselect.waitSec = Stage.pendingDeselect.waitSec - dt
        if Stage.pendingDeselect.waitSec <= 0 then
            Stage.pendingDeselect = nil
            Stage.selectedHandIdx = nil
            playSE("/Game/Bacchus/Audio/SE/CancelSelected.CancelSelected", 0.65)
            Stage.dirty = true
        end
    end

    -- 3. 吊台展示期持续锁定酒瓶数值（防任何单机悬停/蓝图事件把度数重置成 1！）
    if Stage.mode == "match" and Stage.S and Stage.S.phase == "preview" and Stage.trayReapplyVals then
        if Stage.trayReapplyFrames > 0 then
            Stage.trayReapplyFrames = Stage.trayReapplyFrames - 1
            if Stage.trayReapplyFrames == 10 or Stage.trayReapplyFrames == 0 then
                local ds = getActiveTrayDrinks()
                for i = 1, math.min(3, #ds) do applyTrayBottleVisual(ds[i], Stage.trayReapplyVals[i]) end
            end
        elseif Stage.frameCount % 6 == 0 then
            local ds = getActiveTrayDrinks()
            for i = 1, math.min(3, #ds) do applyDrinkNumberVisual(ds[i], Stage.trayReapplyVals[i]) end
        end
    end

    -- 4. Steam 网络同步 + 加载黑屏淡出 + 30fps 活物画晃动 + 曼波30s暂停演出 + 3D 盲杯悬停微浮 + 出牌演出 + 自动倒计时 + AI
    Stage.stepNetwork(dt)
    Stage.stepLoadingCurtain(dt)
    Stage.stepLivingAnimation(dt)
    Stage.stepMamboPause(dt)
    Stage.stepCupHover()
    Stage.stepCardAnim(dt)
    Stage.stepPhaseTimer(dt)
    Stage.stepAI(dt)

    -- 5. 高频巡检压制单机教学弹窗（防止新号弹出「俄罗斯轮盘赌豪饮生存战」盖住选画墙）；选画大厅同步压制单机延迟刷出的酒瓶
    if Stage.frameCount % 6 == 0 then
        local removedTut = false
        for _, cn in ipairs({ "WB_TutorialDialog_C", "WB_TutorialDialogButton_C", "WB_TipsList_C", "WB_MainGame_FamTrickHelpDialog_C", "WB_SoulTrickHelpDialog_C", "WB_MainGame_SelectGlassGuide_C", "WB_MainGame_BeforeStart_C", "WB_MainGame_BeforeStart_V2_C" }) do
            for _, v in ipairs(FindAllOf(cn) or {}) do
                if nm(v) ~= cn and isValid(v) then
                    local inv = false pcall(function() inv = v:IsInViewport() end)
                    pcall(function() v:SetVisibility(1) end)
                    if inv then
                        pcall(function() v:RemoveFromParent() end)
                        removedTut = true
                    end
                end
            end
        end
        if removedTut and not Stage.escOpen then
            pcall(restoreGameAndUIInputMode)
        end
    end
    if Stage.mode == "lobby" and Stage.frameCount % 5 == 0 then
        for _, cn in ipairs({ "BP_DrinkBoard_C", "BP_Drink_C", "BP_Glass_C" }) do
            for _, v in ipairs(FindAllOf(cn) or {}) do
                if nm(v) ~= cn and isValid(v) then pcall(function() v:SetActorHiddenInGame(true) end) end
            end
        end
    end
    if Stage.frameCount % 10 == 0 then
        Stage.enforceDialogueLock()
    end
    if Stage.frameCount % 30 == 0 then
        Stage.prepareNative3DStage()
    end

    -- 6. 按需重绘 UI
    if Stage.dirty then
        Stage.dirty = false
        Stage.render()
    end
end

function Stage.start()
    L("=== Stage v6.0 start (Steam Lobby + 2P/3P P2P Sync + Disconnect Recovery + Portable Assets) ===")
    math.randomseed(os.time() % 99991)
    Stage.mode = "lobby"
    Stage.netRole = "solo"
    Stage.mySeat = 1
    Stage.lobbyReady = false
    Stage.lobbyAutoHosted = false
    Stage.lobbyStartCountdown = nil
    Stage.lastLobbySig = ""
    Stage.escOpen = false
    Stage.wasSettingOpen = false
    Stage.setNativeGameMenuBlocked(true)
    Stage.setStageLevelLookSuppressed(true)
    setUINavMouseFreeMode(true)
    Stage.selectedHandIdx = nil
    Stage.pendingDeselect = nil
    Stage.livingSlots = {}
    Stage.cardAnim = nil
    Stage.aiWaitSec = 0
    Stage.frameCount = 0
    Net.pollState()
    Stage.lastNetEscSeq = (Net.state and Net.state.escSeq ~= nil) and Net.state.escSeq or nil
    Stage.hasCppEscBridge = (Stage.lastNetEscSeq ~= nil)
    Stage.bindInputs()
    Stage.active = true
    Stage.dirty = false
    Stage.loopGen = (Stage.loopGen or 0) + 1
    local myGen = Stage.loopGen

    ExecuteInGameThread(function()
        local ok, err = pcall(function()
            Stage.buildUI()
            Stage.render()
        end)
        if not ok then L("start err: " .. tostring(err)) end
        ExecuteInGameThreadWithDelay(33, function() pcall(Stage.frameLoop, myGen) end)
    end)
end

L("pvp_stage.lua v5.1 loaded")
return Stage
