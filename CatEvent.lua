-- 确保AutoCat对象已创建
AutoCat = AutoCat or {}
local AC = AutoCat -- 简写以方便引用

-- 初始化命名空间
AC.Event = AC.Event or {} -- 事件相关的变量和函数
AC.EventHandlers = AC.EventHandlers or {} -- 事件处理程序

-- 检查饰品可用性的函数
function AC.CheckTrinketUsability()
	-- 创建隐藏的tooltip用于扫描装备描述
	if not AC.TrinketScanTooltip then
		AC.TrinketScanTooltip = CreateFrame("GameTooltip", "AutoCatTrinketScanTooltip", nil, "GameTooltipTemplate")
		AC.TrinketScanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
	end
	
	-- 检查上部饰品（槽位13）
	local itemLink = GetInventoryItemLink("player", 13)
	if itemLink then
		AC.TrinketScanTooltip:ClearLines()
		AC.TrinketScanTooltip:SetInventoryItem("player", 13)
		
		-- 扫描tooltip文本查找"使用："并获取物品名称
		local hasUseEffect = false
		local tooltipTexts = {}
		local itemName = nil
		for i = 1, AC.TrinketScanTooltip:NumLines() do
			local line = getglobal("AutoCatTrinketScanTooltipTextLeft" .. i)
			if line and line:GetText() then
				local text = line:GetText()
				table.insert(tooltipTexts, text)
				-- 第一行就是物品名称
				if i == 1 then
					itemName = text
				end
				if text and (strfind(text, "使用：") or strfind(text, "Use:")) then
					hasUseEffect = true
				end
			end
		end
		AutoCat.TrinketUsable.upper = hasUseEffect
		
	else
		AutoCat.TrinketUsable.upper = false
	end
	
	-- 检查下部饰品（槽位14）
	itemLink = GetInventoryItemLink("player", 14)
	if itemLink then
		AC.TrinketScanTooltip:ClearLines()
		AC.TrinketScanTooltip:SetInventoryItem("player", 14)
		
		-- 扫描tooltip文本查找"使用："并获取物品名称
		local hasUseEffect = false
		local tooltipTexts = {}
		local itemName = nil
		for i = 1, AC.TrinketScanTooltip:NumLines() do
			local line = getglobal("AutoCatTrinketScanTooltipTextLeft" .. i)
			if line and line:GetText() then
				local text = line:GetText()
				table.insert(tooltipTexts, text)
				-- 第一行就是物品名称
				if i == 1 then
					itemName = text
				end
				if text and (strfind(text, "使用：") or strfind(text, "Use:")) then
					hasUseEffect = true
				end
			end
		end
		AutoCat.TrinketUsable.below = hasUseEffect
		
	else
		AutoCat.TrinketUsable.below = false
	end
end

-- 检查UnitXP函数是否可用
local UnitXP_SP3 = pcall(UnitXP, "nop", "nop");

-- 事件相关变量
AC.Event.UnitXP_SP3 = UnitXP_SP3 -- 暴露UnitXP可用性到命名空间
AC.Event.nampowerEnabled = false -- Nampower模组是否启用
AC.Event.nampowerMajor = 0
AC.Event.nampowerMinor = 0
AC.Event.nampowerPatch = 0
AC.Event.errorBehind = true -- 是否能打背标记变量
AC.Event.errorBehindTimer = 0 -- 背标记计时器
AC.Event.castStartTime = {} -- 施法计时器
AC.Event.mainHandBeginTime = 0 -- 普攻计时器(主手)
AC.Event.mainHandDuration = 0 -- 普攻持续时间
AC.Event.gcdTimer = 0 -- GCD计时器
AC.Event.isCast = false -- 是否正在施法
AC.Event.playerCasting = false -- 玩家是否在读条（事件驱动）
AC.Event.playerCastingSpell = "" -- 玩家当前读条法术名（事件驱动）
AC.Event.lastPlayerCastStartSpell = "" -- 最近一次施法开始法术名
AC.Event.lastPlayerCastStartTime = 0 -- 最近一次施法开始时间
AC.Event.oldEnergy = 0 -- 旧能量值
AC.Event.restoredEnergyTime = 0.0 -- 回能时间点
AC.Event.lastRakeTime = 0 -- 上次扫击时间
AC.Event.lastRipTime = 0 -- 上次撕扯时间
AC.Event.lastMoonfireTime = 0 -- 上次月火术时间
AC.Event.lastSwarmTime = 0 -- 上次虫群时间
AC.Event.bleenCheckDelay = 0.3 -- 流血检查延迟
AC.Event.dotDurationDelay = 0.08 -- 新增：网络延迟补偿

-- 自身buff位（32个，含隐藏光环）满时，新buff不会下发到客户端，Nampower也读不到；
-- 但服务器端效果仍在，只能靠光环施加事件和回能消息推断。duration为空表示不限制总时长。
AC.Event.buffTickFallback = {
	["阿莎曼之怒"] = { pattern = "^你从阿莎曼之怒获得了%d+点能量", duration = 10, gap = 4, start = 0, last = 0 },
	["猛虎之怒"] = { pattern = "^你从猛虎之怒获得了%d+点能量", gap = 3.5, start = 0, last = 0 },
}

function AC.Event.IsBuffTickActive(buffName)
	local f = AC.Event.buffTickFallback[buffName]
	if not f or f.last == 0 then
		return false
	end
	local now = GetTime()
	return now - f.last <= f.gap and (not f.duration or now - f.start <= f.duration)
end

-- 节能施法buff位满时同样不可见，且没有回能消息可用：
-- 从光环施加事件开始，到下一个耗能技能施放或到期为止。
-- 客户端不知道这个buff，能量不够时可能在本地就拦下技能，
-- 所以出现一次能量不足后不再当免费技能用（blocked），但到期前仍要避免变身把它浪费掉。
AC.Event.clearcastFallback = { active = false, blocked = false, start = 0, expire = 0 }

function AC.Event.IsClearcastHidden()
	local c = AC.Event.clearcastFallback
	return c.active and GetTime() < c.expire
end

-- 撕裂神像的buff（终结技后下一个撕碎减能量）没有光环施加事件，buff位满时没有任何信号，
-- 只能按"装着撕裂神像放终结技且buff位已满"推断，到下一个撕碎或到期为止
AC.Event.tearFallback = { active = false, expire = 0 }

function AC.Event.IsHiddenBuffActive(buffName)
	if buffName == "节能施法" then
		return AC.Event.IsClearcastHidden() and not AC.Event.clearcastFallback.blocked
	end
	if buffName == "撕裂神像" then
		return AC.Event.tearFallback.active and GetTime() < AC.Event.tearFallback.expire
	end
	return AC.Event.IsBuffTickActive(buffName)
end

-- CombatLogAdd 由 SuperWoW 提供，写入 WoWCombatLog.txt（需开启战斗记录）
local function WriteCombatLog(text)
	if type(CombatLogAdd) == "function" then
		CombatLogAdd("#LOCAL# AutoCat：" .. text)
	end
end
AC.Event.WriteCombatLog = WriteCombatLog

local function MarkBuffFallback(name, f, hidden, source)
	local now = GetTime()
	if now - f.last > f.gap then
		f.start = now
		if hidden == nil then
			hidden = not AC.Lib.Buff(name)
		end
		if hidden then
			local text = name .. "不可见（buff位已满），按" .. source .. "判定生效"
			WriteCombatLog(text)
			if Cat and Cat:IsDebugging() then
				DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Cat Debug:|r " .. text)
			end
		end
	end
	f.last = now
end

local function NoteBuffTick(msg)
	if string.find(msg, "^你获得了猛虎之怒的效果") then
		AC.Combat.ConfirmTigerFury()
		return
	end
	for name, f in pairs(AC.Event.buffTickFallback) do
		if string.find(msg, f.pattern) then
			if name == "猛虎之怒" then
				AC.Combat.ConfirmTigerFury(true)
			end
			MarkBuffFallback(name, f, nil, "回能消息")
			return
		end
	end
end

local SHAPESHIFT_SPELLS = {
	["猎豹形态"] = true, ["熊形态"] = true, ["巨熊形态"] = true,
	["水栖形态"] = true, ["旅行形态"] = true, ["枭兽形态"] = true,
}

-- 读不到消耗字段时按会消耗处理：宁可提前结束兜底，也不要误判还有节能施法
local function SpellConsumesClearcast(spellId, name)
	if SHAPESHIFT_SPELLS[name] then
		return true
	end
	local ok, cost = pcall(GetSpellRecField, spellId, "manaCost")
	if not ok or type(cost) ~= "number" then
		return true
	end
	if cost > 0 then
		return true
	end
	local pctOk, pct = pcall(GetSpellRecField, spellId, "manaCostPercentage")
	return pctOk and type(pct) == "number" and pct > 0
end

local function NoteClearcastProc(capped, durationMs)
	local c = AC.Event.clearcastFallback
	local now = GetTime()
	if not capped then
		c.active = false
		return
	end
	if c.active and c.start == now then
		return
	end
	c.active = true
	c.blocked = false
	c.start = now
	c.expire = now + ((tonumber(durationMs) or 0) > 0 and tonumber(durationMs) / 1000 or 15)
	WriteCombatLog("节能施法不可见（buff位已满），按光环施加事件判定生效")
	if Cat and Cat:IsDebugging() then
		DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Cat Debug:|r 节能施法不可见（buff位已满），按光环施加事件判定生效")
	end
end

-- 触发节能施法的那个技能可能和光环施加事件同一帧到达，同一帧的施法不算消耗
local function NoteClearcastConsume(spellId, name)
	local c = AC.Event.clearcastFallback
	if not AC.Event.IsClearcastHidden() or GetTime() <= c.start then
		return
	end
	if SpellConsumesClearcast(spellId, name) then
		c.active = false
		WriteCombatLog("不可见的节能施法已被" .. name .. "消耗")
	end
end

-- Nampower 光环数组 1-32 槽是buff，全部非空即buff位已满
local function IsPlayerBuffBarFull()
	if type(GetUnitField) ~= "function" then
		return false
	end
	local ok, auras = pcall(GetUnitField, "player", "aura")
	if not ok or type(auras) ~= "table" then
		return false
	end
	for slot = 1, 32 do
		local spellId = auras[slot]
		if type(spellId) ~= "number" or spellId <= 0 then
			return false
		end
	end
	return true
end

local function NoteTearIdolCast(name)
	local t = AC.Event.tearFallback
	if name == "撕碎" then
		if t.active and GetTime() < t.expire then
			WriteCombatLog("不可见的撕裂神像已被撕碎消耗")
		end
		t.active = false
	elseif (name == "凶猛撕咬" or name == "撕扯") and AC.Lib.CheckInventoryItemName(18, "撕裂神像") then
		if IsPlayerBuffBarFull() then
			t.active = true
			t.expire = GetTime() + 10
			WriteCombatLog("撕裂神像不可见（buff位已满），按" .. name .. "判定生效")
		else
			t.active = false
		end
	end
end

local function NotePlayerCast(spellId)
	if type(GetSpellRecField) ~= "function" or not spellId then
		return
	end
	local ok, name = pcall(GetSpellRecField, spellId, "name")
	name = ok and name or tostring(spellId)
	NoteClearcastConsume(spellId, name)
	NoteTearIdolCast(name)
end

local function NoteClearcastBlocked()
	local c = AC.Event.clearcastFallback
	if AC.Event.IsClearcastHidden() and not c.blocked then
		c.blocked = true
		WriteCombatLog("不可见的节能施法被客户端能量检查拦截，改为只阻止变身")
	end
end

-- Nampower AURA_CAST_ON_SELF：arg1=技能ID，arg8=持续毫秒，arg9=光环栏状态（1=buff栏满，2=debuff栏满）
-- 每个光环效果各触发一次，阿莎曼之怒有两个回能效果，同一时刻会收到两次
local lastAuraCastLog = 0
local function NoteAuraCast(spellId, capStatus, durationMs)
	if type(GetSpellRecField) ~= "function" or not spellId then
		return
	end
	local ok, name = pcall(GetSpellRecField, spellId, "name")
	if ok and name == "节能施法" then
		NoteClearcastProc(math.mod(tonumber(capStatus) or 0, 2) == 1, durationMs)
		return
	end
	local f = ok and name and AC.Event.buffTickFallback[name]
	if f then
		if name == "猛虎之怒" then
			AC.Combat.ConfirmTigerFury()
		end
		local capped = math.mod(tonumber(capStatus) or 0, 2) == 1
		if name == "阿莎曼之怒" and GetTime() ~= lastAuraCastLog then
			lastAuraCastLog = GetTime()
			WriteCombatLog("阿莎曼之怒光环施加事件，buff栏" .. (capped and "已满" or "未满"))
		end
		MarkBuffFallback(name, f, capped, "光环施加事件")
	end
end

-- 创建一个 Frame 并监听事件
local frame = CreateFrame("Frame")

local function RegisterOptionalEvent(eventName)
	return pcall(frame.RegisterEvent, frame, eventName)
end

-- 一键宏可能一帧触发多次。同类问题连续出现时只提示一次，安静 3 秒后才重新提示。
local lastAction, lastActionTime, lastSecondaryTime
local hintTimes, nextHint = {}, 0
function AC.Event.ShowHint(key, text)
	local now = GetTime()
	local last = hintTimes[key]
	if last and now - last < 3 then
		hintTimes[key] = now
		return
	end
	-- 反射换目标是一次性通知，不能被之前的站位提示吞掉。
	if now < nextHint and key ~= "reflectSwitch" then
		return
	end
	hintTimes[key] = now
	nextHint = now + 1.5
	UIErrorsFrame:AddMessage(text, 1.0, 0.1, 0.1, 1.0, UIERRORS_HOLD_TIME)
end

function AC.Event.NoteAction(action)
	lastAction, lastActionTime = action, GetTime()
	if action == "dot" or action == "heal" then
		lastSecondaryTime = lastActionTime
	end
end

-- 只转发需要玩家操作的错误，不接管原版 UIErrorsFrame。
local function ShowActionError(msg)
	local now = GetTime()
	if not msg or not lastActionTime or now - lastActionTime > 0.6 then
		return
	end
	if msg == ERR_OUT_OF_MANA or msg == "法力值不足" then
		AC.Event.ShowHint("mana", "法力不足，请回蓝")
	elseif msg == SPELL_FAILED_MOVING or msg == "不能在移动中实施该动作" then
		AC.Event.ShowHint("moving", "请停下移动再施法")
	elseif msg == SPELL_FAILED_NOT_MOUNTED then
		AC.Event.ShowHint("mounted", "请先下坐骑")
	elseif msg == SPELL_FAILED_NOT_STANDING then
		AC.Event.ShowHint("standing", "请先站起来")
	elseif lastSecondaryTime and now - lastSecondaryTime < 0.4 then
		-- 连按时上一发非目标 DoT 或自动治疗的错误可能延迟到下一次按键才到。
		return
	elseif msg == SPELL_FAILED_BAD_TARGETS or msg == ERR_INVALID_ATTACK_TARGET or msg == "无效的目标"
		or msg == SPELL_FAILED_TARGET_FRIENDLY or msg == SPELL_FAILED_TARGETS_DEAD
		or msg == ERR_GENERIC_NO_TARGET or msg == ERR_NO_ATTACK_TARGET then
		AC.Event.ShowHint("target", "目标不可攻击，请切换敌对目标")
	elseif msg == SPELL_FAILED_UNIT_NOT_INFRONT or msg == ERR_BADATTACKFACING or msg == "你必须面对目标" then
		AC.Event.ShowHint("facing", "请转身面对目标")
	elseif lastAction == "cat" and (msg == SPELL_FAILED_NOT_BEHIND or msg == "你必须位于目标背后") then
		AC.Event.ShowHint("behind", "请绕到目标背后")
	elseif msg == SPELL_FAILED_LINE_OF_SIGHT or msg == "视线被阻挡" or msg == "目标不在视野中" then
		AC.Event.ShowHint("sight", "视线受阻，请调整站位")
	elseif msg == SPELL_FAILED_OUT_OF_RANGE or msg == ERR_OUT_OF_RANGE or msg == ERR_BADATTACKPOS
		or msg == ERR_SPELL_OUT_OF_RANGE or msg == "超出射程" then
		AC.Event.ShowHint("range", "距离太远，请靠近目标")
	elseif msg == SPELL_FAILED_TOO_CLOSE then
		AC.Event.ShowHint("close", "距离太近，请拉开距离")
	end
end

-- 自然回能每2秒一跳：平时+20，狂暴下+40，同一帧可能叠上几点其他回能。
-- 两跳至少隔1.5秒，避免把重整的"设为60"之类误认成一跳
AC.Event.lastEnergyTick = 0
local tickEnergy = nil

local function NoteEnergyTick(e)
    if not AC.Lib.InCatForm() then
        tickEnergy = nil
        return
    end
    if tickEnergy then
        local gain = e - tickEnergy
        local isTick = (gain >= 20 and gain <= 25) or (gain >= 40 and gain <= 45 and AC.Lib.Buff("狂暴"))
        if isTick and GetTime() - AC.Event.lastEnergyTick > 1.5 then
            AC.Event.lastEnergyTick = GetTime()
        end
    end
    tickEnergy = e
end

-- 能量只要上涨就写一行战斗记录，不区分来源
local loggedEnergy = nil

local function LogEnergyGain(e)
    if not AC.Lib.InCatForm() then
        loggedEnergy = nil
        return
    end
    if loggedEnergy and e > loggedEnergy then
        WriteCombatLog("你回复了" .. (e - loggedEnergy) .. "点能量（" .. loggedEnergy .. "→" .. e .. "）")
    end
    loggedEnergy = e
end

-- 距下一次自然回能的秒数；最近4秒内没观察到回能时返回nil
function AC.Event.GetTimeToNextTick()
    local since = GetTime() - AC.Event.lastEnergyTick
    if since > 4 then
        return nil
    end
    return 2 - math.mod(since, 2)
end

local function GetUnitGuid(unit)
	local exists, guid = UnitExists(unit)
	if exists then
		return guid
	end
	return nil
end

-- 自己的撕扯/扫击/月火术/虫群（Nampower）：只认自己的施放、未命中和跳伤害。
-- 目标身上的同名光环不分施放者，别的德鲁伊的DoT会让光环检测一直以为"还在"。
local RIP_ID = 9896
local RAKE_ID = 9904
local BITE_ID = 31018
local BLEED_AMPLITUDE = { [RIP_ID] = 2, [RAKE_ID] = 3 }
-- 超过一跳间隔再加这么久没跳伤害，就当已经掉了
local BLEED_TICK_SLACK = 0.5
-- 杀戮（撕咬刷新流血）不发任何事件，只能靠撕咬后马上返还的1个连击点判断
local CARNAGE_WINDOW = 0.5

-- 鸟德DoT各等级技能ID不同，按技能名记录；持续时间和跳伤害间隔优先读技能数据
local BIRD_DOT_NAMES = { ["月火术"] = true, ["虫群"] = true }
local BIRD_DOT_DURATION = 18
local BIRD_DOT_AMPLITUDE = 3
local birdDotInfo = {}

local function BirdDotInfo(spellId)
    if not spellId then
        return nil
    end
    local info = birdDotInfo[spellId]
    if info == nil then
        info = false
        if type(GetSpellRecField) == "function" then
            local ok, name = pcall(GetSpellRecField, spellId, "name")
            if ok and BIRD_DOT_NAMES[name] then
                local amplitude = 0
                local ampOk, amps = pcall(GetSpellRecField, spellId, "effectAmplitude")
                if ampOk and type(amps) == "table" then
                    for i = 1, 3 do
                        local a = tonumber(amps[i]) or 0
                        if a > amplitude then
                            amplitude = a
                        end
                    end
                end
                local duration = 0
                if type(GetSpellDuration) == "function" then
                    local durOk, ms = pcall(GetSpellDuration, spellId)
                    duration = durOk and tonumber(ms) or 0
                end
                info = {
                    key = name,
                    amplitude = amplitude > 0 and amplitude / 1000 or BIRD_DOT_AMPLITUDE,
                    duration = duration > 0 and duration / 1000 or BIRD_DOT_DURATION,
                }
            end
        end
        birdDotInfo[spellId] = info
    end
    return info or nil
end

local function NewDotTables()
    return { [RIP_ID] = {}, [RAKE_ID] = {}, ["月火术"] = {}, ["虫群"] = {} }
end

AC.Event.myBleeds = NewDotTables()
AC.Event.pendingBleeds = NewDotTables()
AC.Event.comboPoints = 0
AC.Event.comboSpent = 0
AC.Event.comboSpentTime = 0
AC.Event.lastBite = { time = 0, guid = nil }

local function BleedDuration(spellId)
    if spellId == RAKE_ID then
        return AC.Config.rakeDuration
    end
    local used = AC.Event.comboPoints
    if GetTime() - AC.Event.comboSpentTime < 0.5 then
        used = AC.Event.comboSpent
    end
    if used < 1 then
        used = 5
    end
    -- 日志实测5星撕扯跳8次（16秒）
    local duration = 6 + 2 * used
    if AC.Lib.CheckInventoryItemName(18, "野蛮神像") then
        duration = duration * 0.9
    end
    return duration
end

local function PromotePendingBleed(key, guid)
    local p = AC.Event.pendingBleeds[key][guid]
    if p and GetTime() - p.time > AC.Event.bleenCheckDelay then
        AC.Event.myBleeds[key][guid] = { start = p.time, duration = p.duration, amplitude = p.amplitude, lastTick = p.time }
        AC.Event.pendingBleeds[key][guid] = nil
        return nil
    end
    return p
end

local function IsMyBleedUp(key, guid, now, minRemaining)
    local r = AC.Event.myBleeds[key][guid]
    if not r then
        return false
    end
    if now - math.max(r.lastTick, r.start) > r.amplitude + BLEED_TICK_SLACK then
        return false
    end
    return now < r.start + r.duration - AC.Event.dotDurationDelay - (minRemaining or 0)
end

function AC.Event.HasMyBleed(key, guid, minRemaining)
    if PromotePendingBleed(key, guid) then
        return true
    end
    return IsMyBleedUp(key, guid, GetTime(), minRemaining)
end

-- 鸟德用：spellName 为"月火术"或"虫群"，minRemaining 为剩余不足多少秒时视为没有
function AC.Event.HasMyDot(spellName, guid, minRemaining)
    if not guid or not AC.Event.myBleeds[spellName] then
        return false
    end
    return AC.Event.HasMyBleed(spellName, guid, minRemaining)
end

local function NoteBleedCast(key, guid, duration, amplitude)
    AC.Event.pendingBleeds[key][guid] = {
        time = GetTime(),
        duration = duration or BleedDuration(key),
        amplitude = amplitude or BLEED_AMPLITUDE[key],
    }
end

local function NoteBleedTick(key, guid)
    PromotePendingBleed(key, guid)
    local r = AC.Event.myBleeds[key][guid]
    if not r then
        return
    end
    local now = GetTime()
    -- 最后一跳和到期同时发生；过了预计到期还在跳，说明撕咬刷新没认出来，从那次撕咬重新算
    if now > r.start + r.duration + BLEED_TICK_SLACK then
        local b = AC.Event.lastBite
        if BLEED_AMPLITUDE[key] and b.guid == guid and b.time > r.start and b.time + r.duration > now then
            r.start = b.time
        else
            r.start = now - r.amplitude
        end
    end
    r.lastTick = now
end

local function RefreshMyBleeds(guid, t)
    for spellId in pairs(BLEED_AMPLITUDE) do
        PromotePendingBleed(spellId, guid)
        local r = AC.Event.myBleeds[spellId][guid]
        if r and IsMyBleedUp(spellId, guid, t) then
            r.start = t
        end
    end
end

local function NoteComboPoints()
    local cp = GetComboPoints("target")
    if cp < AC.Event.comboPoints then
        AC.Event.comboSpent = AC.Event.comboPoints
        AC.Event.comboSpentTime = GetTime()
    end
    AC.Event.comboPoints = cp
    local b = AC.Event.lastBite
    if cp > 0 and b.guid and GetTime() - b.time < CARNAGE_WINDOW and GetUnitGuid("target") == b.guid then
        RefreshMyBleeds(b.guid, b.time)
        b.guid = nil
    end
end

local function ClearMyBleeds()
    AC.Event.myBleeds = NewDotTables()
    AC.Event.pendingBleeds = NewDotTables()
    AC.Event.lastBite = { time = 0, guid = nil }
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UI_ERROR_MESSAGE")
frame:RegisterEvent("UNIT_INVENTORY_CHANGED")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("UNIT_ENERGY")
frame:RegisterEvent("SPELLCAST_START")
frame:RegisterEvent("SPELLCAST_STOP")
frame:RegisterEvent("SPELLCAST_FAILED")
frame:RegisterEvent("SPELLCAST_INTERRUPTED")
frame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
frame:RegisterEvent("PLAYER_AURAS_CHANGED")
frame:RegisterEvent("CHAT_MSG_SPELL_SELF_DAMAGE")
frame:RegisterEvent("CHAT_MSG_SPELL_PERIODIC_SELF_BUFFS")
frame:RegisterEvent("CHAT_MSG_SPELL_SELF_BUFF")
frame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
frame:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")

-- 鸟德Eclipse状态跟踪相关事件
frame:RegisterEvent("UNIT_AURA")

-- 熊德相关事件
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")

-- Nampower结构化事件；未安装时安全忽略注册失败。
RegisterOptionalEvent("UNIT_CASTEVENT")
RegisterOptionalEvent("SPELL_MISS_SELF")
RegisterOptionalEvent("AURA_CAST_ON_SELF")
RegisterOptionalEvent("SPELL_DAMAGE_EVENT_SELF")
frame:RegisterEvent("PLAYER_COMBO_POINTS")



-- 事件处理函数
function AC.EventHandlers.OnEvent()
    -- 初始化
    if event == "PLAYER_LOGIN" then
        -- 简化加载信息

        -- Nampower检查与结构化事件开关
        if type(GetNampowerVersion) == "function" then
            local major, minor, patch = GetNampowerVersion()
            AC.Event.nampowerEnabled = true
            AC.Event.nampowerMajor = tonumber(major) or 0
            AC.Event.nampowerMinor = tonumber(minor) or 0
            AC.Event.nampowerPatch = tonumber(patch) or 0
            if AC.Event.nampowerMajor >= 4 then
                SetCVar("NP_EnableAutoAttackEvents", "1")
                SetCVar("NP_EnableAuraCastEvents", "1")
                SetCVar("NP_EnableSpellGoEvents", "1")
                SetCVar("NP_EnableSpellStartEvents", "1")
            end
        end

        -- 初始化内部配置与职业模块。
        if Cat then
            Cat:OnInitialize()
        end

    -- 进入游戏世界刷新常量值
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- 刷新化爪击、撕碎能量等状态值
        AC.Lib.DriudRefreshInfo()

    -- 装备变化刷新常量值
    elseif event == "UNIT_INVENTORY_CHANGED" then
        -- 刷新爪击、撕碎能量等状态值（包含饰品可用性检查）
        AC.Lib.DriudRefreshInfo()

    -- 目标变化刷新流血状态
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- 检测目标是否可以流血
        AC.Config.targetBleed = AC.Lib.CanBleed()
        -- 检测目标是否奥术免疫
        AC.Config.targetArcaneImmune = AC.Lib.IsArcaneImmune()
        -- 检测目标是否自然免疫
        AC.Config.targetNatureImmune = AC.Lib.IsNatureImmune()
        
        -- 熊德目标变化处理
        if AC.Bear then
            AC.Bear:OnTargetChanged()
        end
        if AC.Combat and AC.Combat.ClearT35BurstFlags then
            AC.Combat.ClearT35BurstFlags()
        end

    -- 施法错误与背面判断
    elseif event == "UI_ERROR_MESSAGE" then
        ShowActionError(arg1)
        if arg1 == (ERR_OUT_OF_ENERGY or "能量不足") then
            NoteClearcastBlocked()
        end
        if arg1=="你必须位于目标背后" then
            AC.Event.errorBehindTimer = GetTime()
            AC.Event.errorBehind = false
            -- DEFAULT_CHAT_FRAME:AddMessage("|cFFff647e提示：|r|cFFfca4bc1秒内打正面。|r")
        end
        if AC.Healer and AC.Healer.OnUIError then
            AC.Healer.OnUIError(arg1)
        end

    -- 进入战斗
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- 重载后 PLAYER_ENTERING_WORLD 时天赋可能还没加载，阈值会变成默认值
        AC.Lib.DriudRefreshInfo()

        -- 熊德进入战斗处理
        if AC.Bear then
            AC.Bear:OnEnterCombat()
        end

    -- 离开战斗
    elseif event == "PLAYER_REGEN_ENABLED" then
        lastActionTime, lastSecondaryTime = nil, nil
        hintTimes, nextHint = {}, 0
        -- 熊德离开战斗处理
        if AC.Bear then
            AC.Bear:OnLeaveCombat()
        end
        if AC.Combat and AC.Combat.ClearT35BurstFlags then
            AC.Combat.ClearT35BurstFlags()
        end
        ClearMyBleeds()

        -- DEFAULT_CHAT_FRAME:AddMessage("|cFFff647e提示：|r|cFFfca4bc"..arg1.."|r")
    -- 施法事件处理，用于处理GCD
    elseif event == "SPELLCAST_START" then
        isCast = true
        AC.Event.playerCasting = true
        AC.Event.playerCastingSpell = arg1 or ""
        AC.Event.lastPlayerCastStartSpell = arg1 or ""
        AC.Event.lastPlayerCastStartTime = GetTime()
        if Cat and Cat:IsDebugging() then
            DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF906d96Event Debug:|r SPELLCAST_START arg1=[%s]", tostring(arg1)))
        end

        -- GCD时间启动
        gcdtimer = GetTime()
        
        -- 治疗模块施法开始处理
        if AC.Healer and AC.Healer.OnSpellcastStart then
            AC.Healer.OnSpellcastStart()
        end
        
    elseif event == "SPELLCAST_STOP" then
        if isCast then
            isCast = false
        else
        -- 未读条，应该是瞬发，GCD时间启动
        gcdtimer = GetTime()
        end
        if Cat and Cat:IsDebugging() then
            DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF906d96Event Debug:|r SPELLCAST_STOP arg1=[%s] last=[%s]", tostring(arg1), tostring(AC.Event.playerCastingSpell)))
        end
        AC.Event.playerCasting = false
        AC.Event.playerCastingSpell = ""
        
        -- 治疗模块施法停止处理
        if AC.Healer and AC.Healer.OnSpellcastStop then
            AC.Healer.OnSpellcastStop()
        end
        
    elseif event == "SPELLCAST_FAILED" then
        if isCast then
            isCast = false
        end
        AC.Event.playerCasting = false
        AC.Event.playerCastingSpell = ""
        
        -- 治疗模块施法失败处理
        if AC.Healer and AC.Healer.OnSpellcastFailed then
            AC.Healer.OnSpellcastFailed()
        end
        
    elseif event == "SPELLCAST_INTERRUPTED" then
        if isCast then
            isCast = false
        end
        AC.Event.playerCasting = false
        AC.Event.playerCastingSpell = ""
        
        -- 治疗模块施法中断处理
        if AC.Healer and AC.Healer.OnSpellcastInterrupted then
            AC.Healer.OnSpellcastInterrupted()
        end
        
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" and arg2 == "猛虎之怒" then
            AC.Combat.ConfirmTigerFury()
        end
        -- 治疗模块法术成功处理
        if AC.Healer and AC.Healer.OnSpellcastSucceeded then
            AC.Healer.OnSpellcastSucceeded(arg1, arg2, arg3, arg4, arg5)
        end
    
    -- 形态变化后处理：只要不是猫形态，就清除猛虎之怒计时
    elseif event == "PLAYER_AURAS_CHANGED" or event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_SHAPESHIFT_FORMS" then
        if AC.Combat and AC.Combat.ClearTigerFuryTimer and not AC.Lib.InCatForm() then
            AC.Combat.ClearTigerFuryTimer()
        end
        if event == "PLAYER_AURAS_CHANGED" and AC.Bear and AC.Bear.UpdateReportBuffs then
            AC.Bear:UpdateReportBuffs(false)
        end
    
    -- 鸟德Eclipse状态跟踪
    elseif event == "UNIT_AURA" then
        if arg1 == "player" and AC.Bird and AC.Bird.CheckEclipseBuffs then
            AC.Bird:CheckEclipseBuffs()
        end

    -- 回能量事件处理
    elseif event == "UNIT_ENERGY" and arg1 == "player" then
        local e = UnitMana("player")
        NoteEnergyTick(e)
        LogEnergyGain(e)
        if e < 100 then -- 防止获取到蓝
            local Difference = e-AC.Event.oldEnergy
            --message("起始"..AC.Event.oldEnergy.."  当前"..e.."  差值"..Difference)
            AC.Event.oldEnergy = e

            -- 重置回能时间节点
            if Difference <= 20 then
                AC.Event.restoredEnergyTime = GetTime()
            end
        end



    -- 施法、攻击事件处理
    elseif event == "UNIT_CASTEVENT" then

        -- 施法事件监测
        if arg3 == "START" then
            AC.Event.castStartTime[arg1] = arg5

        elseif arg3 == "CAST" then
            -- 用于打断
            if AC.Event.castStartTime[arg1] then
                AC.Event.castStartTime[arg1] = nil
            end

            local playerGUID = GetUnitGuid("player")
            if arg1 == playerGUID then
                -- 猛虎之怒各等级：不依赖 Buff 栏可见性或 GetSpellRecField。
                if playerGUID and (arg4 == 5217 or arg4 == 6793 or arg4 == 9845 or arg4 == 9846) then
                    AC.Combat.ConfirmTigerFury()
                end
                NotePlayerCast(arg4)
            end
            if arg1 == playerGUID and AC.Bear and AC.Bear.OnPlayerSpellCast then
                local spellName
                if type(GetSpellNameAndRankForId) == "function" then
                    spellName = GetSpellNameAndRankForId(arg4)
                end
                if not spellName and type(SpellInfo) == "function" then
                    spellName = SpellInfo(arg4)
                end
                if spellName then
                    AC.Bear:OnPlayerSpellCast(spellName)
                end
            end

            -- 监控双流血
            -- 扫击
            if arg1 == playerGUID and arg2 and arg4 == RAKE_ID then
                NoteBleedCast(RAKE_ID, arg2)
                AC.Event.lastRakeTime = GetTime() -- 记录上次扫击时间
                if AC.Combat and arg1 == playerGUID and AC.Lib.Buff("阿莎曼之怒") then
                    AC.Combat.t35BurstRakeFlag = 1
                    if Cat and Cat:IsDebugging() then
                        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Cat Debug:|r T3.5爆发扫击已确认施放，扫击flag=1")
                    end
                end
            -- 撕扯
            elseif arg1 == playerGUID and arg2 and arg4 == RIP_ID then
                NoteBleedCast(RIP_ID, arg2)
                AC.Event.lastRipTime = GetTime() -- 记录上次撕扯时间
                if AC.Combat and arg1 == playerGUID and AC.Lib.Buff("阿莎曼之怒") then
                    AC.Combat.t35BurstRipFlag = 1
                    if Cat and Cat:IsDebugging() then
                        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Cat Debug:|r T3.5爆发撕扯已确认施放，撕扯flag=1")
                    end
                end
            elseif arg1 == playerGUID and arg2 and arg4 == BITE_ID then
                AC.Event.lastBite = { time = GetTime(), guid = arg2 }
            elseif arg1 == playerGUID and arg2 and BirdDotInfo(arg4) then
                local info = BirdDotInfo(arg4)
                NoteBleedCast(info.key, arg2, info.duration, info.amplitude)
            -- 会重置普攻的技能（针对职业：战士）
            -- 英勇打击或顺劈斩
            elseif arg4 == 25286 or arg4 == 20569 then
                -- 记录挥击开始时间
                AC.Event.mainHandBeginTime = GetTime()
                -- 记录挥击时的普攻总时长
                AC.Event.mainHandDuration = UnitAttackSpeed("player")
            end

        elseif arg3 == "FAIL" and AC.Event.castStartTime[arg1] then
            AC.Event.castStartTime[arg1] = nil

        -- 挥击监测，这里只监测主手武器
        elseif arg3 == "MAINHAND" then
            -- 记录挥击开始时间
            AC.Event.mainHandBeginTime = GetTime()
            -- 记录挥击时的普攻总时长
            AC.Event.mainHandDuration = UnitAttackSpeed("player")
        end

    -- Nampower 2.31+ 的结构化未命中事件：
    -- arg1=施法者GUID，arg2=目标GUID，arg3=技能ID，arg4=未命中类型。
    elseif event == "SPELL_MISS_SELF" then
        if arg2 and (arg3 == RAKE_ID or arg3 == RIP_ID) then
            AC.Event.pendingBleeds[arg3][arg2] = nil
        elseif arg3 == BITE_ID then
            AC.Event.lastBite.guid = nil
        elseif arg2 and BirdDotInfo(arg3) then
            AC.Event.pendingBleeds[BirdDotInfo(arg3).key][arg2] = nil
        end

    -- 自己的DoT每跳伤害（扫击、月火术的直接伤害也算），确认DoT还在
    elseif event == "SPELL_DAMAGE_EVENT_SELF" then
        if arg1 and (arg3 == RAKE_ID or arg3 == RIP_ID) then
            NoteBleedTick(arg3, arg1)
        elseif arg1 and BirdDotInfo(arg3) then
            NoteBleedTick(BirdDotInfo(arg3).key, arg1)
        end

    elseif event == "PLAYER_COMBO_POINTS" then
        NoteComboPoints()

    -- 兼容不提供 SPELL_MISS_SELF 的旧版 Nampower。
    elseif event == "CHAT_MSG_SPELL_SELF_DAMAGE" and AC.Event.nampowerEnabled then
        local targetGUID = GetUnitGuid("target")
        if targetGUID and
            (string.find(arg1 or "", "你的扫击.*招架.*")
            or string.find(arg1 or "", "你的扫击.*躲闪.*")
            or string.find(arg1 or "", "你的扫击.*格挡.*")
            or string.find(arg1 or "", "你的扫击.*没有击中.*")) then
            AC.Event.pendingBleeds[RAKE_ID][targetGUID] = nil
        elseif targetGUID and
            (string.find(arg1 or "", "你的撕扯.*招架.*")
            or string.find(arg1 or "", "你的撕扯.*躲闪.*")
            or string.find(arg1 or "", "你的撕扯.*格挡.*")
            or string.find(arg1 or "", "你的撕扯.*没有击中.*")) then
            AC.Event.pendingBleeds[RIP_ID][targetGUID] = nil
        end

    -- 阿莎曼之怒/猛虎之怒回能，用于buff位满时的兜底判定
    elseif event == "CHAT_MSG_SPELL_PERIODIC_SELF_BUFFS" or event == "CHAT_MSG_SPELL_SELF_BUFF" then
        NoteBuffTick(arg1 or "")

    elseif event == "AURA_CAST_ON_SELF" then
            NoteAuraCast(arg1, arg9, arg8)
    end
end

local interval = 0.05  -- 轮询间隔（秒）
local elapsed = 0

-- 轮询更新函数
function AC.EventHandlers.OnUpdate()
local begin_timer = GetTime()
local timer = begin_timer - AC.Event.restoredEnergyTime
if timer >= 2.0 then
    AC.Event.restoredEnergyTime = begin_timer
end

-- 更新德鲁伊蓝量
local manaMax = UnitManaMax("player")
if manaMax > 100 then
    AC.Config.manaValue = UnitMana("player")
end
end

-- 本地Update函数，用于Frame
local function OnUpdate()
elapsed = elapsed + arg1
if elapsed >= interval then
    elapsed = 0  -- 重置计时器
    AC.EventHandlers.OnUpdate()  -- 调用轮询函数
end
end

-- 设置事件处理函数
frame:SetScript("OnEvent", function() AC.EventHandlers.OnEvent() end)
frame:SetScript("OnUpdate", OnUpdate)


-- 获取当前回能时间（盗贼、猫德使用）
-- 注：双流血猫德不建议使用
function AC.Event.GetRestoredEnergy()
    local timer = GetTime() - AC.Event.restoredEnergyTime
    return timer
end

-- 获取当前技能GCD
-- 适用于瞬发技能，读条技能不适用
function AC.Event.GetGCD()
    return GetTime() - AC.Event.gcdTimer
end

-- 获取当前目标是否有自己的扫击
-- 装了Nampower只认自己的施放和跳伤害；没装时退回目标光环检测
function AC.Event.GetRakeDot()
    if AC.Event.nampowerEnabled then
        local guid = GetUnitGuid("target")
        return guid and AC.Event.HasMyBleed(RAKE_ID, guid) or false
    end

    local hasRakeBuff = AC.Lib.Buff("扫击", "target")
    -- 如果没有扫击buff且上次扫击超过5秒，返回false强制补扫击
    if not hasRakeBuff and (GetTime() - AC.Event.lastRakeTime) > 5 then
        return false
    end
    return hasRakeBuff
end

-- 获取当前目标是否有自己的撕扯
function AC.Event.GetRipDot()
    if AC.Event.nampowerEnabled then
        local guid = GetUnitGuid("target")
        return guid and AC.Event.HasMyBleed(RIP_ID, guid) or false
    end

    local hasRipBuff = AC.Lib.Buff("撕扯", "target")
    -- 如果没有撕扯buff且上次撕扯超过10秒，返回false强制补撕扯
    if not hasRipBuff and (GetTime() - AC.Event.lastRipTime) > 10 then
        return false
    end
    return hasRipBuff
end


-- 获取目标的朝向
function AC.Event.CheckBehind(value)
    -- 检测异常捕获的方向错误
    if AC.Event.errorBehind == false then
        if GetTime() - AC.Event.errorBehindTimer > 1.2 then
            AC.Event.errorBehind = true
        else
            return false
        end
    end

    -- 任意参数，则不进行UnitXP调用，用于特殊情况下，UnitXP无法正常使用下的临时处理
    if value == 0 then
        return true
    end

    -- 如果UnityXP模组存在，通过模组返回
    if UnitXP_SP3 then
        return UnitXP("behind", "player", "target")
    end

    return true
end

-- 获取目标是否正在施法
-- 注：需要SuperWow支持
function AC.Event.TargetCast()
    -- Nampower不可用时无法获得目标的结构化施法状态。
    if not AC.Event.nampowerEnabled then
        return false
    end

    -- 获取目标GUID，并确保其存在
    local a, guid = UnitExists("target")
    if not guid then
        return false
    end

    if AC.Event.castStartTime[guid] ~= nil then
        return true
    end

    return false
end

-- 获取普攻剩余时间（主手）
function AC.Event.GetMainHandLeft()
    local t = GetTime() - AC.Event.mainHandBeginTime
    local left = AC.Event.mainHandDuration - t;

    if left < 0 then
        return 0
    end

    return left
end

-- 获取法术索引
-- name: 法术名称
-- rank: 法术等级，可选
-- 返回: 法术索引，如果未找到返回nil
function AC.Event.GetSpellIndex(name, rank)
    local i = 1
    local spellName, spellRank
    
    while true do
        spellName, spellRank = GetSpellName(i, BOOKTYPE_SPELL)
        
        if not spellName or spellName == "" then
            break
        end
        
        if spellName == name then
            if not rank or spellRank == rank then
                return i
            end
        end
        
        i = i + 1
    end
    
    return nil
end

-- 记录扫击施放时间（供外部调用）
function AC.Event.RecordRakeCast()
    AC.Event.lastRakeTime = GetTime()
end

-- 获取距离上次扫击的时间
function AC.Event.GetTimeSinceLastRake()
    return GetTime() - AC.Event.lastRakeTime
end

-- 统一事件管理函数
function AC.Event.UnregisterAllEvents()
    -- 注销标准事件（frame会在游戏结束时自动清理）
    if frame then
        frame:UnregisterAllEvents()
    end
end

-- 获取当前目标是否有自己的月火术（鸟德用）
-- 装了Nampower只认自己的施放和跳伤害；没装时退回目标光环检测
function AC.Event.GetMoonfireDot()
    if AC.Event.nampowerEnabled then
        return AC.Event.HasMyDot("月火术", GetUnitGuid("target"))
    end

    local hasMoonfireBuff = AC.Lib.Buff("月火术", "target")
    -- 如果没有月火术buff且上次月火术超过18秒，返回false强制补月火术
    if not hasMoonfireBuff and AC.Event.lastMoonfireTime and (GetTime() - AC.Event.lastMoonfireTime) > 18 then
        return false
    end
    return hasMoonfireBuff
end

-- 获取当前目标是否有自己的虫群（鸟德用）
-- minRemaining: 可选，剩余时间不足该秒数时视为没有虫群
function AC.Event.GetSwarmDot(minRemaining)
    minRemaining = minRemaining or 0

    if AC.Event.nampowerEnabled then
        return AC.Event.HasMyDot("虫群", GetUnitGuid("target"), minRemaining)
    end

    local hasSwarmBuff = AC.Lib.Buff("虫群", "target")
    -- 如果没有虫群buff且上次虫群超过18秒，返回false强制补虫群
    if not hasSwarmBuff and AC.Event.lastSwarmTime and (GetTime() - AC.Event.lastSwarmTime) > 18 then
        return false
    end
    -- 原生光环拿不到剩余时间，只能按自己上次施放时间估算
    if hasSwarmBuff and minRemaining > 0 and AC.Event.lastSwarmTime and
        (18 - (GetTime() - AC.Event.lastSwarmTime)) < minRemaining then
        return false
    end
    return hasSwarmBuff
end

-- 设置事件处理函数
frame:SetScript("OnEvent", function() AC.EventHandlers.OnEvent() end)

-- CatEvent.lua 文件结尾