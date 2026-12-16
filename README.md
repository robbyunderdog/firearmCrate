# Firearm Crates (Project Zomboid, Build 42)

Packs firearms into crates that weigh 25% less than the loose guns (adjustable). Every gun keeps
its condition, repairs, attachments, magazine, loaded and chambered rounds, fire mode, custom name
and mod data. It works with any ranged weapon: vanilla, Guns of Marz, Guns of Tien / Post-93 and
other gun mods. There is no hard-coded gun list.

## In game

- A crate holds exactly 6 guns of the same model (e.g. 6 AKMs). There are no partial or mixed crates.
- Right-click a gun, then **Pack AKM Crate** (or **Pack 2 AKM Crates** when you have 12+). Guns
  of that model in your main inventory count, and selected guns in a floor crate are picked up.
  With too few, the option is greyed out and says how many you have.
- **Pack All Full Crates (N)** packs every model you have 6+ of in your main inventory.
- Favorited, equipped and hotbar guns are never packed.
- The packed item is named after the gun, e.g. **AKM Crate**. Right-click it, then **Unpack Firearm Crate**.
- Hover over a crate to see what's inside.

Sandbox options (page "Firearm Crates"): weight reduction % (default 25), firearms per crate
(default 6), packing time.

**Extended categories - Better Hoarding!** (optional): each crate is sorted into the same category
as its guns, e.g. an AKM Crate under "Firearm - Rifle". `FirearmCrates_CAEC.lua` does this
through that mod's public `CAEC_Processors.registerCategorizer` API. Its license allows
depending on and calling it, but not copying its code, so none is copied.

**Better Sorting** (optional): crates are sorted under "Weapon - Firearm", next to the guns.
`FirearmCrates_BetterSorting.lua` adds the crate to Better Sorting's public `BScats` list.

## How it works

`HandWeapon` weight is always computed from its script weight plus attachments, and a bag's
WeightReduction only applies while it's equipped. So a gun can't simply be made lighter. Instead,
each gun is saved as a data snapshot in the crate's modData and rebuilt on unpack. That follows
the same approach the Gunworks framework uses for its underbarrel swap.

```
FirearmCrates/                      <- Workshop upload folder
  workshop.txt, preview.png         <- Workshop page text + 256x256 image
  Contents/mods/FirearmCrates/
    common/                         <- required by B42 (empty)
    42/mod.info, poster.png
    42/media/scripts/               <- crate item definition
    42/media/sandbox-options.txt
    42/media/lua/shared/FirearmCrates/FirearmCrates.lua     <- snapshot / rebuild / weights
    42/media/lua/shared/TimedActions/ISPackFirearmAction.lua
    42/media/lua/shared/TimedActions/ISUnpackFirearmCrateAction.lua
    42/media/lua/client/FirearmCrates/FirearmCratesMenu.lua <- right-click menu + tooltip
    42/media/lua/shared/Translate/EN/*.json
```

## Testing locally

`%USERPROFILE%\Zomboid\Workshop\FirearmCrates` is a junction to this folder, so the game always
sees your latest edits.

1. Launch the game, go to **Mods**, and enable **Firearm Crates**.
2. Start a save with it enabled (an existing save works too: Load -> More -> Mods).
3. Run the game with `-debug` (Steam -> Properties -> Launch Options) to get the in-game Lua console
   and the item spawner. Errors are written to `%USERPROFILE%\Zomboid\console.txt`.

## Publishing to the Steam Workshop

1. Replace `FirearmCrates/preview.png` (256x256) and `42/poster.png` with your own images. They are
   copies of the template images for now.
2. In the main menu, open **Workshop -> Create and update items**, pick **FirearmCrates** and
   follow the steps. The game uploads it and writes the new Workshop ID into `workshop.txt`.
