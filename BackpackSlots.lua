-- Source: tools/BackpackSlots.lua. Ship this file inside the addon.
local Bags = {}
AutoCat_BackpackSlots = Bags

local detected
local keys = {Key=true, Keys=true, ["钥匙"]=true, ["鑰匙"]=true}
local function HasBonusSlots()
    -- Use only this addon's detection and the client's item data.
    if detected then return true end

    -- The keyring rounds up to full rows. Only a non-key proves expansion.
    for slot = 29, 32 do
        local link = GetContainerItemLink(KEYRING_CONTAINER, slot)
        if link then
            local _, _, id = string.find(link, "item:(%d+)")
            id = tonumber(id)
            -- The 1.12 client can crash on these uncached quest templates.
            if id and (id < 42351 or id > 42357) then
                local _, _, _, _, class = GetItemInfo(id)
                if class and not keys[class] then
                    detected = true
                    return true
                end
            end
        end
    end
    return false
end

function Bags.GetContainerNumSlots(bag)
    local size = GetContainerNumSlots(bag)
    if bag == 0 and size == 16 and HasBonusSlots() then return 20 end
    return size
end

function Bags.Resolve(bag, slot)
    if bag == 0 and slot and slot > 16 and slot <= 20
        and GetContainerNumSlots(0) == 16 and HasBonusSlots() then
        return KEYRING_CONTAINER, slot + 12
    end
    return bag, slot
end

function Bags.GetContainerItemLink(bag, slot)
    return GetContainerItemLink(Bags.Resolve(bag, slot))
end

function Bags.GetContainerItemInfo(bag, slot)
    return GetContainerItemInfo(Bags.Resolve(bag, slot))
end

function Bags.UseContainerItem(bag, slot)
    return UseContainerItem(Bags.Resolve(bag, slot))
end

function Bags.SetBagItem(tooltip, bag, slot)
    bag, slot = Bags.Resolve(bag, slot)
    if bag == KEYRING_CONTAINER then
        local _, cooldown, cost = tooltip:SetInventoryItem("player", KeyRingButtonIDToInvSlotID(slot))
        return cooldown, cost
    end
    return tooltip:SetBagItem(bag, slot)
end
