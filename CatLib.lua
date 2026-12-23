-- 创建全局AutoCat对象
AutoCat = AutoCat or {}
local AC = AutoCat -- 简写以方便引用

-- 初始化AutoCat的命名空间
AC.Lib = AC.Lib or {} -- 库函数
AC.Config = AC.Config or {} -- 配置
AC.Event = AC.Event or {} -- 事件相关

-- 创建本地变量以存储原来的全局变量
local _tipColor = "|cFF906d96Cat Tip:|r |cFFf9cdfd"

-- 配置变量
AC.Config.targetBleed = true -- 目标是否可以流血
AC.Config.targetArcaneImmune = false -- 目标是否奥术免疫
AC.Config.targetNatureImmune = false -- 目标是否自然免疫
AC.Config.clawEnergy = 40 -- 爪击所需能量
AC.Config.rakeEnergy = 35 -- 扫击所需能量
AC.Config.tearEnergy = 60 -- 撕扯所需能量
AC.Config.rakeDuration = 9 -- 扫击持续时间
AC.Config.ripDuration = 12 -- 撕扯持续时间
AC.Config.shapeshiftMana = 435 -- 变身所需蓝量
AC.Config.manaValue = 1000 -- 当前蓝量

-- 创建本地工具提示框
local CatPlusTooltip = CreateFrame("GameTooltip", "CatPlusTooltip", UIParent, "GameTooltipTemplate")

-- 开始自动攻击
function AC.Lib.StartAttack()
	
	if ( not PlayerFrame.inCombat ) then CastSpellByName("攻击") end
	for A=1,172 do if IsAttackAction(A)then if not IsCurrentAction(A)then UseAction(A) end end end
end

function AC.Lib.PlayerBuffNameByIndex(index)
	CatPlusTooltip:SetOwner(UIParent, "ANCHOR_NONE");
	CatPlusTooltip:SetPlayerBuff(index);
	local buffName = CatPlusTooltipTextLeft1:GetText();
	CatPlusTooltip:Hide();

	if buffName then
		return true, buffName
	end

	return false, "未发现BUFF"
end

-- 内部调用
function AC.Lib.GetBuffNameByIndex(unit, index)
	if UnitBuff(unit, index) then
		CatPlusTooltip:SetOwner(UIParent, "ANCHOR_NONE");
		CatPlusTooltip:SetUnitBuff(unit, index);
		local buffName = CatPlusTooltipTextLeft1:GetText();
		CatPlusTooltip:Hide();

		if buffName then
			return true, buffName
		end
	end

	return false, "未发现BUFF"
end

-- 内部调用
function AC.Lib.GetDebuffNameByIndex(unit, index)
	if UnitDebuff(unit, index) then
		CatPlusTooltip:SetOwner(UIParent, "ANCHOR_NONE");
		CatPlusTooltip:SetUnitDebuff(unit, index);
		local buffName = CatPlusTooltipTextLeft1:GetText();
		CatPlusTooltip:Hide();

		if buffName then
			return true, buffName
		end
	end

	return false, "未发现BUFF"
end

-- 从原生玩家光环枚举中取得供 SetPlayerBuff/GetPlayerBuffTimeLeft/CancelPlayerBuff 使用的句柄。
-- GetPlayerBuff 返回的句柄有自己的排序，不能用 Nampower 的原始 aura 槽代替。
local function FindLegacyPlayerAuraIndex(buffName)
	if type(GetPlayerBuff) ~= "function" then
		return -1
	end

	for displayIndex = 0, 64 do
		local succeeded, buffIndex = pcall(GetPlayerBuff, displayIndex, "HELPFUL|HARMFUL")
		if not succeeded or type(buffIndex) ~= "number" or buffIndex < 0 then
			break
		end

		local found, name = AC.Lib.PlayerBuffNameByIndex(buffIndex)
		if found and name == buffName then
			return buffIndex
		end
	end

	return -1
end

local auraNameCache = {}
local function AuraSpellName(spellId)
	local name = auraNameCache[spellId]
	if name == nil then
		local succeeded, value = pcall(GetSpellRecField, spellId, "name")
		name = succeeded and type(value) == "string" and value or false
		auraNameCache[spellId] = name
	end
	return name
end

local function IsHiddenAura(spellId)
	if type(IsAuraHidden) ~= "function" then
		return false
	end
	local succeeded, value = pcall(IsAuraHidden, spellId)
	return succeeded and (value == 1 or value == true or value == "1")
end

-- 用 Nampower 的完整光环数组（1-32 buff，33-48 debuff）查找单位光环，unit 可以是单位ID或GUID。
-- match(name) 返回 true 即命中。返回值：Nampower读取成功、是否找到、spellId、1-based aura槽、光环名。
-- 自身光环跳过隐藏光环（天赋被动等），其他单位不跳过，原生界面能看到的视觉光环也要认。
local function FindAuraByNampower(unit, match)
	if type(GetUnitField) ~= "function" or type(GetSpellRecField) ~= "function" then
		return false
	end

	local succeeded, auras = pcall(GetUnitField, unit, "aura")
	if not succeeded or type(auras) ~= "table" then
		return false
	end

	local skipHidden = unit == "player"
	for slot = 1, 48 do
		local spellId = auras[slot]
		if type(spellId) == "number" and spellId > 0 and not (skipHidden and IsHiddenAura(spellId)) then
			local name = AuraSpellName(spellId)
			if name and match(name) then
				return true, true, spellId, slot, name
			end
		end
	end

	return true, false
end

-- 返回值：Nampower读取成功、是否找到、原生玩家光环句柄、spellId、0-based原始aura槽。
local function FindPlayerAuraByNampower(buffName)
	local available, found, spellId, slot = FindAuraByNampower("player", function(name)
		return name == buffName
	end)
	if not available then
		return false
	end
	if not found then
		return true, false, -1, nil, nil
	end
	return true, true, -1, spellId, slot - 1
end

-- 单位身上是否有名字包含 text 的光环（buff 或 debuff），返回 (found, 光环名)
function AC.Lib.FindAuraContaining(text, unit)
	unit = unit or "player"
	local available, found, _, _, auraName = FindAuraByNampower(unit, function(name)
		return string.find(name, text, 1, true) ~= nil
	end)
	if available then
		if not found and unit == "player" and AC.Event.IsHiddenBuffActive and AC.Event.IsHiddenBuffActive(text) then
			return true, text
		end
		return found, auraName
	end

	for i = 1, 64 do
		local ok, name = AC.Lib.GetBuffNameByIndex(unit, i)
		if not ok then
			break
		end
		if string.find(name, text, 1, true) then
			return true, name
		end
	end
	for i = 1, 64 do
		local ok, name = AC.Lib.GetDebuffNameByIndex(unit, i)
		if not ok then
			break
		end
		if string.find(name, text, 1, true) then
			return true, name
		end
	end
	if unit == "player" and AC.Event.IsHiddenBuffActive and AC.Event.IsHiddenBuffActive(text) then
		return true, text
	end
	return false
end

-- 查找 Aura（BUFF 或 DEBUFF）并返回 (found, index)
function AC.Lib.Buff(buffName, unit)
	unit = unit or "player";  -- 默认检查玩家自己
	local maxIndex = 64;

	if unit == "player" then
		-- Nampower 能读取完整光环数组，避免自身光环过多时原生枚举不完整。
		-- 未安装或读取失败时，保留原来的 Tooltip 扫描作为降级方案。
		local nampowerAvailable, found, index, spellId, auraSlot = FindPlayerAuraByNampower(buffName)
		if nampowerAvailable then
			if not found and AC.Event.IsHiddenBuffActive and AC.Event.IsHiddenBuffActive(buffName) then
				return true
			end
			return found, index, spellId, auraSlot
		end

		-- 扫描buff位
		for i = 0, maxIndex do
			-- 通过索引尝试访问buff
			local found, name = AC.Lib.PlayerBuffNameByIndex(i)
			if not found then
				break
			end

			-- 找到buff，并名称正确
			if name==buffName then
				return true, i
			end
		end
		if AC.Event.IsHiddenBuffActive and AC.Event.IsHiddenBuffActive(buffName) then
			return true
		end
	else
		local nampowerAvailable, found, spellId, auraSlot = FindAuraByNampower(unit, function(name)
			return name == buffName
		end)
		if nampowerAvailable then
			if found then
				return true, auraSlot, spellId
			end
			return false, -1
		end

		-- 扫描debuff位
		for i = 1, maxIndex do
			-- 通过索引尝试访问buff
			local found, name = AC.Lib.GetDebuffNameByIndex(unit,i)
			if not found then
				break
			end

			-- 找到buff，并名称正确
			if name==buffName then
				return true, i
			end
		end

		-- 扫描buff位
		for i = 1, maxIndex do
			-- 通过索引尝试访问buff
			local found, name = AC.Lib.GetBuffNameByIndex(unit,i)
			if not found then
				break
			end

			-- 找到buff，并名称正确
			if name==buffName then
				return true, i
			end
		end
	end

	return false, -1  -- 未找到
end

-- 取消自己身上的buff
function AC.Lib.CancelBuffByName(buffName)
	local f, i, spellId = AC.Lib.Buff(buffName)
	if f then
		if spellId and type(CancelPlayerAuraSpellId) == "function" then
			-- 已经从 raw aura 数组确认存在，跳过 Nampower 内部的二次存在性检查。
			pcall(CancelPlayerAuraSpellId, spellId, 1)
		else
			if not i or i < 0 then
				i = FindLegacyPlayerAuraIndex(buffName)
			end
			if i and i >= 0 then
				CancelPlayerBuff(i)
			end
		end
	end
end

-- 获取玩家光环剩余时间。Nampower 使用 raw aura 槽；原生 API 使用 GetPlayerBuff 句柄。
function AC.Lib.GetPlayerAuraTimeLeft(buffName)
	local nampowerAvailable, found, index, spellId, auraSlot = FindPlayerAuraByNampower(buffName)
	if nampowerAvailable then
		if not found then
			return nil, "未找到buff"
		end

		if auraSlot and type(GetPlayerAuraDuration) == "function" then
			local succeeded, durationSpellId, remainingMs = pcall(GetPlayerAuraDuration, auraSlot)
			if succeeded and durationSpellId == spellId and type(remainingMs) == "number" then
				return remainingMs / 1000, "Nampower方式"
			end
		end

		if not index or index < 0 then
			index = FindLegacyPlayerAuraIndex(buffName)
		end
		if index and index >= 0 and type(GetPlayerBuffTimeLeft) == "function" then
			return GetPlayerBuffTimeLeft(index), "原生索引方式"
		end

		return 0, "找到buff但无法获取剩余时间"
	end

	local legacyFound, legacyIndex = AC.Lib.Buff(buffName, "player")
	if legacyFound and legacyIndex and legacyIndex >= 0 then
		if type(GetPlayerBuffTimeLeft) == "function" then
			return GetPlayerBuffTimeLeft(legacyIndex), "原生方式"
		end
		return 0, "找到buff但无法获取剩余时间"
	end

	return nil, "未找到buff"
end


-- 获取技能是否CD结束
function AC.Lib.SpellReady(name)
	local spell_id = AC.Lib.GetSpellID(name)
	if not spell_id then
		return false
	end
	if GetSpellCooldown(spell_id, "spell") == 0 then
		return true
	end
	return false
end

-- 获取技能是否CD结束，增加可以判断还差多久结束
function AC.Lib.SpellReadyOffset(name, offset)
	if not offset then offset=0.5 end
	if AC.Lib.GetSpellCooldown(name) < offset then
		return true
	end
	return false
end

-- 没学会的法术当作一直在冷却
function AC.Lib.GetSpellCooldown(spell)
	local i = AC.Lib.GetSpellID(spell)
	if not i then
		return 999
	end
	local start, dur = GetSpellCooldown(i, "spell")
	local time = dur-(GetTime()-start);
	if time < 0 then time=0 end
	return time
end

-- 学新技能或换天赋会挪动法术书位置，缓存的位置每次先核对名字
local spellIdCache = {}
function AC.Lib.GetSpellID(name)
	local cached = spellIdCache[name]
	if cached and GetSpellName(cached, "spell") == name then
		return cached
	end
	local i = 1
	local spellName = GetSpellName(i, "spell")
	while spellName do
		if spellName == name then
			spellIdCache[name] = i
			return i
		end
		i = i + 1
		spellName = GetSpellName(i, "spell")
	end
	spellIdCache[name] = nil
	return nil
end

-- 获取当前姿态，战士、德鲁伊可用
function AC.Lib.GetShape(id)
	local _,_,a=GetShapeshiftFormInfo(id)
	if a then return true end
	return false
end

-- 是否在猎豹形态。变形栏顺序随已学形态变化（没学水栖时猎豹在第2格），只有猎豹形态用能量
function AC.Lib.InCatForm()
	return UnitPowerType("player") == 3
end

-- 德鲁伊变形后的蓝获取
function AC.Lib.DriudMana()
	-- Nampower扩展了变形状态下 UnitMana 的返回值。
	if AC.Event.nampowerEnabled then
		local e,m = UnitMana("player")
		if not m then
			return AC.Config.manaValue
		end
		return m
	end
	return AC.Config.manaValue
end

-- 查找、冷却扫描和使用都按同一套背包格号处理。
local Bags = AutoCat_BackpackSlots

local function FindItemInBag(itemName)
    for bag = 0, 4 do
        for slot = 1, Bags.GetContainerNumSlots(bag) do
            local itemLink = Bags.GetContainerItemLink(bag, slot)
            if itemLink then
                local _, _, name = string.find(itemLink, "%[(.-)%]")
                if name == itemName then
                    return bag, slot
                end
            end
        end
    end
    return nil, nil
end

-- 检查物品是否在背包中
function AC.Lib.HasItemInBag(itemName)
	local bag, slot = FindItemInBag(itemName)
	return bag ~= nil
end

-- 神像是装备，不需要扫描消耗品冷却，也不依赖全局宏函数。
function AC.Lib.EquipIdol(itemName)
	if AC.Lib.CheckInventoryItemName(18, itemName) then return false end
	local bag, slot = FindItemInBag(itemName)
	if not bag then return false end
	local _, _, locked = Bags.GetContainerItemInfo(bag, slot)
	if locked then return false end
	Bags.UseContainerItem(bag, slot)
	return true
end

-- 使用背包中物品
function AC.Lib.UseItemByName(itemName)
	local bag, slot = FindItemInBag(itemName)
	if not bag then
		return false
	end
	
	-- 创建隐藏的tooltip用于扫描物品描述
	if not AC.ItemScanTooltip then
		AC.ItemScanTooltip = CreateFrame("GameTooltip", "AutoCatItemScanTooltip", nil, "GameTooltipTemplate")
		AC.ItemScanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
	end
	
	-- 清除之前的内容并设置当前物品
	AC.ItemScanTooltip:ClearLines()
	Bags.SetBagItem(AC.ItemScanTooltip, bag, slot)
	
	-- 扫描tooltip文本查找冷却时间相关字样
	local hasCooldownRemaining = false
	for i = 1, AC.ItemScanTooltip:NumLines() do
		local line = getglobal("AutoCatItemScanTooltipTextLeft" .. i)
		if line and line:GetText() then
			local text = line:GetText()
			-- 检查是否包含冷却时间相关字样
			if text and (strfind(text, "冷却时间剩余") or strfind(text, "冷却时间：")) then
				hasCooldownRemaining = true
				break
			end
		end
	end
	
	-- 如果有冷却时间剩余，不使用物品并返回false
	if hasCooldownRemaining then
		return false
	end
	
	-- 没有冷却时间剩余，正常使用物品
	Bags.UseContainerItem(bag, slot)
	return true
end

-- 以鼠标当前位置确认地面落点（兼容1.12：有时施放后当帧还未进入SpellIsTargeting，需短时重试）
function AC.Lib.ConfirmGroundTargetAtCursor()
	if SpellIsTargeting and SpellIsTargeting() and CameraOrSelectOrMoveStart and CameraOrSelectOrMoveStop then
		CameraOrSelectOrMoveStart()
		CameraOrSelectOrMoveStop()
	end

	if not AC.GroundTargetFrame then
		AC.GroundTargetFrame = CreateFrame("Frame")
	end
	local frame = AC.GroundTargetFrame
	local elapsed = 0
	local tries = 0

	frame:SetScript("OnUpdate", function()
		elapsed = elapsed + (arg1 or 0.05)
		if elapsed < 0.03 then
			return
		end
		elapsed = 0
		tries = tries + 1

		if SpellIsTargeting and SpellIsTargeting() and CameraOrSelectOrMoveStart and CameraOrSelectOrMoveStop then
			CameraOrSelectOrMoveStart()
			CameraOrSelectOrMoveStop()
		end

		if (SpellIsTargeting and not SpellIsTargeting()) or tries >= 30 then
			frame:SetScript("OnUpdate", nil)
		end
	end)
end

-- 当前激活的变形栏序号，没有变形时返回nil
function AC.Lib.GetActiveFormIndex()
	if not GetNumShapeshiftForms then
		return nil
	end
	for i = 1, GetNumShapeshiftForms() do
		local _, _, isActive = GetShapeshiftFormInfo(i)
		if isActive then
			return i
		end
	end
	return nil
end

local function ThrowItemNow(itemName)
	if not AC.Lib.UseItemByName(itemName) then
		DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96AutoCat:|r 背包里没有[" .. itemName .. "]或该物品冷却中")
		return false
	end
	AC.Lib.ConfirmGroundTargetAtCursor()
	return true
end

-- 在鼠标处使用投掷类物品；猫/熊形态（能量/怒气）下先取消变形，回到人形态后再投掷
function AC.Lib.ThrowItemAtCursor(itemName)
	if not itemName or itemName == "" then
		return false
	end
	if (CastingBarFrame and (CastingBarFrame.casting or CastingBarFrame.channeling))
		or (SpellIsTargeting and SpellIsTargeting()) then
		return false
	end
	if not AC.Lib.HasItemInBag(itemName) then
		DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96AutoCat:|r 背包里没有[" .. itemName .. "]")
		return false
	end

	local powerType = UnitPowerType("player")
	if powerType ~= 1 and powerType ~= 3 then
		return ThrowItemNow(itemName)
	end

	local formIndex = AC.Lib.GetActiveFormIndex()
	if not formIndex then
		return false
	end
	CastShapeshiftForm(formIndex)

	if not AC.ThrowItemFrame then
		AC.ThrowItemFrame = CreateFrame("Frame")
	end
	local frame = AC.ThrowItemFrame
	local waited = 0
	frame:SetScript("OnUpdate", function()
		waited = waited + (arg1 or 0.05)
		if UnitPowerType("player") == 0 then
			frame:SetScript("OnUpdate", nil)
			ThrowItemNow(itemName)
		elseif waited > 1.5 then
			frame:SetScript("OnUpdate", nil)
		end
	end)
	return true
end

-- 德鲁伊刷新特性状态
function AC.Lib.DriudRefreshInfo()
	-- 非德鲁伊，则无效执行
	local _, class = UnitClass("player")
	if class ~= "DRUID" then
		return 0
	end

	local oldTear = AC.Config.tearEnergy
	local oldClaw = AC.Config.clawEnergy
	local oldRake = AC.Config.rakeEnergy
	local oldRakeDuration = AC.Config.rakeDuration
	local oldRipDuration = AC.Config.ripDuration
	local oldDriudShapeshift = AC.Config.shapeshiftMana

	local count = 0
	if AC.Lib.CheckInventoryItemName(1,"起源皮盔") then count=count+1 end
	if AC.Lib.CheckInventoryItemName(3,"起源肩垫") then count=count+1 end
	if AC.Lib.CheckInventoryItemName(5,"起源长袍") then count=count+1 end
	if AC.Lib.CheckInventoryItemName(7,"起源短裤") then count=count+1 end
	if AC.Lib.CheckInventoryItemName(8,"起源便靴") then count=count+1 end

	local rage = 0
	if count > 2 then rage = 3 end

	-- 保存撕碎能量为常量
	-- 60固定 - 天赋（强化撕碎）- T2.5三件套
	AC.Config.tearEnergy = 60 - AC.Lib.IsTalentLearned(2,10)*6 - rage

	if AC.Lib.CheckInventoryItemName(18,"凶猛神像") then rage=rage+3 end

	-- 常量回归，重新检测
	AC.Config.rakeDuration = 9
	AC.Config.ripDuration = 12
	if AC.Lib.CheckInventoryItemName(18,"野蛮神像") then
		AC.Config.rakeDuration = AC.Config.rakeDuration * 0.9
		AC.Config.ripDuration = AC.Config.ripDuration * 0.9
	end

	-- 保存爪击能量为常量
	AC.Config.clawEnergy = 45 - AC.Lib.IsTalentLearned(2,1) - rage
	AC.Config.rakeEnergy = 40 - AC.Lib.IsTalentLearned(2,1) - rage

	-- 保存变身所需要的蓝量
	if AC.Lib.CheckInventoryItemName(18,"狂野变形者神像") then
		AC.Config.shapeshiftMana = 435 - 75
	else
		AC.Config.shapeshiftMana = 435
	end
	AC.Config.shapeshiftMana = math.floor(AC.Config.shapeshiftMana * (1 - AC.Lib.IsTalentLearned(1,8) * 0.1))

	-- 信息提示状态变化
	if Cat:IsDebugging() then -- 开关，是否显示变化信息
		if oldDriudShapeshift ~= AC.Config.shapeshiftMana then
			DEFAULT_CHAT_FRAME:AddMessage(_tipColor.."变身耗蓝: "..AC.Config.shapeshiftMana.."|r")
		end
		if oldTear ~= AC.Config.tearEnergy then
			DEFAULT_CHAT_FRAME:AddMessage(_tipColor.."[撕碎] 能量消耗: "..AC.Config.tearEnergy.."|r")
		end
		if oldClaw ~= AC.Config.clawEnergy then
			DEFAULT_CHAT_FRAME:AddMessage(_tipColor.."[爪击] 能量消耗: "..AC.Config.clawEnergy.."|r")
		end
		if oldRake ~= AC.Config.rakeEnergy then
			DEFAULT_CHAT_FRAME:AddMessage(_tipColor.."[扫击] 能量消耗: "..AC.Config.rakeEnergy.."|r")
		end
		if oldRakeDuration ~= AC.Config.rakeDuration then
			DEFAULT_CHAT_FRAME:AddMessage(_tipColor.."[扫击] 持续时间: "..AC.Config.rakeDuration.."|r")
		end
		if oldRipDuration ~= AC.Config.ripDuration then
			DEFAULT_CHAT_FRAME:AddMessage(_tipColor.."[撕扯] 持续时间: "..AC.Config.ripDuration.."|r")
		end
	end

	-- 同时检查饰品可用性
	if AC.CheckTrinketUsability then
		if Cat and Cat:IsDebugging() then
			DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Trinket Debug:|r 从 CatLib 调用 CheckTrinketUsability")
		end
		AC.CheckTrinketUsability()
	else
		if Cat and Cat:IsDebugging() then
			DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000Trinket Error:|r CheckTrinketUsability 函数不存在!")
		end
	end

	return rage
end

-- 检查身上装备格子的装备名称
function AC.Lib.CheckInventoryItemName(slot, name)
	local Link = GetInventoryItemLink("player",slot)
	if Link and strfind(Link,name) then return true end
	return false
end

-- 获取天赋参数
function AC.Lib.IsTalentLearned(tabIndex, talentIndex)
	local _, _, _, _, rank = GetTalentInfo(tabIndex, talentIndex)
	return rank
end


-- 无法流血的怪物列表
local monsterList = {
	-- 木喉
	["裂地者欧曼诺斯"] = true,
	["欧曼诺斯的颤岩"] = true,

	-- K40
    ["地狱之怒碎片"] = true,
    ["噩梦爬行者"] = true,
    ["麦迪文的回响"] = true,
    ["恶魔之心"] = true,
    ["战争使者监军"] = true,
    ["兵卒"] = true,
    ["共鸣水晶"] = true,
    ["徘徊的魔法师"] = true,
    ["徘徊的占星家"] = true,
    ["徘徊的魔术师"] = true,
    ["徘徊的工匠"] = true,
    ["鬼灵训练师"] = true,
    ["荒芜的入侵者"] = true,

	-- 卡拉赞下层
	["幻影守卫"] = true,
	["幽灵厨师"] = true,
	["闹鬼铁匠"] = true,
	["幻影仆从"] = true,
	["莫罗斯"] = true,

	-- NAXX
    ["瘟疫战士"] = true,
    ["白骨构造体"] = true,
    ["邪恶之斧"] = true,
    ["邪恶法杖"] = true,
    ["邪恶之剑"] = true,
    ["纳克萨玛斯之魂"] = true,
    ["纳克萨玛斯之影"] = true,
    ["憎恨吟唱者"] = true,
    ["死灵骑士"] = true,
    ["死灵骑士卫兵"] = true,
    ["骷髅骏马"] = true,

	-- TAQ

	-- 黑龙
	["奥妮克希亚火嗣"] = true,

	-- FX
	["莫阿姆"] = true,

	-- MC
    ["熔核巨人"] = true,
    ["暗炉卫士"] = true,
    ["暗炉织焰者"] = true,
    ["暗炉圣职者"] = true,
    ["法师领主索瑞森"] = true,
	["巫王索瑞森"] = true,
	["熔核摧毁者"] = true,

	-- STSM
	["安娜丝塔丽男爵夫人"] = true,
	["埃提耶什"] = true,

	-- 龙吼居所
	["被遗忘的先祖"] = true,
	["哈尔甘·红标"] = true,

	-- 黑石深渊
	["弗莱拉斯大使"] = true,
	["安格雷尔"] = true,
	["西斯雷尔"] = true,
	["多普雷尔"] = true,
	["格鲁雷尔"] = true,
	["瓦勒雷尔"] = true,
	["黑特雷尔"] = true,
	["杜姆雷尔"] = true,
	["玛格姆斯"] = true,

	-- 玛拉顿
	["瑟莱德丝公主"] = true,

	-- 暴风城地牢
	["戴米安"] = true,

	-- 其他
    ["黑衣守卫斥候"] = true,
    ["哀嚎的女妖"] = true,
    ["尖叫的女妖"] = true,
    ["无眼观察者"] = true,
    ["黑暗法师"] = true,
    ["幽灵训练师"] = true,
    ["受难的上层精灵"] = true,
    ["死亡歌手"] = true,
    ["恐怖编织者"] = true,
    ["哀嚎的死者"] = true,
    ["亡鬼幻象"] = true,
    ["恐惧骸骨"] = true,
    ["骷髅刽子手"] = true,
    ["骷髅剥皮者"] = true,
    ["骷髅守护者"] = true,
    ["骷髅巫师"] = true,
    ["骷髅军官"] = true,
    ["骷髅侍僧"] = true,
    ["游荡的骷髅"] = true,
    ["骷髅铁匠"] = true,
    ["鬼魅随从"] = true,
    ["艾德雷斯妖灵"] = true,
    ["天灾勇士"] = true,
	["天灾卫兵"] = true,
    ["不安宁的阴影"] = true,
    ["不死的看守者"] = true,
    ["哀嚎的鬼怪"] = true,
    ["被诅咒的灵魂"] = true,
    ["不死的居民"] = true,
    ["不死的看守者"] = true,
    ["幽灵工人"] = true,
	["鬼灵工人"] = true,
	["徘徊的农夫"] = true,
	["被诅咒的水兵"] = true,
	["峭壁咆哮者"] = true,
	["峭壁行者"] = true,
	["峭壁击碎者"] = true,
	["古拉巴什狂暴者"] = true,
	["腐烂古树"] = true,
	["黑色新娘"] = true,
	["阿克提阿斯"] = true,
}
-- 元素生物,机械中的白名单列表
local MPmonsterWhiteList = {

	-- K40
    ["失控的骑士"] = true,

	-- MC
    ["加尔"] = true,
    ["焚化者古雷曼格"] = true,
	["巴萨尔萨"] = true,
	["斯摩达利斯"] = true,

	-- 玛拉顿
	["锐刺鞭笞者"] = true,

	-- World
    ["灌木塑根者"] = true,
    ["灌木露水收集者"] = true,
    ["长瘤的灌木兽"] = true,
	["焦油潜伏者"] = true,
	["焦油爬行者"] = true,
	["焦油兽王"] = true,
	["焦油兽"] = true,
}

-- 奥术免疫怪物名单
local arcaneImmuneList = {
    -- K40
    ["溢出的法力"] = true,
    ["异常的法力"] = true,
    ["不稳定的奥术元素"] = true,
    ["破碎的奥术元素"] = true,
    ["阿诺玛鲁斯"] = true,
    ["绿色亲和"] = true,
}

-- 自然免疫怪物名单
local natureImmuneList = {
	["被污染的胶团"] = true,
	["落潭"] = true,
	["魔力亲和"] = true,
}

-- 战斗中反射过奥术/自然法术的怪（按GUID）：阿努比萨斯哨兵的反射技能每次开怪随机，只能等反射发生后再记
AC.Lib.reflectArcane = {}
AC.Lib.reflectNature = {}

local function IsReflecting(list, unit)
	local _, guid = UnitExists(unit)
	return guid and list[guid] or false
end

-- 不使用持续伤害技能的目标
local noDotList = {
	["血领主曼多基尔"] = true,
	["Bloodlord Mandokir"] = true,
}

-- 精灵之火黑名单
local faerieFireBlockList = {
	-- 木喉
	["被污染的胶团"] = true,

	-- NAXX
	["鬼灵训练师"] = true,
	["鬼灵坐骑"] = true,
	["鬼灵骑兵"] = true,

	-- TAQ
	["维克洛尔大帝"] = true,
	["维克尼拉斯大帝"] = true,

	-- BWL
	["黑翼缚法者"] = true,

	-- 神庙
	["德拉维沃尔"] = true,

	-- 世界BOSS
	["桑德兰王子"] = true,

	-- 世界
	["熔岩元素"] = true,
	["涅玛丝拉"] = true,
	["雷霆流放者"] = true,
	["狂风漩涡"] = true,

	-- 黑石深渊
	["达格兰·索瑞森大帝"] = true,
}

-- 检验是否应避免对目标使用持续伤害技能
function AC.Lib.ShouldAvoidDots(unit)
	unit = unit or "target"
	local name = UnitName(unit)
	return name and noDotList[name] == true or false
end

-- 检验单位能否流血
function AC.Lib.CanBleed(unit)
	unit = unit or "target"
	local name = UnitName(unit)

	if not name then
		return false
	end

	if AC.Lib.ShouldAvoidDots(unit) then
		return false
	end

	-- 元素生物,机械，直接认定为不可流血
	local creature = UnitCreatureType(unit) or "其它"
	local position = string.find("元素生物,机械", creature)
	if position then
		-- 元素生物与机械中的白名单
		if MPmonsterWhiteList[name] == true then
			return true
		end
		return false
	end

	-- 判断怪物名单
	if monsterList[name] == true then
		return false
	end

	return true
end

-- 检验单位是否可被施放精灵之火
function AC.Lib.CanFaerieFire(unit)
	unit = unit or "target"
	local name = UnitName(unit)

	if not name then
		return false
	end

	if faerieFireBlockList[name] == true then
		return false
	end

	return true
end

-- 鸟德可以利用的欧曼诺斯共鸣伤害加成
local ormanosDamageBonus = {
	["板岩的共鸣"] = "arcane",
	["花岗岩的共鸣"] = "nature",
}

function AC.Lib.GetOrmanosDamageBonus(unit)
	unit = unit or "target"
	if UnitName(unit) ~= "裂地者欧曼诺斯" then
		return nil
	end

	local available, found, _, _, auraName = FindAuraByNampower(unit, function(name)
		return ormanosDamageBonus[name] ~= nil
	end)
	if available then
		if found then
			return ormanosDamageBonus[auraName], auraName
		end
		return nil
	end

	local i = 1
	while true do
		local found, name = AC.Lib.GetBuffNameByIndex(unit, i)
		if not found then
			break
		end
		if ormanosDamageBonus[name] then
			return ormanosDamageBonus[name], name
		end
		i = i + 1
	end

	i = 1
	while true do
		local found, name = AC.Lib.GetDebuffNameByIndex(unit, i)
		if not found then
			break
		end
		if ormanosDamageBonus[name] then
			return ormanosDamageBonus[name], name
		end
		i = i + 1
	end

	return nil
end

-- 检验单位是否奥术免疫
function AC.Lib.IsArcaneImmune(unit)
	unit = unit or "target"
	local name = UnitName(unit)

	if not name then
		return false
	end

	if arcaneImmuneList[name] == true then
		return true
	end

	-- 大理石共鸣会使裂地者欧曼诺斯免疫奥术伤害
	if name == "裂地者欧曼诺斯" and AC.Lib.Buff("大理石的共鸣", unit) then
		return true
	end

	return IsReflecting(AC.Lib.reflectArcane, unit)
end

-- 检验单位是否自然免疫
function AC.Lib.IsNatureImmune(unit)
	unit = unit or "target"
	local name = UnitName(unit)

	if not name then
		return false
	end

	if natureImmuneList[name] == true then
		return true
	end

	-- 石英共鸣会使裂地者欧曼诺斯免疫自然伤害
	if name == "裂地者欧曼诺斯" and AC.Lib.Buff("石英的共鸣", unit) then
		return true
	end

	return IsReflecting(AC.Lib.reflectNature, unit)
end

-- 检查目标是否在近战距离内（用于饰品等物品使用）
-- 同时检查目标是否为敌对单位且未死亡
function AC.Lib.IsTargetInRange()
	-- 检查目标是否存在、是否死亡、是否为敌对单位
	if not UnitExists("target") or UnitIsDead("target") or not UnitCanAttack("player", "target") then
		return false
	end
	
	-- 优先用 Nampower 按爪击的射程判断（与动作条射程判定一致，大体型Boss边缘也算在内）；
	-- 返回 -1 表示该技能不适用此判断，此时退回距离判断
	if type(IsSpellInRange) == "function" then
		local ok, inRange = pcall(IsSpellInRange, "爪击", "target")
		if ok and inRange == 1 then
			return true
		elseif ok and inRange == 0 then
			return false
		end
	end

	if AC.Event.UnitXP_SP3 then
		-- 近战距离：距离小于1码
		local distance = UnitXP("distanceBetween", "player", "target")
		return (distance and distance < 2)
	else
		-- 回退到原有的距离判断
		return CheckInteractDistance("target", 3)  -- 近战交互距离
	end
end

-- 检查敌对目标是否在指定码数内；没有UnitXP时退回交易距离（约11码）判断
function AC.Lib.IsTargetWithin(yards)
	if not UnitExists("target") or UnitIsDead("target") or not UnitCanAttack("player", "target") then
		return false
	end

	if AC.Event.UnitXP_SP3 then
		local distance = UnitXP("distanceBetween", "player", "target")
		return (distance and distance <= yards) and true or false
	end
	return CheckInteractDistance("target", 2) and true or false
end

-- 有限无敌药水只在目标怪物距离自己15码内时使用
function AC.Lib.UseLimitedInvulnerabilityPotion()
	if not AC.Lib.IsTargetWithin(15) then
		return false
	end
	return AC.Lib.UseItemByName("有限无敌药水")
end

-- 检查玩家是否在移动（需要UnitXP SP3或Nampower，都没有时视为未移动）
function AC.Lib.IsPlayerMoving()
	if AC.Event.UnitXP_SP3 then
		local succeeded, speed = pcall(UnitXP, "speed", "player")
		if succeeded and (tonumber(speed) or 0) > 0.01 then
			return true
		end
	end

	if AC.Event.nampowerEnabled and type(PlayerIsMoving) == "function" then
		local succeeded, moving = pcall(PlayerIsMoving)
		if succeeded and moving == 1 then
			return true
		end
	end

	return false
end

-- 这两个团本的随从也可能是骷髅级或超过20万血，只认名单中的目标。
local naxxBosses = {
	["阿努布雷坎"] = true, ["黑女巫法琳娜"] = true, ["迈克斯纳"] = true,
	["瘟疫使者诺斯"] = true, ["肮脏的希尔盖"] = true, ["洛欧塞布"] = true,
	["教官拉苏维奥斯"] = true, ["收割者戈提克"] = true,
	["库尔塔兹领主"] = true, ["瑟里耶克爵士"] = true,
	["女公爵布劳缪克丝"] = true, ["大领主莫格莱尼"] = true,
	["帕奇维克"] = true, ["格罗布鲁斯"] = true, ["格拉斯"] = true,
	["塔迪乌斯"] = true, ["萨菲隆"] = true, ["克尔苏加德"] = true,
}

local karazhanBosses = {
	["守护者纳尔穆恩"] = true, ["魔网观察者因塔苟斯"] = true,
	["阿诺玛鲁斯"] = true, ["麦迪文的回响"] = true,
	-- 棋盘保留主要棋子，不含兵卒、损坏的战车等召唤物。
	["国王"] = true, ["皇后"] = true, ["战车"] = true, ["主教"] = true, ["骑士"] = true,
	["桑夫·塔斯达尔"] = true, ["破碎者鲁普图兰"] = true, ["鲁普图兰的碎块"] = true,
	["库鲁尔"] = true, ["孟菲斯托斯"] = true,
	-- 卡下与卡上共用 GetRealZoneText() 返回的“卡拉赞之塔”。
	["布莱克沃尔德勋爵二世"] = true, ["巢穴女王阿拉克萨娜"] = true,
	["格里齐基尔"] = true, ["爪王嚎牙"] = true, ["莫罗斯"] = true,
}

local bossesByZone = {
	["纳克萨玛斯"] = naxxBosses, ["上层大墓地"] = naxxBosses,
	["卡拉赞之塔"] = karazhanBosses, ["荒芜巨岩"] = karazhanBosses,
}

-- 统一的目标类型判断函数
function AC.Lib.GetTargetType()
	if not UnitExists("target") then
		return "none"
	end

	local bosses = bossesByZone[GetRealZoneText()]
	if bosses then
		return bosses[UnitName("target")] and "boss" or "trash"
	end

	if UnitClassification("target") == "worldboss" or (UnitHealthMax("target") or 0) >= 200000 then
		return "boss"
	end
	return "trash"
end

-- 判断目标是否为小怪
function AC.Lib.IsTrashTarget()
	return AC.Lib.GetTargetType() == "trash"
end

-- 判断目标是否为Boss
function AC.Lib.IsBossTarget()
	return AC.Lib.GetTargetType() == "boss"
end

