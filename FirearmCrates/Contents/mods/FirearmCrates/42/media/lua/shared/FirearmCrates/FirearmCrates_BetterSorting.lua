--[[
    Optional compatibility with "Better Sorting" (BetterSortCC).

    Better Sorting puts every ranged gun in "Weapon - Firearm" (WepFire). A crate is not a weapon
    item, so on its own it would stay in the generic "Weapon" category. This adds the crate to
    Better Sorting's public BScats list (the same list its own mod-support files use), so crates
    sort together with the guns. Does nothing when Better Sorting isn't active.

    Must run at file load: Better Sorting applies BScats on OnGameBoot.
]]

local function isActive(id)
    local mods = getActivatedMods and getActivatedMods()
    if not mods then return false end
    return mods:contains(id) or mods:contains("\\" .. id)
end

if isActive("BetterSortCC") then
    BScats = BScats or {}
    table.insert(BScats, {
        category = "WepFire",
        items = { "FirearmCrates.PackedFirearmCrate" },
    })
end
