-- -------------------------------------
-- AutoCat 鸟德功能模块
-- 基于现有猫德和熊德架构
-- -------------------------------------

-- 非德鲁伊退出运行
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" then
	return
end

-- 确保AutoCat对象已创建
AutoCat = AutoCat or {}

-- 简写以方便引用
local AC = AutoCat

AC.Bird = AC.Bird or {}
local Bird = AC.Bird

-- 添加调试输出确认模块加载
DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96CatBird:|r 鸟德模块开始加载...")

-- 鸟德不需要额外的库，使用基础游戏API即可

-- 鸟德配置由共通设置管理，无需在此文件中定义

-- Eclipse状态管理（基于昼至/夜至debuff判断等待）
Bird.Eclipse = {
	-- 当前状态："日蚀"、"月蚀" 或 ""
	state = "",
}


-- 检查是否开启调试（直接使用Cat的方式）
function Bird:IsDebugging()
	return Cat and Cat:IsDebugging()
end

-- 调试输出函数（简化版，无等级）
function Bird:DebugPrint(message, value1, value2, value3, value4, value5, value6, value7, value8, value9, value10, value11, value12)
	if not self:IsDebugging() then
		return
	end
	
	local formattedMessage
	if message and value1 ~= nil then
		formattedMessage = string.format(message, value1, value2, value3, value4, value5, value6, value7, value8, value9, value10, value11, value12)
	else
		formattedMessage = tostring(message or "")
	end
	-- 使用Cat的调试系统
	if Cat and Cat:IsDebugging() then
		DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird Debug:|r " .. formattedMessage)
	end
end

-- Eclipse状态管理方法
function Bird:OnEclipseGained(eclipseName)
	self:DebugPrint("获得Eclipse：%s", eclipseName)
	
	-- 更新状态
	self.Eclipse.state = eclipseName
end

function Bird:OnEclipseLost(eclipseName)
	self:DebugPrint("失去Eclipse：%s", eclipseName)
	
	-- 简化处理：状态保持，等待通过debuff判断
	-- self.Eclipse.state 保持不变，通过昼至/夜至debuff判断等待状态
end

-- 检查当前Eclipse状态（基于昼至/夜至debuff判断等待）
function Bird:GetEclipseState()
	-- 直接检查当前的Eclipse buff状态
	local hasSolarEclipse = AC.Lib.Buff("日蚀")
	local hasLunarEclipse = AC.Lib.Buff("月蚀")
	
	-- 检查昼至/夜至debuff状态
	local hasDayfall = AC.Lib.Buff("昼至")  -- 日蚀相关debuff
	local hasNightfall = AC.Lib.Buff("夜至")  -- 月蚀相关debuff
	
	local currentState = ""
	local isWaiting = false
	
	if hasSolarEclipse then
		-- 有日蚀buff：正常日蚀期
		currentState = "日蚀"
		isWaiting = false
	elseif hasLunarEclipse then
		-- 有月蚀buff：正常月蚀期
		currentState = "月蚀"
		isWaiting = false
	elseif hasDayfall and not hasSolarEclipse then
		-- 有昼至debuff但没有日蚀buff：日蚀等待期
		currentState = "日蚀"
		isWaiting = true
	elseif hasNightfall and not hasLunarEclipse then
		-- 有夜至debuff但没有月蚀buff：月蚀等待期
		currentState = "月蚀"
		isWaiting = true
	else
		-- 无Eclipse状态
		currentState = ""
		isWaiting = false
	end
	
	-- 更新内部状态
	self.Eclipse.state = currentState
	
	return currentState, isWaiting
end

-- 检查Eclipse buff状态变化（由UNIT_AURA事件触发）
function Bird:CheckEclipseBuffs()
	-- 检查当前的Eclipse buff状态
	local hasSolarEclipse = AC.Lib.Buff("日蚀")
	local hasLunarEclipse = AC.Lib.Buff("月蚀")
	
	-- 确定当前应该有的状态
	local currentBuffState = ""
	if hasSolarEclipse then
		currentBuffState = "日蚀"
	elseif hasLunarEclipse then
		currentBuffState = "月蚀"
	end
	
	-- 检查状态变化
	if currentBuffState ~= self.Eclipse.state then
		if currentBuffState ~= "" then
			-- 获得了新的Eclipse buff
			self:OnEclipseGained(currentBuffState)
		elseif self.Eclipse.state ~= "" then
			-- 失去了Eclipse buff
			self:OnEclipseLost(self.Eclipse.state)
		end
	end
end

-- 鸟德调试功能完全依赖Cat的调试系统

-- 初始化函数
function Bird:Initialize()
	self:DebugPrint("鸟德模块初始化开始")
	
	-- 鸟德不需要加载库和事件注册（无通报功能）
	
	self:DebugPrint("鸟德模块初始化完成")
end

-- 移除了通报相关的事件处理函数

-- 目标变化事件处理
function Bird:OnTargetChanged()
	-- 可在此添加目标变化时的逻辑
end

-- 进入战斗事件处理
function Bird:OnEnterCombat()
	-- 可在此添加进入战斗的逻辑
end

-- 离开战斗事件处理
function Bird:OnLeaveCombat()
	-- 可在此添加离开战斗的逻辑
end

-- 神像舞：根据下一个技能装备相应的神像
-- nextSpell: 下一个要释放的技能名称（"月火术"、"虫群"、"星火术"）
-- 注意：此函数在战斗和非战斗状态下都可以使用
function Bird:EquipIdolForSpell(nextSpell)
	-- 检查是否启用了神像舞
	if not AC.Options.bird.combat.idolDance or AC.Options.bird.combat.idolDance == 0 then
		return false
	end
	
	-- 检查是否在战斗中
	local inCombat = UnitAffectingCombat("player")
	
	-- 如果在战斗中，需要检查GCD剩余时间
	if inCombat then
		-- 检查GCD剩余时间，只有GCD剩余时间大于1.2秒时才换神像
		-- 使用愤怒技能来检测GCD（愤怒是瞬发技能，如果没有独立CD，其冷却就是GCD）
		local gcdRemaining = AC.Lib.GetSpellCooldown("月火术")
		-- 如果GCD剩余时间小于等于1.2秒，不换神像
		if gcdRemaining > 0 and gcdRemaining <= 1.2 then
			-- GCD剩余时间不足1.2秒，不换神像
			return false
		end
	end
	-- 如果不在战斗中，无视GCD，总是可以换神像
	
	-- 技能到神像的映射
	local spellToIdol = {
		["月火术"] = "月亮神像",
		--["虫群"] = "传播神像",
		["星火术"] = "潮汐神像"
	}
	
	local idolName = spellToIdol[nextSpell]
	if not idolName then
		-- 未知技能，不装备神像
		return false
	end
	
	if not AC.Lib.EquipIdol(idolName) then return false end
	self:DebugPrint("神像舞：为技能%s装备%s", nextSpell, idolName)
	return true
end

-- 鸟德主要战斗循环
function Bird:CastAll()
	AC.Event.NoteAction("bird")
	-- 获取基础状态信息
	local health = UnitHealth("player")
	local maxHealth = UnitHealthMax("player")
	local healthPercent = (health / maxHealth) * 100
	local mana = UnitMana("player")
	local powerType = UnitPowerType("player")
	local combat = UnitAffectingCombat("player")
	local name, _ = UnitName("player")
	-- 如果没有目标并且安装了UnitXP_SP3的话，使用UnitXP选择目标
	if not UnitExists("target") and AC.Event.UnitXP_SP3 then
		UnitXP("target", "nextEnemyInCycle")
	end
	-- 目标信息
	local targettarget, _ = UnitName("targettarget")
	local targetHealth = UnitHealth("target")
	local targetMaxHealth = UnitHealthMax("target")
	local targetHealthPercent = 0
	if targetMaxHealth and targetMaxHealth > 0 then
		targetHealthPercent = (targetHealth / targetMaxHealth) * 100
	end
	
	self:DebugPrint("鸟德状态：血量%d/%d(%.1f%%)，法力%d，目标血量%.1f%%", 
		health, maxHealth, healthPercent, mana, targetHealthPercent)
	
	-- 确保在正确的形态下
	self:EnsureCorrectForm()

	-- Boss战中使用魂能之速
	if combat and AC.Options.soulSpeedBoss == 1 and AC.Lib.IsBossTarget() then
		-- 检查是否已有魂能之速buff
		if not AC.Lib.Buff("魂能之速") then
			-- 使用魂能之速
			AC.Lib.UseItemByName("魂能之速")
			self:DebugPrint("Boss战中使用魂能之速")
		end
	end

	-- OT处理：当成为怪物攻击目标时的应对策略
	if combat and UnitExists("target") and UnitExists("targettarget") and UnitIsUnit("player", "targettarget") then
		if AC.Lib.IsBossTarget() then -- Boss判断
			if AC.Options.bird.combat.otInvulnerability then
				local hasLimitedInvulBuff = AC.Lib.Buff("无敌")
				if not hasLimitedInvulBuff then
					if AC.Lib.UseLimitedInvulnerabilityPotion() then
						self:DebugPrint("OT检测到，使用有限无敌药水")
					end
				end
			end
		end
	end

	-- 鸟德饰品设置（进入战斗后才使用）：none/use/boss
	if combat then
		local isBoss = AC.Lib.IsBossTarget()
		local function TrinketEnabled(mode)
			return mode == "use" or (mode == "boss" and isBoss)
		end
		if GetInventoryItemCooldown("player", 13) == 0 and TrinketEnabled(AC.Options.bird.combat.trinketUpper) and AC.TrinketUsable.upper then
			UseInventoryItem(13)
		end
		if GetInventoryItemCooldown("player", 14) == 0 and TrinketEnabled(AC.Options.bird.combat.trinketBelow) and AC.TrinketUsable.below then
			UseInventoryItem(14)
		end
	end

	-- 血量危险时处理
	if health < AC.Options.healthStoneValue and AC.Options.healthStone == 1 then
		AC.Lib.UseItemByName("特效治疗石")
	end
	if health < AC.Options.herbalTeaValue and AC.Options.herbalTea == 1 then
		AC.Lib.UseItemByName("诺达纳尔草药茶")
	end

	-- 鸟德法力管理：激活、草药茶/符文
	-- 1. 激活逻辑：确保给自己使用
	if AC.Options.bird.mana.autoActivate then
		if mana < AC.Options.bird.mana.activateValue and AC.Lib.SpellReady("激活") then
			-- 保存当前目标
			local currentTargetName = UnitName("target")
			-- 目标自己使用激活
			TargetUnit("player")
			CastSpellByName("激活")
			self:DebugPrint("法力不足(%d < %d)，对自己使用激活", mana, AC.Options.bird.mana.activateValue)
			-- 恢复之前的目标
			if currentTargetName then
				TargetByName(currentTargetName)
			else
				ClearTarget()
			end
			return
		end
	end
	
	-- 2. 草药茶/符文逻辑（根据血量条件选择）
	if AC.Options.bird.mana.consumable then
		if mana < AC.Options.bird.mana.consumableValue then
			local health = UnitHealth("player")
			local maxHealth = UnitHealthMax("player")
			local healthPercent = (health / maxHealth) * 100
			
			if healthPercent < 50 then
				-- 血量低于50%，使用草药茶
				AC.Lib.UseItemByName("诺达纳尔草药茶")
				self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，使用草药茶", mana, AC.Options.bird.mana.consumableValue, healthPercent)
			else
				-- 血量>=50%，优先使用恶魔符文，没有则用黑暗符文，如果都没有则用草药茶
				if AC.Lib.UseItemByName("恶魔符文") then
					self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，使用恶魔符文", mana, AC.Options.bird.mana.consumableValue, healthPercent)
				elseif AC.Lib.UseItemByName("黑暗符文") then
					self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，使用黑暗符文", mana, AC.Options.bird.mana.consumableValue, healthPercent)
				else
					-- 没有符文，回退到草药茶
					AC.Lib.UseItemByName("诺达纳尔草药茶")
					self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，无符文可用，使用草药茶", mana, AC.Options.bird.mana.consumableValue, healthPercent)
				end
			end
			-- 注意：这里不return，继续往下走
		end
	end

	-- 3. 药水（大蓝与加速药水共享药水冷却，大蓝优先）
	if combat and UnitExists("target") and UnitCanAttack("player", "target") then
		local targetType = AC.Lib.GetTargetType()
		local manaPotionMode = AC.Options.bird.mana.manaPotion
		local manaPotionValue = AC.Options.bird.mana.manaPotionValue or 2000
		local manaPotionEnabled = manaPotionMode == "use"
			or (manaPotionMode == "boss" and targetType == "boss")
			or (manaPotionMode == "trash" and targetType == "trash")
		if manaPotionEnabled and mana < manaPotionValue and AC.Lib.UseItemByName("特效法力药水") then
			self:DebugPrint("法力不足(%d < %d)，使用特效法力药水", mana, manaPotionValue)
		else
			local hastePotionMode = AC.Options.bird.combat.hastePotion
			if (hastePotionMode == "use" or (hastePotionMode == "boss" and targetType == "boss"))
				and AC.Lib.UseItemByName("加速药水") then
				self:DebugPrint("使用加速药水")
			end
		end
	end

	-- 鸟德攻击流程
	self:BirdCombatFlow()
end

-- 确保在正确的形态下（枭兽形态优先，否则人类形态）
function Bird:EnsureCorrectForm()
	local powerType = UnitPowerType("player")
	
	-- 检查是否有枭兽形态技能
	local hasMoonkinForm = self:HasMoonkinForm()
	
	if hasMoonkinForm then
		-- 有枭兽形态，检查是否已在枭兽形态下
		local inMoonkinForm = self:IsInMoonkinForm()
		
		if not inMoonkinForm then
			-- 进入枭兽形态
			CastSpellByName("枭兽形态")
			self:DebugPrint("进入枭兽形态")
			return
		end
	else
		-- 没有枭兽形态，确保在人类形态下
		if powerType ~= 0 then
			CastSpellByName("取消变形")
			self:DebugPrint("取消变形回到人类形态")
			return
		end
	end
end

-- 检查是否学会了枭兽形态（兼容1.12版本）
function Bird:HasMoonkinForm()
	-- 方法1：尝试通过法术书检查
	local i = 1
	while true do
		local spellName, spellRank = GetSpellName(i, "spell")
		if not spellName then
			break
		end
		if spellName == "枭兽形态" then
			self:DebugPrint("通过法术书发现枭兽形态: %s", spellName)
			return true
		end
		i = i + 1
	end
	
	-- 方法2：检查变身形态栏
	if GetNumShapeshiftForms then
		for i = 1, GetNumShapeshiftForms() do
			local texture, name, isActive, isCastable = GetShapeshiftFormInfo(i)
			if name and string.find(name, "枭兽") then
				self:DebugPrint("通过变身栏发现枭兽形态: %s", name)
				return true
			end
		end
	end
	
	self:DebugPrint("未发现枭兽形态技能")
	return false
end

-- 检查是否在枭兽形态中（兼容1.12版本）
function Bird:IsInMoonkinForm()
	-- 方法1：检查变身形态栏的激活状态
	if GetNumShapeshiftForms then
		for i = 1, GetNumShapeshiftForms() do
			local texture, name, isActive, isCastable = GetShapeshiftFormInfo(i)
			if isActive and name and string.find(name, "枭兽") then
				self:DebugPrint("当前在枭兽形态: %s", name)
				return true
			end
		end
	end
	
	-- 方法2：检查能量类型（枭兽形态使用法力）
	local powerType = UnitPowerType("player")
	if powerType == 0 then
		-- 在法力形态下，检查是否有枭兽形态的buff
		local buffName = AC.Lib.Buff("枭兽形态")
		if buffName then
			self:DebugPrint("通过buff检测到枭兽形态")
			return true
		end
	end
	
	return false
end

-- 日蚀刚触发时正在读的星火不打断：开读已触发公共冷却，打断后剩余时间只够约0.8发愤怒，不如星火伤害高
local function WaitForSolarCast()
	if type(GetCastInfo) == "function" then
		-- NP 没有活动读条时，不能再用旧的 SPELLCAST_START 覆盖它。
		local cast = GetCastInfo()
		return cast and (cast.castRemainingMs or 0) > 0 or false
	end
	return AC.Event.playerCasting and true or false
end

-- 非目标小怪补DoT：按GUID施法（SuperWoW），当前目标不变。
local MULTIDOT_DURATION = 18
local MULTIDOT_RETRY = 2
local MULTIDOT_MIN_HP_PCT = 30
local multiDotSeen = {}
local multiDotMine = {}
local multiDotTried = {}
local multiDotNameText, multiDotNameSet
-- 某些怪在另一种怪出现后就不该再打（本场战斗内有效）
local MULTIDOT_STOP_AFTER = {
	["摇摇欲坠的流放者"] = "鲁普图兰的碎块",
}
local MULTIDOT_STOP_TRIGGER = {}
for _, trigger in pairs(MULTIDOT_STOP_AFTER) do
	MULTIDOT_STOP_TRIGGER[trigger] = true
end
local multiDotAppeared = {}
-- 朝向/视线失败的怪：转身或走位之前不再尝试
local MULTIDOT_BLOCK_TIME = 5
local MULTIDOT_TURN_RAD = 0.3
local multiDotBlocked = {}
local multiDotLastCast = { guid = nil, time = 0 }
local multiDotPlateScan = 0

-- 圣所龙人的反射是临时光环，不能像安其拉哨兵一样记到脱战。
local function IsSanctumDragonkin(unit)
	local name = UnitName(unit)
	return name == "圣所龙人" or name == "Sanctum Dragonkin"
end

local reflectNames = { ["反射"] = true, Reflection = true, Reflect = true }
local function HasReflection(unit)
	-- Nampower 可以直接读非当前目标的光环，不必切过去试打。
	if type(GetUnitField) == "function" and type(GetSpellRecField) == "function" then
		local ok, auras = pcall(GetUnitField, unit, "aura")
		if ok and type(auras) == "table" then
			for i = 1, 32 do
				local id = auras[i]
				if type(id) == "number" and id > 0 then
					local found, name = pcall(GetSpellRecField, id, "name")
					if found and reflectNames[name] then
						return true
					end
				end
			end
			return false
		end
	end
	for i = 1, 32 do
		local found, name = AC.Lib.GetBuffNameByIndex(unit, i)
		if not found then
			break
		end
		if reflectNames[name] then
			return true
		end
	end
	return false
end

local reflectWaiting, nextReflectScan = nil, 0

local minimapArrow, minimapArrowSearched
local function GetPlayerFacingRad()
	if not minimapArrow then
		if minimapArrowSearched then
			return nil
		end
		minimapArrowSearched = true
		local children = { Minimap:GetChildren() }
		for i = 1, table.getn(children) do
			local child = children[i]
			if child:IsObjectType("Model") and not child:GetName() and child:GetModel()
				and string.find(string.lower(child:GetModel()), "minimaparrow") then
				minimapArrow = child
				break
			end
		end
		if not minimapArrow then
			return nil
		end
	end
	return minimapArrow:GetFacing()
end

local function GetPlayerPos()
	if type(UnitPosition) == "function" then
		local x, y = UnitPosition("player")
		return x, y
	end
end

local function IsMultiDotBlocked(guid)
	local b = multiDotBlocked[guid]
	if not b then
		return false
	end
	if GetTime() - b.time > MULTIDOT_BLOCK_TIME then
		multiDotBlocked[guid] = nil
		return false
	end
	local facing = GetPlayerFacingRad()
	if facing and b.facing then
		local diff = math.abs(facing - b.facing)
		if diff > math.pi then
			diff = 2 * math.pi - diff
		end
		if diff > MULTIDOT_TURN_RAD then
			multiDotBlocked[guid] = nil
			return false
		end
	end
	local x, y = GetPlayerPos()
	if x and b.x and (x - b.x) * (x - b.x) + (y - b.y) * (y - b.y) > 4 then
		multiDotBlocked[guid] = nil
		return false
	end
	return true
end

local multiDotFrame = CreateFrame("Frame")
pcall(multiDotFrame.RegisterEvent, multiDotFrame, "UNIT_CASTEVENT")
pcall(multiDotFrame.RegisterEvent, multiDotFrame, "UNIT_COMBAT_GUID")
pcall(multiDotFrame.RegisterEvent, multiDotFrame, "SPELL_MISS_SELF")
pcall(multiDotFrame.RegisterEvent, multiDotFrame, "SPELL_MISS_OTHER")
multiDotFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
multiDotFrame:RegisterEvent("UI_ERROR_MESSAGE")

local function MultiDotSpellName(spellId)
	local spellName
	if type(GetSpellNameAndRankForId) == "function" then
		spellName = GetSpellNameAndRankForId(spellId)
	end
	if not spellName and type(SpellInfo) == "function" then
		spellName = SpellInfo(spellId)
	end
	return spellName
end

multiDotFrame:SetScript("OnEvent", function()
	if event == "PLAYER_REGEN_ENABLED" then
		multiDotSeen = {}
		multiDotMine = {}
		multiDotTried = {}
		multiDotAppeared = {}
		multiDotBlocked = {}
		AC.Lib.reflectArcane = {}
		AC.Lib.reflectNature = {}
		reflectWaiting = nil
		return
	end
	-- 未命中类型11是反射；火焰和奥术反射是同一个技能，别人的火焰法术被反也说明月火会被反
	if (event == "SPELL_MISS_SELF" or event == "SPELL_MISS_OTHER") and arg4 == 11 and arg2
		and not IsSanctumDragonkin(arg2) then
		local school = type(GetSpellRecField) == "function" and GetSpellRecField(arg3, "school")
		if school == 6 or school == 2 then
			AC.Lib.reflectArcane[arg2] = true
		elseif school == 3 then
			AC.Lib.reflectNature[arg2] = true
		end
	end
	if event == "SPELL_MISS_OTHER" then
		return
	end
	-- 只把紧跟在补DoT之后的朝向/视线错误算到那只怪头上
	if event == "UI_ERROR_MESSAGE" then
		local last = multiDotLastCast
		if last.guid and GetTime() - last.time < 0.4
			and (arg1 == SPELL_FAILED_NOT_READY or arg1 == ERR_SPELL_COOLDOWN) then
			multiDotTried[last.key] = nil
			last.guid = nil
		elseif last.guid and GetTime() - last.time < 0.4
			and (arg1 == SPELL_FAILED_UNIT_NOT_INFRONT or arg1 == SPELL_FAILED_LINE_OF_SIGHT) then
			local x, y = GetPlayerPos()
			multiDotBlocked[last.guid] = { time = GetTime(), facing = GetPlayerFacingRad(), x = x, y = y }
			last.guid = nil
		end
		return
	end
	-- 抵抗或未命中时撤销记录，下一次按键可以重补
	if event == "SPELL_MISS_SELF" then
		local spellName = MultiDotSpellName(arg3)
		if arg2 and multiDotMine[arg2] and spellName then
			multiDotMine[arg2][spellName] = nil
		end
		return
	end
	local now = GetTime()
	if arg1 then
		multiDotSeen[arg1] = now
	end
	if event ~= "UNIT_CASTEVENT" or not arg2 or arg2 == "" then
		return
	end
	multiDotSeen[arg2] = now
	if arg3 ~= "CAST" or type(GetUnitGuid) ~= "function" or arg1 ~= GetUnitGuid("player") then
		return
	end
	local spellName = MultiDotSpellName(arg4)
	if spellName == "虫群" or spellName == "月火术" then
		multiDotMine[arg2] = multiDotMine[arg2] or {}
		multiDotMine[arg2][spellName] = now
	end
end)

-- 木桩始终参与补DoT，方便测试；没被打过的木桩不在战斗中，也照补
local MULTIDOT_DUMMY = {
	["团队副本训练假人"] = true,
	["训练假人"] = true,
	["学徒训练假人"] = true,
	["活动假人"] = true,
}

local function GetMultiDotNames()
	local text = AC.Options.bird.combat.multiDotNames or ""
	if text ~= multiDotNameText then
		multiDotNameText = text
		multiDotNameSet = {}
		for name in string.gfind(string.gsub(text, "，", ","), "[^,%s]+") do
			multiDotNameSet[name] = true
		end
	end
	return multiDotNameSet
end

local function HasMyDot(spellName, guid)
	if AC.Event.nampowerEnabled then
		return AC.Event.HasMyDot(spellName, guid)
	end
	local mine = multiDotMine[guid]
	return mine and mine[spellName] and GetTime() - mine[spellName] < MULTIDOT_DURATION or false
end

local function MultiDotReachable(guid)
	if type(IsSpellInRange) == "function" then
		local ok, inRange = pcall(IsSpellInRange, "月火术", guid)
		if ok and inRange == 0 then
			return false
		end
	end
	if AC.Event.UnitXP_SP3 then
		if not UnitXP("inSight", "player", guid) then
			return false
		end
		-- 法术要求目标在面前，身后的怪会施放失败
		if UnitXP("behind", guid, "player") then
			return false
		end
		local distance = UnitXP("distanceBetween", "player", guid)
		if distance and distance > 36 then
			return false
		end
	end
	return true
end

-- 读条中或公共冷却中施放会被Nampower排进队列，随后被循环的下一个法术顶掉
local function CanCastDotNow()
	if type(GetCastInfo) == "function" then
		local cast = GetCastInfo()
		if cast and (cast.castRemainingMs or 0) > 0 then
			return false
		end
	elseif AC.Event.playerCasting then
		return false
	end
	return AC.Lib.GetSpellCooldown("月火术") <= 0
end

-- 遍历能拿到GUID的周围单位：事件记录、姓名板、队友目标、鼠标指向、当前目标
local function ForEachKnownGuid(fn)
	local visited = {}
	local function visit(guid)
		if guid and guid ~= "" and not visited[guid] then
			visited[guid] = true
			fn(guid)
		end
	end
	local now = GetTime()
	-- 没人打过的怪不会触发任何事件，只能从姓名板拿GUID（SuperWoW: GetName(1)）
	if now - multiDotPlateScan > 0.5 then
		multiDotPlateScan = now
		local children = { WorldFrame:GetChildren() }
		for i = 1, table.getn(children) do
			local plateGuid = children[i]:GetName(1)
			if type(plateGuid) == "string" and string.sub(plateGuid, 1, 2) == "0x" then
				multiDotSeen[plateGuid] = now
			end
		end
	end
	for guid, t in pairs(multiDotSeen) do
		if now - t > 30 then
			multiDotSeen[guid] = nil
		else
			visit(guid)
		end
	end
	local prefix, count = "party", GetNumPartyMembers()
	if GetNumRaidMembers() > 0 then
		prefix, count = "raid", GetNumRaidMembers()
	end
	for i = 1, count do
		local _, guid = UnitExists(prefix .. i .. "target")
		visit(guid)
	end
	local _, mouseGuid = UnitExists("mouseover")
	visit(mouseGuid)
	local _, targetGuid = UnitExists("target")
	visit(targetGuid)
end

-- 只换到已进战、面前能打的怪。没有替代目标时保留龙人，每次按键都检查反射是否消失。
local function WaitForSanctumReflection()
	if not IsSanctumDragonkin("target") or not HasReflection("target") then
		reflectWaiting = nil
		return false
	end
	local _, guid = UnitExists("target")
	local key = guid or "target"
	local now = GetTime()
	if reflectWaiting == key and now < nextReflectScan then
		return true
	end
	nextReflectScan = now + 0.25

	local best, bestHealth = nil, 0
	local function consider(unit)
		if not UnitExists(unit) or UnitIsUnit(unit, "target") or UnitIsPlayer(unit)
			or UnitIsDead(unit) or not UnitAffectingCombat(unit) or not UnitCanAttack("player", unit)
			or (UnitIsVisible and not UnitIsVisible(unit)) then
			return
		end
		local hp = UnitHealth(unit) or 0
		if hp <= bestHealth or IsMultiDotBlocked(unit) or not MultiDotReachable(unit)
			or HasReflection(unit) or AC.Lib.reflectArcane[unit] or AC.Lib.reflectNature[unit] then
			return
		end
		-- 索尔纽斯转阶段仍在战斗中，但睡眠时不能选回去。
		if UnitName(unit) == "索尔纽斯" and AC.Lib.Buff("Sleep Visual DND", unit) then
			return
		end
		best, bestHealth = unit, hp
	end
	if UnitAffectingCombat("player") then
		if type(SetAutoloot) == "function" then
			ForEachKnownGuid(consider)
		else
			local raid = GetNumRaidMembers() > 0
			local count = raid and GetNumRaidMembers() or GetNumPartyMembers()
			for i = 1, count do
				consider((raid and "raid" or "party") .. i .. "target")
			end
		end
	end
	if best then
		TargetUnit(best)
		if UnitIsUnit("target", best) then
			AC.Event.ShowHint("reflectSwitch", "圣所龙人反射，已切换至" .. UnitName("target"))
			reflectWaiting = nil
			return false
		end
	end
	AC.Event.ShowHint("reflectWait", "圣所龙人反射，暂无可切换目标")
	reflectWaiting = key
	return true
end

-- 返回 true 表示本次按键已对非目标小怪施法
function Bird:TryMultiDot()
	if not AC.Options.bird.combat.multiDot or type(SetAutoloot) ~= "function" then
		return false
	end
	if not UnitAffectingCombat("player") then
		return false
	end
	if UnitManaMax("player") > 0 and UnitMana("player") / UnitManaMax("player") < 0.2 then
		return false
	end
	if not CanCastDotNow() then
		return false
	end

	local names = GetMultiDotNames()
	local _, targetGuid = UnitExists("target")
	local candidates = {}
	local function consider(guid)
		local name = UnitName(guid)
		if name and MULTIDOT_STOP_TRIGGER[name] and not UnitIsDead(guid) then
			multiDotAppeared[name] = true
		end
		local dummy = name and MULTIDOT_DUMMY[name]
		if guid == targetGuid or not name or not (names[name] or dummy) or UnitIsDead(guid) or UnitIsPlayer(guid) then
			return
		end
		if not UnitCanAttack("player", guid) or not (dummy or UnitAffectingCombat(guid)) then
			return
		end
		local maxHp = UnitHealthMax(guid) or 0
		local hp = UnitHealth(guid) or 0
		-- 木桩不会死，常被别人打在斩杀线以下
		if maxHp <= 0 or (not dummy and hp / maxHp * 100 < MULTIDOT_MIN_HP_PCT) then
			return
		end
		if AC.Lib.ShouldAvoidDots(guid) or IsMultiDotBlocked(guid) or not MultiDotReachable(guid) then
			return
		end
		table.insert(candidates, { guid = guid, hp = hp, name = name })
	end

	ForEachKnownGuid(consider)

	-- 触发怪可能在候选之后才被看到，统一在收集完后过滤
	for i = table.getn(candidates), 1, -1 do
		local stopAfter = MULTIDOT_STOP_AFTER[candidates[i].name]
		if stopAfter and multiDotAppeared[stopAfter] then
			table.remove(candidates, i)
		end
	end

	if table.getn(candidates) == 0 then
		return false
	end
	-- 血多的怪通常最后才被集火，DoT能跳满
	table.sort(candidates, function(a, b) return a.hp > b.hp end)

	-- 自然之赐不叠加，月火不消耗它、只有读条法术消耗：身上有它时月火再爆一次就白爆了
	local holdMoonfire = AC.Lib.Buff("自然之赐") and not AC.Lib.IsPlayerMoving()
	local spells = { "虫群", "月火术" }
	for s = 1, table.getn(spells) do
		if spells[s] == "月火术" and holdMoonfire then
			break
		end
		for i = 1, table.getn(candidates) do
			if self:TryDotGuid(candidates[i].guid, spells[s], "非目标小怪") then
				return true
			end
		end
	end
	return false
end

-- 对指定GUID补一个DoT；已有、免疫或刚尝试过则跳过
function Bird:TryDotGuid(guid, spellName, reason)
	if IsSanctumDragonkin(guid) and HasReflection(guid) then
		return false
	end
	local now = GetTime()
	local key = guid .. spellName
	local immune
	if spellName == "虫群" then
		immune = AC.Lib.IsNatureImmune(guid)
	else
		immune = AC.Lib.IsArcaneImmune(guid)
	end
	if immune or HasMyDot(spellName, guid)
		or (multiDotTried[key] and now - multiDotTried[key] <= MULTIDOT_RETRY) then
		return false
	end
	multiDotTried[key] = now
	multiDotLastCast.guid = guid
	multiDotLastCast.key = key
	multiDotLastCast.time = now
	self:EquipIdolForSpell(spellName)
	AC.Event.NoteAction("dot")
	CastSpellByName(spellName, guid)
	self:DebugPrint("%s补%s：%s", reason, spellName, UnitName(guid) or guid)
	return true
end

-- 桑夫·塔斯达尔：看到虚无行者就补DoT；打不到村长时依次选大号、小号小怪；暗影怪永不选中
local SANV_BOSS = "桑夫·塔斯达尔"
local SANV_VOID = "德莱尼虚无行者"
local SANV_SHADOW = "失落暗影的德莱尼人"
local SANV_BIG = { ["德莱尼朝圣者"] = true, ["德莱尼裂隙追踪者"] = true }
local SANV_SMALL = { ["失落裂隙的德莱尼人"] = true }

-- 能作为目标打：存在、可见、可攻击、射程和视线内（朝向可以转身，不检查）
local function SanvCanHit(guid)
	if not UnitExists(guid) or UnitIsDead(guid) or not UnitCanAttack("player", guid) then
		return false
	end
	if UnitIsVisible and not UnitIsVisible(guid) then
		return false
	end
	if type(IsSpellInRange) == "function" then
		local ok, inRange = pcall(IsSpellInRange, "月火术", guid)
		if ok and inRange == 0 then
			return false
		end
	end
	if AC.Event.UnitXP_SP3 then
		if not UnitXP("inSight", "player", guid) then
			return false
		end
		local distance = UnitXP("distanceBetween", "player", guid)
		if distance and distance > 36 then
			return false
		end
	end
	return true
end

local sanvSeenTime = 0
local sanvScanTime = 0

-- 返回 true 表示本次按键已处理完（补了DoT或清掉了目标）
function Bird:SanvControl()
	if not UnitAffectingCombat("player") or type(SetAutoloot) ~= "function" then
		return false
	end
	local _, targetGuid = UnitExists("target")
	local targetName = UnitName("target")
	local active = targetName == SANV_BOSS or targetName == SANV_VOID or targetName == SANV_SHADOW
		or SANV_BIG[targetName] or SANV_SMALL[targetName]
	-- 宏一帧会触发好几次，不在村长战斗时每秒只扫一次周围单位找村长
	local now = GetTime()
	if not active and now - sanvSeenTime > 2 then
		if now - sanvScanTime < 1 then
			return false
		end
		sanvScanTime = now
	end
	local boss
	local voids, bigs, smalls = {}, {}, {}
	ForEachKnownGuid(function(guid)
		local name = UnitName(guid)
		if name == SANV_BOSS then
			if not UnitIsDead(guid) then
				active = true
				sanvSeenTime = now
				if SanvCanHit(guid) then
					boss = guid
				end
			end
		elseif name == SANV_VOID then
			if SanvCanHit(guid) and not IsMultiDotBlocked(guid) and MultiDotReachable(guid) then
				table.insert(voids, guid)
			end
		elseif SANV_BIG[name] or SANV_SMALL[name] then
			if SanvCanHit(guid) then
				local list = SANV_BIG[name] and bigs or smalls
				table.insert(list, { guid = guid, hp = UnitHealth(guid) or 0 })
			end
		end
	end)
	if not active then
		return false
	end

	if CanCastDotNow() then
		local spells = { "月火术", "虫群" }
		for i = 1, table.getn(voids) do
			for s = 1, table.getn(spells) do
				if self:TryDotGuid(voids[i], spells[s], "虚无行者") then
					return true
				end
			end
		end
	end

	local want
	if boss then
		want = boss
	else
		local lists = { bigs, smalls }
		for l = 1, table.getn(lists) do
			local list = lists[l]
			for i = 1, table.getn(list) do
				if list[i].guid == targetGuid then
					want = targetGuid
				end
			end
			if not want and table.getn(list) > 0 then
				if list == bigs then
					table.sort(list, function(a, b) return a.hp > b.hp end)
				else
					table.sort(list, function(a, b) return a.hp < b.hp end)
				end
				want = list[1].guid
			end
			if want then
				break
			end
		end
	end

	if want then
		if want ~= targetGuid then
			TargetUnit(want)
			self:DebugPrint("村长战斗：切换目标到%s", UnitName(want) or want)
		end
		return false
	end
	if targetName == SANV_SHADOW then
		ClearTarget()
		self:DebugPrint("村长战斗：暗影怪不打，清除目标")
		return true
	end
	return false
end

-- 智能斩杀：按目标最近2秒的掉血速度估算还能活多久，读条落地前会死就换成能打上的法术
-- 回测：实际读条时间直接作门槛最好，打折只会多漏、误判不减；数据不足1秒不预测
local EXECUTE_WINDOW = 2
local EXECUTE_MIN_SPAN = 1
local EXECUTE_DEFAULT_CAST = { ["愤怒"] = 1.3, ["星火术"] = 2.0 }
-- 日志里愤怒飞行时间中位0.67秒、九成在1.43秒内，对应每秒约20码
local WRATH_SPEED = 20
local WRATH_FLIGHT_DEFAULT = 0.67
local executeCastTimes = { ["愤怒"] = {}, ["星火术"] = {} }
-- 团员目标也一直记录，切过去时马上就有掉血数据；键为GUID，没有SuperWoW时只记当前目标
local executeHistory = {}
local executeLastSample = 0
local executeLastPrune = 0
local executeLastCastKey
local executeSticky = { key = nil, spell = nil, time = 0 }

local function ExecuteUnitKey(unit)
	local exists, guid = UnitExists(unit)
	if not exists then
		return nil
	end
	if guid then
		return guid
	end
	if unit == "target" then
		return (UnitName("target") or "") .. (UnitHealthMax("target") or 0)
	end
	return nil
end

local function SampleExecuteUnit(unit, now)
	local key = ExecuteUnitKey(unit)
	if not key or UnitIsDead(unit) then
		return
	end
	local h = executeHistory[key]
	if not h then
		h = { t = {}, hp = {} }
		executeHistory[key] = h
	end
	if h.last == now then
		return
	end
	h.last = now
	table.insert(h.t, now)
	table.insert(h.hp, UnitHealth(unit))
	while h.t[1] and now - h.t[1] > EXECUTE_WINDOW + 0.2 do
		table.remove(h.t, 1)
		table.remove(h.hp, 1)
	end
end

local executeFrame = CreateFrame("Frame")
executeFrame:SetScript("OnUpdate", function()
	local now = GetTime()
	if now - executeLastSample < 0.1 then
		return
	end
	executeLastSample = now
	if not UnitAffectingCombat("player") then
		if next(executeHistory) then
			executeHistory = {}
		end
		return
	end
	SampleExecuteUnit("target", now)
	SampleExecuteUnit("mouseover", now)
	local prefix, count = "party", GetNumPartyMembers()
	if GetNumRaidMembers() > 0 then
		prefix, count = "raid", GetNumRaidMembers()
	end
	for i = 1, count do
		SampleExecuteUnit(prefix .. i .. "target", now)
	end
	if now - executeLastPrune > 1 then
		executeLastPrune = now
		for key, h in pairs(executeHistory) do
			if now - h.last > 3 then
				executeHistory[key] = nil
			end
		end
	end

	-- 急速、自然之赐、昼至夜至都会改读条时间，直接记实际读条，取最近5次最短的（偏保守）
	if type(GetCastInfo) == "function" then
		local cast = GetCastInfo()
		if cast and cast.castType == 0 and (cast.castDurationMs or 0) > 0 then
			local castKey = cast.castStartS
			if castKey ~= executeLastCastKey then
				executeLastCastKey = castKey
				local list = executeCastTimes[MultiDotSpellName(cast.spellId) or ""]
				if list then
					table.insert(list, cast.castDurationMs / 1000)
					if table.getn(list) > 5 then
						table.remove(list, 1)
					end
				end
			end
		end
	end
end)

local function EstimateCastTime(spellName)
	local list = executeCastTimes[spellName]
	local best = EXECUTE_DEFAULT_CAST[spellName]
	for i = 1, table.getn(list) do
		if list[i] < best then
			best = list[i]
		end
	end
	return best
end

local function EstimateTargetLife(key)
	local h = key and executeHistory[key]
	local n = h and table.getn(h.t) or 0
	if n < 2 then
		return nil
	end
	local oldest
	for i = 1, n do
		if h.t[n] - h.t[i] <= EXECUTE_WINDOW then
			oldest = i
			break
		end
	end
	if not oldest or h.t[n] - h.t[oldest] < EXECUTE_MIN_SPAN then
		return nil
	end
	local rate = (h.hp[oldest] - h.hp[n]) / (h.t[n] - h.t[oldest])
	if rate <= 0 then
		return nil
	end
	return h.hp[n] / rate
end

local function WrathFlightTime()
	if AC.Event.UnitXP_SP3 then
		local ok, distance = pcall(UnitXP, "distanceBetween", "player", "target")
		if ok and tonumber(distance) then
			return tonumber(distance) / WRATH_SPEED
		end
	end
	return WRATH_FLIGHT_DEFAULT
end

-- 返回实际要施放的法术和预计寿命：星火读不完但愤怒读得完就打愤怒，都读不完就打月火
function Bird:ChooseExecuteSpell(spellName, arcaneImmune, natureImmune)
	if not AC.Options.bird.combat.smartExecute then
		return spellName
	end
	-- 读条中按键施放不出去，这时换成瞬发月火会被Nampower排进队列
	if type(GetCastInfo) == "function" then
		local cast = GetCastInfo()
		if cast and (cast.castRemainingMs or 0) > 0 then
			return spellName
		end
	elseif AC.Event.playerCasting then
		return spellName
	end
	local key = ExecuteUnitKey("target")
	local now = GetTime()
	local life = EstimateTargetLife(key)
	local choice = spellName
	if life then
		local gcd = AC.Lib.GetSpellCooldown("月火术")
		if life < gcd + EstimateCastTime(spellName) then
			-- 已经在斩杀了，愤怒飞不到只亏一发月火的差价，所以这里算上飞行时间
			if spellName == "星火术" and not natureImmune
				and life >= gcd + EstimateCastTime("愤怒") + WrathFlightTime() then
				choice = "愤怒"
			elseif not arcaneImmune and not AC.Lib.ShouldAvoidDots("target") then
				choice = "月火术"
			end
		end
	end
	-- 寿命在门槛附近时每0.1秒的波动会让决定来回跳，排进队列的月火又被读条顶掉
	if choice ~= spellName then
		executeSticky.key, executeSticky.spell, executeSticky.time = key, choice, now
	elseif key and executeSticky.key == key and now - executeSticky.time < 1 then
		local sticky = executeSticky.spell
		if (sticky == "月火术" and not arcaneImmune)
			or (sticky == "愤怒" and spellName == "星火术" and not natureImmune) then
			choice = sticky
		end
	end
	return choice, life
end

-- 鸟德战斗流程（DruidBird技能释放逻辑 + AutoCat buff判断）
function Bird:BirdCombatFlow()
	if AC.Options.bird.combat.sanvControl and self:SanvControl() then
		return
	end
	-- 复生、驱散或选中队友后仍有目标，但不能对其施放伤害法术。
	if not UnitExists("target") then
		AC.Event.ShowHint("target", "请选择敌对目标")
		return
	elseif UnitIsDead("target") then
		AC.Event.ShowHint("target", "目标已死亡，请切换目标")
		return
	elseif not UnitCanAttack("player", "target") then
		AC.Event.ShowHint("target", (UnitName("target") or "当前目标") .. "不可攻击，请切换目标")
		return
	elseif UnitName("target") == "索尔纽斯" and AC.Lib.Buff("Sleep Visual DND", "target") then
		AC.Event.ShowHint("target", "索尔纽斯沉睡中，请切换小怪")
		return
	end
	if WaitForSanctumReflection() then
		return
	end

	local targetHealth = UnitHealth("target")
	local targetMaxHealth = UnitHealthMax("target")
	local targetHealthPercent = 0
	if targetMaxHealth and targetMaxHealth > 0 then
		targetHealthPercent = (targetHealth / targetMaxHealth) * 100
	end
	
	-- 新逻辑不再依赖Eclipse状态，但保留用于调试
	local eclipseState, isEclipseWaiting = self:GetEclipseState()
	
	-- 使用AutoCat的DOT状态检查
	local swarm = AC.Event.GetSwarmDot()
	local moonfire = AC.Event.GetMoonfireDot()
	local lowHealthNoSwarm = AC.Options.bird.combat.lowHealthNoSwarm
		and targetHealth < (AC.Options.bird.combat.lowHealthNoSwarmThreshold or 100000)
	local avoidDots = AC.Lib.ShouldAvoidDots("target")
	local ormanosBonusSchool, ormanosBuff = AC.Lib.GetOrmanosDamageBonus()
	-- 免疫可能在战斗中动态变化，不能使用目标切换时的缓存
	local targetArcaneImmune = AC.Lib.IsArcaneImmune()
	local targetNatureImmune = AC.Lib.IsNatureImmune()
	
	-- 使用AutoCat的BUFF状态检查
	local hasBalance = AC.Lib.Buff("万物平衡")
	local hasDayfall = AC.Lib.Buff("昼至")
	local hasNightfall = AC.Lib.Buff("夜至")
	
	local hasSolarEclipse = AC.Lib.Buff("日蚀")
	local hasLunarEclipse = AC.Lib.Buff("月蚀")
	
	local mana = UnitMana("player")
	-- 自然之赐不叠加，月火不消耗它、只有读条法术消耗：身上有它时月火再爆一次就白爆了
	local holdMoonfireForGrace = AC.Lib.Buff("自然之赐") and not AC.Lib.IsPlayerMoving()
	
	self:DebugPrint("鸟德攻击流程：目标血量%.1f%%，法力%d，奥术免疫：%s，自然免疫：%s，日蚀：%s，月蚀：%s，昼至：%s，夜至：%s，虫群：%s，月火：%s，自然之赐：%s，万物平衡：%s", 
		targetHealthPercent, mana, tostring(not not targetArcaneImmune), tostring(not not targetNatureImmune), tostring(not not hasSolarEclipse), tostring(not not hasLunarEclipse), tostring(not not hasDayfall), tostring(not not hasNightfall), tostring(not not swarm), tostring(not not moonfire), tostring(not not AC.Lib.Buff("自然之赐")), tostring(not not hasBalance))
	
	-- 可否减益函数（使用AutoCat的DOT检查）
	local function CanDebuff(name)
		if avoidDots then
			return false
		end
		if name == "虫群" then
			return not swarm and not targetNatureImmune
		elseif name == "月火术" then
			return not moonfire and not targetArcaneImmune
		end
		return false
	end

	local function CastNuke(spellName)
		local spell, life = self:ChooseExecuteSpell(spellName, targetArcaneImmune, targetNatureImmune)
		if spell ~= spellName then
			self:EquipIdolForSpell(spell)
			self:DebugPrint("智能斩杀：目标约%.1f秒后死亡，%s改为%s", life or 0, spellName, spell)
		end
		CastSpellByName(spell)
		if spell == "月火术" then
			AC.Event.lastMoonfireTime = GetTime()
		end
	end

	local function CastWrathOrFallback(reason)
		if targetNatureImmune then
			if CanDebuff("月火术") and not holdMoonfireForGrace then
				self:EquipIdolForSpell("月火术")
				CastSpellByName("月火术")
				AC.Event.lastMoonfireTime = GetTime()
				self:DebugPrint("%s：目标自然免疫，跳过愤怒并先补月火术", reason)
				return
			end

			self:EquipIdolForSpell("星火术")
			CastNuke("星火术")
			self:DebugPrint("%s：目标自然免疫，跳过愤怒并改打星火术", reason)
			return
		end

		CastNuke("愤怒")
	end

	-- 打愤怒前先补虫群（若目标没有虫群）
	local function TrySwarmBeforeWrath(reason)
		if lowHealthNoSwarm then
			return false
		end
		if targetNatureImmune then
			return false
		end
		-- 绿色亲和虽奥术免疫，但不补虫群
		if UnitName("target") == "绿色亲和" then
			return false
		end
		if CanDebuff("虫群") then
			self:EquipIdolForSpell("虫群")
			CastSpellByName("虫群")
			AC.Event.lastSwarmTime = GetTime()
			self:DebugPrint("%s：愤怒前补虫群", reason)
			return true
		end
		return false
	end

	-- 打星火术前先补月火（若目标没有月火）
	local function TryMoonfireBeforeStarfire(reason)
		if holdMoonfireForGrace then
			return false
		end
		if CanDebuff("月火术") then
			self:EquipIdolForSpell("月火术")
			CastSpellByName("月火术")
			AC.Event.lastMoonfireTime = GetTime()
			self:DebugPrint("%s：先补月火术", reason)
			return true
		end
		return false
	end
	
	-- 斩杀逻辑已移除，等待下一步指示
	
	-- 法力管理：激活、草药茶/符文
	-- 1. 激活逻辑：确保给自己使用
	if AC.Options.bird.mana.autoActivate then
		if mana < AC.Options.bird.mana.activateValue and AC.Lib.SpellReady("激活") then
			-- 保存当前目标
			local currentTargetName = UnitName("target")
			-- 目标自己使用激活
			TargetUnit("player")
			CastSpellByName("激活")
			self:DebugPrint("法力不足(%d < %d)，对自己使用激活", mana, AC.Options.bird.mana.activateValue)
			-- 恢复之前的目标
			if currentTargetName then
				TargetByName(currentTargetName)
			else
				ClearTarget()
			end
			return
		end
	end
	
	-- 2. 草药茶/符文逻辑（根据血量条件选择）
	if AC.Options.bird.mana.consumable then
		if mana < AC.Options.bird.mana.consumableValue then
			local health = UnitHealth("player")
			local maxHealth = UnitHealthMax("player")
			local healthPercent = (health / maxHealth) * 100
			
			if healthPercent < 50 then
				-- 血量低于50%，使用草药茶
				AC.Lib.UseItemByName("诺达纳尔草药茶")
				self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，使用草药茶", mana, AC.Options.bird.mana.consumableValue, healthPercent)
			else
				-- 血量>=50%，优先使用恶魔符文，没有则用黑暗符文，如果都没有则用草药茶
				if AC.Lib.UseItemByName("恶魔符文") then
					self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，使用恶魔符文", mana, AC.Options.bird.mana.consumableValue, healthPercent)
				elseif AC.Lib.UseItemByName("黑暗符文") then
					self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，使用黑暗符文", mana, AC.Options.bird.mana.consumableValue, healthPercent)
				else
					-- 没有符文，回退到草药茶
					AC.Lib.UseItemByName("诺达纳尔草药茶")
					self:DebugPrint("法力不足(%d < %d)，血量%.1f%%，无符文可用，使用草药茶", mana, AC.Options.bird.mana.consumableValue, healthPercent)
				end
			end
			-- 注意：这里不return，继续往下走
		end
	end
	
	if self:TryMultiDot() then
		return
	end

	-- 两种系别都免疫时不施放伤害法术
	if targetArcaneImmune and targetNatureImmune then
		AC.Event.ShowHint("immune", "目标免疫或反射奥术和自然，请切换目标")
		self:DebugPrint("目标同时免疫奥术和自然：停止施放伤害法术")
		return
	end

	-- 移动中读条会失败：打月火；奥术免疫时改补虫群，虫群剩余超过一半（9秒）则不补
	if AC.Lib.IsPlayerMoving() then
		if avoidDots then
			self:DebugPrint("移动中：目标不打DoT，跳过")
		elseif not targetArcaneImmune then
			self:EquipIdolForSpell("月火术")
			CastSpellByName("月火术")
			AC.Event.lastMoonfireTime = GetTime()
			self:DebugPrint("移动中：月火术")
		elseif not lowHealthNoSwarm and UnitName("target") ~= "绿色亲和" and not AC.Event.GetSwarmDot(9) then
			self:EquipIdolForSpell("虫群")
			CastSpellByName("虫群")
			AC.Event.lastSwarmTime = GetTime()
			self:DebugPrint("移动中：目标奥术免疫，补虫群")
		else
			self:DebugPrint("移动中：目标奥术免疫，不补虫群")
		end
		return
	end

	-- 奥术免疫检查：只使用自然伤害。Boss先补虫群再打愤怒，绿色亲和除外
	if targetArcaneImmune then
		if AC.Lib.IsBossTarget() and TrySwarmBeforeWrath("目标奥术免疫") then
			return
		end
		CastWrathOrFallback("目标奥术免疫")
		self:DebugPrint("目标奥术免疫：只使用愤怒")
		return
	end

	-- 自然免疫检查：只使用奥术伤害
	if targetNatureImmune then
		if TryMoonfireBeforeStarfire("目标自然免疫") then
			return
		end
		self:EquipIdolForSpell("星火术")
		CastNuke("星火术")
		self:DebugPrint("目标自然免疫：只使用星火术/月火术")
		return
	end

	-- 裂地者欧曼诺斯：没有免疫冲突时，优先使用鸟德能够利用的共鸣加成
	if ormanosBonusSchool == "nature" then
		if TrySwarmBeforeWrath("欧曼诺斯共鸣") then
			return
		end
		CastWrathOrFallback("欧曼诺斯共鸣")
		self:DebugPrint("欧曼诺斯共鸣<%s>：只打自然（愤怒/虫群）", ormanosBuff or "")
		return
	elseif ormanosBonusSchool == "arcane" then
		if TryMoonfireBeforeStarfire("欧曼诺斯共鸣") then
			return
		end
		self:EquipIdolForSpell("星火术")
		CastNuke("星火术")
		self:DebugPrint("欧曼诺斯共鸣<%s>：只打奥术（星火/月火）", ormanosBuff or "")
		return
	end

	-- 新的技能释放逻辑
	-- 1. 检查日蚀/月蚀状态（最高优先级）
	local hasSolarEclipse = AC.Lib.Buff("日蚀")
	local hasLunarEclipse = AC.Lib.Buff("月蚀")
	
	if hasSolarEclipse then
		if WaitForSolarCast() then
			return
		end

		local solarTimeLeft = self:GetBuffTimeLeft("日蚀")
		-- 日蚀期间专注愤怒（愤怒不需要神像）
		if TrySwarmBeforeWrath("日蚀") then
			return
		end
		CastWrathOrFallback("日蚀")
		self:DebugPrint("日蚀：愤怒(剩余%.1f秒)", solarTimeLeft or 0)
		return
	end
	
	if hasLunarEclipse then
		-- local lunarTimeLeft = self:GetBuffTimeLeft("月蚀")
		-- -- 计算星火术实际施法时间(考虑buff减免)
		-- local starfireCastTime = 3.0  -- 基础施法时间

		-- -- 检查自然恩典buff(减少0.5秒)
		-- if AC.Lib.Buff("自然恩典") then
		-- 	starfireCastTime = starfireCastTime - 0.5
		-- end
		
		-- -- 检查万物平衡buff(减少0.5秒)
		-- if AC.Lib.Buff("万物平衡") then
		-- 	starfireCastTime = starfireCastTime - 0.5
		-- end
		
		-- -- 月蚀最后1.5秒，直接补月火
		-- if lunarTimeLeft and lunarTimeLeft <= starfireCastTime then
		-- 	CastSpellByName("月火术")
		-- 	AC.Event.lastMoonfireTime = GetTime()
		-- 	self:DebugPrint("月蚀剩余%.1f秒，直接补月火", lunarTimeLeft)
		-- 	return
		-- end
		
		-- 月蚀期间专注星火术
		if TryMoonfireBeforeStarfire("月蚀") then
			return
		end
		-- 神像舞：装备潮汐神像
		self:EquipIdolForSpell("星火术")
		CastNuke("星火术")
		self:DebugPrint("月蚀：星火术(剩余%.1f秒)", lunarTimeLeft or 0)
		return
	end
	
	-- 2. 检查昼至和夜至状态（剩余时间判断）
	local hasDayfall = AC.Lib.Buff("昼至")
	local hasNightfall = AC.Lib.Buff("夜至")
	local dayfallTimeLeft = self:GetBuffTimeLeft("昼至")
	local nightfallTimeLeft = self:GetBuffTimeLeft("夜至")
	
	-- 昼至剩余2秒以下，不视为昼至状态
	if hasDayfall and dayfallTimeLeft and dayfallTimeLeft <= 2 then
		hasDayfall = false
		self:DebugPrint("昼至剩余%.1f秒，不视为昼至状态", dayfallTimeLeft)
	end
	
	-- 夜至剩余2秒以下，不视为夜至状态
	if hasNightfall and nightfallTimeLeft and nightfallTimeLeft <= 1 then
		hasNightfall = false
		self:DebugPrint("夜至剩余%.1f秒，不视为夜至状态", nightfallTimeLeft)
	end
	
	-- 3. 昼至状态下打星火术
	if hasDayfall and not hasNightfall then
		if TryMoonfireBeforeStarfire("昼至状态") then
			return
		end
		-- 神像舞：装备潮汐神像
		self:EquipIdolForSpell("星火术")
		CastNuke("星火术")
		self:DebugPrint("昼至状态：星火术")
		return
	end
	
	-- 4. 夜至状态下打愤怒
	if hasNightfall and not hasDayfall then
		if TrySwarmBeforeWrath("夜至状态") then
			return
		end
		-- 愤怒不需要神像
		CastWrathOrFallback("夜至状态")
		self:DebugPrint("夜至状态：愤怒")
		return
	end
	
	-- 5. 两个状态都有或者都没有的情况
	if (hasDayfall and hasNightfall) or (not hasDayfall and not hasNightfall) then
		-- 自然之赐/万物平衡已移除：统一打星火术
		if TryMoonfireBeforeStarfire("昼至夜至冲突/空窗") then
			return
		end
		self:EquipIdolForSpell("星火术")
		CastNuke("星火术")
		self:DebugPrint("昼至夜至冲突/空窗：星火术")
		return
	end
end

-- 所有状态检查都使用现有的AC.Lib.Buff系统

-- 销毁函数
function Bird:Destroy()
	self:DebugPrint("鸟德模块销毁开始")
	-- 所有事件注销由CatEvent.lua统一管理
	self:DebugPrint("鸟德模块销毁完成")
end

-- 创建全局AutoBird函数
AutoBird = function()
    if AC.Bird then
        AC.Bird:CastAll()
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird Tip:|r |cFFf9cdfd鸟德模块未加载！|r")
    end
end

-- 检查法术是否存在并且CD是否就绪（避免未学习法术时死循环）
function Bird:GetSpellSlotByName(spellName)
	local i = 1
	while true do
		local name = GetSpellName(i, "spell")
		if not name then
			break
		end
		if name == spellName then
			return i
		end
		i = i + 1
	end
	return nil
end

-- 获取最高等级法术槽位（兼容1.12的“等级 X”文本）
function Bird:GetHighestSpellSlotByName(spellName)
	local bestSlot = nil
	local bestRank = -1
	local i = 1

	while true do
		local name, rankText = GetSpellName(i, "spell")
		if not name then
			break
		end

		if name == spellName then
			local rankNumber = -1
			if rankText then
				local _, _, rankNumber = string.find(rankText, "(%d+)")
				local n = tonumber(rankNumber)
				if n then
					rankNumber = n
				end
			end

			-- 有明确等级时按等级最大；无等级数字时回退到后出现的同名法术
			if rankNumber > bestRank or (rankNumber == bestRank and (not bestSlot or i > bestSlot)) then
				bestRank = rankNumber
				bestSlot = i
			end
		end

		i = i + 1
	end

	return bestSlot
end

function Bird:IsSpellReadyByName(spellName)
	local spellIndex = self:GetHighestSpellSlotByName(spellName)

	if not spellIndex then
		return false, "not_learned"
	end

	local start, duration = GetSpellCooldown(spellIndex, "spell")
	if start == 0 then
		return true, "ready"
	end

	if start and duration and (start + duration) <= GetTime() then
		return true, "ready"
	end

	return false, "cooldown"
end

-- 鸟德手动命令：有限无敌药水 -> 饰品 -> 飓风（鼠标为圆心）
function Bird:ExecuteHurricaneCombo()
	AC.Event.NoteAction("bird")
	-- 正在读条/引导时不重复执行，避免重复触发
	if (CastingBarFrame and (CastingBarFrame.casting or CastingBarFrame.channeling))
		or (SpellIsTargeting and SpellIsTargeting()) then
		self:DebugPrint("正在施法中，已跳过本次连招")
		return
	end

	local hurricaneReady = self:IsSpellReadyByName("飓风")
	if not hurricaneReady then
		self:DebugPrint("飓风不可用（CD中或未学习），已跳过药水/饰品")
		return
	end

	local aoeOptions = AC.Options and AC.Options.bird and AC.Options.bird.aoe or {}
	local usePotion = aoeOptions.usePotion
	local useUpperTrinket = aoeOptions.trinketUpper
	local useBelowTrinket = aoeOptions.trinketBelow

	-- 兼容旧配置：没有AOE配置时默认全开
	if usePotion == nil then usePotion = true end
	if useUpperTrinket == nil then useUpperTrinket = true end
	if useBelowTrinket == nil then useBelowTrinket = true end

	-- 1) 可以的话吃有限无敌药水
	if usePotion then
		AC.Lib.UseItemByName("有限无敌药水")
	end

	-- 2) 可以的话使用饰品
	if useUpperTrinket and GetInventoryItemCooldown("player", 13) == 0 and AC.TrinketUsable.upper then
		UseInventoryItem(13)
	end
	if useBelowTrinket and GetInventoryItemCooldown("player", 14) == 0 and AC.TrinketUsable.below then
		UseInventoryItem(14)
	end

	-- 3) 以鼠标为圆心施放飓风（最高等级）
	local hurricaneSlot = self:GetHighestSpellSlotByName("飓风")
	if hurricaneSlot and CastSpell then
		CastSpell(hurricaneSlot, "spell")
	else
		CastSpellByName("飓风")
	end

	AC.Lib.ConfirmGroundTargetAtCursor()
end

-- 注册鸟德斜杠命令
SLASH_AUTOCATBIRD1 = "/autobird"
SLASH_AUTOCATBIRD2 = "/AutoBird"

-- 处理鸟德斜杠命令
SlashCmdList["AUTOCATBIRD"] = function(msg)
    AutoBird()
end
-- 注册手动飓风连招命令
SLASH_BIRDHURRICANE1 = "/autobirdhurricane"
SLASH_BIRDHURRICANE2 = "/abhe"

SlashCmdList["BIRDHURRICANE"] = function(msg)
	if not AC.Bird then
		DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird:|r 鸟德模块未加载")
		return
	end
	AC.Bird:ExecuteHurricaneCombo()
end

-- 获取玩家buff剩余时间
function Bird:GetBuffTimeLeft(buffName, unit)
    unit = unit or "player"
    
    -- 只支持检查玩家自己的buff
    if unit ~= "player" then
        return nil, "仅支持检查玩家buff"
    end

    local timeLeft, source = AC.Lib.GetPlayerAuraTimeLeft(buffName)
    if timeLeft then
        return timeLeft, string.format("%s: 剩余%.1f秒", source, timeLeft)
    end

    return nil, source
end

-- 增强版Eclipse状态检查（含剩余时间）
function Bird:GetEclipseStateWithTime()
    local eclipseState, isWaiting = self:GetEclipseState()
    
    local eclipseTimeLeft = nil
    local dayfallTimeLeft = nil
    local nightfallTimeLeft = nil
    
    -- 获取各buff剩余时间
    if eclipseState == "日蚀" then
        eclipseTimeLeft = self:GetBuffTimeLeft("日蚀")
    elseif eclipseState == "月蚀" then
        eclipseTimeLeft = self:GetBuffTimeLeft("月蚀")
    end
    
    dayfallTimeLeft = self:GetBuffTimeLeft("昼至")
    nightfallTimeLeft = self:GetBuffTimeLeft("夜至")
    
    return eclipseState, isWaiting, eclipseTimeLeft, dayfallTimeLeft, nightfallTimeLeft
end

-- 注册测试Eclipse状态的斜杠命令
SLASH_BIRDECLIPSE1 = "/birdeclipse"
SLASH_BIRDECLIPSE2 = "/be"

SlashCmdList["BIRDECLIPSE"] = function(msg)
    if not AC.Bird then
        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird:|r 鸟德模块未加载")
        return
    end
    
    local eclipseState, isWaiting = AC.Bird:GetEclipseState()
    
    -- 检查相关buff状态
    local hasSolarEclipse = AC.Lib.Buff("日蚀")
    local hasLunarEclipse = AC.Lib.Buff("月蚀")
    local hasDayfall = AC.Lib.Buff("昼至")
    local hasNightfall = AC.Lib.Buff("夜至")
    
    DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF906d96Bird Eclipse:|r 状态：%s，等待中：%s", 
        eclipseState or "无", tostring(isWaiting)))
    DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF906d96Bird Buffs:|r 日蚀：%s，月蚀：%s，昼至：%s，夜至：%s", 
        tostring(not not hasSolarEclipse), tostring(not not hasLunarEclipse), tostring(not not hasDayfall), tostring(not not hasNightfall)))
    
    -- 测试buff剩余时间获取
    if msg == "time" then
        local buffsToTest = {"日蚀", "月蚀", "昼至", "夜至", "万物平衡", "自然之赐"}
        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird Time Test:|r 检测buff剩余时间")
        for _, buffName in ipairs(buffsToTest) do
            local timeLeft, info = AC.Bird:GetBuffTimeLeft(buffName)
            if timeLeft then
                DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF00FF00✓|r %s - %s", buffName, info))
            else
                DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFFFF0000✗|r %s - %s", buffName, info))
            end
        end
        return
    end
    
    -- 增强版Eclipse信息显示
    if msg == "full" then
        local eclipseState, isWaiting, eclipseTimeLeft, dayfallTimeLeft, nightfallTimeLeft = AC.Bird:GetEclipseStateWithTime()
        
        DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF906d96Bird Eclipse Full:|r 状态：%s，等待中：%s", 
            eclipseState or "无", tostring(isWaiting)))
            
        if eclipseTimeLeft then
            DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF00FF00Eclipse:|r 剩余%.1f秒", eclipseTimeLeft))
        end
        if dayfallTimeLeft then
            DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFFFFAA00昼至:|r 剩余%.1f秒", dayfallTimeLeft))
        end
        if nightfallTimeLeft then
            DEFAULT_CHAT_FRAME:AddMessage(string.format("|cFF0088FF夜至:|r 剩余%.1f秒", nightfallTimeLeft))
        end
        return
    end
    
    -- 测试命令：模拟Eclipse获得/失去
    if msg == "solar" then
        AC.Bird:OnEclipseGained("日蚀")
        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird Test:|r 模拟获得日蚀")
    elseif msg == "lunar" then
        AC.Bird:OnEclipseGained("月蚀")
        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird Test:|r 模拟获得月蚀")
    elseif msg == "losesolar" then
        AC.Bird:OnEclipseLost("日蚀")
        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird Test:|r 模拟失去日蚀")
    elseif msg == "loselunar" then
        AC.Bird:OnEclipseLost("月蚀")
        DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96Bird Test:|r 模拟失去月蚀")
    end
end

-- 调试输出确认函数注册
DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96CatBird:|r AutoBird函数和命令已注册")
DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96CatBird:|r 手动飓风连招命令：/autobirdhurricane 或 /abhe")
DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96CatBird:|r Eclipse测试命令：/birdeclipse 或 /be")
DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96CatBird:|r Buff时间测试：/be time")
DEFAULT_CHAT_FRAME:AddMessage("|cFF906d96CatBird:|r 完整信息显示：/be full")
