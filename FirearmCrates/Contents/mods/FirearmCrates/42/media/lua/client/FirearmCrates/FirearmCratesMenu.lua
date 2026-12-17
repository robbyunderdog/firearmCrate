require "FirearmCrates/FirearmCrates"
require "TimedActions/ISPackFirearmAction"
require "TimedActions/ISUnpackFirearmCrateAction"
require "ISUI/ISInventoryPaneContextMenu"
require "ISUI/ISToolTipInv"
require "ISUI/ISInventoryPane"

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
--- maxCrates: optional cap on how many crates to pack.
local function planForType(playerObj, gunType, selected, maxCrates)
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
    if maxCrates then crates = math.min(crates, maxCrates) end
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
        -- The % sign goes in the value, not the translation text: the game formats the text
        -- with Java's String.format, where a bare % breaks the whole string.
        tostring(math.floor(FC.getReduction() * 100 + 0.5)) .. "%")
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

    -- For each right-clicked gun type: pack one crate, and, if more are possible, pack them all.
    local size = FC.getCrateSize()
    for _, gunType in ipairs(typeOrder) do
        local name = FC.typeName(gunType)
        local plan = planForType(playerObj, gunType, byType[gunType])
        if plan.crates > 0 then
            local one = planForType(playerObj, gunType, byType[gunType], 1)
            local option = context:addOption(getText("ContextMenu_FirearmCrates_Pack", name),
                playerObj, Menu.packCrates, { one })
            addTooltip(option, packTooltipText(one.loose))
            if plan.crates > 1 then
                option = context:addOption(getText("ContextMenu_FirearmCrates_PackMany", plan.crates, name),
                    playerObj, Menu.packCrates, { plan })
                addTooltip(option, packTooltipText(plan.loose))
            end
        else
            local option = context:addOption(getText("ContextMenu_FirearmCrates_Pack", name), nil, nil)
            option.notAvailable = true
            local text = getText("Tooltip_FirearmCrates_NeedMore", size, name, plan.available)
            if blockedReason and #byType[gunType] == 0 then text = getText(blockedReason) end
            addTooltip(option, text)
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
        pcall(FC.applyName, item)
        pcall(FC.updateTooltip, item)
    end
    return originalRender(self)
end

-------------------------------------------------
-- Crate names in inventory and loot lists
-------------------------------------------------

-- Each player's game names the crates it shows, from the gun data stored in the crate.
-- In multiplayer the server's name doesn't always reach players, and this also puts the
-- name in the player's own language. Runs before the list is built and sorted by name.
local originalRefresh = ISInventoryPane.refreshContainer
function ISInventoryPane:refreshContainer(...)
    local container = self.inventory
    local items = container and container:getItems()
    if items then
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item and FC.isCrate(item) then pcall(FC.applyName, item) end
        end
    end
    return originalRefresh(self, ...)
end

FirearmCratesMenu = Menu
return Menu
