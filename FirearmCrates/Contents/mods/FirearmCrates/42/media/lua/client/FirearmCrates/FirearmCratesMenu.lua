require "FirearmCrates/FirearmCrates"
require "TimedActions/ISPackFirearmAction"
require "TimedActions/ISUnpackFirearmCrateAction"
require "ISUI/ISInventoryPaneContextMenu"
require "ISUI/ISToolTipInv"

local FC = FirearmCrates
local Menu = {}

local function fmt(n)
    return string.format("%.2f", n)
end

local function addTooltip(option, text)
    local tooltip = ISInventoryPaneContextMenu.addToolTip()
    tooltip.description = text
    option.toolTip = tooltip
end

-------------------------------------------------
-- Actions
-------------------------------------------------

--- plans: array of { gunType, crates, transfer = {guns outside the main inventory} }
function Menu.packCrates(playerObj, plans)
    for _, plan in ipairs(plans) do
        for _, gun in ipairs(plan.transfer) do
            ISInventoryPaneContextMenu.transferIfNeeded(playerObj, gun)
        end
        for _ = 1, plan.crates do
            ISTimedActionQueue.add(ISPackFirearmAction:new(playerObj, plan.gunType))
        end
    end
end

function Menu.unpackCrates(playerObj, crates)
    for _, crate in ipairs(crates) do
        ISInventoryPaneContextMenu.transferIfNeeded(playerObj, crate)
        ISTimedActionQueue.add(ISUnpackFirearmCrateAction:new(playerObj, crate))
    end
end

-------------------------------------------------
-- Helpers
-------------------------------------------------

--- Works out how many full crates of one gun type can be packed.
--- selected: guns of that type the player right-clicked (may be in other containers).
--- Main-inventory guns of the type always count; selected guns elsewhere are picked up.
local function planForType(playerObj, gunType, selected)
    local inv = playerObj:getInventory()
    local size = FC.getCrateSize()
    local inInv = FC.findCratable(inv, playerObj, gunType)

    local outside = {}
    for _, gun in ipairs(selected or {}) do
        if gun:getContainer() ~= inv and FC.isCratable(playerObj, gun) then
            outside[#outside + 1] = gun
        end
    end

    local available = #inInv + #outside
    local crates = math.floor(available / size)
    local needFromOutside = math.max(0, crates * size - #inInv)
    local transfer = {}
    for i = 1, math.min(needFromOutside, #outside) do transfer[i] = outside[i] end

    -- Weight of the guns that will actually be packed, for the tooltip.
    local loose, counted = 0, 0
    for _, gun in ipairs(inInv) do
        if counted >= crates * size then break end
        loose = loose + gun:getUnequippedWeight(); counted = counted + 1
    end
    for _, gun in ipairs(transfer) do loose = loose + gun:getUnequippedWeight() end

    return { gunType = gunType, crates = crates, transfer = transfer, available = available, loose = loose }
end

local function packTooltipText(loose)
    local packed = loose * (1 - FC.getReduction())
    return getText("Tooltip_FirearmCrates_PackOption",
        tostring(FC.getCrateSize()), fmt(loose), fmt(packed),
        tostring(math.floor(FC.getReduction() * 100 + 0.5)))
end

--- One plan per gun type in the main inventory that has at least one full crate.
local function packAllPlans(playerObj)
    local types, order = {}, {}
    local items = playerObj:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if FC.isCratable(playerObj, item) and not types[item:getFullType()] then
            types[item:getFullType()] = true
            order[#order + 1] = item:getFullType()
        end
    end
    local plans, crates, loose = {}, 0, 0
    for _, gunType in ipairs(order) do
        local plan = planForType(playerObj, gunType, nil)
        if plan.crates > 0 then
            plans[#plans + 1] = plan
            crates = crates + plan.crates
            loose = loose + plan.loose
        end
    end
    return plans, crates, loose
end

-------------------------------------------------
-- Context menu
-------------------------------------------------

function Menu.onFillInventoryObjectContextMenu(playerNum, context, items)
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj then return end

    local actual = ISInventoryPane.getActualItems(items)
    local crates = {}
    local byType, typeOrder = {}, {}
    local blockedReason = nil

    for _, item in ipairs(actual) do
        if FC.isCrate(item) then
            crates[#crates + 1] = item
        elseif FC.isFirearm(item) then
            local gunType = item:getFullType()
            if not byType[gunType] then
                byType[gunType] = {}
                typeOrder[#typeOrder + 1] = gunType
            end
            local ok, why = FC.canPack(playerObj, item)
            if ok then
                table.insert(byType[gunType], item)
            else
                blockedReason = blockedReason or why
            end
        end
    end

    local size = FC.getCrateSize()
    local offeredCrates = 0
    for _, gunType in ipairs(typeOrder) do
        local name = FC.typeName(gunType)
        local plan = planForType(playerObj, gunType, byType[gunType])
        if plan.crates > 0 then
            offeredCrates = offeredCrates + plan.crates
            local label = plan.crates == 1
                and getText("ContextMenu_FirearmCrates_Pack", name)
                or getText("ContextMenu_FirearmCrates_PackMany", plan.crates, name)
            local option = context:addOption(label, playerObj, Menu.packCrates, { plan })
            addTooltip(option, packTooltipText(plan.loose))
        else
            local option = context:addOption(getText("ContextMenu_FirearmCrates_Pack", name), nil, nil)
            option.notAvailable = true
            local text = getText("Tooltip_FirearmCrates_NeedMore", size, name, plan.available)
            if blockedReason and #byType[gunType] == 0 then text = getText(blockedReason) end
            addTooltip(option, text)
        end
    end

    -- Offer "pack all" when right-clicking a gun or crate and it would pack more than shown above.
    if #typeOrder > 0 or #crates > 0 then
        local plans, total, loose = packAllPlans(playerObj)
        if total > offeredCrates then
            local option = context:addOption(getText("ContextMenu_FirearmCrates_PackAll", total),
                playerObj, Menu.packCrates, plans)
            addTooltip(option, packTooltipText(loose))
        end
    end

    if #crates > 0 then
        local count = 0
        for _, crate in ipairs(crates) do count = count + FC.countEntries(crate) end
        local option
        if #crates == 1 then
            option = context:addOption(getText("ContextMenu_FirearmCrates_Unpack"),
                playerObj, Menu.unpackCrates, crates)
        else
            option = context:addOption(getText("ContextMenu_FirearmCrates_UnpackMany", #crates),
                playerObj, Menu.unpackCrates, crates)
        end
        addTooltip(option, getText("Tooltip_FirearmCrates_UnpackOption", count))
    end
end

Events.OnFillInventoryObjectContextMenu.Add(Menu.onFillInventoryObjectContextMenu)

-------------------------------------------------
-- Hover tooltip: list what is inside a crate
-------------------------------------------------

local originalRender = ISToolTipInv.render
function ISToolTipInv:render()
    local item = self.item
    if item and FC.isCrate(item) then
        pcall(FC.updateTooltip, item)
    end
    return originalRender(self)
end

FirearmCratesMenu = Menu
return Menu
