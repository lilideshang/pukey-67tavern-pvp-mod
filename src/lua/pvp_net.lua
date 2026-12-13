--[[
    PUKEY 联机模式 · Steam P2P 同步与便携路径模块 (pvp_net.lua)
    ==========================================================================
    职责：
      1. 自动定位 Mod 根目录（100% 便携相对路径，解压即用）
      2. 对接 PukeyPvPMod.dll 内置 Steam 大厅 & Channel 7 P2P 通道（steam_state.lua / steam_tx.txt / steam_rx.txt）
      3. 主机权威状态快照构建（严格隐藏对手手牌与隐藏醉酒度，防剧透防作弊）与事件流同步
--]]

local Net = {}

-- 解析当前脚本所在目录（...\ue4ss\Mods\PUKEYPvP\Scripts\ -> ...\ue4ss\Mods\PUKEYPvP\；兼容中文安装路径！）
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
    local parent = dir:match("^(.*\\)Scripts\\$")
    if parent and okRoot(parent) then return parent end
    -- 兼容中文/非 ASCII Steam 游戏安装路径（通过相对路径绕过 Windows Lua ANSI fopen 编码问题）
    for _, rel in ipairs({ "Mods\\PUKEYPvP\\", "ue4ss\\Mods\\PUKEYPvP\\" }) do
        if okRoot(rel) then return rel end
    end
    if parent then return parent end
    -- 兜底相对路径
    local gameMod = "ue4ss\\Mods\\PUKEYPvP\\"
    if okRoot(gameMod) then return gameMod end
    return dir
end

Net.modRoot    = detectModRoot()
Net.runtimeDir = Net.modRoot .. "runtime\\"
Net.assetsDir  = Net.modRoot .. "assets\\"
Net.statePath  = Net.runtimeDir .. "steam_state.lua"
Net.txPath     = Net.runtimeDir .. "steam_tx.txt"
Net.rxPath     = Net.runtimeDir .. "steam_rx.txt"
Net.rxProcPath = Net.runtimeDir .. "steam_rx.proc"
Net.mamboCmd   = Net.runtimeDir .. "mambo_audio.txt"

function Net.fileExists(path)
    if not path or path == "" then return false end
    local f = io.open(path, "rb")
    if f then f:close(); return true end
    return false
end

-- 解析便携素材路径（使用 Mod 内置 assets\ 目录）
function Net.resolveAsset(subPath, devFallback)
    local p1 = Net.assetsDir .. subPath
    if Net.fileExists(p1) then return p1 end
    if devFallback and Net.fileExists(devFallback) then return devFallback end
    return p1
end

-- ============================================================
--  Steam 大厅状态与命令发送
-- ============================================================
Net.state = {
    ready = false,
    steamId = "0",
    persona = "玩家",
    lobbyId = "",
    ownerId = "",
    isHost = false,
    status = "init",
    lastErr = "",
    members = {},
}

local function sendCmd(line)
    local f = io.open(Net.txPath, "ab")
    if f then
        f:write(line .. "\n")
        f:close()
        return true
    end
    return false
end

function Net.host()           return sendCmd("host") end
function Net.join(lobbyId)    return sendCmd("join|" .. tostring(lobbyId or "")) end
function Net.joinClipboard()  return sendCmd("join_clip") end
function Net.copyLobby()      return sendCmd("copy_lobby") end
function Net.leave()          return sendCmd("leave") end
function Net.invite()         return sendCmd("invite") end
function Net.setJoinable(b)   return sendCmd("joinable|" .. (b and "1" or "0")) end
function Net.setProfile(frame, art, ready)
    return sendCmd(string.format("profile|%d|%d|%d", tonumber(frame) or 1, tonumber(art) or 1, ready and 1 or 0))
end

function Net.writeMamboAudio(cmd)
    local f = io.open(Net.mamboCmd, "wb")
    if f then f:write(cmd); f:close() end
end

-- ============================================================
--  安全 Lua 表序列化 / 反序列化（支持中文 UTF-8、嵌套表、零外部依赖）
-- ============================================================
local function serializeVal(v, depth)
    local tv = type(v)
    if tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        return tostring(v)
    elseif tv == "boolean" then
        return v and "true" or "false"
    elseif tv == "string" then
        return string.format("%q", v)
    elseif tv == "table" then
        if depth > 8 then return "{}" end
        local parts = {}
        local isArr = true
        local maxI = 0
        for k, _ in pairs(v) do
            if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
                isArr = false; break
            end
            if k > maxI then maxI = k end
        end
        if isArr and maxI > 0 and maxI <= 256 then
            for i = 1, maxI do
                parts[#parts + 1] = serializeVal(v[i], depth + 1)
            end
        else
            for k, val in pairs(v) do
                if val ~= nil then
                    local ks
                    if type(k) == "string" and k:match("^[A-Za-z_][A-Za-z0-9_]*$") then
                        ks = k .. "="
                    elseif type(k) == "number" then
                        ks = "[" .. tostring(k) .. "]="
                    else
                        ks = "[" .. string.format("%q", tostring(k)) .. "]="
                    end
                    parts[#parts + 1] = ks .. serializeVal(val, depth + 1)
                end
            end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "nil"
end

function Net.encodeTable(tbl)
    return "return " .. serializeVal(tbl, 0)
end

function Net.decodeTable(str)
    if type(str) ~= "string" or str == "" then return nil end
    local fn = load(str, "netpkt", "t", {})
    if not fn then return nil end
    local ok, res = pcall(fn)
    if ok and type(res) == "table" then return res end
    return nil
end

local function hexEncode(s)
    return (s:gsub(".", function(c) return string.format("%02x", string.byte(c)) end))
end

local function hexDecode(h)
    return (h:gsub("%x%x", function(cc) return string.char(tonumber(cc, 16)) end))
end

function Net.sendPacket(toSteamId, pkt)
    if not toSteamId or toSteamId == "" or toSteamId == Net.state.steamId then return false end
    local raw = Net.encodeTable(pkt)
    return sendCmd("send|" .. tostring(toSteamId) .. "|" .. hexEncode(raw))
end

function Net.broadcastPacket(pkt)
    local raw = Net.encodeTable(pkt)
    return sendCmd("bcast|" .. hexEncode(raw))
end

-- 读取最新 Steam 大厅状态快照
function Net.pollState()
    if not Net.fileExists(Net.statePath) then return Net.state end
    local ok, tbl = pcall(dofile, Net.statePath)
    if ok and type(tbl) == "table" then
        Net.state = tbl
        if type(Net.state.members) ~= "table" then Net.state.members = {} end
    end
    return Net.state
end

-- 消费全部收到的 P2P 消息，返回数组 { { from = steamId, pkt = table }, ... }
function Net.pollMessages()
    local list = {}
    if not Net.fileExists(Net.rxPath) then return list end
    os.remove(Net.rxProcPath)
    local okRen = os.rename(Net.rxPath, Net.rxProcPath)
    if not okRen then return list end
    local f = io.open(Net.rxProcPath, "rb")
    if not f then return list end
    local all = f:read("*a") or ""
    f:close()
    os.remove(Net.rxProcPath)

    for line in all:gmatch("[^\r\n]+") do
        local from, hex = line:match("^([0-9]+)\t([0-9a-fA-F]+)$")
        if from and hex then
            local raw = hexDecode(hex)
            local pkt = Net.decodeTable(raw)
            if pkt then
                list[#list + 1] = { from = from, pkt = pkt }
            end
        end
    end
    return list
end

-- ============================================================
--  主机权威：按目标席位生成防剧透/防作弊过滤后的对局快照
-- ============================================================
function Net.buildFilteredSnapshot(S, forSeat, phaseTimer, events)
    local revealScores = (S.phase == "roundend" or S.phase == "matchend")
    local snapPlayers = {}
    for _, p in ipairs(S.players) do
        local isSelf = (p.seat == forSeat)
        local handIds = nil
        local peeked = nil
        if isSelf then
            handIds = {}
            for _, hc in ipairs(p.hand or {}) do
                handIds[#handIds + 1] = { uid = hc.uid, id = hc.def and hc.def.id or "c_gunmu" }
            end
            peeked = {}
            for k, v in pairs(p.peekedCups or {}) do peeked[k] = v end
        end
        snapPlayers[#snapPlayers + 1] = {
            seat           = p.seat,
            name           = p.name,
            steamId        = p.steamId or "",
            frameId        = p.frameId or p.seat,
            artIdx         = p.artIdx or p.seat,
            isAI           = p.isAI == true,
            disconnected   = p.disconnected == true,
            out            = p.out == true,
            busted         = p.busted == true,
            won            = p.won or 0,
            skipDrinkTurn  = p.skipDrinkTurn == true,
            upsetActive    = p.upsetActive == true,
            upsetTriggered = p.upsetTriggered == true,
            pickedCup      = p.pickedCup,
            handCount      = #(p.hand or {}),
            -- 严格隐藏对手醉酒值：仅自己或回合/全场结算时下发！
            score          = (isSelf or revealScores) and (p.score or 0) or nil,
            effectiveScore = (isSelf or revealScores) and (p.effectiveScore or p.score or 0) or nil,
            hand           = handIds,
            peekedCups     = peeked,
        }
    end

    local snapCups = {}
    for _, c in ipairs(S.cups or {}) do
        -- 永不下发盲杯内部度数，彻底防剧透！
        snapCups[#snapCups + 1] = {
            idx      = c.idx,
            takenBy  = c.takenBy,
            revealed = c.revealed == true,
            isIceTea = c.isIceTea == true,
        }
    end

    -- 仅在 preview 亮瓶阶段下发 3 瓶度数
    local previewVals = {}
    if S.phase == "preview" then
        for i, v in ipairs(S.previewValues or {}) do previewVals[i] = v end
    end

    local rebirths = nil
    if S.lastRebirthEvents and #S.lastRebirthEvents > 0 then
        rebirths = {}
        for _, rb in ipairs(S.lastRebirthEvents) do
            rebirths[#rebirths + 1] = { seat = rb.seat, name = rb.name }
        end
    end

    return {
        t            = "snap",
        round        = S.round,
        turn         = S.turn,
        extra        = S.extra == true,
        phase        = S.phase,
        activeSeat   = S.activeSeat,
        aborted      = S.aborted == true,
        winnerSeat   = S.winner and S.winner.seat or nil,
        lastHeadline = S.lastHeadline or "",
        lastRebirthEvents = rebirths,
        phaseTimer   = math.floor((phaseTimer or 0) * 10 + 0.5) / 10,
        previewValues = previewVals,
        cups         = snapCups,
        players      = snapPlayers,
        events       = events or {},
    }
end

-- 客户端收到主机快照后，重建本地渲染用的只读状态表 S
function Net.applySnapshot(snap, Rules)
    local S = Rules.newState()
    S.round        = snap.round or 1
    S.turn         = snap.turn or 1
    S.extra        = snap.extra == true
    S.phase        = snap.phase or "preview"
    S.activeSeat   = snap.activeSeat or 1
    S.aborted      = snap.aborted == true
    S.lastHeadline = snap.lastHeadline or ""
    S.lastRebirthEvents = snap.lastRebirthEvents or {}
    S.previewValues = snap.previewValues or {}
    S.cups         = {}
    for i, c in ipairs(snap.cups or {}) do
        S.cups[i] = {
            idx = c.idx or i,
            value = 0, -- 客户端永远不持有暗杯真实度数
            takenBy = c.takenBy,
            revealed = c.revealed == true,
            isIceTea = c.isIceTea == true,
        }
    end
    S.players = {}
    for i, sp in ipairs(snap.players or {}) do
        local hand = {}
        for _, hc in ipairs(sp.hand or {}) do
            local def = Rules.cardDefById(hc.id)
            if def then hand[#hand + 1] = { uid = hc.uid or 0, def = def } end
        end
        S.players[i] = {
            seat           = sp.seat or i,
            name           = sp.name or ("玩家" .. i),
            steamId        = sp.steamId or "",
            frameId        = sp.frameId or i,
            artIdx         = sp.artIdx or i,
            isAI           = sp.isAI == true,
            disconnected   = sp.disconnected == true,
            out            = sp.out == true,
            busted         = sp.busted == true,
            won            = sp.won or 0,
            skipDrinkTurn  = sp.skipDrinkTurn == true,
            upsetActive    = sp.upsetActive == true,
            upsetTriggered = sp.upsetTriggered == true,
            pickedCup      = sp.pickedCup,
            handCount      = sp.handCount or #hand,
            score          = sp.score or 0,
            effectiveScore = sp.effectiveScore or sp.score or 0,
            hand           = hand,
            playedCards    = {},
            peekedCups     = sp.peekedCups or {},
        }
    end
    if snap.winnerSeat then
        S.winner = Rules.bySeat(S, snap.winnerSeat)
    end
    return S
end

return Net
