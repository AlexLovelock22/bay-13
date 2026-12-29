# RC26 part style guide

The PC-08 plasma cannon, SG-12 twin SMG and RG-16 rail gun are the references. If a new part looks right standing next to them, it's right.

## The style: worn industrial sci-fi

Heavy equipment that has been used, repaired and repainted. Chunky and readable like Robocraft, with realistic materials.

- **Shape:** a few big, simple forms. Smooth round drums set against angular armour. Every part has one signature feature (PC-08: the four flared vents).
- **Function shows:** you can see what turns, what tilts, what holds it up and where the energy is.
- **Colour:** roughly 60% painted armour, 30% dark metal, 10% or less glow and accents.
- **Two paints:** blocks and rods are their tier's colour (`PAINT` in `build/tiers.gd`): white, cyan, pink, red, charcoal. Every other part's
  armour is the robot's one accent colour (`PALETTE` in `build/rc_grid.gd`), chosen by the player.
- **Glow means energy.** Cyan is the main colour, amber a small second one. It sits inside something (behind a cage, in a recess), never as a loose sticker.
- **Wear tells a story:** chips on edges, grime in corners, streaks running down. No random scratches everywhere.

| Material | Look | Robot's paint colour? |
|---|---|---|
| Armour | off-white paint, fairly matt | yes |
| Frame | near-black gunmetal, edges worn lighter | no |
| Steel | mid grey, shinier: bolts, pivots, pistons | no |
| Trim / rubber | almost black: gaps, seals, hoses | no |
| Hazard | yellow and black, tiny amounts | no |
| Glow | cyan, then amber | no |

## Fidelity: three reading distances

| Distance | What must read | PC-08 example |
|---|---|---|
| Across the arena (50 m) | silhouette and glow alone say what it is | fat barrel, flared vents |
| Driving camera (5-10 m) | main parts and materials | cage, drum, arms, square base |
| Building, up close (1-2 m) | bolts, panel lines, chips, markings | PC-08 text, hoses, pivot caps |

**Too little:** flat single-colour surfaces, long plain stretches, sharp edges that catch no light.
**Too much:** detail spread evenly with nowhere to rest, modelled parts smaller than about 5 mm, readable small print, glow on every panel.
**Rule of thumb:** about 70% calm surface, 30% detail, with the detail grouped where things join, move or vent.

### Numbers

| | Standard | PC-08 |
|---|---|---|
| Main forms | 5-9 | about 8 |
| Triangles, weapon | 15,000-30,000 | about 30,000 (the ceiling) |
| Triangles, plain block | under 300 | - |
| Texture sharpness | 1-1.5 mm per pixel | 1.03 mm |
| Texture size | 2K for most parts, 4K only for the biggest | 4K (about 64 MB of video memory) |
| Bevel on big edges | 3-5 mm | 3-5 mm |
| Glow materials | 2 at most | 2 |
| Frame rate at 1440p | 350 or more | 381 hangar, 502 arena, with four fitted |

Model it if it changes the outline or is bigger than about 1 cm. Otherwise put it in the texture.

## What concept art needs

**Must have**
1. The same design in three views: 3/4 front, straight side, straight top. A rear view if the back matters.
2. A clear outline on a plain background, with even lighting.
3. 5-9 main forms and one signature feature.
4. The moving parts visible, with the pivots marked.
5. Materials easy to tell apart: paint, dark metal, glow.
6. Scale. One block is 0.5 m. Weapons stand on one block and the gun must stay inside a 1.25 m radius (2 m for the rail gun).

**Not needed:** exact bolts, readable small print, backgrounds, effects, matching views down to the last detail.

**Send it back if** the views show different designs, parts float or have no support, the moving parts can't be told, or dark areas hide the shape.

### Prompt to start from

> Concept sheet of a [PART] for a robot-building vehicle combat game. Worn industrial sci-fi, chunky readable shapes, off-white
> chipped paint over dark gunmetal, small recessed [CYAN] glow with a little amber. Signature feature: [FEATURE]. Mounted on a
> heavy square base with visible pivots. One large 3/4 front view plus straight side and top views of the same design, consistent
> between views. Large calm panels, minimal small text, detail only around joints and vents. Even studio lighting, plain dark background, a few callout labels on moving parts. No scene, no effects.

## Making one

1. **Measure the limits:** mounting block, reach, hinge, muzzle.
2. **Size it from the side view**, then squash what doesn't fit. Keep the signature feature's proportions.
3. **Big forms only.** Render the concept's own angles and compare. Fix proportions before adding anything.
4. **Split it by movement:** fixed, turning, tilting. Each piece's origin goes on its pivot.
5. **Second layer:** frames, rails, clamps, hoses, pivots. Then bolts and grilles, grouped.
6. **Materials by slot name:** HULL, SHELL, FRAME, STEEL, TRIM, RUBBER, HAZARD, GLOW, AMBER.
7. **Bake the surface:** softened edges, chips, grime, panel lines, markings, and a mask for the robot's paint colour.
8. **Look at it in the game**, in white and one strong colour, at all three distances. Check it turned, tilted and at 1440p.

### The files

| Step | Plasma | SMG | Rail gun |
|---|---|---|---|
| Model (REPLACES its .blend) | `tools/make_plasma.py` | `tools/make_smg.py` | `tools/make_rail.py` |
| Markings and panel lines | `tools/plasma_markings.py` | `tools/smg_markings.py` | `tools/rail_markings.py` |
| Textures | `tools/bake_part.py -- plasma` | `tools/bake_part.py -- smg` | `tools/bake_part.py -- rail` |
| Into the game | `tools/make_parts.py` | `tools/make_parts.py` | `tools/make_parts.py` |

After editing a `.blend` by hand, run only the last two. The commands are at the top of each file. `tools/part_kit.py` has the
shared modelling tools. Both guns stand on the plasma's stand: new guns should too, with the hinge in the same place.

SG-20, the tier 5 SMG: the SG-12 with wide breathers on its sides, made by the same script (`-- smg5`). About 12,700, 2.5K texture, 1.4 mm per pixel.
SG-12, the tier 4 SMG, for comparison: about 11,000 triangles without the stand, 2K texture, 1.5 mm per pixel.
RG-16: about 32,000 without the stand, 3K texture, 1.2 mm per pixel.
SG-01, the tier 1 SMG: about 21,300 with a small stand of its own, 2K texture, 1.3 mm per pixel. `FINE` in `bake_part.py` scales its wear down.
SG-02, the tier 2 SMG: halfway between the SG-01 and SG-03. About 23,800 with its own stand, 2K texture, 1.3 mm per pixel.
SG-03, the tier 3 SMG: halfway between the SG-01 and SG-12 in every direction. About 22,500 with its own stand, 2K texture, 1.5 mm per pixel.

Big glowing areas look flat. Break them up: a thin hot line or rings with dark metal between (RG-16's coil), or a ring round a
dark middle (its muzzle).

### Building blocks

The same paint as the guns, but calmer: hundreds are seen at once. One panel line a face, bolts on about a third of blocks, no
lettering or glow. Robots must never look scrappy: no chips or scuffs on blocks at all,
and only gentle mottling. The guns stay the most worn thing on a robot. `tools/block_textures.py` draws the textures and
`build/block_paint.gdshader` puts them together; `mottling`, `grime` and `bolted` at its top set how much of each there is.

### The wheel (WH-04)

Clean paint like the blocks, but bolts, panel lines and lettering like the guns; no chips. Pads, blades, arms and plate take
the robot's colour. `tools/make_wheel.py` and `tools/wheel_markings.py` make it, then `bake_part.py -- wheel` and `make_parts.py`.

- It repeats every third of a turn, so only a third is modelled and painted: sharper textures for the same memory.
- The suspension is eight pieces that move. Its pivots are in three files that must agree: `make_wheel.py`, `make_parts.py`
  and `build/wheel_size.gd`. Everything near the block stays within that one block (0.25 m up or down).
- About 30,700 triangles for the tyre and 12,600 for the suspension, 3K texture, 1.6 mm per pixel. That's the ceiling: robots have
  four or more, and four cost about 2% of the frame rate next to the old wheel.

### The other tiers' wheels (WH-01, WH-02, WH-03 and WH-05)

The WH-04 is tier 4's. The rest are made and finished just as it is, by `tools/make_wheels.py` and `tools/wheels_markings.py` (give each the
tier), then `bake_part.py -- wheel1` and so on. Their sizes and pivots are all in `tools/wheel_tiers.py`,
and the game's own in `RCTiers.OWN` must agree.

- What says "wheel" at every tier: three curved blades round a lit hexagon hub, in a dark rim. Lower tiers are plainer, never broken or rusty.
- Each tier has more plates on its tyre (none, 3, 6, 12, 12 fangs), more light (hub, 3 strips, half the rim, all of it, and the tyre's split),
  a steeper tread and more suspension (one bar, two, then A-shaped arms, then two springs and a cover).
- Tiers 1 and 2 are 2 x 2 x 3 blocks, tier 3 is 3 x 3 x 3, and 4 and 5 are 3 x 3 x 4, the last number being out from the robot.
- Tier 1 has no upper arm.

### The hoverblade (HB-04)

Finished like the wheel: clean paint, with bolts, lettering and hazard stripes. `tools/make_hover.py` and `tools/hover_markings.py`
make it, then `bake_part.py -- hover` and `make_parts.py`.

- Only a quarter of the ring, one lobe, the bracket and a third of the rotor are modelled and painted.
- The disc sits 6 cm in front of the middle of its space to leave room for the bracket. That number is in `make_hover.py`,
  `make_parts.py`, `hover_markings.py` and `HOVER_PIVOT` in `build/models.gd`.
- The plasma between the blades is `build/plasma_swirl.gdshader`. It and the lights brighten as the blades work harder.
- About 28,000 triangles, 2K texture, 1.5 mm per pixel.

It's tier 4's. The others are made by `tools/make_hovers.py` and `tools/hovers_markings.py`, in the same kind of shares:

- HB-01, HB-02 and HB-03, tiers 1 to 3, are two blocks across instead of three, and in line with the block they're on, so they go side by side
  every two blocks. They gain covers, lit rims, pods, louvres and blades as they go up: 10,400, 18,200 and 23,500 triangles, 1K and 1.5K textures.
- HB-05, tier 5, is as big as the HB-04: a split nose, fins swept back, breathers and two lit rims, and two rotors that turn opposite ways.
  About 38,000, 2.5K texture.
- Their sizes and the middles of their discs are in `RCTiers.OWN` (`pad` and `pivot`). A disc's middle is also in `make_hovers.py`, `hovers_markings.py` and `make_parts.py`.

### The thrusters (VT-01 to VT-05)

`tools/make_thrusters.py` makes them all (give it the tier), then `tools/thrusters_markings.py`, `bake_part.py -- thruster1` and so on, and `make_parts.py`.
After that run `tools/bake_shapes.gd`, for the room they take up. `tools/make_thruster_sounds.py` makes their roar.

- A wedge with its corners cut off, corner up: neither square nor round. Its mouth sweeps back, and the lower lip's out in front.
- Every tier has the same proportions, near enough twice as long as it's wide and high with its fins open: 1.8 blocks long, then 2.5, 3.1, 3.7 and 4.6.
- Each tier's made differently, not just bigger. VT-01 is a closed pod. VT-02 is in two halves with the works showing between them. VT-03 has scoops along its lower
  corners and a crest. VT-04 has armour standing off its sides and an air intake on its back. VT-05 is the VT-04 again, with its fins stacked in two layers and lit between.
- The mount's the same size on all of them, as it goes on one block.
- Three triangular fins round the nozzle, one of them on top. They're nearly shut at rest and open with speed (`FINS_SHUT` and `FINS_OPEN` in `build/models.gd`).
- Three pieces: the body, the nozzle, which swings, and one fin, drawn three times. Where they go is in `make_parts.py`, and in `THRUSTERS` in `build/models.gd` (tiers 4 and 5)
  or `RCTiers.OWN` (the rest). `make_thrusters.py` says what the numbers are.
- The exhaust is the bright end: the mouth's lit slots are dimmer, so you can tell which way it pushes. The flame is `build/thruster_flame.gdshader`, on a mesh made in `build/models.gd`.
- 7,000 to 11,300 triangles before slimming. The PC-08 wedge and baby thrusters they replaced are still in `art/`, but the game doesn't use them.

### The walker legs (WL-03, WL-04 and WL-05)

`tools/make_leg.py` (give it the tier) and `tools/leg_markings.py` make them, then `bake_part.py -- leg3`, `leg`, which is tier 4's, or `leg5`, and
`make_parts.py`. How long each is and where its joints are is in `tools/leg_rig.py`, and again in `RCLegSize`, for the game: they have to agree.

- They all share tier 4's mount, which fits one cell. From there on they're thicker as well as longer: 1.5, 1.9 and 2.2 times as thick as they're drawn.
- The WL-03 is weaker, not plainer: three toes, and its shin's bare below the knee's guard, with two rods beside it.
- The WL-05 reaches a block further out than the WL-04, and stands planted: two struts side by side, a second layer of armour, a kneecap with an amber
  light, a lit ring at the ankle and a collar over longer, broader toes. Longer, rather than fatter, is what keeps it from looking chunky.
- About 18,700, 19,600 and 24,000 triangles. 4K textures, 3K for tier 3.

### The aerorods (PC-08)

`tools/make_rod.py` and `tools/rod_markings.py` make them, then `bake_part.py -- rod` and `make_parts.py`.

- Straight ones 2, 3 and 4 blocks long, and an elbow: a quarter circle through 3 x 3 blocks. Exact lengths, end plates included.
- The end plates are only a quarter of a block deep, so even the short one is mostly rod. Every rod shares the same one.
- Robots can carry dozens, so the light strip is thin and much dimmer than a gun's.
- About 1,700 triangles, the elbow 2,500. One 2K texture for all four, 2.2 mm per pixel.

### The nano healers (NH-03, NH-04 and NH-05)

Worn like the other guns. `tools/make_nano.py` (give it the tier) and `tools/nano_markings.py` make them, then `bake_part.py -- nano3`, `nano4` or
`nano`, which is tier 5's, and `make_parts.py`. `tools/make_nano_sounds.py` makes their sounds.

- The flared vanes round the emitter and what it heals with on its back are what you know it by. Tiers 4 and 5 stand on the plasma's stand, tier 3 on its SMG's.
- Lower tiers are weaker, not plainer: they keep every panel and grille. The NH-04 is the NH-05 without its feeds, 6% smaller. The NH-03 is 15% smaller, with two
  vanes, top and bottom, one row of lit coils and two canisters for a tank.
- Its barrel cage, toothed collar, grilles and flared rear blades are the plasma cannon's, so they look like one maker's.
- The tank's light shows through slits at the back only, the side you see driving. Never a pair of windows in front.
- Two pieces: the body, and the turbine at the back, which spins up as it heals. `FAN` in `build/models.gd` is where it goes.
- Its lights brighten as it heals (`build/nano.gd`). BRONZE is dark heat-stained metal: coils and exhausts only.
- About 30,500 triangles without the stand, 26,700 and 24,200 for tiers 4 and 3. 3K textures, 2.5K for tier 3.

**What made the first version look like a cartoon:** two windows in front that read as eyes, big flat glowing areas, large bright
orange parts, smooth fat pipes, blank panels, and clean paint. Check a new gun for all six next to the others.

## Known weak spots

- Black markings are hard to read on dark or strong paint colours.
- The coils look nearly flat white-cyan from a distance; they need more variation in brightness.
- 30,000 triangles and a 4K texture are fine for one weapon type, but shouldn't be the norm.

### The hangar (Bay 13, `bay13.tscn`)

The guns' materials at wall size, calmer: big plain panels, with detail grouped round the doors, vents and struts. Lit mostly cool from
above, amber lamps on the struts. The game starts here.

- Six pieces: wide bay, door bay, strut, window end, blast door end and half the ceiling, each with its own textures (3-12 mm per
  pixel, 3K-6K), plus a fine grain over all of them (`hangar/detail.png`, in `hangar/wall.gdshader`). About 103,000 triangles.
- The struts follow h4's pillars: a narrow spine that kicks out at 45 degrees, with curved shoulders angled back beside it.
- Grey and low in contrast: nothing is near black or near white, so the robot and the lamps stand out. AgX tonemapping.
- The floor (`hangar/floor.gdshader`) mirrors the room, sharper where it's damp. `shine` and `blur` set how much. Its tiles, painted
  markings and stains are all drawn by `tools/floor_textures.py`.
- `tools/make_hangar.py` (REPLACES `art/hangar.blend`), then `bake_hangar.py` (4 minutes; name pieces after `--` to do only those)
  and `place_hangar.py`, which sets out the room. After a hand edit to the .blend, run only the last two.
- After any change to the room or its lights: open `bay13.tscn`, select Lightmap and press Bake Lightmaps (about 10 seconds).

### The bridges (PC-08 Canyon class)

The river map's bridges, from the concept sheet of a deck module on its foundation pylon. Their paint is between the hangar's and
the guns': off-white over near-black, worn at the edges, stained by the river at the footing.

- Six pieces: span, link, pier head, column, footing and bank end. A span only goes over a pier, with plain 12 m links between, so piers
  are about 60 m apart. The column slides into the footing, so piers of any height need no stretching.
- `tools/make_bridge.py` (REPLACES `art/bridge.blend`), then `bake_bridge.py` and `export_bridge.py`. `build/bridges.gd` lays them along
  gentle curves and makes what robots bump into: its sizes have to agree with `make_bridge.py`.
- They're modelled straight, and `maps/bridge/bend.gdshaderinc` bends them, so they need corners every 3 m or so (BENDS in
  `make_bridge.py`), and no simpler versions for far off, which would lose them. Every material on them has to include it.
- The ground is shaped to meet the roads when the map's built, so after moving a bridge (LINES in `build/bridges.gd`) run `Update map.bat`.
- All but the end are the same turned half round, so only half of each is painted.
- A span is about 29,000 triangles, a link 6,000 and a pier 30,000. 3K-4K textures, 8-18 mm per pixel.

### The wreck (the breaker's yard's freighter)

"The Long Patience", cut in two across the river. Its paint is ochre over near-black, faded, and rusty from its plates' edges in; each
slice has one thing to look at (a torn-off mount, a missing plate, a radiator) and is plain round it.

- 11 m slices go end to end, any outside on either side of any of them: only half of each is made, and turned round for the other.
- `tools/make_wreck.py` (REPLACES `art/wreck.blend`) makes the plain slices and the torn end, `make_wreck_parts.py` (REPLACES
  `art/wreck_parts.blend`) the ones with a door, an open roof or a hole, the end frame, and every ramp, deck, wall, trestle and lamp. Then
  `bake_wreck.py` and `export_wreck.py`, on each. WRECK_SIZE=2048 paints a quick one to try.
- `build/wreck.gd` puts them together and makes what robots bump into, in plain boxes: its sizes have to agree with both.
  `build/yard.gd` says what goes where. Smaller parts can be stretched a little.
- `make_engine.py` (REPLACES `art/wreck_engine.blend`) makes the broken-off engines, for `RCWreck.engines()`: the hull whole, and one bell that's
  put in seven times, in three sizes. Those are in both files (ENGINES and BELLS), and have to agree.
  Their sparks and smoke are `build/faults.gd`: how often is at its top.
- `make_bow.py` (REPLACES `art/wreck_bow.blend`) makes the cut-off bow, for `RCWreck.bow()`. Its front is flat facets, plated by `armour()`: give it
  points whose sides come out flat, or it's a mess of triangles.
- `make_crane.py` (REPLACES `art/wreck_crane.blend`) makes the gantry crane, for `RCWreck.crane()`: a leg, a tower's braces, 10 m of beam and so on,
  each used several times and all painted as one.
- `make_cargo.py` (REPLACES `art/wreck_cargo.blend`) makes what's left of the ship's cargo, for `RCWreck.cargo()`. Blue-grey and off-white, so it
  stands out from her yellow. Where each goes is `CARGO` in `build/yard.gd`: run `tools/note_wreck.gd` after moving any.
- Pieces are baked one by one, so the shade where parts meet the hull is a 3D texture, `maps/wreck/nooks.png`. After moving anything in
  `_wreck` in `build/yard.gd`, run `tools/note_wreck.gd` and `tools/shade_wreck.py`, or the old shade stays behind.
- After baking new pictures for it or the props, or adding a piece, run `tools/note_colours.gd` (12 seconds): it's how the dust that shots
  knock off things knows its colour.
- Bots drive fast and swing wide in the hold: no legs near its middle lane, and nothing low to get wedged under.
- 4K-6K textures, 7-16 mm per pixel.

### The other tiers' plasma cannons (PC-01, PC-02, PC-03 and PC-12)

The PC-08 is tier 4's. `tools/make_plasmas.py` makes tiers 1 to 3 (give it the tier) and `tools/make_plasma.py -- plasma5` tier 5's. Then `tools/plasma_markings.py` with
the tier, and `bake_part.py -- plasma1` and so on.

- What says "plasma" at every tier: lit coils in a dark cage, a round drum with its name on, and four flared vents. Lower tiers have fewer and smaller of everything else.
- Only the gun is each tier's own. It stands on its tier's SMG's stand, so they swing in the same room and share its textures.
- The PC-12 is the PC-08 with a glowing cell strapped to each side. A gun's tier 5 is its tier 4 with one thing bolted on, and its barrel left alone: the SG-20's is its breathers.

### The other tiers' rail guns (RG-02, RG-03 and RG-20)

The RG-16 is tier 4's, and there's no tier 1. `tools/make_rails.py` makes tiers 2 and 3 (give it the tier) and `tools/make_rail.py -- rail5` tier 5's. Then
`tools/rails_markings.py`, or `tools/rail_markings.py 5`, and `bake_part.py -- rail2` and so on.

- `LONGER` in both scripts is how much was added to the barrels, one block. They got more coils, teeth and ribs along them at the same spacing: nothing's stretched.
- What says "rail gun" at every tier: four long rails round a lit coil, a sight on top, and capacitors hanging off its sides: two, three, then four of them.
- The RG-02 has no fins and the RG-03 one short pair. Both stand on their tier's SMG's stand.
- The RG-20 is the RG-16 with a second row of capacitors over the first.

## The tesla blades (TB-16 and TB-20)

- A ram weapon: a coil in a housing, with an arm out to each side and three arcs between them. White and dark armour, yellow ticks and blue lights like the guns, and copper only on the coil.
- 4.8 m wide and 2.9 m long, but only one block thick, so they stack. `tools/make_tesla.py` gives its sizes at half that and `grow()` doubles them. About 32,000 triangles, 4K texture, 1.8 mm per pixel.
- `tools/make_tesla.py` makes `art/tesla.blend`, `tools/tesla_markings.py` its lettering, and `tools/bake_part.py` its paint. Then `tools/make_parts.py` and `tools/slim_parts.py` put it in the game.
- That's tier 5's. Tier 4's TB-16 is the same without the middle emitter, on arms 56 cm shorter: `make_tesla.py -- 4` makes `art/tesla4.blend`, and `tools/export_tesla4.py` puts it in the game. How it differs is `blade` in `RCTiers.OWN`.
- The arcs aren't in the model. `RCModels._arc_mesh()` makes them and `build/tesla_arc.gdshader` moves them. If the arms change shape, change `RCModels.ARCS` and `ARC_HALF`, the `THICK` and `HALF` in the shader, `RCGrid.TESLA_ROOM`, the shapes in `RCGrid.hulls()` and `RCRobot._add_blade()`, and the probes in `build/blades.gd` to match.
- The lightning that runs over a robot it bites is `build/surge.gd` and `build/surge.gdshader`. It's mixed over the paint, not added to it, or it wouldn't show on white blocks.
- Thin threads in the bay, thick streams when driving, and a flare with sparks when it bites. Red on an enemy.
- `tools/make_tesla_sounds.py` makes its hum and its four hits. The hum has to be set to loop in its import settings.
