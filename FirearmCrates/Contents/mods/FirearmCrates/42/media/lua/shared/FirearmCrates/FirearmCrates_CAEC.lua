--[[
    Optional compatibility with "Extended categories - Better Hoarding!" (CAExtendedCategories).

    That mod replaces item categories (e.g. guns become "Firearm - Rifle"). Without help, a crate
    would only get a generic category. This registers a categorizer through that mod's public
    API so each crate takes the same category as the guns packed in it. Only its functions are
    called; none of its code is copied. Does nothing when the mod isn't active.
]]

require "FirearmCrates/FirearmCrates"

local FC = FirearmCrates
local FALLBACK = "Firearm" -- CAEC's generic firearm category

--- CAEC category of the gun type packed in this crate, or the generic firearm category.
local function crateCategory(instance)
    if instance and FC.isCrate(instance) then
        local first = FC.getEntries(instance)[1]
        local gunScript = first and first.type and getScriptManager():FindItem(first.type)
        if gunScript and CAEC and CAEC.categorizeItem then
            local ok, category = pcall(CAEC.categorizeItem, gunScript)
            if ok and type(category) == "string" and category ~= "" then return category end
        end
    end
    return FALLBACK
end

--- Same callback for both passes. Returning instanceSpecific = true tells CAEC to ask again for
--- every crate instance (crates hold different guns), instead of caching one category per type.
local function categorizer(item, instance)
    if item:getFullName() ~= FC.CRATE_TYPE then return nil end
    local ok, category = pcall(crateCategory, instance)
    return ok and category or FALLBACK, true
end

local function register()
    local P = CAEC_Processors
    if not P or not P.registerCategorizer then return end
    -- Priority 0 runs before CAEC's own categorizers (theirs start at 1).
    P.registerCategorizer("FirearmCrates", categorizer, 0, "script")
    P.registerCategorizer("FirearmCrates", categorizer, 0, "instance")
end

-- CAEC builds its categories when a save loads, after every mod's Lua is loaded at boot.
Events.OnGameBoot.Add(register)
