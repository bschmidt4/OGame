# OGame

One endless, shared, procedurally generated survival world, built in Godot 4.8.
There are no separate servers to pick from. Each 512 m region runs on its own server
process, and players walk between them without a loading screen.

## Play

1. Install [Godot 4.8](https://godotengine.org/download) (the standard build, not .NET).
2. In Godot, import this folder and press **F5**.
3. Type a name, make **Your character**, and choose **Start a world on this computer**.

To play with others, one person hosts and everyone else enters that computer's address:

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . -- --coordinator
```

Players need to reach UDP port 7700 (sign-in, chat) and 7710 to 8109 (regions).
Port 7701 is for the servers only and listens on localhost.

### Controls

| | |
|---|---|
| WASD, mouse | move, look |
| Shift / Space | sprint / jump |
| walk into a wall | climb it: Space leaps, C lets go |
| C or Ctrl | roll: nothing can hurt you for most of it |
| Left mouse | strike, chop, mine; hold to keep going |
| Right mouse | heavy blow: slow, twice the harm, and it shakes a great foe's footing. Either button in the air strikes as you land |
| T or middle mouse | lock your eyes on a creature or person |
| H | eat the best food for your wounds |
| E | use: puzzles, chests, beds, plants, waystones |
| Q | next tool or weapon |
| Tab / M | satchel, clothes and crafting / map (click a ringed stone circle to travel) |
| B | build: click places, wheel chooses, R turns, X demolishes, F strengthens or mends |
| Enter | chat. `/found NAME`, `/invite PLAYER`, `/join ALLIANCE`, `/leave`, `/kick PLAYER`, `/a TEXT`, `/who` |
| G / Esc | picture quality (low, medium, high, ultra) / settings, and leaving the world |
| Gamepad | sticks move and look, right trigger strikes, left trigger strikes heavily, right stick click locks on, A jump, B roll or let go, X use, Y satchel, up eats, bumpers change tool and build |

## What is in the world

- **Land** in nine biomes: meadow, forest, autumn hills, snow, dune desert with red mesas,
  volcanic ground with lakes of fire, a twilight hollow of glowing plants, drowned fens of moss-hung
  cypress, and terraced hills under cherry and bamboo. Between them run cliffs, plateaus and eroded mountain ranges. It is a pure function of the seed, so it has no
  edge and takes no storage.
- **Rivers** rise in the hills, drop over cliffs as waterfalls, fill lakes and run to the sea. The
  current carries swimmers along.
- **Landmarks**, each generated from its own seed: vaults (dungeons of locked rooms), ruined
  abbeys, great walls, painted doors in the rock, stone circles, ruins and enemy
  camps. Every puzzle is built so it can be solved.
- **Waystones**: in every stone circle leans one carved stone. Lay a hand on it and it remembers you: pale
  lichen fills its spirals, and from the map you can travel to any circle that knows you, however far. The
  map shows the regions you have walked, and the land just round each circle that knows you.
- **Great foes** wait in two kinds of place: Orrin, Warden of the Drowned Sun, in a ruined court under a
  gilded ring, and Vharn the Rimefang among the bones of something larger. Walk through the mist and
  they wake. Each has about ten moves, held back now and then to catch an early roll, strung together
  while you stay close, and new ones from half strength. Low waves can be jumped. Hits wear down a
  foe's balance, heavy and falling ones most. When it kneels, your next blow does over three times the
  harm. Rest at the ember outside first, and you wake there if you fall. More people make it stronger, and
  everyone who fought shares what it drops: the makings of a blade or a glaive of its own.
- **Survival**: you wake with nothing but your underwear. Pull flax and shrubs for fibre, strike
  trees for wood, and make the rest. Hunger, cold, lava, tool wear and wildlife all bite.
- **Weather** drifts over the world in fronts and is the same for everyone: rain, thunderstorms, snow
  on high ground, sandstorms in the desert. Rain soaks and chills people and puts out fires in the
  open, so cook under a roof, or wear a resin cape.
- **Fishing**: hold a rod, strike at open water, and strike again when the float goes under. Fish bite
  sooner in rain and in low light.
- **Poison**: a mirejaw's bite keeps hurting and stops wounds mending. A tonic of bitterroot, which
  grows where mirejaws live, cures it and keeps it off for four minutes.
- **Creatures**: deer, boar and wolves roam the land; mirejaws lie in fen pools with only their eyes
  showing; skeletons haunt the burial grounds of old ruins
  and sit at the fires of giants and cyclopes; the dead soldiers of a forgotten legion still guard the vaults. Every blow is announced by a pose, a sound and lit eyes, and is aimed when it starts, so
  step aside or back. A solid hit breaks a wind-up, though not twice in a row.
- **Clothes** go on five parts of the body: flax by hand, hide and iron at a workbench. Each adds
  warmth, and armour that takes up to half off a blow. Everyone sees what you wear.
- **Death** leaves everything you had where you fell, clothes included. Go back for
  the pack before someone else finds it.
- **Bases**: snap-together pieces that need support, doors only your alliance can open, storage, beds
  and claim totems. Wood can be strengthened with stone (3x) and then iron (8x), and mended once
  nobody has struck it for 30 seconds. Unclaimed buildings decay in three days. Walls and shut doors
  keep creatures out.
- **Raids**: axes get through wood and picks through stone, slowly and at a cost in tools. Iron only
  gives way to **blast kegs**, made from ancient shards out of vaults. A keg burns for 8 seconds, and
  anyone who reaches it can smash it. What stands behind a wall is safe until the wall is gone. The
  owners are told when their home is attacked. Once they have all been away for 15 minutes it takes about
  a third of the harm, so a night's sleep doesn't cost a home. A claim nobody returns to for 30 days
  lapses.
- **People** choose their build, face, hair, beard, marks and colour in the character creator. The
  world keeps it and everyone sees it. Change it at the title screen whenever you like.
- **Alliances** share claims, storage, chat and map positions, and can't hurt each other.
- **History**: the first player into a region is recorded there for good.

## How it works

```
             coordinator  (accounts, alliances, who owns whom, starts regions)
            /     |     \
     region 0,0  1,0  2,0 ...   one process per 512 m, started on approach, stopped when idle
            \     |     /
              client             linked to every region within 175 m at once
```

- **Crossing a border.** The client links to the next region before reaching it. The old server
  gives the character to the coordinator, which raises the character's *epoch* number and hands
  it to the new server. Old epochs are refused, so a character can't exist twice.
- **Reaching over a border.** Your own server checks and charges you, the target's server
  changes the world, and the result returns to whichever server owns you by then.
- **Walls hold.** Servers check every step, blow and touch against what players built and against the
  stonework and gates of landmarks (`shared/building.gd`, `shared/stonework.gd`), so a changed client
  can't walk through them. When reports go missing, a step is allowed if there was a way round.
- **Fair fights.** `shared/bosses.gd` holds every move as numbers. The server judges blows by them and
  the client poses the body by them, so the blade you see is the one that counts. Blows are judged 0.15 s
  after they fall, by when you have seen them and your roll has arrived.
- **Crashes.** Regions and characters save every 5 seconds. If a region dies, the coordinator
  starts it again and returns its players.

| Folder | |
|---|---|
| `shared/` | world generator, landmarks and puzzles, items, building rules, networking |
| `server/` | `coordinator.gd`, `region_server.gd`, and `boss_mind.gd`: how great foes think |
| `client/` | rendering, movement, HUD. Most models, and all shaders and sounds, are made in code; what others made for us is [credited below](#how-it-looks) |
| `tests/` | see below |

## How it looks

Most of it is modelled, painted and shaded in code. Most trees, the bushes, the rocks, how people move, and sixteen sheets of
wood, stone and iron start from the work of others, credited below.

- **Terrain**: noise shaped into hills, sheer steps and ranges, then cut by branching gullies
  that follow the slope (`_erode` in `shared/world_gen.gd`). Rock, strata, ice, moss and sand
  ripples are drawn per pixel in `client/shaders/ground.gdshader`.
- **Rivers** (`shared/rivers.gd`): the world is a lattice of basins, each draining to its steepest lower
  neighbour. Levels only ever fall, so any server can work out its own stretch without the rest.
- **Rock**: `tools/rock.gd` carves the texture on cliffs and boulders into `client/textures/`.
- **Stone circles**: `tools/megaliths.gd` carves the standing stones, the packing stones round their feet and
  the pecked signs into `client/stones/`, after photographs of Callanish, Castlerigg, Newgrange and Kilmartin.
  `client/megalith.gd` stands them, and `client/shaders/megalith.gdshader` paints grain, lichen, moss and signs.
- **Buildings**: `client/pieces.gd` puts up what players build as a joiner, a mason or a smith would, stone by
  stone and board by board. Pieces look at their neighbours: walls share posts, courses are bonded into the next
  wall, a room is finished differently from the weather side. `client/mason.gd` lays the parts and makes their simpler
  versions for further off; use it, or `Mason.surface()`, for anything else that is built.
  `client/shaders/surface.gdshaderinc` adds worn edges, dirt, rain streaks, moss and rust, so no two walls match.
- **People**: `tools/people.gd` describes two bodies, their hair and every garment as smoothly
  blended shapes. `tools/bake.gd` turns them into skinned meshes in `client/people/`, and
  `client/avatar.gd` moves them: feet planted at the speed of the land, knees and hips solved to
  meet the floor, springs for landings, hair and cloak. A player's looks follow from their account.
- **Animals** (`client/gait.gd`, `client/creature.gd`): a paw that is down stays pinned to its spot, and one in
  the air heads for where the body will need it. Which foot moves when, and how long a stride is, come from
  measured dogs (Maes and others 2008) at every speed, so walk, trot and gallop run into each other. The trunk
  rides on whichever legs bear it, the head stays level, and tail and ears trail on springs. Wolves set the
  hind foot in the print of the fore, stalk low, and gather before they spring. Each paw feels for the ground once a step.
- **Trees**: most are premade, and fitted by `tools/adopt.gd` (see below). Palms, bamboo and snags are grown by
  `tools/trees.gd` (`tools/arbor.gd`), with twigs that `tools/leaves.gd` paints leaf by leaf. A tree far
  off has shed most of its twigs one by one while the rest grew (`leaf.gdshader`), so that its five meshes
  (`client/grove.gd`) change places unseen. The results are kept in `client/textures/` and `client/trees/`.
- **Style**: flat colours, and light that falls in a few clear steps with cool shade (`cel()` in `sunlight.gdshaderinc`).
- **Trodden grass** (`client/wake.gd`): whatever moves pushes a small picture of the ground around you, blades lean the
  way it went, and it springs back over about four seconds.
- **Undergrowth**: flowers, ferns, reeds and lilies on leaf cards (`client/foliage.gd`).
- **Grass** (`client/sward.gd`, `client/gpu/sward_*.glsl`): the graphics card grows it afresh every frame. It holds
  17 bytes of soil for every square metre within reach, and picks from it the tufts that are on the screen
  and not hidden behind a hill, a wall or other grass, going by a pyramid of the last frame's depths
  (`client/veil.gd`). Near your feet about 900 blades stand on a square metre. Further off three
  of every four sink away each time the distance doubles, and the rest widen to cover as much. Past the last of them
  the ground takes over their colour and sheen. The picture quality sets how thick and how far: 120 m on low,
  165 m on high. Where there are no compute shaders, thinner patches are laid out once instead.
- **Light**: `client/daylight.gd` tints sky, haze and ambient light for the hour and the land
  you stand in. `client/air.gd` adds pollen, snow, blown sand, embers, fireflies and mist.
- **Clouds** (`client/clouds.gd`, `client/gpu/`): a layer of real volume, marched by compute shaders into
  a map of the sky a few tiles a frame. The same clouds shade the ground.
- **Ray tracing** (`client/rays.gd`, `client/gpu/rays_*.glsl`): on cards that can, land, trees and
  buildings cast traced soft shadows, bounce their colour onto what is near, and show in water and rain
  pools. Settings offer it only where it works. People and creatures still use shadow maps, and
  don't show in reflections.
- **Changing the land**: raise `TERRAIN` in `shared/cfg.gd`. A world saved on older land is
  moved aside, never deleted, and a new one begins.
- **Changing what a character is saved with**: `Store.renew` in `shared/store.gd` brings older ones up to date.

Preview places without starting a server:

```bash
godot --path . -s tests/look.gd -- --out /tmp --scenes meadow,cliff,mesa,snow,fall,stream,lake,valley,abbey,stones,way,fen,blossom,steps,base,door0,room1
```

After changing `tools/megaliths.gd`, carve again:

```bash
godot --headless --path . -s tools/megaliths.gd
```

After changing `tools/people.gd` or `tools/beasts.gd`, bake again (allow a good few minutes; `--only` takes parts of the work):

```bash
godot --headless --path . -s tools/bake.gd
```

After changing how twigs are painted, or how trees grow (the first takes some minutes, the second seconds):

```bash
godot --headless --path . -s tools/leaves.gd   # -- --only ivy,palm
godot --headless --path . -s tools/trees.gd    # palms, bamboo and snags
```

See one tree close up, or as it looks from afar:

```bash
godot --path . -s tests/grove.gd -- --kind oak#0 --out /tmp/oak.png --from 0,1.7,12 --away 0
```

Oaks, maples, pines, willows and cherries are from the [Stylized Trees Pack](https://elijahcobden.itch.io/stylized-trees-pack) by **ElijahCobden**, licensed
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). We changed them: scaled, trunks made stouter, recoloured and given our own bark, crowns recoloured
and shaded anew, the leaf pictures turned grey, and lighter copies made for the distance. Bushes, rocks and boulders are from the
[Stylized Nature MegaKit](https://quaternius.itch.io/stylized-nature-megakit) by [Quaternius](https://quaternius.com) (CC0);
the bushes wear the oak leaf picture from the Stylized Trees Pack (CC BY 4.0).
`tools/adopt.gd` fits both to the game; the command is at the top of that script.

How people move comes from CC0 clips: Universal Animation Library 1 and 2 by [Quaternius](https://quaternius.com) and
[Mesh2Motion](https://mesh2motion.org). `tools/moves.gd` fits them to our skeleton and writes `client/people/moves.res`;
`client/avatar.gd` plays them. The command is at the top of that script.

The sheets on buildings are painted by a script over CC0 scans from [Poly Haven](https://polyhaven.com) (rough_wood,
medieval_blocks_05, thatch_roof_angled, roof_slates_03, monastery_stone_floor, hessian_230, fabric_leather_02) and
[ambientCG](https://ambientcg.com) (Wood048, TreeEnd005, Rock041, Rock048, Rock050, Plaster007, Metal021, Rust009). To make
them again, with numpy, scipy and pillow (`--fetch` downloads the scans first):

```bash
python3 -I tools/art/surfaces.py --scans /tmp/scans --out client/textures --fetch
```

See building pieces without a world (`wood`, `stone`, `iron`, `things`, or `close`, `room`, `up`, `roof`, `back`, `stairs`
with 0, 1 or 2 for the material), or count their triangles with `--count`:

```bash
godot --path . -s tests/pieces.gd -- --view wood,room1,things0 --out /tmp
```

See people and creatures without a server (`start`, `gear`, `faces`, `looks`, `looks2`, `moves`, `run`, `roll`, `heavy`, `beasts`, `foes`, `herd`, `strike`, `blow`, `mire`, `tools`):

```bash
godot --path . -s tests/cast.gd -- --view gear --out /tmp/gear.png
```

See how an animal moves: one stride in eight pictures, or a course of `seconds:speed[:act]` as a strip or a film:

```bash
godot --path . -s tests/zoo.gd -- --kind wolf --yaw 1.5708 --speed 6.4 --strip 8 --cols 4 --fov 17 --out /tmp/gallop.png
```

```bash
godot --path . -s tests/zoo.gd -- --kind wolf --yaw 1.5708 --course 2:1.1 2:2.3 3:6.4 2:0 --film /tmp/run
```

## Tests

```bash
GODOT=godot tests/run.sh
```

This checks the generator and solves hundreds of vaults, then starts real servers and sends bots
across borders, through crafting and building, a raid on a locked house, a server crash, a restart, a vault and a death.
It also plays the real client's movement headless and walks a player through an abbey, both arenas, a
stone circle and a painted door, and up the great wall. `tests/shots.gd` takes screenshots of the running game.

`tests/gait.gd` walks, trots, gallops, turns and stops every animal, fed as unevenly as the network feeds them, and
fails if a planted paw slides or sinks, a leg is pulled out of reach or a joint jumps from one frame to the next.

`tests/duel.gd` plays 18 boss fights against simulated players of middling skill, and checks that each
move can be rolled through at up to 120 ms of lag. `tests/fight.gd` fights both for real, client and servers.

See a boss's moves moment by moment:

```bash
godot --path . -s tests/bout.gd -- --who warden --move cleave --at 0.4,0.8,0.93 --out /tmp/bout.png
```

Three more need a display. Run the first after changing any shader: it looks for pixels that are not a
sane amount of light, which glow would turn into white balls.

```bash
godot --path . --resolution 480x270 -s tests/edges.gd
```

```bash
godot --path . --resolution 640x360 -s tests/rays.gd
```

The third counts the blades that grow, are in view and get drawn in six places, and checks, standing still and
on the move, that leaving out the hidden ones changes nothing in the picture:

```bash
godot --path . --resolution 1280x720 -s tests/sward.gd -- --out /tmp/grass
```

## The trailer

`tests/trailer.gd` stages and films the shots with the real player, creatures and bosses, frame by frame, so it
works on a slow machine too. `tools/trailer.py` cuts them to a score that `tools/score.py` makes from scratch,
and puts back the sounds the game played (needs Python with numpy and pillow, and ffmpeg):

```bash
godot --path . --audio-driver Dummy --fixed-fps 24 --resolution 1280x720 -s tests/trailer.gd -- --out /tmp/film --quality 1 --msaa 1 --shots wake,loom,dawn,fall,climb,blossom,snow,desert,gloam,ash,home,herd,wolf,nave,storm,keg,gate,howl,pounce,leap,roll,breath,quake,nova,crit,fell,title
```

```bash
godot --headless --path . -s tools/sounds.gd -- --out /tmp/sounds
```

```bash
python3 tools/trailer.py /tmp/film /tmp/sounds /tmp/ogame_trailer.mp4
```

The camera and the moves are staged, and clouds are held still within a shot. Everything on screen but the
words is drawn by the game.

## Known limits

- Region servers all run on the coordinator's machine for now. `_ensure()` in
  `server/coordinator.gd` is the one place to change to spread them across machines.
- One region is one process, so a crowd in a single region is limited by one CPU core.
- Fall damage is reported by the client. Round stonework (columns, boulders) isn't checked by servers.
- Traffic is not encrypted yet. Add DTLS before opening a world to the public.
- You can't build within 4 m of a region border.
- Creatures stay in their own region.
