# Game context (PlaceId 97760612632920)
Source: GAME_DUMP_V2 (42 chunks, 2026-12-19). Repo: AliDeniz25s/s, branch main.
Roblox speed + jump + egg/pets tycoon: lobby, 11 player plots (fences), 38 stages, eggs guarded by monsters, pets, treadmills/trampolines, trail shop, station upgrade workshop, intro cutscene.

## Layout
- src/server/ = ServerScriptService scripts (23), src/client/ + src/gui/ = LocalScripts (11), src/shared/ = ReplicatedStorage modules (8), src/serverstorage/ = ServerStorage modules (4)
- assets/models/manifest.json: stages, 220 top-level models (pivot/primary/tags/attrs), static remotes, script index (repo path <-> Roblox path)
- Kohl's Admin (346 scripts under ServerScriptService) is vendor code and is NOT in src/
- Suffix: .server.luau = Script, .client.luau = LocalScript, .luau = ModuleScript

## Remotes (ReplicatedStorage, static)
GrantDevStatEvent, PlaceCarriedEgg, SelectCarriedEgg, EggInventoryNotice, StationExit, StationRequest, StationFloat, IntroCutsceneEvent
Others are created at runtime by scripts; grep Instance.new("Remote") in src/.

## Module dependencies (require)
- StationClient -> StationTierConfig
- AnimPack -> GameConfig
- TrailShopClient -> TrailConfig
- JumpMinigameClient -> StationTierConfig
- StationUpgradeClient -> StationTierConfig
- IntroCutsceneClient -> IntroCutsceneConfig, ShopConfig
- ShopClientController -> ShopConfig
- ShopConfig -> ShopExtra, ShopOrder
- ShopExtra -> ShopProductIds
- PlayerDataSave -> GameConfig, ShopConfig, StationTierConfig, TrailConfig
- SpeedJumpShopServer -> ShopConfig
- eggs -> GameConfig
- StationSystem -> StationTierConfig
- EggCarry -> GameConfig
- TrailShopServer -> TrailConfig
- EggInventory -> GameConfig
- JumpMinigameServer -> StationTierConfig
- StationUpgradeServer -> StationTierConfig
- IntroCutsceneServer -> GameConfig, IntroCutsceneConfig
- MonsterFactory -> GameConfig
- PetFactory -> GameConfig

## Do not touch (user said working)
Pet income, eggs/monsters, lobby line separation, lobby speed/jump restrictions.

## Stages
1-3 meadow/desert/swamp (ExtendedDepth 0). 4-13 themed 1000-deep extensions (Frost..Void). 14-38 monster-named (PairId attr). Full attrs in manifest.json.
- 2026-12-19 ServerStorage dump saved in docs/dumps/ServerStorage.md (pets are real models, monsters runtime, eggs layered blocks).
- Studio dump cuts scripts at 20000 chars: use cat on src/ for full source.
- Pending: Steal an Egg visual pass on eggs, pets, monsters (visual code only).
