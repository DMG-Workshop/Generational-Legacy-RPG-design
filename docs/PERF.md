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

- The screen's opening (2 s headless) is the tile set (`make_tileset`), figure warming and the first whole view. Making the
  first view smaller (the nearest chunks first, the rest as the budget allows) and caching the tile set between screens is the
  next step.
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
