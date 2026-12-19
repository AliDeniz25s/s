# Graph Report - s  (2026-12-19)

## Corpus Check
- 44 files · ~128,858 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 541 nodes · 1015 edges · 45 communities (32 shown, 13 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 7 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `71d59920`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- thorns
- ObstacleHeight
- AnimPack.client.luau
- JumpMinigameServer.server.luau
- TrailShopClient.client.luau
- ExtendedDepth
- StationSystem.server.luau
- SpeedJumpShopServer.server.luau
- ShopConfig.luau
- IntroCutsceneClient.client.luau
- propKinds
- StationClient.client.luau
- LobbyStageSpeedGuard.server.luau
- stages
- DevPanelClient.client.luau
- MonsterFactory.luau
- PetFactory.luau
- DevPanelServer.server.luau
- HatchAnimation.server.luau
- TrailShopServer.server.luau
- ExtendedWidth
- PropSet
- attrs
- eggs.server.luau
- MonsterPrivacy.client.luau
- EconomyFix.server.luau
- EggMonsterSpawner.server.luau
- TabLeaderboardServer.server.luau
- attrs
- attrs
- attrs
- attrs

## God Nodes (most connected - your core abstractions)
1. `stages` - 34 edges
2. `ExtendedWidth` - 33 edges
3. `PropSet` - 33 edges
4. `ExtendedDepth` - 33 edges
5. `PairId` - 20 edges
6. `thorns` - 14 edges
7. `deadtree` - 13 edges
8. `rock` - 13 edges
9. `ObstacleHeight` - 13 edges
10. `StageIndex` - 13 edges

## Surprising Connections (you probably didn't know these)
- `run()` --calls--> `label()`  [INFERRED]
  src/client/IntroCutsceneClient.client.luau → src/client/JumpMinigameClient.client.luau
- `boost()` --calls--> `Config.listed()`  [INFERRED]
  src/shared/ShopOrder.luau → src/shared/ShopConfig.luau
- `priciest()` --calls--> `Config.listed()`  [INFERRED]
  src/shared/ShopOrder.luau → src/shared/ShopConfig.luau
- `boost()` --calls--> `Config.listed()`  [INFERRED]
  src/shared/ShopProductIds.luau → src/shared/ShopConfig.luau
- `priciest()` --calls--> `Config.listed()`  [INFERRED]
  src/shared/ShopProductIds.luau → src/shared/ShopConfig.luau

## Import Cycles
- None detected.

## Communities (45 total, 13 thin omitted)

### Community 0 - "thorns"
Cohesion: 0.12
Nodes (54): arch, banner, bones, boulder, brazier, bubbles, cactus, cloud (+46 more)

### Community 1 - "ObstacleHeight"
Cohesion: 0.09
Nodes (36): ObstacleHeight, StageIndex, Theme, attrs, structure, attrs, structure, attrs (+28 more)

### Community 2 - "AnimPack.client.luau"
Cohesion: 0.10
Nodes (15): addShake(), animate(), camPos(), clamp(), cseq(), flashBall(), lerp(), lightPillar() (+7 more)

### Community 3 - "JumpMinigameServer.server.luau"
Cohesion: 0.09
Nodes (17): addMoney(), applyPower(), balance(), burst(), cleanup(), computeDistance(), computeHeight(), curve() (+9 more)

### Community 4 - "TrailShopClient.client.luau"
Cohesion: 0.10
Nodes (16): corner(), new(), stroke(), text(), flash(), fmt(), refresh(), request() (+8 more)

### Community 5 - "ExtendedDepth"
Cohesion: 0.10
Nodes (25): ExtendedDepth, PairId, attrs, structure, attrs, structure, attrs, structure (+17 more)

### Community 6 - "StationSystem.server.luau"
Cohesion: 0.18
Nodes (20): addJump(), addMoney(), addSpeed(), anchorSize(), feetOffset(), floatText(), fmtMult(), getChar() (+12 more)

### Community 7 - "SpeedJumpShopServer.server.luau"
Cohesion: 0.14
Nodes (17): addPart(), buildEggTool(), clear(), onCharacter(), onPlayer(), refresh(), collectShots(), hideMarkers() (+9 more)

### Community 9 - "ShopConfig.luau"
Cohesion: 0.14
Nodes (11): Config.bundleWorth(), Config.listed(), Config.tierOf(), add(), bundle(), name(), tag(), boost() (+3 more)

### Community 10 - "IntroCutsceneClient.client.luau"
Cohesion: 0.12
Nodes (6): buildEggParts(), font(), mk(), run(), tw(), label()

### Community 11 - "propKinds"
Cohesion: 0.26
Nodes (17): bamboo, barrel, bush, flower, lilypad, mushroom, pool, reeds (+9 more)

### Community 12 - "StationClient.client.luau"
Cohesion: 0.22
Nodes (11): applyTier(), build(), makePrompt(), maxTier(), myPlotName(), rebuild(), rebuildCurrent(), refreshPlot() (+3 more)

### Community 13 - "LobbyStageSpeedGuard.server.luau"
Cohesion: 0.25
Nodes (11): applyStageStats(), computeStageJumpHeight(), computeStageJumpPower(), computeStageWalkSpeed(), getLeaderstat(), getState(), jumpHeightForStat(), sanitizeValue() (+3 more)

### Community 14 - "stages"
Cohesion: 0.17
Nodes (11): source, attrs, structure, attrs, structure, attrs, structure, stages (+3 more)

### Community 15 - "DevPanelClient.client.luau"
Cohesion: 0.29
Nodes (10): canSeeDevPanel(), fmt(), moneyNow(), parseAmount(), refresh(), send(), setOpen(), setReadout() (+2 more)

### Community 16 - "MonsterFactory.luau"
Cohesion: 0.26
Nodes (8): ARCH.beast(), ARCH.brute(), ARCH.golem(), ARCH.titan(), col(), decorate(), Factory.build(), makeHead()

### Community 17 - "PetFactory.luau"
Cohesion: 0.36
Nodes (9): ARCH.bird(), ARCH.blob(), ARCH.critter(), ARCH.dragon(), cseq(), eyes(), has(), P() (+1 more)

### Community 18 - "DevPanelServer.server.luau"
Cohesion: 0.29
Nodes (6): addMoney(), amplifiedGain(), getMoney(), getStat(), moneyObject(), setMoney()

### Community 19 - "HatchAnimation.server.luau"
Cohesion: 0.33
Nodes (9): banner(), burst(), hidePet(), mainColor(), onPet(), play(), shards(), showPet() (+1 more)

### Community 20 - "TrailShopServer.server.luau"
Cohesion: 0.27
Nodes (7): applyAttrs(), buildVisual(), load(), money(), spend(), state(), watch()

### Community 21 - "ExtendedWidth"
Cohesion: 0.20
Nodes (10): ExtendedWidth, attrs, structure, attrs, structure, attrs, structure, Stage_17_DuneBasher (+2 more)

### Community 22 - "PropSet"
Cohesion: 0.20
Nodes (10): PropSet, attrs, structure, attrs, structure, attrs, structure, Stage_14_EmberMauler (+2 more)

### Community 23 - "attrs"
Cohesion: 0.25
Nodes (8): candycane, cupcake, gumdrop, lollipop, attrs, propKinds, structure, Stage_8_Candy

### Community 24 - "eggs.server.luau"
Cohesion: 0.43
Nodes (4): addStat(), getOrCreateLeaderstats(), getOrCreateStat(), setupPlayer()

### Community 25 - "MonsterPrivacy.client.luau"
Cohesion: 0.52
Nodes (6): isEggItem(), refreshMonster(), setHidden(), watchCharacter(), watchMonster(), watchPlayer()

### Community 27 - "EconomyFix.server.luau"
Cohesion: 0.70
Nodes (4): key(), onPlayer(), save(), syncLeaderstat()

### Community 28 - "EggMonsterSpawner.server.luau"
Cohesion: 0.80
Nodes (4): isDev(), main(), putStatus(), status()

### Community 29 - "TabLeaderboardServer.server.luau"
Cohesion: 0.70
Nodes (4): addStat(), getOrCreateLeaderstats(), getOrCreateStat(), setupPlayer()

### Community 31 - "attrs"
Cohesion: 0.67
Nodes (3): attrs, structure, Stage_1_Meadow

### Community 32 - "attrs"
Cohesion: 0.67
Nodes (3): attrs, structure, Stage_27_ThornBoar

### Community 33 - "attrs"
Cohesion: 0.67
Nodes (3): attrs, structure, Stage_30_AbyssalMegalodon

### Community 34 - "attrs"
Cohesion: 0.67
Nodes (3): attrs, structure, Stage_32_LavaSalamander

## Knowledge Gaps
- **13 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `stages` connect `stages` to `ObstacleHeight`, `ExtendedDepth`, `ExtendedWidth`, `PropSet`, `attrs`, `attrs`, `attrs`, `attrs`, `attrs`?**
  _High betweenness centrality (0.046) - this node is a cross-community bridge._
- **Should `thorns` be split into smaller, more focused modules?**
  _Cohesion score 0.11530398322851153 - nodes in this community are weakly interconnected._
- **Why does `Stage_8_Candy` connect `attrs` to `stages`?**
  _High betweenness centrality (0.008) - this node is a cross-community bridge._
- **Should `ObstacleHeight` be split into smaller, more focused modules?**
  _Cohesion score 0.0873015873015873 - nodes in this community are weakly interconnected._
- **Why does `ExtendedWidth` connect `ExtendedWidth` to `ObstacleHeight`, `ExtendedDepth`, `stages`, `PropSet`, `attrs`, `attrs`, `attrs`, `attrs`, `attrs`?**
  _High betweenness centrality (0.007) - this node is a cross-community bridge._
- **Should `AnimPack.client.luau` be split into smaller, more focused modules?**
  _Cohesion score 0.0967741935483871 - nodes in this community are weakly interconnected._
- **Should `JumpMinigameServer.server.luau` be split into smaller, more focused modules?**
  _Cohesion score 0.09195402298850575 - nodes in this community are weakly interconnected._