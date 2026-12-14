## 1.4.2 - 2026-12-14

- Fixed WoW Forever multi-character surname collisions: `knownRecipes` is now keyed by `UnitGUID("player")` so alts sharing a first name never merge recipes, and live bag/owned-mat labels use the full character surname (eliminating duplicate character entries alongside Syndicator and fixing `"Current character only"` filtering).

## 1.4.1 - 2026-12-13

- Added dedicated **WoW Forever (`1.60.1`) static recipe & producer libraries** (`FrugalForge_Data_Forever.lua` and `FrugalForge_Data_Producers_Forever.lua`, 2,036 recipes + 111 smelting/intermediate producers across all 8 crafting professions) generated from `wowf` `1.60.1.71346` DB2 tables so Forever's custom skill thresholds, reagents, and new recipes work accurately out of the box.
- Auto-selects the Forever dataset on `1.60.x` clients (and clears stale cached targets when switching datasets), while preserving the Anniversary dataset on TBC Classic.
- Added opposite-faction recipe filtering so Horde/Alliance-exclusive recipes aren't recommended to the wrong faction.
- Added live profession-window difficulty calibration (`C_TradeSkillUI` `relativeDifficulty` + lowered `minSkill` adjustment) as an automatic safety net for future hotfixes, plus a dataset/calibration indicator in the UI footer.

## 1.4.0 - 2026-12-12

- Complete modern dark slate UI overhaul (`FrugalForgeUI.lua`): custom Profession Picker (learned professions sorted first with live skill), Skill Progress Bar, prominent Estimated Cost + Coverage header, and a 3-tab workspace (`Route`, `Shopping`, `Settings`) with quick-filter pills.
- Polished expandable Step Cards with crafted item icons, skill-range pills, colored acquisition badges (`Trainer`, `Known`, `Vendor Recipe`, `AH / Drop`, `Prep / Smelt`), and inline reagent drawers.
- First-class Transition / Smelt Materials tracking: cross-profession producers (`Copper Ore -> Copper Bar`, `Bronze Bar`, `Essences`, etc.) and same-profession intermediates now surface in a dedicated `PREP / TRANSITION MATERIALS` section with account-wide owned raw-mat readiness + partial smelt/craft hints on AH rows.
- Fixed `copperToText` lexical scope error in `FrugalForge.lua`.
- Updated release workflow to tag both WoW Forever (`1.60.1`) and Classic TBC Anniversary (`2.5.x`) automatically.

## 1.3.0 - 2026-12-12

- Auto-Live planning & debounced live refresh on `/frugal` open, bag changes, and skill-ups.
- One-click **Buy Vendor Mats** inside `/frugal` and docked `FF: Buy Mats` button on Blizzard's Merchant window (`FrugalForgeActions.lua`).
- One-click **Send to Auctionator** shopping list (`FrugalForge: <Profession>`) and **Search AH** integration.
- Interactive shopping list rows with per-character owned mat tooltips, AH click-to-search, and Shift-click chat linking.
- `Trainer / Known recipes only` filter with automatic trade-skill learned-recipe caching.
- Replaced legacy `GetItemInfo` / `GetItemCount` / `GetSpellInfo` calls with `C_Item` / `C_Spell` shims for WoW Forever (`16001`).

## 1.2.0 - 2026-12-11

- Added WoW Forever (`16001` / `1.60.1`) support: Auctionator instant pricing, `C_AuctionHouse` search fallback, `Syndicator` / live `C_Container` owned mats, Vanilla `300` skill cap, and Jewelcrafting hidden on Forever.

## 1.1.4 - 2026-02-15

- UI cleanup

## 1.1.3 - 2026-02-05

- Essence conversions now work both ways (lesser↔greater) for planning and owned mats.
- Materials list combines lesser/greater essences into greater-equivalents with cheapest pricing.
- Enchanting: rods only added when required by planned enchants; missing-price filtering skips rods; shard scans bypass rarity filter.
- Vendor recipe handling improved (vendor overrides + recipe prices only when actually vendor-sold).

## 1.1.2 - 2026-02-05

- Selection tie-breaker now falls back to “no-owned” reagent cost when expected costs are equal, avoiding pricey recipes when owned mats zero out cost.
- Orange recipes remain 1.0 skill-up chance through the orange cutoff; decay starts at yellow.

## 1.1.1 - 2026-02-05

- Skill-up chance now decays progressively within yellow/green/pre-gray bands instead of flat rates.
- Minimap button is smaller, draggable, and can be hidden via Alt-click or `/frugal minimap` (tooltip updated).

## 1.1.0 - 2026-02-04

- Fix intermediate handling so owned base mats satisfy intermediate crafts (e.g., owned Runecloth now correctly reduces Bolt of Runecloth purchases by preferring craft when fully satisfiable from owned).
- Fix shopping list base-mat quantities when owned intermediate outputs cover part of intermediate demand (don’t expand owned bolts/settings/etc into their base reagents).
- Fix Build Targets crash caused by `buildRecipeByOutput` being nil (Lua forward-declare scoping issue).
- Shopping list now accounts for owned quantities when an item appears both as a purchased mat and as an intermediate to craft (owned reduces crafts after covering buy-needed; "need" reflects total buy+craft demand).
- Scanner cleanup: remove legacy `ProfessionLevelerScan*` bridge globals, clamp scan delay (faster by default), filter vendor/quality-disallowed items, and de-dupe/sanitize scan target IDs.
- Data pack tweaks: correct vendor prices for Coarse/Fine Thread and ensure common ore/bar item IDs are present in the Anniversary item list.
- Docs: clarify planner object model + selection-vs-shopping semantics (`AGENTS.md`) and note that FrugalScan is the single source of truth (`docs/addon-planning.md`).
- Bump addon version to 1.1.0.

## 1.0.1 - 2026-02-04

- Non-trainer recipes are de-prioritized and called out as recipe-required in the plan/shopping list.
- Plan generation now blocks when any required price is missing, with a prompt to scan first.
- Scan Missing can derive missing items directly from targets without a plan.
- Intermediate craft lines insert before first use and show total-needed with current owned.
- Improved addon version lookup and README cleanup.
