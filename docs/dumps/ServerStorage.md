# ServerStorage dump notes (Studio output, 2026-12-19)
Source: Studio output dump. Scripts are cut at about 20000 chars and contain Edit artifacts, so this is NOT verbatim source. Full source must come from src/ via cat.
## Containers
- PetModels: 33 models named Pet_<EggId>. Parts welded to Root with a Weld named W. Root holds AtTop and AtFeet attachments, Fx_spark emitters, HatchBurst emitter, PetGlow PointLight. Parts: Body, Shine, EyeWhite, Pupil, Glint, Mouth, Foot, Ear, Tail, Shell pieces for blob types.
- TrainingStations: Plot_N folders (Trampoline etc). Not model work.
- GameDump: 42 disabled Script chunks Dump_01.. holding a text tree of the whole place. Ignore for model work.
- ModuleScripts MonsterFactory and PetFactory sit directly in ServerStorage.
## PetFactory
- ROWS: { eggId, petName, archetype, fxList, flags } for 38 eggs. Archetypes: critter, bird, dragon, blob, golem, puff, spirit. Flags are letters (E ears, P pointy ears, R round ears, X bushy tail, W wings, H horns or crest, S spikes, C crown, G core, J jaw, M mane, A antenna, B bow).
- P(c, name, size, where, color, opts) builds a Part (number size = Ball) welded to c.root with Weld W. opts: neon, plain, mat, tr, rot, cyl, anim (AnimType swing or pulse attributes).
- eyes(c, x, y, z, r, glowy) makes EyeWhite, Pupil, Glint or glowing Eye. FX table holds particle presets (sparkle, fire, ember, smoke, snow, gem, electric, speed, toxic, bubble, leaf, petal, shadow, void, cosmic, rainbow, gold, dust, cloud, rain, candy, moon).
- Seen in dump: critter, bird, dragon, start of blob. Missing: rest of blob, golem, puff, spirit, colour setup and build().
## MonsterFactory
- DEFS: { name, archetype, scale, body rgb, accent rgb, glow rgb, features } 41 entries. Archetypes brute, titan, beast, drake, golem. Features H horns, S spikes, C halo, N nose ring, T tail, G chest core, J tusks, W wings.
- Helpers c.root, c.part (WeldConstraint), c.limb (Motor6D), c.hip, makeHead, decorate. Built into workspace at runtime. Collision groups Monsters and MonsterWall.
- Missing from dump: end of build() after the limb helper.
## Eggs
- GameConfig.Eggs[id] = Name, Color, SpotColor, Pet, Scale, Layers, SplitAfterLayer, Spots, Material, StripeColor, StripeLayers. Layers is a list of widths stacked bottom to top.
- Consumers: EggCarry.buildEggTool (held), AnimPack buildEggParts and poseEgg (hatch and display), eggs script (world eggs).
## Do not touch (user said working)
- Pet income, eggs and monsters logic, lobby line separation, lobby speed and jump restrictions. Visual build code only.
## Still missing for the Steal an Egg visual pass
- Full src of PetFactory, MonsterFactory, GameConfig and AnimPack lines 230 to 310.
