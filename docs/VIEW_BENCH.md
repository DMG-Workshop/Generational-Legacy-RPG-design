# View benchmark

The open world can be drawn two ways: the view from above (`top`, the tile view) and the 2.5D view (`25d`,
`ui/play/world3d_view.gd`, the Graphics setting "World view"). The 2.5D view stays off by default until it is known to run
well on weaker computers and phones. `tools/view_bench.gd` is a repeatable way to compare the two on one machine.

## Running it

It needs a window, so it runs under a virtual display with the Compatibility renderer, as the screenshots tool does:

```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy \
  -s res://tools/view_bench.gd -- [seconds=10] [warm=1] [scenes=wilds,town_day,town_night_rain,plot] \
  [views=top,25d] [size=1280x720,phone] [preset=low|medium|high] [out=FILE.json]
```

- `size` is a list of `WxH` window sizes. `phone` is 1170x540 with the phone (touch) layout, like a 19.5:9 phone held
  sideways. The virtual display must be at least as big as the largest size.
- `preset` picks a Graphics preset. If you leave it out, the game's default is used (`high`, pixel scale 2). The
  preset's frame cap is lifted either way, so a frame's time is what the frame cost, not time spent waiting for the cap.
- The defaults (both sizes, four scenes, two views, 10 seconds) take about 7 minutes on 4 cores with software
  rendering.

On GitHub, start **View benchmark** (`.github/workflows/view-bench.yml`) by hand from the Actions tab. It has the same
inputs. It never runs on a pull request. The JSON and the log are kept as the `view-bench` artifact.

### What one run does

For each size, scene and view, the tool:

1. Founds the same house (seed 77, a human warrior). The house is founded *peaceful* (`GameCreative`), so no creature
   starts a fight.
2. Opens the sandbox screen in the **other** view and lets it settle for 20 frames.
3. Switches the setting to the view under test and times the first frame after the switch (`switch`).
4. Has the heir walk a fixed loop for `warm` seconds without measuring, then for `seconds` seconds while recording every
   frame. The route of the loop is found once before timing starts, so no route search runs inside a timed frame.

The scenes:

| Scene | Where | Loop |
|-------|-------|------|
| `wilds` | Whisperwood's forest, 14 tiles east and 8 north of its anchor, at noon | a 12 x 10 box among the trees |
| `town_day` | Hearthmere's middle at noon | round the streets past the houses and shops (81 tiles) |
| `town_night_rain` | the same at midnight, in rain | the same |
| `plot` | the family plot with a built two-storey house (walls, doors, furniture, stairs, upper floor, roof) | in through the door, out again, round the house |

The world clock is held at the scene's hour, so no year passes and none of a year's dice are drawn. The tool checks that
the dynasty's dice (`d.rng.state`) did not move while walking, and exits 1 if they did. Saves, settings and the session
mark go to a folder of their own under `user://`, which is deleted afterwards. The tool also checks that the player's own
`settings.cfg` is byte for byte as it was. So `world_view`, and every other setting, is as it was before the run.

## Reading it

| Column | Meaning |
|--------|---------|
| `mean`, `p95`, `p99`, `worst` | frame time in ms: the time between one frame and the next. p95 means 1 frame in 20 is slower than this. `worst` is the single slowest frame, usually a hitch. |
| `fps` | 1000 / mean |
| `draws`, `objects`, `prims` | the renderer's draw calls, objects and primitives in a frame (`Performance.RENDER_TOTAL_*_IN_FRAME`), averaged |
| `vmem MB` | the most video memory in use during the walk (`RENDER_VIDEO_MEM_USED`) |
| `switch` | ms from storing the setting to the first frame drawn in the new view. For `25d` this includes building the 3D world. |

The last lines give the 2.5D view against the view from above for each scene: the ratio of mean and p95 frame times
(below 1 means 2.5D is faster) and both views' draw calls.

**Software rendering makes the numbers relative.** On a virtual display Mesa's llvmpipe draws every pixel on the
CPU. Frame times are therefore far longer than on any real GPU and scale with the window's size. Use the table to compare
the two views, and one commit with another, on the **same** machine. It does not tell you how fast either view runs for
a player. Run each comparison back to back, because other work on the machine shifts every number.

## Results

Measured 2026-12-07 on a CI-like container: 4 cores of an Intel Xeon at 2.10GHz, Mesa 25.2.8 llvmpipe (software
rendering), Godot 4.7.2 Compatibility renderer, preset `high` (the default), `seconds=15`. Two test suites were running
on the same machine at the time (load about 3), so expect about 10% of noise. The table below is a single run.

| Size | Scene | View | Mean ms | p95 | p99 | Worst | fps | Draw calls | Objects | Primitives | Video MB | Switch ms |
|------|-------|------|--------:|----:|----:|------:|----:|-----------:|--------:|-----------:|---------:|----------:|
| 1280x720 | wilds | top | 118.0 | 240.0 | 261.6 | 268.2 | 8.5 | 241 | 11799 | 26740 | 103.9 | 256 |
| 1280x720 | wilds | 25d | 93.7 | 207.5 | 258.9 | 290.0 | 10.7 | 209 | 689 | 19566 | 112.1 | 1378 |
| 1280x720 | town_day | top | 135.7 | 241.2 | 279.3 | 320.5 | 7.4 | 492 | 7136 | 19957 | 105.8 | 112 |
| 1280x720 | town_day | 25d | 110.7 | 190.2 | 253.5 | 257.3 | 9.0 | 305 | 827 | 28160 | 113.1 | 1609 |
| 1280x720 | town_night_rain | top | 155.2 | 251.0 | 306.8 | 306.8 | 6.4 | 471 | 7503 | 19336 | 106.2 | 211 |
| 1280x720 | town_night_rain | 25d | 113.2 | 187.9 | 203.4 | 256.4 | 8.8 | 330 | 1209 | 28967 | 113.5 | 1592 |
| 1280x720 | plot | top | 136.7 | 272.3 | 327.7 | 362.4 | 7.3 | 339 | 8304 | 22056 | 111.6 | 133 |
| 1280x720 | plot | 25d | 126.3 | 225.2 | 258.6 | 317.9 | 7.9 | 237 | 687 | 23155 | 118.5 | 1827 |
| phone | wilds | top | 60.6 | 110.0 | 131.7 | 161.2 | 16.5 | 178 | 13840 | 34668 | 111.1 | 128 |
| phone | wilds | 25d | 41.8 | 68.5 | 85.4 | 98.5 | 23.9 | 139 | 370 | 26289 | 117.6 | 1713 |
| phone | town_day | top | 73.6 | 127.1 | 141.6 | 161.9 | 13.6 | 431 | 8607 | 27115 | 111.4 | 105 |
| phone | town_day | 25d | 61.7 | 100.1 | 121.9 | 133.8 | 16.2 | 247 | 498 | 35704 | 118.8 | 1539 |
| phone | town_night_rain | top | 77.5 | 131.3 | 154.3 | 183.6 | 12.9 | 414 | 9021 | 26570 | 111.4 | 121 |
| phone | town_night_rain | 25d | 55.7 | 77.5 | 94.9 | 129.5 | 18.0 | 274 | 942 | 36316 | 118.9 | 1516 |
| phone | plot | top | 68.3 | 139.3 | 180.1 | 196.1 | 14.6 | 331 | 9613 | 28286 | 111.4 | 114 |
| phone | plot | 25d | 71.9 | 80.0 | 95.3 | **2605.6** | 13.9 | 167 | 402 | 29444 | 118.3 | 2061 |

2.5D against the view from above, as mean / p95 frame-time ratios: wilds 0.79 / 0.86, town by day 0.82 / 0.79, town at
night in rain 0.73 / 0.75, plot 0.92 / 0.83 at 1280x720. In the phone layout: 0.69 / 0.62, 0.84 / 0.79, 0.72 / 0.59 and
1.05 / 0.57.

### What it says

- **Walking: the 2.5D view is no slower.** It is 10 to 30% faster in frame time in every scene but the plot, where the two
  views are even. It makes about a third fewer draw calls and a twentieth of the objects: the top view draws every tile
  and glyph as a canvas item, while the 3D view draws merged chunk meshes into a small viewport. It draws more primitives
  in towns (about 28-36k against 20-27k: the buildings' boxes) and uses about 7 MB more video memory.
- **Switching to 2.5D is slow.** The first frame after choosing 2.5D takes 1.4 to 2.1 s, against 0.1 to 0.26 s for the
  top view. The 3D world is built on that frame. It is slowest at the plot (1.8 s desktop, 2.1 s phone layout), where the
  built house adds its pieces. This is a one-off when entering the open world or changing the setting. On a phone it
  would show as a long freeze.
- **A hitch at the plot in the phone layout.** One frame of 2.6 s appears during the walk round the family house in 2.5D
  (it appeared in two runs, 2608 and 2606 ms). The p95 there is 80 ms, so it is one rebuild, not a steady cost. The
  likely causes are the house's roof lifting or a chunk built as the heir walks, but neither has been confirmed. It does
  not show at 1280x720, where more of the world is in view from the start.

## What a phone measurement still needs

These numbers are from software rendering on a server, not from a phone's GPU. Before making 2.5D the default on phones,
it still has to be measured on the target phone, as `docs/RENDER_TRIAL.md` describes for the rendering trial:

- frame times while walking the same four scenes on the phone, in both views, at the Graphics presets a phone would use
  (`low` and `medium`);
- battery drain and temperature over a longer walk (`tools/trial_adb.sh` records them for the trial; the game would need
  the same);
- the switch time and the plot hitch above, on the phone.

The tool cannot run on a phone as it is, because it is a `-s` script. A phone run needs a debug build that starts this
benchmark: an exported scene, or a hidden option. That is not built.
