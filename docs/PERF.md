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
