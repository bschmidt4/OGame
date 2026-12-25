# Handover

Written 25 December 2026, when work moved from a cloud session (no graphics card) to the owner's own computer
(Windows, RTX 5070 Ti, Godot 4.8). `README.md` explains how the game is built, run and tested; this file holds what
it doesn't: what the owner wants, what is unfinished, what is known to be wrong, and what was learned.
Delete this file once its open points are dealt with.

## What the owner is making

An open-world multiplayer survival game mixing Rust, No Man's Sky, Valheim and Breath of the Wild: one infinite,
shared, procedurally generated world, one server per region, no seams between them, and no separate worlds.

What the owner has asked for, and what still holds:

- "Before implementing something, research the best way to do it; remember the focus is AAA quality."
- **Newest, and it replaces the old wish for "hyper realistic" models:** everything is "too realistic"; make it stylized, in the
  manner of Breath of the Wild, with premade assets where they fit (never Nintendo's own). A first sample of the new look was
  approved on 25 December 2026. Today's player models stay as they are; only the light on them changed.
- Foes should be common fantasy ones: skeletons, giants, cyclops, ancient soldiers. No glider for now. Grass stays this dense,
  bends the way people move, and sways without jitter.
- No crosshair, a camera that is not rigid, and the best character animation we can get.
- The look and the movement sit beside Breath of the Wild without copying it. The climbing towers went for that reason.
- Keep improving the land and its visual quality, and check the work (audit) as part of every round.
- Players begin with nothing but underwear. People are adults, and always at least in plain linen underwear.
- They like to see pictures of the result, and prefer short, plain reports. Say honestly what is not done.

Photographs and film are for reference only and are never shipped. What ships must be CC0, or CC BY with the credit its
licence asks for in `README.md`.

## The five requests of this round

| Asked for | State |
|---|---|
| Wolf with smooth, natural movement, like real wolves | Done, and tested by `tests/gait.gd`. Deer, boar, mirejaw and Rimefang share it. |
| No more towers | Done. Stone circles ("waystones") carry fast travel, and old saves are read. |
| Extremely dense grass, with culling and LOD | Working. **Speed on a real card has never been measured.** |
| Smaller, denser, truer leaves | Working. Needs a critical look, near and far. |
| Buildings as detailed as Breath of the Wild | Player-built pieces: done. **The world's own buildings: not started.** |

These were built separately and merged just before this handover. Each was looked at in its own copy; **the merged
game has not yet been looked at in a picture.**

## Do first

1. Pull, then import once: `godot --headless --path . --import`.
2. Look at the merged game (`tests/look.gd`, scenes `meadow,forest,base,room1,ruins,abbey,stones,way`), on the real card.
3. Measure it. `tests/speed.gd` walks and looks about at each picture quality, and prints lines starting `SPEED`.
   Run each `--levels` value as its own process (ray tracing keeps its geometry from the start), with other games closed:
   `godot --path . --resolution 1920x1080 -s tests/speed.gd -- --out DIR --scenes meadow,forest,base --levels 2`
   For a "before", check out `a17afc3` in a separate worktree and copy `tests/speed.gd` into it.
   Decide with the owner what frame rate to aim for.
4. Run `tests/edges.gd` (shaders) and `tests/rays.gd` (ray tracing). They have not been run on the merged code. `rays.gd`
   and the traced look matter most, as nothing here has ever run on a real ray tracing card.
5. Run the tests, then play for ten minutes. On the merged code all fifteen suites in `tests/run.sh` last passed on the
   cloud machine, though not in one run: unit and play needed a fix first, and host failed once on a very busy machine
   (the game took too long to open) and passed when run again.

## Then: the world's buildings

Ruins, abbey, great wall, court, painted doors, vaults and enemy camps now wear the new sheets (`Site._built`), with drawn block
joints. The ruins are laid in real blocks (`client/blockwork.gd`, on a worker thread); all else is still plain boxes. The new materials and part-laying code were made to be reused here: `client/mason.gd`
(`Mason.surface()`, blocks, boards, simpler versions for further off) and `client/shaders/surface.gdshaderinc`.

- `shared/landmark_gen.gd` and `shared/arena_gen.gd` return plain boxes which the servers also use for collision.
  Don't move or resize them. Put the richness in the client (`client/site.gd`, or a file beside it): coursed blocks
  with worn edges, stepped broken tops, corner stones, plinths, column drums and capitals, arch stones, rubble at the
  foot of walls, paving with grass in the joints, roots, cloth, lashings. Seed it from the landmark.
- Vault insides need it as much as the outsides. Puzzles must stay easy to read.
- `Site.setup` must not stall the frame: build on worker threads, or over several frames.
- The abbey's spire and the great wall's gate towers may stay; they are ordinary architecture.

## Known faults

**Grass** (`client/sward.gd`, `client/veil.gd`, `client/gpu/sward_*.glsl`)
- Looking straight down, some of it reads as flat leafy shapes. The last change made loose blades finer; not re-judged.
- It was proved that hiding grass behind things changes no pixel, still and moving. In the test views 74 to 83 of
  every 100 blades within reach are skipped. Ultra quality and ray tracing with the new grass were not checked.
- The compatibility renderer fails to compile `leaf.gdshader`. The game targets Forward+, so this only matters for a fallback.

**Trees** (`tools/leaves.gd`, `tools/sprig.gd`, `tools/arbor.gd`, `tools/trees.gd`, `client/grove.gd`)
- From a distance the maple's leaves still gather into clumps. Some twigs look smeared when seen edge-on.
- `tools/leaves.gd` repaints the leaves, `tools/trees.gd` regrows the trees. Run the second after touching
  `Foliage.STEPS`, `LATE` or `shown`; `leaf.gdshader` repeats the numbers in `shown`.

**Animals** (`client/gait.gd`, `client/creature.gd`)
- The mirejaw slips in tight turns and on slopes. The test leaves those cases out for it.
- `animate()` costs about twice what it did (83 to 96 µs a wolf). Feeling for the ground less often should more than
  pay for that, but it was not profiled in the running game.
- No sitting or lying down to rest. The neck ruff has no spring of its own. The grazing deer's muzzle stops just short of the grass.

**Wolf model** (`tools/art/beasts.py`): fur on the forehead coarser than real, ruff too thin, mouth corner breaks up from
the side, no whiskers. It is heavy: about 80,000 triangles of body and 248,000 of fur close up.

**People** (`tools/art/people.py` and friends): skin shows where the jerkin should have shirt sleeves, freckles fall in a
grid, the man's trousers sit low, cloth is
sewn between the legs of trousers, greaves and boots (`tools/art/garments.py`), scalp shows through the fringe, one nostril is too bright.

**Buildings**: worn plaster repeated visibly across inside walls. It looked better in the last pictures; check a big room.

**Longer standing**: traffic is not encrypted; login names can be squatted; servers don't check round stonework; fall
damage is reported by the client; people and creatures are missing from traced reflections; shafts of light in fog
lose fixed shadows when tracing. Fixes with no test yet: regrown trees, unloaded ground, opening advice, gamepad.

## After that

1. Deer, boar, mirejaw and the bosses (warden and Rimefang) still have the older, simpler models.
   Give them, and the wolf, bold simple shapes, flat colours and fur in clumps, to suit the new style.
   Still to restyle: trees other than oaks, undergrowth, water, clouds, foes, buildings, props, snow and ice cliffs.
2. Fix the people's faults above.
3. Film the trailer again with the new models (`tests/trailer.gd`, then `tools/trailer.py`). This was promised.

## Things worth knowing

- **Remaking people and the wolf** needs `pip install bpy scipy scikit-image pillow` (Blender as a module) and the CC0
  "Human Base Meshes" from Blender Studio; see `tools/art/common.py`. The half-made files and the reference photos stayed
  behind in the cloud. Everything the game itself loads is in the repository.
- `tools/art/pack.gd` turns the sculpts into `client/people/*.res`. Rebuild a model before packing it, or body and bones disagree.
- `tests/run.sh` is a bash script (Git Bash on Windows): `GODOT=/path/to/godot tests/run.sh`. It uses fixed ports, so close
  any running world first. The cloud machine was Linux; the tests have not been run on Windows as far as I know.
- Tests that need a window: `look`, `speed`, `zoo` (animals), `cast` (people), `grove` (one tree), `pieces` (building
  parts), `sward` (grass counts and proof), `edges`, `rays`, `bout`, `creator`, `shots`, `trailer`.
- There is no lint script in the repository. After importing, check each entry script with
  `godot --headless --path . --check-only -s tests/NAME.gd` (also `main.gd` and the `tools/*.gd`) and look for `Parse Error` and `SHADER ERROR`.
- `:=` can't take its type from a Dictionary value, and fails to parse. Write `var x: float = d.x`.
- `return` is not allowed in a shader's `light()`. Godot doesn't notice a changed `.glslinc`: delete the matching
  `.godot/imported/*.glsl-*` files and import again.
- Building pieces get their mesh a frame or two after they are placed (`WorldView._dress`), so nothing may read it at once.
- Importing on Windows marks some `.import` files as changed. That is line endings and defaults; leave them out of commits.

## Working rules

- All work is on the branch `claude/elegant-wozniak-qb1b10`; `main` is moved up to it when the owner says so. No pull request unless the owner asks.
- Keep the owner's personal details out of commits, files and requests to other services.
- Check the scripts, run the unit tests and whatever covers the change before every commit, and report failures as they are.
