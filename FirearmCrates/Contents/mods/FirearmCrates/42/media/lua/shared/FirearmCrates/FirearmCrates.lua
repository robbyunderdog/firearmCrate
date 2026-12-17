--[[
    Firearm Crates - core logic (shared: runs in singleplayer, on MP clients and on the MP server).

    Why guns are serialised instead of kept as items:
      HandWeapon:getActualWeight() is always computed from the script weight plus attachments,
      so a gun's weight cannot be lowered. A bag's WeightReduction only applies while the bag is
      equipped, and does nothing inside a floor crate. So a packed crate is a plain item whose
      weight we set ourselves, and each gun is stored as a data snapshot in its modData. The
      snapshot is rebuilt into a real gun on unpack.

    The snapshot/rebuild order follows the Gunworks framework's own Underbarrel snapshot
    (used by Guns of Marz / Guns of Tien), so GoM attachments, magazines and AmmoList survive.
]]

FirearmCrates = FirearmCrates or {}
local FC = FirearmCrates

FC.CRATE_TYPE  = "FirearmCrates.PackedFirearmCrate"
FC.DATA_KEY    = "FirearmCrates"
FC.DATA_VER    = 1

-------------------------------------------------
-- Sandbox settings
-------------------------------------------------

local function sandbox()
    return (SandboxVars and SandboxVars.FirearmCrates) or {}
end

--- Fraction of weight removed when packing (0.0 - 0.9).
function FC.getReduction()
    local pct = tonumber(sandbox().WeightReduction) or 25
    if pct < 0 then pct = 0 elseif pct > 90 then pct = 90 end
    return pct / 100
end

--- A crate always holds exactly this many guns of one type.
function FC.getCrateSize()
    local n = tonumber(sandbox().FirearmsPerCrate) or 6
    if n < 1 then n = 1 end
    return math.floor(n)
end

function FC.getPackTime()
    local n = tonumber(sandbox().PackTimePerFirearm) or 40
    if n < 1 then n = 1 end
    return n
end

-------------------------------------------------
-- Optional Gunworks framework (required by Guns of Marz). Loaded lazily, never required.
-------------------------------------------------

local gunworksLoaded = false
local GW = {}

local function tryRequire(path)
    local ok, mod = pcall(require, path)
    if ok and type(mod) == "table" then return mod end
    return nil
end

local function gunworks()
    if not gunworksLoaded then
        gunworksLoaded = true
        GW.Underbarrel = tryRequire("WeaponSystems/Utils/Underbarrel")
        GW.Ammo        = tryRequire("WeaponSystems/Utils/Ammo")
    end
    return GW
end

-------------------------------------------------
-- Helpers
-------------------------------------------------

--- Call obj:method(...) only if the method exists. Returns ok, result.
local function call(obj, method, ...)
    if not obj then return false, nil end
    local fn = obj[method]
    if not fn then return false, nil end
    return pcall(fn, obj, ...)
end

local function get(obj, method, ...)
    local ok, v = call(obj, method, ...)
    if ok then return v end
    return nil
end

--- Recursive copy of serialisable data only (numbers, strings, booleans, tables).
local function deepCopy(value)
    local t = type(value)
    if t == "number" or t == "string" or t == "boolean" then return value end
    if t ~= "table" then return nil end
    local copy = {}
    for k, v in pairs(value) do
        local kt = type(k)
        if kt == "string" or kt == "number" then
            local c = deepCopy(v)
            if c ~= nil then copy[k] = c end
        end
    end
    return copy
end
FC.deepCopy = deepCopy

--- Weapon stats copied verbatim, so the rebuilt gun matches exactly no matter how its stats
--- were changed (vanilla attachments, Gunworks modifier layers, other mods).
--- Ammo, condition and magazine state are handled separately.
FC.STATS = {
    { "getAimingPerkCritModifier",      "setAimingPerkCritModifier" },
    { "getAimingPerkHitChanceModifier", "setAimingPerkHitChanceModifier" },
    { "getAimingPerkMinAngleModifier",  "setAimingPerkMinAngleModifier" },
    { "getAimingPerkRangeModifier",     "setAimingPerkRangeModifier" },
    { "getAimingTime",                  "setAimingTime" },
    { "getCriticalDamageMultiplier",    "setCriticalDamageMultiplier" },
    { "getCriticalChance",              "setCriticalChance" },
    { "getDoorDamage",                  "setDoorDamage" },
    { "getHitChance",                   "setHitChance" },
    { "getJamGunChance",                "setJamGunChance" },
    { "getMaxDamage",                   "setMaxDamage" },
    { "getMinDamage",                   "setMinDamage" },
    { "getMaxHitCount",                 "setMaxHitCount" },
    { "getMaxRange",                    "setMaxRange" },
    { "getMinRange",                    "setMinRange" },
    { "getMaxSightRange",               "setMaxSightRange" },
    { "getMinSightRange",               "setMinSightRange" },
    { "getMuzzleFlashModelKey",         "setMuzzleFlashModelKey" },
    { "getProjectileCount",             "setProjectileCount" },
    { "getProjectileSpread",            "setProjectileSpread" },
    { "getProjectileWeightCenter",      "setProjectileWeightCenter" },
    { "getReloadTime",                  "setReloadTime" },
    { "getSoundRadius",                 "setSoundRadius" },
    { "getSoundVolume",                 "setSoundVolume" },
    { "getToHitModifier",               "setToHitModifier" },
    { "getSwingTime",                   "setSwingTime" },
    { "getMinAngle",                    "setMinAngle" },
    { "getMaxAngle",                    "setMaxAngle" },
    { "getKnockdownMod",                "setKnockdownMod" },
    { "getRecoilDelay",                 "setRecoilDelay" },
    { "getSplatNumber",                 "setSplatNumber" },
    { "getConditionLowerChance",        "setConditionLowerChance" },
    { "getPushBackMod",                 "setPushBackMod" },
    { "getClipSize",                    "setClipSize" },
    { "getMaxAmmo",                     "setMaxAmmo" },
    { "getMinRangeRanged",              "setMinRangeRanged" },
    { "getBaseSpeed",                   "setBaseSpeed" },
    { "isUseEndurance",                 "setUseEndurance" },
    { "getEnduranceMod",                "setEnduranceMod" },
    { "getSoundGain",                   "setSoundGain" },
    { "getTreeDamage",                  "setTreeDamage" },
    { "isRackAfterShoot",               "setRackAfterShoot" },
    { "isPiercingBullets",              "setPiercingBullets" },
    { "isAngleFalloff",                 "setAngleFalloff" },
    { "isRangeFalloff",                 "setRangeFalloff" },
    { "isKnockBackOnNoDeath",           "setKnockBackOnNoDeath" },
    { "isSplatBloodOnNoDeath",          "setSplatBloodOnNoDeath" },
    { "isMultipleHitConditionAffected", "setMultipleHitConditionAffected" },
    { "getWeaponSprite",                "setWeaponSprite" },
    { "getWeaponReloadType",            "setWeaponReloadType" },
    { "getSwingSound",                  "setSwingSound" },
    { "getClickSound",                  "setClickSound" },
    { "getRackSound",                   "setRackSound" },
    { "getBreakSound",                  "setBreakSound" },
    { "getShellFallSound",              "setShellFallSound" },
    { "getImpactSound",                 "setImpactSound" },
    { "getDoorHitSound",                "setDoorHitSound" },
    { "getHitFloorSound",               "setHitFloorSound" },
    { "getBulletOutSound",              "setBulletOutSound" },
}

-------------------------------------------------
-- Which guns can be packed
-------------------------------------------------

function FC.isFirearm(item)
    return item ~= nil and instanceof(item, "HandWeapon") and item:isRanged()
end

function FC.isCrate(item)
    return item ~= nil and item:getFullType() == FC.CRATE_TYPE
end

--- Returns true, or false plus the IGUI key explaining why not.
function FC.canPack(character, item)
    if not FC.isFirearm(item) then return false, "IGUI_FirearmCrates_NotFirearm" end
    if character then
        if character:isEquipped(item) or item:isEquipped() then
            return false, "IGUI_FirearmCrates_Equipped"
        end
        if character:isAttachedItem(item) then
            return false, "IGUI_FirearmCrates_Attached"
        end
    end
    -- A Gunworks gun switched to its underbarrel weapon keeps its host in player modData.
    -- Packing it would make Gunworks recreate the host and duplicate the gun.
    if item:getModData().GW_UBMode == true then
        return false, "IGUI_FirearmCrates_Underbarrel"
    end
    return true
end

--- Guns that may go into a crate automatically: packable and not favorited.
function FC.isCratable(character, item)
    return FC.isFirearm(item) and not item:isFavorite() and (FC.canPack(character, item))
end

--- Cratable guns of one type in a container (top level only), in container order.
function FC.findCratable(container, character, fullType)
    local list = {}
    local items = container:getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if item:getFullType() == fullType and FC.isCratable(character, item) then
            list[#list + 1] = item
        end
    end
    return list
end

--- The gun type's normal name (ignores custom names), e.g. "AKM".
function FC.typeName(fullType, fallback)
    if getItemNameFromFullType then
        local ok, name = pcall(getItemNameFromFullType, fullType)
        if ok and name and name ~= "" then return name end
    end
    return fallback or fullType
end

-------------------------------------------------
-- Snapshot (gun -> plain data)
-------------------------------------------------

local function snapshotParts(weapon)
    local list = {}
    local parts = weapon:getAllWeaponParts()
    if not parts then return list end
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        if part then
            list[#list + 1] = {
                type      = part:getFullType(),
                partType  = get(part, "getPartType"),
                condition = part:getCondition(),
                modData   = deepCopy(part:getModData()),
            }
        end
    end
    return list
end

local function snapshotAmmo(weapon)
    local ammoType = weapon:getAmmoType()
    return {
        currentAmmoCount    = weapon:getCurrentAmmoCount(),
        roundChambered      = weapon:isRoundChambered(),
        spentRoundChambered = weapon:isSpentRoundChambered(),
        spentRoundCount     = weapon:getSpentRoundCount(),
        jammed              = weapon:isJammed(),
        containsClip        = weapon:isContainsClip(),
        magazineType        = weapon:getMagazineType(),
        maxAmmo             = weapon:getMaxAmmo(),
        ammoType            = ammoType and get(ammoType, "getItemKey") or nil,
        fireMode            = weapon:getFireMode(),
    }
end

function FC.snapshot(weapon)
    local snap = {
        type             = weapon:getFullType(),
        name             = weapon:getDisplayName(),
        typeName         = get(get(weapon, "getScriptItem"), "getDisplayName"),
        weight           = weapon:getUnequippedWeight(),
        condition        = weapon:getCondition(),
        conditionMax     = weapon:getConditionMax(),
        haveBeenRepaired = weapon:getHaveBeenRepaired(),
        favorite         = weapon:isFavorite(),
        bloodLevel       = get(weapon, "getBloodLevel"),
        customName       = weapon:isCustomName() and weapon:getName() or nil,
        parts            = snapshotParts(weapon),
        ammo             = snapshotAmmo(weapon),
        modData          = deepCopy(weapon:getModData()),
        stats            = {},
        preservers       = {},
    }

    for _, pair in ipairs(FC.STATS) do
        local ok, v = call(weapon, pair[1])
        local t = type(v)
        if ok and (t == "number" or t == "string" or t == "boolean") then
            snap.stats[pair[1]] = v
        end
    end

    -- Extra state registered with Gunworks by other mods (same hook the underbarrel system uses).
    local UB = gunworks().Underbarrel
    if UB and type(UB.StatePreservers) == "table" then
        for _, p in ipairs(UB.StatePreservers) do
            if p.id and p.snapshot then
                local ok, data = pcall(p.snapshot, weapon)
                if ok and data ~= nil then snap.preservers[p.id] = deepCopy(data) end
            end
        end
    end

    return snap
end

-------------------------------------------------
-- Rebuild (plain data -> gun)
-------------------------------------------------

local function detachAllParts(weapon)
    local attached = weapon:getAllWeaponParts()
    if not attached or attached:size() == 0 then return end
    local parts = {}
    for i = 0, attached:size() - 1 do parts[#parts + 1] = attached:get(i) end
    for _, part in ipairs(parts) do pcall(weapon.detachWeaponPart, weapon, part) end
end

--- Attaches saved parts. Any part that can't go back on is returned as a loose item.
local function restoreParts(weapon, parts, leftovers)
    detachAllParts(weapon)
    if not parts then return end
    for _, saved in ipairs(parts) do
        local item = saved.type and instanceItem(saved.type)
        if item and instanceof(item, "WeaponPart") then
            pcall(weapon.attachWeaponPart, weapon, item)
            local attached = saved.partType and weapon:getWeaponPart(saved.partType) or nil
            local isOn = attached ~= nil and attached:getFullType() == saved.type
            local target = isOn and attached or item
            if saved.condition ~= nil then target:setCondition(saved.condition) end
            if saved.modData then
                local md = target:getModData()
                for k, v in pairs(saved.modData) do md[k] = deepCopy(v) end
            end
            if not isOn then leftovers[#leftovers + 1] = item end
        end
    end
end

local function restoreAmmo(weapon, ammo)
    if not ammo then return end
    -- MagazineType must be set before ContainsClip.
    if ammo.magazineType then
        weapon:setMagazineType(ammo.magazineType)
    end
    if ammo.maxAmmo then weapon:setMaxAmmo(ammo.maxAmmo) end

    -- Gunworks can convert a gun to another bullet family; restore it if so.
    local current = weapon:getAmmoType()
    local currentKey = current and get(current, "getItemKey") or nil
    if ammo.ammoType and ammo.ammoType ~= currentKey then
        local Ammo = gunworks().Ammo
        if Ammo and Ammo.GetEnumForBullet then
            local ok, enum = pcall(Ammo.GetEnumForBullet, ammo.ammoType)
            if ok and enum then weapon:setAmmoType(enum) end
        end
    end

    weapon:setCurrentAmmoCount(ammo.currentAmmoCount or 0)
    weapon:setRoundChambered(ammo.roundChambered == true)
    weapon:setSpentRoundChambered(ammo.spentRoundChambered == true)
    weapon:setSpentRoundCount(ammo.spentRoundCount or 0)
    weapon:setJammed(ammo.jammed == true)
    if ammo.containsClip ~= nil then weapon:setContainsClip(ammo.containsClip == true) end
end

--- Returns weapon, leftoverParts (array). weapon is nil if the type no longer exists
--- (e.g. the gun's mod was removed); the caller keeps the entry in that case.
function FC.rebuild(snap)
    if not snap or not snap.type then return nil, {} end
    local weapon = instanceItem(snap.type)
    if not weapon or not instanceof(weapon, "HandWeapon") then return nil, {} end

    local leftovers = {}

    -- A fresh gun may get random parts/ammo from its OnCreate (GoM does this). Replace all of it.
    restoreParts(weapon, snap.parts, leftovers)

    local md = weapon:getModData()
    local keys = {}
    for k in pairs(md) do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do md[k] = nil end
    if snap.modData then
        for k, v in pairs(snap.modData) do md[k] = deepCopy(v) end
    end

    if snap.conditionMax and snap.conditionMax > 0 then weapon:setConditionMax(snap.conditionMax) end
    if snap.condition ~= nil then weapon:setCondition(snap.condition) end
    if snap.haveBeenRepaired then weapon:setHaveBeenRepaired(snap.haveBeenRepaired) end
    if snap.bloodLevel then call(weapon, "setBloodLevel", snap.bloodLevel) end
    if snap.favorite then weapon:setFavorite(true) end
    if snap.customName and snap.customName ~= "" then
        weapon:setName(snap.customName)
        weapon:setCustomName(true)
    end

    restoreAmmo(weapon, snap.ammo)

    local UB = gunworks().Underbarrel
    if snap.preservers and UB and type(UB.StatePreservers) == "table" then
        for _, p in ipairs(UB.StatePreservers) do
            local data = p.id and snap.preservers[p.id]
            if data ~= nil and p.restore then pcall(p.restore, weapon, deepCopy(data)) end
        end
    end

    -- Exact stat values last, so the gun matches what was packed.
    if snap.stats then
        for _, pair in ipairs(FC.STATS) do
            local v = snap.stats[pair[1]]
            if v ~= nil then call(weapon, pair[2], v) end
        end
    end

    if snap.ammo and snap.ammo.fireMode then weapon:setFireMode(snap.ammo.fireMode) end

    return weapon, leftovers
end

-------------------------------------------------
-- Crate data
-------------------------------------------------

--- The list of gun snapshots stored in a crate (live modData table).
function FC.getEntries(crate)
    local data = crate:getModData()[FC.DATA_KEY]
    if type(data) ~= "table" or type(data.guns) ~= "table" then return {} end
    return data.guns
end

function FC.countEntries(crate)
    return #FC.getEntries(crate)
end

function FC.totalLooseWeight(entries)
    local total = 0
    for _, e in ipairs(entries) do total = total + (tonumber(e.weight) or 0) end
    return total
end

function FC.packedWeight(entries)
    local w = FC.totalLooseWeight(entries) * (1 - FC.getReduction())
    -- Two decimals, never zero so the crate is still a real object.
    w = math.floor(w * 100 + 0.5) / 100
    if w < 0.1 then w = 0.1 end
    return w
end

--- e.g. "2x AKM, M9 Beretta"
function FC.describeContents(entries)
    local counts, order = {}, {}
    for _, e in ipairs(entries) do
        -- Look the name up on this machine: a dedicated server has no item translations, so the
        -- name it saved when packing can be the raw ID (e.g. "MarzGuns.GLOCK17").
        local name = e.customName or (e.type and FC.typeName(e.type, e.typeName or e.name)) or e.name or "?"
        if not counts[name] then
            counts[name] = 0
            order[#order + 1] = name
        end
        counts[name] = counts[name] + 1
    end
    table.sort(order)
    local parts = {}
    for _, name in ipairs(order) do
        if counts[name] > 1 then
            parts[#parts + 1] = tostring(counts[name]) .. "x " .. name
        else
            parts[#parts + 1] = name
        end
    end
    return table.concat(parts, ", ")
end

--- Hover text listing the contents. Not saved by the game, so the client sets it on display.
function FC.updateTooltip(crate)
    local entries = FC.getEntries(crate)
    crate:setTooltip(getText("IGUI_FirearmCrates_CrateTooltip",
        string.format("%.2f", FC.totalLooseWeight(entries)),
        FC.describeContents(entries)))
end

--- "AKM Crate", from the first gun in the crate. nil for an empty crate.
function FC.crateName(crate)
    local first = FC.getEntries(crate)[1]
    if not first then return nil end
    return getText("IGUI_FirearmCrates_CrateName", FC.typeName(first.type, first.typeName or first.name))
end

--- Names the crate after its contents. Safe to call often: does nothing if already named.
--- In multiplayer the client calls this on display, because the name the server sets can be
--- lost or untranslated (the gun data in modData always arrives, so the client rebuilds it).
function FC.applyName(crate)
    local name = FC.crateName(crate)
    if name and crate:getName() ~= name then
        crate:setName(name)
        crate:setCustomName(true)
    end
end

--- Sets the crate's weight, name and tooltip from its contents. Weight and name are saved.
function FC.refreshCrate(crate)
    local entries = FC.getEntries(crate)
    local weight = FC.packedWeight(entries)
    crate:setActualWeight(weight)
    crate:setWeight(weight)
    crate:setCustomWeight(true)
    FC.applyName(crate)
    FC.updateTooltip(crate)
end

--- Creates a new crate item holding the given snapshots (not yet added to any container).
function FC.createCrate(entries)
    local crate = instanceItem(FC.CRATE_TYPE)
    if not crate then return nil end
    crate:getModData()[FC.DATA_KEY] = { version = FC.DATA_VER, guns = deepCopy(entries) or {} }
    FC.refreshCrate(crate)
    return crate
end

return FC
