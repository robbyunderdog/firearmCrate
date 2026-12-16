require "TimedActions/ISBaseTimedAction"
require "FirearmCrates/FirearmCrates"

--- Unpacks every firearm in a crate into the character's main inventory.
ISUnpackFirearmCrateAction = ISBaseTimedAction:derive("ISUnpackFirearmCrateAction")

function ISUnpackFirearmCrateAction:isValid()
    if not self.crate then return false end
    local inv = self.character:getInventory()
    if isClient() then
        return inv:containsID(self.crate:getID())
    end
    return inv:contains(self.crate)
end

function ISUnpackFirearmCrateAction:start()
    self:setActionAnim("Loot")
    self:setOverrideHandModels(nil, nil)
    self.sound = self.character:playSound("PutItemInBag")
end

function ISUnpackFirearmCrateAction:update()
    self.character:setMetabolicTarget(Metabolics.LightDomestic)
end

function ISUnpackFirearmCrateAction:stop()
    ISBaseTimedAction.stop(self)
end

function ISUnpackFirearmCrateAction:perform()
    ISBaseTimedAction.perform(self)
end

function ISUnpackFirearmCrateAction:complete()
    local FC = FirearmCrates
    local inv = self.character:getInventory()
    local crate = self.crate
    if not crate or not inv:contains(crate) then return false end

    local remaining = {}
    for _, snap in ipairs(FC.getEntries(crate)) do
        local gun, leftovers = FC.rebuild(snap)
        if gun then
            inv:AddItem(gun)
            sendAddItemToContainer(inv, gun)
            for _, part in ipairs(leftovers) do
                inv:AddItem(part)
                sendAddItemToContainer(inv, part)
            end
        else
            -- The gun's type no longer exists (its mod was probably removed). Keep it packed
            -- so it is not lost; it will unpack again once the mod is back.
            remaining[#remaining + 1] = snap
            print("[FirearmCrates] Could not recreate '" .. tostring(snap.type) .. "', leaving it in the crate.")
        end
    end

    sendRemoveItemFromContainer(inv, crate)
    inv:Remove(crate)

    if #remaining > 0 then
        local leftoverCrate = FC.createCrate(remaining)
        if leftoverCrate then
            inv:AddItem(leftoverCrate)
            sendAddItemToContainer(inv, leftoverCrate)
        end
    end
    return true
end

function ISUnpackFirearmCrateAction:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    local count = math.max(1, FirearmCrates.countEntries(self.crate))
    -- Unpacking is a bit quicker than packing.
    return math.max(20, math.floor(FirearmCrates.getPackTime() * 0.6 * count))
end

function ISUnpackFirearmCrateAction:new(character, crate)
    local o = ISBaseTimedAction.new(self, character)
    o.crate = crate
    o.stopOnWalk = false
    o.stopOnRun = true
    o.maxTime = o:getDuration()
    return o
end
