# Link Start [BETA] (`linkstart`)

Modular Luau client project for **Link Start [BETA]**.

## Verified Build Metadata
- **PlaceName:** `Link Start [BETA]`
- **PlaceId:** `126607615038559`
- **GameId:** `10773025436`
- **PlaceVersion:** `5440` (observed via `roblox-executor-mcp` on 2026-12-25, UpdateLog `4.2: Patch`)

## Initial Recon Snapshot
- **Workspace folders:** `ClientMobs`, `BossRooms`, `Fighters`, `Gathering`, `GroundItems`, `RareDrops`, `DeathBags`, `ClientVillagers`, `ClientForges`, `Stations`, `SafeZones`, `SpawnZones`, `RespawnPoints`, `ObjectiveAims`, `WorldMenus`, `SaleMenus`
- **ReplicatedStorage:** `Remotes` (~80 remotes), `Shared`, `Mobs`, `MobTemplates`, `QuestPlaces`, `Animations`, `FamiliarModels`, `RangedModels`, `TreantTrees`, `Villagers`, `WorldEventState`
- **Key Remotes (`ReplicatedStorage.Remotes`):**
  - Combat & Boss: `CombatRequest` / `CombatEvent`, `RangedRequest` / `RangedEvent`, `BossRequest` / `BossEvent`, `PvPRequest` / `PvPEvent`, `HolySwordRequest` / `HolySwordEvent`
  - Progression & Quests: `QuestRequest` / `QuestEvent`, `ProfileRequest` / `ProfileEvent`, `StatSkillRequest`, `DailyRequest` / `DailyEvent`, `TitleRequest`, `TraitRequest` / `TraitEvent`
  - Gathering & Life Skills: `LifeSkillRequest` / `LifeSkillEvent`, `SmithRequest` / `SmithEvent`, `InventoryRequest` / `InventoryEvent`
  - World & Navigation: `GateRequest` / `GateEvent`, `MountRequest` / `MountEvent`, `FlightRequest`, `DeathBagRequest` / `DeathBagEvent`, `FamiliarRequest` / `FamiliarEvent`, `Here` (`UnreliableRemoteEvent`)
- **Key PlayerScripts:** `CombatClient` (with `LockOn`, `Predict`, `SkillFX`, `LeapClient`, `CombatHUD`), `MobClient`, `BossClient`, `QuestClient`, `FishingClient`, `CraftClient`, `SmithClient`, `DropClient`, `ShopClient`, `GuildClient`, `PartyClient`, `AreaClient`, `DangerClient`, `SheatheClient`
