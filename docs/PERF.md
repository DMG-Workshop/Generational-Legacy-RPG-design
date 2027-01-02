# Loading and stutter (roadmap item 36)

No phone or laptop was available, so this is headless CPU timing (`tools/perf_harness.gd`, run
`godot --headless --path . -s res://tools/perf_harness.gd`). Read the figures as ratios: a phone is several times slower, so a
frame that costs 100 ms here is a visible hitch there.

## What was measured (1280x720 view, chunks of 16x16 tiles, keep 1)

| Operation | Before | After |
|---|---|---|
| `GameWorldGen.chunk` (256 tiles) | 0.7 ms | same |
| `TileView._fill` (one chunk, all layers) | 26 ms mean | same |
| Sandbox screen opening (`_ready`) | about 2000 ms | same (first view is whole; see leftovers) |
| `_sync_tiles` walking, worst frame | 224 ms | 89 ms |
| Whole frame while walking, worst | 378 ms | 133 ms |
| View after a far jump (about 40 chunks) | 1020 ms mean, 1756 worst | 88 ms |
| `GameSandbox.move` (step and spawn scan) | 6 ms mean, 15 worst | same |
| `GameSandbox.step(1)` creature tick | 0.05 ms | same |

## Where the time goes

A chunk fill is about 12 to 25 ms; of that, per tile `GameWilds`/`GameRoads` decor lookups, `GameRelief.step_at` (the light
step) and `GameWorldGen.tile` are the costly calls (each several ms per chunk). Crossing a chunk border wanted a whole row of
chunks in one frame (7 or more fills, 180+ ms); a teleport wanted all of them (a second).

## The fix

`TileView.fill_budget` (data `tiles.fills_per_frame`, 2): `show_view` fills at most that many new chunks per call, the ones
nearest the view's middle first, and the rest on the next frames (`waiting` says how many are left). The first view when the
screen opens is whole (no budget until then), and tests that use a `TileView` directly keep the old fill-everything behaviour
(budget 0). Only rendering changes: the dynasty, its dice and every seeded result are untouched, and the finished picture is
identical (`tests/test_game_perf.gd` compares both).

## Leftovers

- The screen's opening froze the window for about 5 seconds. In the real game it is now made in steps behind a loading screen (`WorldOpening`): the
  shores and rivers and the town plans on workers, the land by `GameChunkStream`, then figures, the ways of the people near and the first view a
  share a frame (`SandboxScreen.open_step`, `sandbox.json` `opening_ms`). Same machine (software drawing), old and new in turn: from above 5.4 s frozen, now 5.4 s
  with the bar moving; 2.5D 4.9 s frozen, now 6.6 s with it moving, the longest single frame about 0.8 s (the first 2.5D chunk).
- That opening is shorter as well since the world is worked out behind the title (`WorldAhead`: the shores, the town plans, the land where the heir
  stands, the ways of the people of the town there, 8 ms a frame on the main thread; the newest save's world, or that of the seed the next new house
  will get). It is done about 3.5 s after the title comes up. Seed 77, a quiet machine, software drawing: 2.5D 5.9 s to about 2.8 s, from above 5.1 s to about 2 s. An opening
  with nothing ready (the game set to start in the open world, or Continue pressed at once) has its people made while the land is worked out: 5.7 s and
  4.5 s. What is left is the first view itself (2.1 s in 2.5D, 1.2 s from above) and the figures' pictures (0.3 s).
- Coming to a place far off (a flight, a waygate, a voyage) was one frame of 1.2 s in 2.5D; it is made behind a loading screen now (`SandboxScreen._arrive`,
  `LoadingCover`), its longest frame about 0.2 s. Entering and leaving a house or a dungeon and starting a life are 0.03 to 0.2 s and have none.
- Caching `GameRelief.step_at` and the decor lookups per chunk would cut a fill itself.

# New land while travelling

Old and new code run turn about in the same batch on a loaded machine (four cores, other work on them: about twice the time of a quiet one), headless,
the workers on. Three seeds; the wild, a town and the far land.

A walk of 700 frames at 60 a second at the usual 16 px a tile in a 1280x720 window, at 6 and 14 tiles a second (18 walks each, 12,600 frames): the view's own time a frame, in ms.

| View | | p95 | p99 | Worst (median walk) | Worst of all | Frames over 33 ms |
|---|---|---|---|---|---|---|
| From above | before | 54.7 | 217.6 | 311.6 | 430.7 | 632 |
| | after | 13.5 | 19.0 | 30.7 | 76.0 | 7 |
| 2.5D | before | 60.2 | 80.8 | 97.3 | 137.5 | 1511 |
| | after | 18.5 | 22.4 | 29.3 | 73.1 | 8 |

One chunk drawn whole, nothing kept, median ms before and after: from above 132 to 99 (wild), 111 to 41 (far), 87 to 42 (town); in 2.5D 129 to 90,
107 to 38, 97 to 56. With its land already brought by a worker: from above 64 to 37, 70 to 21, 41 to 23; in 2.5D 69 to 38, 64 to 22, 51 to 29.

What cost the time was asking, tile by tile, for what a whole block shares: the nearest places, zones and roads, four lattice points an octave of every
noise field, and the landmarks of nine cells. `GameLandBlock` picks those once a 16 by 16 block, and the views read what is beyond the
screen a row at a time (`tiles.fill_ms`, `build_ms`). In counts, which no load changes: a noise field of four octaves
asks 84 lattice points for a chunk where 256 tiles one by one ask 4,096, and a tile of the home map is measured against about 11 places and roads.

At the fastest there is (a trained mount at a run on a road, about 23 tiles a second; two seeds, 6 walks each) the view from above went from p95 175, worst
647 to p95 24, worst 306 ms, 2.5D from p95 66, worst 194 to p95 23, worst 97. There the margin is now and then outrun, and a chunk is filled whole as it
comes on the screen: a long frame, never a hole.

# Long frames at a full gallop

`tools/gallop_bench.gd` rides a trained horse at a full run for 60 seconds (3,600 frames, 728 tiles of fresh ground, two towns on the way), feeding the
way a screen's length at a time as a player's clicks do, and prints the median, p95, p99 and the ten worst frames with what each did. A frame is the main
thread's own processor time (Linux tells it), so other work on the machine moves it little. First `plan=FILE` (finds the way), then
`way=FILE view=top|25d seconds=60`. The workers are on, as in a window. Headless: **what the graphics card does is not in these figures**, and neither is
sending it what was made; a hitch that is left on a real machine and not here is that.

Three runs each, the same way, on a loaded machine of four cores; ms a frame:

| View | | Median | p95 | p99 | Worst |
|---|---|---|---|---|---|
| From above | before | 20.0, 22.5, 20.5 | 120, 133, 125 | 419, 490, 420 | 989, 966, 994 |
| | after | 22.0, 21.4, 22.1 | 35, 35, 37 | 43, 42, 46 | 56, 77, 82 |
| 2.5D | before | 19.7, 22.2, 20.8 | 126, 143, 128 | 444, 471, 413 | 855, 833, 505 |
| | after | 20.8, 21.4, 20.7 | 35, 36, 34 | 43, 43, 41 | 73, 72, 87 |

The usual frame costs the same or a little more: the work is spread over it, not less of it done. What the long frames were:

- **The minimap** drew its whole picture again four times a second (about 340 ms each on new ground). `ui/play/minimap_ground.gd` keeps the picture, wraps it
  round as the heir moves, and reads the tiles about to come in, at most `minimap_reads` a frame within `minimap_ms` (`sandbox.json` `view`).
- **The ways of a town's people** were all worked out in the frame the town came into view (about 960 ms). `GamePath.Search` is the same search cut up;
  `GameVillagers.trip_ahead` does `trip_cells` cells of it a frame for people within `trip_warm_tiles` of the screen. The ways are the same.
- **Looking for a creature to come** asked for the kind of every tile before the hash that thins them out (about 40 ms a step, 141 at worst). The hash is
  asked first; who comes, and where, is the same.
- **The dots of the way** were placed in 2.5D for tiles far off the screen.
- **A chunk outrun**: a margin chunk is now judged by where the view will be, and gets up to three times `fill_ms` as it nears. What the screen shows
  is still filled whole, whatever it takes: never a hole.
- **A town's harbour** (up to 120 ms, once a town) is searched for `DOCK_LOOKS` looks a frame (all of the search since "The last named pauses" below).

- **Who is out of doors** (`GameVillagers.walkers_near`) worked out every house's people and their jobs at each asking. They are kept now
  (`_household`): one asking in Hearthmere takes 0.3 ms where it took 3.4. A town's alarm (`GameTownAlarm`) asks the same list, at most one time in
  `look_ticks` ticks and only with a hostile creature by the town, and leaves out those whose way is not known yet rather than wait for it.

**Spread further** (the same ride, two or three runs each; ms a frame; "over" is how many of the 3,600 frames took longer than a sixtieth of a second):

| View | | Median | p95 | p99 | Worst | Over |
|---|---|---|---|---|---|---|
| From above | before | 10.7, 10.7, 10.5 | 22, 22, 22 | 28, 27, 27 | 41, 39, 52 | 721, 794, 770 |
| | after | 10.9, 11.1 | 19, 19 | 24, 24 | 35, 34 | 399, 441 |
| 2.5D | before | 8.3, 8.5, 8.3 | 24, 24, 24 | 29, 30, 29 | 54, 53, 55 | 1205, 1209, 1192 |
| | after | 12.0, 12.3 | 17, 18 | 19, 20 | 47, 44 | 189, 288 |

- **The panes** were all refreshed in one frame, four times a second. On the move they take a frame each (`_panes_due`).
- **The place line** (what is here, for the status strip) was worked out every frame, 2 to 8 ms of it in a wood or by water. It stands now until the heir is on
  another tile, something is told, or a quarter of a second has gone, and is not worked out in the frame of the step itself (`_place_now`).
- **The ground beyond the screen** took its whole share of a frame whatever else the frame had done. It gets what is left of it (`TileView.left_of`, never
  less than `LEAST`), and in 2.5D the share is 8 ms where it was 14 (`world3d.json` `build_ms`): no chunk came late to the screen in any run.
- What is left: the first time the heir comes to a water's edge it is told whether it is a lake or the sea (`GameSeaLanes.water_body`), about 30 ms, once a shore.

**The last named pauses** (the same way, 35 seconds, 2,100 frames; before and after run side by side, three pairs, on a machine with much other work, so
every figure is higher than in the tables above; ms a frame):

| View | | Median | p95 | p99 | Worst |
|---|---|---|---|---|---|
| From above | before | 21.7, 20.9, 18.8 | 35, 36, 30 | 43, 48, 36 | 118, 131, 90 |
| | after | 21.6, 20.9, 18.7 | 36, 33, 30 | 46, 40, 40 | 89, 79, 90 |
| 2.5D | before | 19.5, 18.8, 17.5 | 31, 30, 27 | 45, 41, 38 | 119, 103, 113 |
| | after | 18.5, 16.5, 14.8 | 29, 25, 23 | 37, 31, 28 | 51, 54, 42 |

- **2.5D: a chunk came on the screen unread** (frames 163, 164, 272, 273, 386: 60 to 106 ms). The margin was read nearest the middle first, but what is kept
  is a square and what the screen shows a diamond in it, so much of the time went to corners never seen while the chunk ahead had not been begun; then its
  ground was made at once and its trees with `screen_ms` (90) to spend. The margin is now read by when it will be seen (`World3DView.due_in`: on the way
  the view is going, or aside). One due within `SOON` tiles gets up to three times `build_ms`, and a chunk or two that is outrun all the same has its ground at
  once and its trees over a few frames (`EDGE`). With nothing due for `FAR_OFF` tiles a frame gives the margin its least. None of these frames is among the ten longest now.
- **The harbour of a town by the water** (2.5D frame 183, 68 to 113 ms; from above frame 626, 90 to 131, where it was asked while drawing). Only the first looks
  were spread; the walk to the water's edge and the way out to the open sea came in one go. And the towns near were listed for the tile a part of the
  world was entered by, so one could be missed and its harbour then searched whole for the place line. The whole search is cut up now
  (`GameSeaLanes.HarbourSearch`, `OutSearch`): the same harbours (64 places on four seeds compared with the old search), known some 20 to 35 frames after they are first asked for.
- **From above at (292, 253)** (frame 1286, 79 to 87 ms) is 45 or less, with both the harbours' search cut up and a pane made to wait
  a frame when its turn falls on a step (`_pane_held`); how much each gave was not measured apart. What was found left there
  is the pictures of a town's walls, begun as it comes near (about 11 ms once).
- What is left: from above, a chunk filled as a town comes into view (frame 609, 43 to 95 ms before and up to 89 after, and once 90 ms at frame 1990); in 2.5D 40 to 54 ms
  now and then, where a step, a chunk built and what stands in a town fall in one frame.

`tests/test_game_gallop.gd` holds these in counts, not in time: reads a frame, cells a frame, looks a frame, no blank tile in the minimap on a ride, and
the same creatures, ways and harbours as when done in one go.

# The 2.5D world map on a big screen

It was drawn at half the window's 1280-wide layout whatever the screen (261 x 261 stretched 4 times at 2560 x 1440), from columns of 8 tiles. It is
drawn now for the screen's own pixels (`worldmap3d.json` `real_pixels`; a phone's at `phone_pixels`), and once open its model is made again at twice the
detail (`fine_split`) by the workers, a few pieces a frame, and kept for the next time. A phone keeps the first model.

## The underworld

Headless, seed 21, walking 617 tiles from the miners' stair through several caverns: coming down 27 ms of rules and about 100 ms for the first two frames (25 blocks of ground), a step's rules 0.3 ms (worst 5.9, a new row of blocks), the screen's own work a frame
1.6 ms in 2.5D and 1.5 ms from above (99 of 100 under 12 ms, worst 23). At most 25 blocks are drawn and kept. The open world is the same as before within the noise of four runs each: opening 2.4 s before and after, a walking frame 28 to 42 ms before and 29 to 34 ms after.

With the second hold (12 seeds, two runs each, headless, on a busy machine): coming down into the upper band 33 to 34 ms before and 34 ms after, into the Deep 30 to 35 before and 38 to 47 after (the longer plan, once a visit); a step's rules with the status line 0.25 to 0.30 ms before and 0.25 to 0.28 after (the median), 0.43 to 0.46 with three errands under way.

The two bands below the Deep (headless; four seeds three times for the rules, seed 21 for the frames; Deep, Kindled Deep, First Dark): coming down 36, 35 and 35 ms of rules; a step with its tick 0.51, 0.47 and 0.43 ms; the screen's work a frame, walking, 1.62, 1.50 and 1.38 ms in 2.5D (99 of 100 under 13.4, 13.5 and 9.9) and 1.38, 1.46 and 1.39 from above. The gap adds about 2.4 ms to the Deep's plan, made once a visit.
