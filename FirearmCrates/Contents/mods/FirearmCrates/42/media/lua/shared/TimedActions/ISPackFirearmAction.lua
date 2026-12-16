require "TimedActions/ISBaseTimedAction"
require "FirearmCrates/FirearmCrates"

--- Packs one full crate: exactly FirearmCrates.getCrateSize() guns of a single type, taken from
--- the character's main inventory. Takes the gun type (a string) rather than item objects, so
--- the action rebuilds cleanly on the MP server.
ISPackFirearmAction = ISBaseTimedAction:derive("ISPackFirearmAction")

local function pickGuns(self)
    local guns = FirearmCrates.findCratable(self.character:getInventory(), self.character, self.gunType)
    local size = FirearmCrates.getCrateSize()
    if #guns < size then return nil end
    local picked = {}
    for i = 1, size do picked[i] = guns[i] end
    return picked
end

function ISPackFirearmAction:isValid()
    return self.gunType ~= nil and pickGuns(self) ~= nil
end

function ISPackFirearmAction:start()
    self:setActionAnim("Loot")
    self:setOverrideHandModels(nil, nil)
    self.sound = self.character:playSound("PutItemInBag")
end

function ISPackFirearmAction:update()
    self.character:setMetabolicTarget(Metabolics.LightDomestic)
end

function ISPackFirearmAction:stop()
    ISBaseTimedAction.stop(self)
end

function ISPackFirearmAction:perform()
    ISBaseTimedAction.perform(self)
end

function ISPackFirearmAction:complete()
    local FC = FirearmCrates
    local inv = self.character:getInventory()
    local guns = pickGuns(self)
    if not guns then return false end

    local entries = {}
    for i, gun in ipairs(guns) do entries[i] = FC.snapshot(gun) end

    local crate = FC.createCrate(entries)
    if not crate then return false end

    for _, gun in ipairs(guns) do
        sendRemoveItemFromContainer(inv, gun)
        inv:Remove(gun)
    end

    inv:AddItem(crate)
    sendAddItemToContainer(inv, crate)
    return true
end

function ISPackFirearmAction:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return FirearmCrates.getPackTime() * FirearmCrates.getCrateSize()
end

function ISPackFirearmAction:new(character, gunType)
    local o = ISBaseTimedAction.new(self, character)
    o.gunType = gunType
    o.stopOnWalk = false
    o.stopOnRun = true
    o.maxTime = o:getDuration()
    return o
end
