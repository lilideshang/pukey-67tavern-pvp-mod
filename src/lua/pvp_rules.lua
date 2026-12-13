--[[
    PUKEY 联机模式 · 纯规则引擎 v4.0（全新 8 张 4 玫瑰自定义卡池 · 支持被动触发 / 冰红茶 / 30s 曼波暂停 / 全自动 AI）
    ==========================================================================
    8 张全新联机卡牌（旧卡全部废弃）：
      1. 曼波音乐      : 强制暂停游戏并播放 30s 主题曲
      2. 龙像尽显      : 强制让其他未出局玩家当前醉酒值 ÷2（向下取整）
      3. 滚木          : 立刻让自己当前醉酒值归零
      4. 死亡回归      : 【被动·无需打出】在手牌中即生效，爆点(>35)后以 20 点重回酒桌并销毁本牌
      5. 67餐厅        : 场上所有酒的度数 ×3
      6. 你们有点猎奇到我了，但这种程度我轻松绷住 : 本轮不喝酒（跳过本动选杯与饮酒）
      7. 以下犯上      : 本回合结算时若未出局且醉酒值 ≤ 7（7点内），则醉酒值视为 21
      8. MAN!          : 指定场上 1 杯酒变为冰红茶（度数变为 -3）
--]]

local M = {}

M.CFG = {
    Rounds = 3,
    TurnsPerRound = 3,
    BottlesPerTurn = 3,
    MinBottle = 1,
    MaxBottle = 11,
    TargetScore = 21,
    BustLimit = 35,
    HandBase = 3,
    HandCap = 9,
    ExtraCards = 3,
}

M.CARD_POOL = {
    {
        id = "c_mambo",
        name = "曼波音乐",
        short = "暂停30s",
        kind = "mambo",
        passive = false,
        desc = "强制暂停游戏并播放 30 秒主题曲",
        imgFile = "c01_mambo.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0001.DA_SkillItemV2_0001",
        se  = "/Game/Bacchus/Audio/SE/ChallengeBonus.ChallengeBonus",
    },
    {
        id = "c_longxiang",
        name = "龙像尽显",
        short = "他方÷2",
        kind = "halve_others",
        passive = false,
        desc = "强制让其他未出局玩家醉酒值 ÷2（向下取整）",
        imgFile = "c02_longxiang.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0002.DA_SkillItemV2_0002",
        se  = "/Game/Bacchus/Audio/SE/Trick_DemonBlessing.Trick_DemonBlessing",
    },
    {
        id = "c_gunmu",
        name = "滚木",
        short = "自身归零",
        kind = "self_zero",
        passive = false,
        desc = "立刻让自己当前醉酒值归零",
        imgFile = "c03_gunmu.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0003.DA_SkillItemV2_0003",
        se  = "/Game/Bacchus/Audio/SE/Trick_Breakthrough_Shatter.Trick_Breakthrough_Shatter",
    },
    {
        id = "c_rebirth",
        name = "死亡回归",
        short = "被动·20点复活",
        kind = "passive_rebirth",
        passive = true,
        desc = "留在手牌即生效：爆点(>35)后以 20 点重回酒桌，触发后销毁",
        imgFile = "c04_rebirth.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0004.DA_SkillItemV2_0004",
        se  = "/Game/Bacchus/Audio/SE/Trick_DemonBlessing_Effect.Trick_DemonBlessing_Effect",
    },
    {
        id = "c_67rest",
        name = "67餐厅",
        short = "全场酒×3",
        kind = "triple_all_cups",
        passive = false,
        desc = "场上所有盲杯中酒的度数立即 ×3",
        imgFile = "c05_67rest.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0005.DA_SkillItemV2_0005",
        se  = "/Game/Bacchus/Audio/SE/Trick_Doping.Trick_Doping",
    },
    {
        id = "c_bengzhu",
        name = "你们有点猎奇到我了，但这种程度我轻松绷住",
        short = "本轮不喝",
        kind = "skip_drink",
        passive = false,
        desc = "本轮不喝酒，跳过本动选杯与饮酒",
        imgFile = "c06_bengzhu.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0006.DA_SkillItemV2_0006",
        se  = "/Game/Bacchus/Audio/SE/Trick_HeavenHell_Water.Trick_HeavenHell_Water",
    },
    {
        id = "c_upset",
        name = "以下犯上",
        short = "≤7视为21",
        kind = "upset_21",
        passive = false,
        desc = "本回合结算时若醉酒值在 7 点以内（≤7），则视为 21 点",
        imgFile = "c07_upset.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0008.DA_SkillItemV2_0008",
        se  = "/Game/Bacchus/Audio/SE/Trick_Check_Ignite.Trick_Check_Ignite",
    },
    {
        id = "c_man",
        name = "MAN!",
        short = "冰红茶-3",
        kind = "man_icetea",
        passive = false,
        desc = "点选场上 1 杯酒变为冰红茶（度数为 -3）",
        imgFile = "c08_man.png",
        da  = "/Game/Bacchus/Gameplay/MainGame/SkillItem/DA_SkillItemV2_0009.DA_SkillItemV2_0009",
        se  = "/Game/Bacchus/Audio/SE/Trick_HeavenHell_Water.Trick_HeavenHell_Water",
    },
}

M.CARD_BY_ID = {}
for _, def in ipairs(M.CARD_POOL) do M.CARD_BY_ID[def.id] = def end

function M.cardDefById(id)
    return M.CARD_BY_ID[id]
end

local function rndInt(a, b)
    return math.random(a, b)
end

function M.newState()
    return {
        phase = "lobby",        -- lobby | discard | preview | card | man_cup | pick | resolve | roundend | matchend
        round = 0,
        turn = 1,
        extra = false,
        activeSeat = 1,
        players = {},
        previewValues = {},
        cups = {},
        actionOrder = {},
        actionCursor = 1,
        log = {},
        lastHeadline = "",
        lastSummary = "",
        coinLog = {},
        roundHistory = {},
        winner = nil,
        uidSeq = 1,
        mamboUsedThisRound = false,
        pendingMamboEvent = nil,
        lastRebirthEvents = {},
        aborted = false,
    }
end

local function addLog(S, msg)
    S.log[#S.log + 1] = msg
    if #S.log > 80 then table.remove(S.log, 1) end
    S.lastSummary = msg
end

function M.bySeat(S, seat)
    for _, p in ipairs(S.players) do
        if p.seat == seat then return p end
    end
    return nil
end

function M.connectedPlayers(S)
    local list = {}
    for _, p in ipairs(S.players) do
        if not p.disconnected then list[#list + 1] = p end
    end
    return list
end

function M.alivePlayers(S)
    local list = {}
    for _, p in ipairs(S.players) do
        if (not p.disconnected) and (not p.out) then list[#list + 1] = p end
    end
    return list
end

local function dealCards(S, n)
    for _, p in ipairs(S.players) do
        if not p.disconnected then
            for _ = 1, n do
                if #p.hand >= M.CFG.HandCap then
                    -- 优先保留手里的被动「死亡回归」，溢出时优先弃最早的非被动牌
                    local rmIdx = 1
                    for idx, hc in ipairs(p.hand) do
                        if not hc.def.passive then rmIdx = idx; break end
                    end
                    table.remove(p.hand, rmIdx)
                end
                local def = M.CARD_POOL[rndInt(1, #M.CARD_POOL)]
                p.hand[#p.hand + 1] = { uid = S.uidSeq, def = def }
                S.uidSeq = S.uidSeq + 1
            end
        end
    end
end

local function buildActionOrder(S, excludeSkipDrink)
    local alive = M.alivePlayers(S)
    local list = {}
    for _, p in ipairs(alive) do
        if not (excludeSkipDrink and p.skipDrinkTurn) then
            list[#list + 1] = p
        end
    end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        return a.seat < b.seat
    end)
    local order = {}
    for _, p in ipairs(list) do order[#order + 1] = p.seat end
    return order
end

local function dealPreviewBottles(S)
    S.previewValues = {}
    S.cups = {}
    S.lastRebirthEvents = {}
    for i = 1, M.CFG.BottlesPerTurn do
        S.previewValues[i] = rndInt(M.CFG.MinBottle, M.CFG.MaxBottle)
    end
    for _, p in ipairs(S.players) do
        p.playedCards = {}
        p.pickedCup = nil
        p.done = false
        p.peekedCups = {}
        p.skipDrinkTurn = false
    end
    S.phase = "preview"
    S.actionOrder = buildActionOrder(S, false)
    S.actionCursor = 1
    S.activeSeat = S.actionOrder[1] or 1
    S.lastHeadline = string.format("三瓶酒亮出：%d点 / %d点 / %d点 — 即将装入盲杯！",
        S.previewValues[1], S.previewValues[2], S.previewValues[3])
    addLog(S, S.lastHeadline)
end

function M.startMatch(S, seatNames, seatAI, seatMeta)
    local names = seatNames or { "你", "好友 A", "好友 B" }
    local ais = seatAI or {}
    local metas = seatMeta or {}
    S.players = {}
    for i, nm in ipairs(names) do
        local m = metas[i] or {}
        S.players[i] = {
            seat = i,
            name = nm,
            isAI = ais[i] == true,
            steamId = m.steamId or "",
            frameId = m.frameId or i,
            artIdx = m.artIdx or i,
            disconnected = false,
            score = 0,
            effectiveScore = 0,
            busted = false,
            out = false,
            won = 0,
            hand = {},
            playedCards = {},
            pickedCup = nil,
            done = false,
            peekedCups = {},
            skipDrinkTurn = false,
            upsetActive = false,
            upsetTriggered = false,
        }
    end
    S.round = 0
    S.turn = 1
    S.extra = false
    S.log = {}
    S.coinLog = {}
    S.roundHistory = {}
    S.winner = nil
    S.aborted = false
    S.pendingMamboEvent = nil
    S.lastRebirthEvents = {}
    addLog(S, "对局开始：" .. table.concat(names, " vs "))
    M.startRound(S, false)
end

function M.startRound(S, extra)
    S.round = S.round + 1
    S.extra = extra and true or false
    S.turn = 1
    S.mamboUsedThisRound = false
    S.pendingMamboEvent = nil
    S.lastRebirthEvents = {}
    for _, p in ipairs(S.players) do
        p.score = 0
        p.effectiveScore = 0
        p.busted = p.disconnected and true or false
        p.out = p.disconnected and true or false
        p.playedCards = {}
        p.pickedCup = nil
        p.done = p.disconnected and true or false
        p.peekedCups = {}
        p.skipDrinkTurn = false
        p.upsetActive = false
        p.upsetTriggered = false
    end
    dealCards(S, M.CFG.HandBase)
    if S.extra then
        dealCards(S, M.CFG.ExtraCards)
        S.phase = "discard"
        S.actionOrder = buildActionOrder(S, false)
        S.actionCursor = 1
        S.activeSeat = S.actionOrder[1] or 1
        S.lastHeadline = "【加时赛】多发 3 张牌，请轮流弃牌或结束弃牌"
        addLog(S, S.lastHeadline)
    else
        dealPreviewBottles(S)
    end
end

function M.discardCard(S, seat, handIdx)
    if S.phase ~= "discard" or S.activeSeat ~= seat then return false end
    local p = M.bySeat(S, seat)
    if not p or not p.hand[handIdx] then return false end
    local removed = table.remove(p.hand, handIdx)
    addLog(S, p.name .. " 弃掉「" .. removed.def.name .. "」")
    return true
end

function M.finishDiscard(S, seat)
    if S.phase ~= "discard" or S.activeSeat ~= seat then return false end
    local p = M.bySeat(S, seat)
    if p then p.done = true end
    S.actionCursor = S.actionCursor + 1
    if S.actionCursor <= #S.actionOrder then
        S.activeSeat = S.actionOrder[S.actionCursor]
        local nxt = M.bySeat(S, S.activeSeat)
        S.lastHeadline = "【加时弃牌】轮到 " .. (nxt and nxt.name or "")
    else
        dealPreviewBottles(S)
    end
    return true
end

function M.confirmShuffle(S)
    if S.phase ~= "preview" then return false end
    local vals = { S.previewValues[1], S.previewValues[2], S.previewValues[3] }
    for i = #vals, 2, -1 do
        local j = rndInt(1, i)
        vals[i], vals[j] = vals[j], vals[i]
    end
    S.cups = {}
    for i = 1, #vals do
        S.cups[i] = { idx = i, value = vals[i], takenBy = nil, revealed = false, isIceTea = false }
    end
    S.actionOrder = buildActionOrder(S, false)
    S.actionCursor = 1
    S.activeSeat = S.actionOrder[1]
    S.phase = "card"
    local p = M.bySeat(S, S.activeSeat)
    S.lastHeadline = "已打乱装入 3 个盲杯！轮到【" .. (p and p.name or "") .. "】出牌"
    addLog(S, S.lastHeadline)
    return true
end

local function advanceCardTurn(S)
    S.actionCursor = S.actionCursor + 1
    if S.actionCursor <= #S.actionOrder then
        S.activeSeat = S.actionOrder[S.actionCursor]
        local p = M.bySeat(S, S.activeSeat)
        S.lastHeadline = "轮流出牌：轮到【" .. (p and p.name or "") .. "】出牌"
    else
        -- 跳过本轮打出「轻松绷住（本轮不喝酒）」的玩家
        local pickOrder = buildActionOrder(S, true)
        if #pickOrder == 0 then
            M.resolveTurn(S)
        else
            S.actionOrder = pickOrder
            S.actionCursor = 1
            S.activeSeat = S.actionOrder[1]
            S.phase = "pick"
            local p = M.bySeat(S, S.activeSeat)
            S.lastHeadline = "出牌结束！轮到【" .. (p and p.name or "") .. "】盲选 1 个酒杯"
            addLog(S, S.lastHeadline)
        end
    end
end

function M.finishCardTurn(S, seat)
    if S.phase ~= "card" or S.activeSeat ~= seat then return false end
    local p = M.bySeat(S, seat)
    if not p or p.out then return false end
    if #p.playedCards == 0 then
        addLog(S, p.name .. " 选择不出牌")
    else
        addLog(S, p.name .. " 结束出牌（本动共打出 " .. #p.playedCards .. " 张）")
    end
    advanceCardTurn(S)
    return true
end

-- 阶段 2：打出 1 张手牌（无醉酒度限制、无张数限制！被动牌「死亡回归」不可手动打出）
-- 返回 ok, playedCardObj, reason
function M.playCard(S, seat, handIdx)
    if S.phase ~= "card" or S.activeSeat ~= seat then return false, nil, "not_turn" end
    if handIdx == nil then
        return M.finishCardTurn(S, seat), nil, "finish"
    end
    local p = M.bySeat(S, seat)
    if not p or p.out then return false, nil, "out" end

    local c = p.hand[handIdx]
    if not c then return false, nil, "missing" end

    -- 被动牌「死亡回归」留在手中即生效，不允许手动白白打掉！
    if c.def.passive then
        S.lastHeadline = "「死亡回归」为被动卡牌，无需打出，爆点时会自动生效！"
        return false, nil, "passive"
    end

    table.remove(p.hand, handIdx)
    p.playedCards[#p.playedCards + 1] = c
    local k = c.def.kind

    if k == "mambo" then
        S.mamboUsedThisRound = true
        S.pendingMamboEvent = { seat = seat, name = p.name, duration = 30.0 }
        S.lastHeadline = string.format("♪【%s】打出「曼波音乐」！强制暂停并播放 30 秒主题曲！", p.name)
        addLog(S, S.lastHeadline)
        return true, c, "ok"

    elseif k == "halve_others" then
        local affected = {}
        for _, op in ipairs(S.players) do
            if op.seat ~= seat and not op.out then
                op.score = math.floor(op.score / 2)
                affected[#affected + 1] = op.name
            end
        end
        S.lastHeadline = string.format("【%s】打出「龙像尽显」！%s 的醉酒值被强制 ÷2！",
            p.name, (#affected > 0) and table.concat(affected, "、") or "对手")
        addLog(S, S.lastHeadline)
        return true, c, "ok"

    elseif k == "self_zero" then
        p.score = 0
        S.lastHeadline = string.format("【%s】打出「滚木」！自身醉酒值立刻归零！", p.name)
        addLog(S, S.lastHeadline)
        return true, c, "ok"

    elseif k == "triple_all_cups" then
        for _, cup in ipairs(S.cups) do
            cup.value = cup.value * 3
        end
        for _, pl in ipairs(S.players) do
            for ci, pv in pairs(pl.peekedCups) do
                pl.peekedCups[ci] = pv * 3
            end
        end
        S.lastHeadline = string.format("【%s】打出「67餐厅」！场上所有酒的度数 ×3！！", p.name)
        addLog(S, S.lastHeadline)
        return true, c, "ok"

    elseif k == "skip_drink" then
        p.skipDrinkTurn = true
        S.lastHeadline = string.format("【%s】打出「你们有点猎奇到我了，但这种程度我轻松绷住」！本轮不喝酒！", p.name)
        addLog(S, S.lastHeadline)
        return true, c, "ok"

    elseif k == "upset_21" then
        p.upsetActive = true
        S.lastHeadline = string.format("【%s】打出「以下犯上」！本回合结算若 ≤ 7 点将视为 21 点！", p.name)
        addLog(S, S.lastHeadline)
        return true, c, "ok"

    elseif k == "man_icetea" then
        S.phase = "man_cup"
        S.lastHeadline = string.format("【%s】打出「MAN!」请点选 1 个盲杯变为冰红茶（-3点）！", p.name)
        addLog(S, p.name .. " 打出「MAN!」准备将一杯酒变为冰红茶")
        return true, c, "ok"
    end

    local msg = string.format("【%s】打出「%s」！（本动已出 %d 张）", p.name, c.def.name, #p.playedCards)
    S.lastHeadline = msg
    addLog(S, msg)
    return true, c, "ok"
end

-- 「MAN!」选定要变成冰红茶（-3点）的盲杯：生效后回到【同一位玩家】出牌阶段，可继续出牌！
function M.applyManCup(S, seat, cupIdx)
    if S.phase ~= "man_cup" or S.activeSeat ~= seat then return false end
    local p = M.bySeat(S, seat)
    local cup = S.cups[cupIdx]
    if not (p and cup) then return false end
    cup.value = -3
    cup.isIceTea = true
    p.peekedCups[cupIdx] = -3
    addLog(S, p.name .. " 把 " .. cupIdx .. " 号杯变成了冰红茶（-3点）！")
    S.phase = "card"
    if p.isAI then
        S.lastHeadline = string.format("【%s】使用「MAN!」把 %d 号盲杯变成了冰红茶（-3点）！", p.name, cupIdx)
    else
        S.lastHeadline = string.format("MAN! 你已将 %d 号杯变为冰红茶（-3点）！可继续出牌或点「我出完了」", cupIdx)
    end
    return true
end

-- 兼容旧方法名（若外部调用 peekCup 自动转到 applyManCup）
function M.peekCup(S, seat, cupIdx)
    return M.applyManCup(S, seat, cupIdx)
end

-- 阶段 3：轮流独占盲选 1 个未被选走的杯子
function M.pickCup(S, seat, cupIdx)
    if S.phase ~= "pick" or S.activeSeat ~= seat then return false end
    local p = M.bySeat(S, seat)
    local cup = S.cups[cupIdx]
    if not (p and cup) or p.out or p.skipDrinkTurn then return false end
    if cup.takenBy ~= nil then return false end

    cup.takenBy = seat
    p.pickedCup = cupIdx
    addLog(S, p.name .. " 选定了 " .. cupIdx .. " 号盲杯")

    S.actionCursor = S.actionCursor + 1
    if S.actionCursor <= #S.actionOrder then
        S.activeSeat = S.actionOrder[S.actionCursor]
        local nxt = M.bySeat(S, S.activeSeat)
        S.lastHeadline = string.format("【%s】选定了 %d 号杯！轮到【%s】盲选剩余酒杯",
            p.name, cupIdx, nxt and nxt.name or "")
    else
        M.resolveTurn(S)
    end
    return true
end

-- 计算玩家喝下某杯酒后的最终醉酒度（冰红茶 -3 最低降到 0 点）
function M.simulateScore(baseScore, cupVal)
    return math.max(0, baseScore + (cupVal or 0))
end

-- 检查手牌里是否有「死亡回归」被动牌
local function consumePassiveRebirth(p)
    for idx, hc in ipairs(p.hand) do
        if hc.def and hc.def.kind == "passive_rebirth" then
            return table.remove(p.hand, idx)
        end
    end
    return nil
end

-- 阶段 4：同时饮酒结算（含「轻松绷住」免喝 & 「死亡回归」爆点自动以 20 点复活并销毁！）
function M.resolveTurn(S)
    for _, cup in ipairs(S.cups) do
        cup.revealed = true
    end
    S.lastRebirthEvents = {}

    local order = buildActionOrder(S, false)
    local details = {}
    for _, seat in ipairs(order) do
        local p = M.bySeat(S, seat)
        if p then
            if p.skipDrinkTurn then
                details[#details + 1] = p.name .. ":绷住免喝"
                addLog(S, p.name .. " 本轮轻松绷住，不喝酒")
            else
                local cup = p.pickedCup and S.cups[p.pickedCup] or nil
                if cup then
                    p.score = M.simulateScore(p.score, cup.value)
                    local bustTag = ""
                    if p.score > M.CFG.BustLimit and not p.busted then
                        local rb = consumePassiveRebirth(p)
                        if rb then
                            p.score = 20
                            p.busted = false
                            p.out = false
                            bustTag = "↺死亡回归(20点)!"
                            S.lastRebirthEvents[#S.lastRebirthEvents + 1] = {
                                seat = p.seat, name = p.name, def = rb.def,
                            }
                            addLog(S, string.format("【死亡回归触发！】%s 爆点后销毁手牌，以 20 点醉酒值重回酒桌！", p.name))
                        else
                            p.busted = true
                            p.out = true
                            bustTag = "💥爆!"
                        end
                    end
                    local line = string.format("%s:%d号(%d)→%d%s", p.name, cup.idx, cup.value, p.score, bustTag)
                    details[#details + 1] = line
                    addLog(S, line)
                end
            end
        end
    end

    S.phase = "resolve"
    S.lastHeadline = "结算：" .. table.concat(details, " | ")
end

function M.nextAfterResolve(S)
    if S.phase ~= "resolve" then return false end
    local alive = M.alivePlayers(S)
    if #alive <= 1 or S.turn >= M.CFG.TurnsPerRound then
        M.endRound(S)
    else
        S.turn = S.turn + 1
        dealPreviewBottles(S)
    end
    return true
end

function M.endRound(S)
    -- 本回合结算：先对所有未爆点玩家应用「以下犯上」（≤7 点则视为 21 点！）
    for _, p in ipairs(S.players) do
        p.upsetTriggered = false
        if not p.out and p.upsetActive and p.score <= 7 then
            p.effectiveScore = 21
            p.upsetTriggered = true
            addLog(S, string.format("【以下犯上触发！】%s 原醉酒值 %d 点（≤7），结算视为 21 点！", p.name, p.score))
        else
            p.effectiveScore = p.score
        end
    end

    local alive = M.alivePlayers(S)
    local winner = nil
    local reason = ""

    if #alive == 0 then
        local sorted = M.connectedPlayers(S)
        table.sort(sorted, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.seat < b.seat
        end)
        winner = sorted[1]
        reason = "全员爆掉·最高分胜"
    elseif #alive == 1 then
        winner = alive[1]
        reason = "唯一存活"
    else
        table.sort(alive, function(a, b)
            local da = math.abs(a.effectiveScore - M.CFG.TargetScore)
            local db = math.abs(b.effectiveScore - M.CFG.TargetScore)
            if da ~= db then return da < db end
            if a.effectiveScore ~= b.effectiveScore then return a.effectiveScore > b.effectiveScore end
            return a.seat < b.seat
        end)
        local d0 = math.abs(alive[1].effectiveScore - M.CFG.TargetScore)
        local tied = {}
        for _, p in ipairs(alive) do
            if math.abs(p.effectiveScore - M.CFG.TargetScore) == d0 and p.effectiveScore == alive[1].effectiveScore then
                tied[#tied + 1] = p
            end
        end
        if #tied >= 2 then
            local pick = tied[rndInt(1, #tied)]
            winner = pick
            reason = "同点硬币局胜出"
            S.coinLog[#S.coinLog + 1] = string.format("R%d 硬币局：%s 胜", S.round, pick.name)
        else
            winner = alive[1]
            reason = winner.upsetTriggered
                and string.format("以下犯上(%d→21点)", winner.score)
                or string.format("%d点离21最近", winner.effectiveScore)
        end
    end

    if winner then
        winner.won = winner.won + 1
        local rec = string.format("第%d%s回合：%s 胜（%s）", S.round, S.extra and "加时" or "", winner.name, reason)
        S.roundHistory[#S.roundHistory + 1] = rec
        S.lastHeadline = rec
        addLog(S, rec)
    end
    S.phase = "roundend"
end

function M.nextRoundOrEnd(S)
    if S.phase ~= "roundend" then return false end
    local conn = M.connectedPlayers(S)
    if #conn <= 1 then
        S.aborted = true
        S.winner = conn[1]
        S.phase = "matchend"
        S.lastHeadline = "其余玩家已掉线，本局结束"
        addLog(S, S.lastHeadline)
        return true
    end
    if S.round >= M.CFG.Rounds then
        local sorted = {}
        for _, p in ipairs(conn) do sorted[#sorted + 1] = p end
        table.sort(sorted, function(a, b)
            if a.won ~= b.won then return a.won > b.won end
            return a.seat < b.seat
        end)
        if sorted[1].won > sorted[2].won then
            S.winner = sorted[1]
            S.phase = "matchend"
            S.lastHeadline = string.format("全场比赛结束！【%s】以 %d 胜夺冠！", S.winner.name, S.winner.won)
            addLog(S, S.lastHeadline)
            return true
        else
            M.startRound(S, true)
            return true
        end
    end
    M.startRound(S, false)
    return true
end

-- ============================================================
--  中途掉线无缝降级：3人局掉线1人 -> 退回2人模式继续游戏；仅剩1人 -> 优雅结束
--  返回: "continue" | "abort" | "noop"
-- ============================================================
function M.disconnectSeat(S, seat)
    local p = M.bySeat(S, seat)
    if not p or p.disconnected then return "noop" end
    p.disconnected = true
    p.out = true
    p.busted = true
    p.done = true
    p.hand = {}

    local conn = M.connectedPlayers(S)
    if #conn <= 1 then
        S.aborted = true
        S.winner = conn[1]
        S.phase = "matchend"
        S.lastHeadline = string.format("【%s】已掉线，其余玩家不足，本局结束", p.name)
        addLog(S, S.lastHeadline)
        return "abort"
    end

    local wasActive = (S.activeSeat == seat)
    -- 从当前 actionOrder 移除该席位，同时保持 actionCursor 指向未行动的下一人
    local newOrder = {}
    local removedBeforeCursor = 0
    for idx, s in ipairs(S.actionOrder or {}) do
        if s == seat then
            if idx < S.actionCursor then removedBeforeCursor = removedBeforeCursor + 1 end
        else
            newOrder[#newOrder + 1] = s
        end
    end
    S.actionOrder = newOrder
    S.actionCursor = math.max(1, (S.actionCursor or 1) - removedBeforeCursor)

    addLog(S, string.format("【%s】已掉线，本局自动转为 %d 人模式继续！", p.name, #conn))

    if S.phase == "matchend" or S.phase == "roundend" or S.phase == "resolve" or S.phase == "preview" then
        S.lastHeadline = string.format("【%s】已掉线，本局转为 %d 人模式继续", p.name, #conn)
        if S.phase == "preview" then
            S.activeSeat = S.actionOrder[1] or conn[1].seat
        end
        return "continue"
    end

    -- 若本回合只剩 <=1 名存活玩家，直接进入本回合结算
    local alive = M.alivePlayers(S)
    if #alive <= 1 then
        M.endRound(S)
        S.lastHeadline = string.format("【%s】掉线，%s", p.name, S.lastHeadline)
        return "continue"
    end

    if wasActive then
        if S.phase == "man_cup" then
            S.phase = "card"
        end
        if S.phase == "card" then
            if S.actionCursor <= #S.actionOrder then
                S.activeSeat = S.actionOrder[S.actionCursor]
                local nxt = M.bySeat(S, S.activeSeat)
                S.lastHeadline = string.format("【%s】已掉线（转%d人局）| 轮到【%s】出牌", p.name, #conn, nxt and nxt.name or "")
            else
                local pickOrder = buildActionOrder(S, true)
                if #pickOrder == 0 then
                    M.resolveTurn(S)
                else
                    S.actionOrder = pickOrder
                    S.actionCursor = 1
                    S.activeSeat = S.actionOrder[1]
                    S.phase = "pick"
                    local nxt = M.bySeat(S, S.activeSeat)
                    S.lastHeadline = string.format("【%s】已掉线（转%d人局）| 轮到【%s】盲选酒杯", p.name, #conn, nxt and nxt.name or "")
                end
            end
        elseif S.phase == "pick" then
            if S.actionCursor <= #S.actionOrder then
                S.activeSeat = S.actionOrder[S.actionCursor]
                local nxt = M.bySeat(S, S.activeSeat)
                S.lastHeadline = string.format("【%s】已掉线（转%d人局）| 轮到【%s】盲选酒杯", p.name, #conn, nxt and nxt.name or "")
            else
                M.resolveTurn(S)
            end
        elseif S.phase == "discard" then
            if S.actionCursor <= #S.actionOrder then
                S.activeSeat = S.actionOrder[S.actionCursor]
                local nxt = M.bySeat(S, S.activeSeat)
                S.lastHeadline = string.format("【%s】已掉线（转%d人局）| 轮到【%s】弃牌", p.name, #conn, nxt and nxt.name or "")
            else
                dealPreviewBottles(S)
            end
        end
    else
        S.lastHeadline = string.format("【%s】已掉线，本局转为 %d 人模式继续", p.name, #conn)
    end
    return "continue"
end

-- ============================================================
--  AI 托管策略（针对全新 8 张卡定制的连招逻辑）
-- ============================================================
local function avgCupValue(S)
    local sum, cnt = 0, 0
    for _, cup in ipairs(S.cups or {}) do sum = sum + cup.value; cnt = cnt + 1 end
    return (cnt > 0) and (sum / cnt) or 6
end

local function findHandKind(p, kind)
    for i, c in ipairs(p.hand) do
        if c.def and c.def.kind == kind then return i end
    end
    return nil
end

function M.aiChooseCard(S, seat)
    local p = M.bySeat(S, seat)
    if not p or p.out or #p.hand == 0 then return nil end
    if #p.playedCards >= 3 then return nil end

    local avgVal = avgCupValue(S)
    local est = p.skipDrinkTurn and p.score or M.simulateScore(p.score, math.floor(avgVal + 0.5))

    -- 1. 快爆点（预估 > 31）且本轮还没免喝：优先「轻松绷住」或「滚木」救命，其次「MAN!」造冰红茶
    if (not p.skipDrinkTurn) and est > 31 then
        local iSkip = findHandKind(p, "skip_drink")
        if iSkip then return iSkip end
        local iZero = findHandKind(p, "self_zero")
        if iZero and p.score >= 24 then return iZero end
        local iMan = findHandKind(p, "man_icetea")
        if iMan then return iMan end
    end

    -- 2. 分数已在黄金区（18~24）或已激活「以下犯上」且 ≤7：打「轻松绷住」稳锁胜局！
    if not p.skipDrinkTurn then
        local iSkip = findHandKind(p, "skip_drink")
        if iSkip then
            if (p.score >= 18 and p.score <= 24) or (p.upsetActive and p.score <= 7 and S.turn >= 2) then
                if math.random() < 0.85 then return iSkip end
            end
        end
    end

    -- 3. 邪恶连招：如果本轮自己已免喝，手上有「67餐厅（全场酒×3）」直接甩出去炸对手！
    if p.skipDrinkTurn then
        local i67 = findHandKind(p, "triple_all_cups")
        if i67 and avgVal > 0 and avgVal <= 20 and math.random() < 0.85 then
            return i67
        end
    end

    -- 4. 第 2/3 动且自己分数 ≤ 7：打「以下犯上」直接锁定视为 21 点！
    if (not p.upsetActive) and p.score <= 7 and S.turn >= 2 then
        local iUp = findHandKind(p, "upset_21")
        if iUp and math.random() < 0.78 then return iUp end
    end

    -- 5. 对手分数正好接近 21（16~26）：打「龙像尽显」把对手强行砍半！
    local strongOpp = false
    for _, op in ipairs(S.players) do
        if op.seat ~= seat and not op.out and op.score >= 16 and op.score <= 26 then
            strongOpp = true; break
        end
    end
    if strongOpp then
        local iLx = findHandKind(p, "halve_others")
        if iLx and math.random() < 0.70 then return iLx end
    end

    -- 6. 偏高（>22）：用「MAN!」把一杯变成 -3 冰红茶，回头自己抢来喝！
    if (not p.skipDrinkTurn) and p.score >= 20 then
        local iMan = findHandKind(p, "man_icetea")
        if iMan and math.random() < 0.70 then return iMan end
    end

    -- 7. 低分想赌高分：分数 <= 8 且场上酒小，偶尔打「67餐厅」×3
    if (not p.skipDrinkTurn) and p.score <= 8 and avgVal > 0 and avgVal <= 6 then
        local i67 = findHandKind(p, "triple_all_cups")
        if i67 and math.random() < 0.45 then return i67 end
    end

    -- 8. 娱乐整活：每回合最多 1 次小概率打「曼波音乐」（防止 AI 无限卡 30s 音乐）
    if not S.mamboUsedThisRound then
        local iMambo = findHandKind(p, "mambo")
        if iMambo and math.random() < 0.10 then return iMambo end
    end

    return nil
end

function M.aiChooseManCup(S, seat)
    local p = M.bySeat(S, seat)
    local cands = {}
    for _, cup in ipairs(S.cups) do
        if not cup.isIceTea then cands[#cands + 1] = cup.idx end
    end
    if #cands > 0 then return cands[rndInt(1, #cands)] end
    return rndInt(1, math.max(1, #S.cups))
end

-- 兼容旧名
function M.aiChoosePeekCup(S, seat)
    return M.aiChooseManCup(S, seat)
end

function M.aiChoosePickCup(S, seat)
    local p = M.bySeat(S, seat)
    local avail = {}
    for _, cup in ipairs(S.cups) do
        if cup.takenBy == nil then avail[#avail + 1] = cup end
    end
    if #avail == 0 then return nil end

    -- 如果知道某杯是冰红茶(-3)或已被自己标记，评估喝下去的优劣
    local bestIdx, bestPenalty = nil, 99999
    local unknownAvail = {}
    for _, cup in ipairs(avail) do
        local pv = p and p.peekedCups[cup.idx]
        if pv ~= nil then
            local sc = M.simulateScore(p.score, pv)
            local eff = (p.upsetActive and sc <= 7) and 21 or sc
            local pen = (sc > M.CFG.BustLimit) and (1000 + sc) or math.abs(eff - M.CFG.TargetScore)
            if pen < bestPenalty then bestPenalty = pen; bestIdx = cup.idx end
        else
            unknownAvail[#unknownAvail + 1] = cup.idx
        end
    end

    if bestIdx ~= nil and (bestPenalty <= 6 or #unknownAvail == 0) then
        return bestIdx
    end
    if #unknownAvail > 0 then
        return unknownAvail[rndInt(1, #unknownAvail)]
    end
    return avail[rndInt(1, #avail)].idx
end

-- 离线回归压测（覆盖 3人局 / 2人局 / 3人局随机中途掉线降级2人局，确保 0 卡死！）
function M.selfTest(games)
    games = games or 300
    local finished, stuck = 0, 0
    local stats = { rebirth = 0, upset = 0, skip = 0, mambo = 0, man = 0, g2p = 0, g3p = 0, gdc = 0 }
    for g = 1, games do
        math.randomseed(g * 10007 + 31)
        local S = M.newState()
        local mode = g % 3 -- 0: 3人局, 1: 2人局, 2: 3人局中途掉线1人转2人局
        local dcAt = -1
        if mode == 1 then
            M.startMatch(S, { "玩家1", "玩家2" }, { false, false })
            stats.g2p = stats.g2p + 1
        elseif mode == 2 then
            M.startMatch(S, { "玩家1", "玩家2", "玩家3" }, { false, false, false })
            dcAt = rndInt(2, 25)
            stats.gdc = stats.gdc + 1
        else
            M.startMatch(S, { "你", "好友 A", "好友 B" }, { false, true, true })
            stats.g3p = stats.g3p + 1
        end
        local guard = 0
        local didDc = false
        while S.phase ~= "matchend" and guard < 3000 do
            guard = guard + 1
            if (not didDc) and dcAt > 0 and guard == dcAt then
                didDc = true
                local dcSeat = rndInt(2, 3)
                M.disconnectSeat(S, dcSeat)
                if S.phase == "matchend" then break end
            end
            if S.phase == "preview" then
                M.confirmShuffle(S)
            elseif S.phase == "card" then
                local p = M.bySeat(S, S.activeSeat)
                if p and p.isAI then
                    local idx = M.aiChooseCard(S, S.activeSeat)
                    if idx then
                        local ok, played = M.playCard(S, S.activeSeat, idx)
                        if ok and played then
                            if played.def.kind == "mambo" then stats.mambo = stats.mambo + 1 end
                            if played.def.kind == "skip_drink" then stats.skip = stats.skip + 1 end
                            if played.def.kind == "man_icetea" then stats.man = stats.man + 1 end
                        end
                    else
                        M.finishCardTurn(S, S.activeSeat)
                    end
                else
                    -- 人类随机出 0~3 张非被动牌
                    local playedOne = false
                    if p and #p.hand > 0 and #p.playedCards < 3 and math.random() < 0.60 then
                        for tryIdx = 1, #p.hand do
                            if not p.hand[tryIdx].def.passive then
                                local ok, played = M.playCard(S, S.activeSeat, tryIdx)
                                if ok and played then
                                    playedOne = true
                                    if played.def.kind == "mambo" then stats.mambo = stats.mambo + 1 end
                                    if played.def.kind == "skip_drink" then stats.skip = stats.skip + 1 end
                                    if played.def.kind == "man_icetea" then stats.man = stats.man + 1 end
                                    break
                                end
                            end
                        end
                    end
                    if not playedOne then M.finishCardTurn(S, S.activeSeat) end
                end
            elseif S.phase == "man_cup" then
                M.applyManCup(S, S.activeSeat, M.aiChooseManCup(S, S.activeSeat))
            elseif S.phase == "pick" then
                local cidx = M.aiChoosePickCup(S, S.activeSeat)
                if not cidx then break end
                M.pickCup(S, S.activeSeat, cidx)
            elseif S.phase == "resolve" then
                stats.rebirth = stats.rebirth + #(S.lastRebirthEvents or {})
                M.nextAfterResolve(S)
            elseif S.phase == "discard" then
                local p = M.bySeat(S, S.activeSeat)
                if p and #p.hand > 4 then M.discardCard(S, S.activeSeat, 1) end
                M.finishDiscard(S, S.activeSeat)
            elseif S.phase == "roundend" then
                for _, pl in ipairs(S.players) do
                    if pl.upsetTriggered then stats.upset = stats.upset + 1 end
                end
                M.nextRoundOrEnd(S)
            else
                break
            end
        end
        if S.phase == "matchend" then finished = finished + 1 else stuck = stuck + 1 end
    end
    return finished, stuck, stats
end

return M
