# Art direction: chunky retro, with a rulebook interface

This is the plan for making the game look more modern while staying pixel art. It does not change a rule. `docs/ART_STYLE.md`
still says how a sprite is drawn (outline, colours, size, facing); this says what the whole screen should feel like and in what
order to get there. Steps 1 and 2 below are built for the panes over the open world (see "What is built"); the picture below is the mock-up they follow.

| Now | Mock-up |
|---|---|
| ![the interface as it is](art_direction/before.png) | ![the proposed look](art_direction/after.png) |

The mock-up is drawn by `tools/mockup.gd` (and `tools/mockup_art.gd`) with the real renderer, over the same world at the same
zoom. Run it with:

```bash
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy -s res://tools/mockup.gd -- out=/tmp/mockup
```

**What it shows:** the interface skin (panels, ribbons, bars, slots, the header, the character sheet), a warm light and a
vignette. **What it does not show:** new world art (the ground, buildings, figures and creatures are the ones the game has now),
a pixel font (it uses the engine's own), or any change of layout (every pane is where it is today).

## Where the look comes from

- **Minecraft: readable and chunky.** Big simple shapes, bright flat colour, and the inventory's inset slots with a dark top-left
  edge and a light bottom-right edge. It is a look that works small, on a phone as well as a monitor.
- **Pathfinder 2E: a rulebook on a table.** Parchment, ink lines, a crimson and gold trim, and a character sheet as the screen
  the player knows best. The game already takes its rules from the tabletop, so its menus can be the book.
- **The Shattered Isles: pixel art with life.** Its store page tags it Pixel Graphics and says it has a paper-style character
  sheet, an animation and an effect for each basic action, and scenery that breaks. The page does not say more about how it looks
  and we have not seen its screenshots, so this is a reference for ambition, not for a particular picture.

## The rules of the look

**One pixel size.** The world and the interface share one pixel: at the default zoom it is 2 screen pixels. Panels are drawn
on that grid and scaled by whole numbers only, with no smoothing (`TEXTURE_FILTER_NEAREST`). A picture with a different pixel
size beside the world is what makes an interface look pasted on.

**The palette.** The sprite palette in `docs/ART_STYLE.md` stays. The interface adds these (ink and gold are the same as the sprites'
outline and accent family):

| Role | Colour |
|---|---|
| Ink (every outline, all text on parchment) | `#2a1c14` |
| Parchment, with `#ecdcb0` light and `#b99f6c` shade | `#d9c597` |
| Wood, with `#74512f` light and `#46301c` shade | `#5a3d24` |
| Gold (studs, selection, the day's trim) | `#e0b341`, shade `#9a6f1c` |
| Crimson (ribbons), light `#b04545`, shade `#5c1c1c` | `#8e2f2f` |
| Inset slot, edge light `#8f7650` | `#4b3b2b` |
| Health, mana, carrying (light, mid, shade) | `#e0605a #c8483f #8e2a28`, `#7fb2ff #4f86e0 #2c5299`, `#e0b341 #c49a2c #8a6a1c` |

**The pieces**
- **Panel:** parchment with a few lighter and darker specks, a one-pixel inner bevel (light top and left, shade bottom and
  right), a brown line and an ink line outside, and a gold stud in each corner. A soft shadow falls down and to the right.
- **Ribbon:** a crimson title strip, lit on top, shaded under, ink outline, gold stitching. Pane titles and section heads.
- **Slot:** an inset square for an item, an action or a stat. Selected or on: a gold frame. Not available: dimmed, not removed.
- **Bar:** an ink frame, a dark track, a segmented fill with a lit top and a shaded bottom. Red, blue and gold keep their jobs.
- **Button:** one family with two faces, so a button always matches what it sits on. A key has a lit top and left, a shaded bottom and
  right, an ink outline and a stud in each corner. On parchment it is a parchment key with ink text and one-pixel gold studs; on wood or
  the night sky it is a wooden plank with light text and two-pixel studs. States, the same on both: normal; pointed at (a gold frame, the
  studs lit, the text gold on wood and crimson on parchment); pressed (sunk and shaded); shut (flat and dull, the text quiet but
  readable); chosen (crimson inside the gold frame, gold text). The keyboard or a pad adds a gold ring outside the button (never only
  a colour change). A tab is the wooden cousin: ink outline, a lit top edge, the open one lighter with a gold frame. The label colour of
  every face and state is in `skin.json` with its contrast, checked in both palettes and the high-contrast variant.
- **Header:** wooden planks, an ink edge and a gold line. It carries the action slots and the status line.
- **Icons:** action pictures are 8 by 8 and item pictures 12 by 12, each in one colour with a one-pixel ink outline, drawn at whole-number scale.

**Text.** Ink on parchment (9.7 to 1). Light text on a bar or a slot has an ink outline. Labels in dark crimson (7.6 to 1). Gold
on crimson is only 4.1 to 1, so ribbon text is the lighter gold `#f4d37a` (5.6 to 1) or at least 18 pixels. Text is set in **Silkscreen** (see Pixel font
below) where it is crisp, in the engine's font elsewhere.

**Light.** One warm key light from the top left, as in the sprites. Night is a cool tint (the day clock already gives it). Fires,
forges and lit windows glow. A soft vignette lowers the corners a little. These are overlays, so they cost nothing in the art.

**Motion.** Panels do not slide: they appear. A slot lights on hover with two frames. Each battle action gets its own animation
and effect, as in the references. Everything respects the reduced-motion option (`UiSettings.motion_time()`), as now.

**Colour-blind and high-contrast.** The red, blue and gold of the bars are not the only way they are told apart: each has its
own icon (heart, gem, pouch). Good and bad still come from `Kit.good()` and `Kit.bad()`, and the skin has a high-contrast
variant (white panels, black ink) that the accessibility option picks.

## What changes, in the order to do it

Each step is its own pull request, with the stored screenshots refreshed in it, and none changes a rule.

1. **The skin as data.** One `data/ui/skin.json` (the palette and sizes above) and one `UiSkin` (rendering only) that makes the
   textures and styleboxes, kept alive. `Kit.style` and `PaneKit` ask it, so the panels change together; the validator checks it.
2. **Panes and panels.** The pane kit and the panels draw with the skin: status, nearby, journal, character, pack, house, shops.
   The title and life screens follow.
3. **The header, slots and icons.** The action bar, the ring, the thing menu and the item icons get their outlines and frames.
4. **A pixel font.** Done: Silkscreen, as data (`font` in `skin.json`), with a Plain font accessibility option.
5. **The world.** Ground tiles with texture and soft edges between kinds, moving water, soft shadows, weather and glow. Sprites
   keep the rules in `docs/ART_STYLE.md`.
6. **Animation.** Walk and idle frames for figures and creatures, and an animation and effect for each battle action.
7. **A blocky 3D trial.** A separate, small experiment (like the iso rendering trial) that draws the same cells as blocks, to
   see what it costs on a phone. Only if the earlier steps leave us wanting it.

### What is built

- **Step 1, the skin as data:** `data/ui/skin.json` and `ui/play/ui_skin.gd`. The palette has a standard and a high-contrast variant (white
  panels, black ink; the accessibility option picks it), the contrast figures above are a list of pairs that `UiSkin.validate`
  checks in both variants (it is part of `tools/check_data.gd`), and every texture is built once, kept, and made at a whole multiple of
  the pixel size (`UiSkin.pixel()`; at a UI scale of 1.25 the pixel is 4, never 2.5). Panels, ribbons, slots and frames are nine patches that tile, so
  they fit any pane size without smoothing.
- **Step 2, panes:** `PaneKit` draws a pane's face (parchment, or wood for the minimap), shadow, ribbon title and slot-style close
  button with it. The status pane has segmented heart, gem and pouch bars (`ui/play/skin_bar.gd`), the minimap an ink and gold edge round
  the ground, the character and pack panes inset slots (`item_slot.gd`). Panel code is unchanged: labels and kit buttons added under a
  pane are dressed as they are added (`UiSkin.watch`), with light-on-dark colours turned to inks, so every panel that opens as a pane
  reads on parchment. Every other window is a scroll in the same skin (**Every window a scroll**, below).
- **Step 3, the header, slots and ring (desktop only):** the action bar sits on a wooden strip (`UiSkin.header_strip`, the header texture
  tiled by whole planks), each slot an inset square (`ActionSlot` skinned) that is gold-lit when its mode is on or the mouse is over it,
  with a gold wash while on, its 8 by 8 picture at 2 skin pixels with a one-pixel ink outline, its key in a small light-on-ink badge
  (`UiSkin.badge_box`), and a slot that does not apply drawn dim, never removed. `header_plate.gd` at the end of the bar shows the gold
  (coin icon) and the heir's name in an ink badge; the status line is light on the planks. The panel ring is a wooden hub with parchment
  plates (`UiSkin.plate_box`), a gold frame on the one pointed at; the thing menu is a parchment sheet with a lit plate under the choice
  pointed at (`UiSkin.dress_popup`); tooltips and the bubble of a held finger are ink on a small scroll (`UiSkin.scroll_box`); name tags and speech bubbles are plates; the tutorial tip strip dresses itself as a plate when it
  enters the tree. `UiSkin.hud_active(host)` is the test: every device, unless the data's `screens` are switched off. On a phone the bar's text buttons,
  the thumb's buttons, the build bar and the orders are parchment keys at their fingertip height, the walk stick is an ink and parchment ring
  (`UiSkin.draw_stick`, faint at rest), and the Report button is a parchment tab (`GameApp._dress_report`).
  The `hud` block of `skin.json` holds the sizes and `UiSkin.validate` checks it, with more contrast pairs for the keys and the gold.
- **Pixel font:** Silkscreen (`assets/fonts`, OFL) for ribbon titles, bar words, plate and badge text, buttons, tabs and headings, through `UiSkin.font_for`, `font_size_for`, `dress_font` and `pick`; sizes snap to whole multiples of the font's pixel at the player's text size and fall back to the engine's font where none is near; `body` text never uses it; high contrast takes the bold face; the Plain font option turns it off. `tests/test_game_skin_font.gd`.
- **Step 2, big panels:** the house, chronicle, shops, quest board, tavern and the skill tree's side column draw with `PanelSkin`
  (`ui/play/panel_skin.gd`) when they are a skinned pane: each row or card is an inset slot with its text on the slot's brown (palette `slot_dim`,
  `slot_good`, `slot_bad`, the `slot` text map, contrast pairs in `skin.json`), prices carry the gold coin, the chronicle's tabs and the
  shops' tabs are wood with the open one lit in gold (`tab` piece), action keys are parchment keys (the button family, below), the house's levels are segmented bars, a row that cannot be bought keeps its reason line in readable ink, and the family tree
  is drawn as parchment cards with crimson name ribbons joined by ink lines (`family_tree_view.gd`), on
  every device. Not yet: the skill tree's canvas, and bars in the tavern and quest board.
- **Step 2, the overlay panels (workshop, heirlooms, trials, looks):** the same look as the house and shops, when the panel is a skinned pane.
  The workshop's Make, Brew, calling's Works and Break up sections are wooden tabs (the open one is kept over a rebuild), each with a crimson
  ribbon heading (`PanelSkin.heading`) and its lines as inset slots; the fee of a piece, brew or work carries a gold coin before its key, a
  dropdown is a raised key with a parchment list (`PanelSkin.option`), and a shut key's reason is a line of text in the slot's quiet ink
  (`PanelSkin.reason`). Heirlooms are a slot each with the level as a segmented bar and the price over the Rework key; trials are a slot each,
  the master's portrait in an inset frame (`PanelSkin.frame`) and the hours spent a segmented bar; the looks panel's people are wooden tabs
  (the chosen one lit), the figure and the shirt swatches sit in slots (the swatches keep their own colours, `skin_keep`) and a shut Random says
  why. Opened from a house that is a pane, the workshop, heirlooms and trials open as panes too (`HousePanel._open_over`). Every key is a
  raised parchment key; a compact window, a touch screen and the full-screen overlays show the same rows and tabs on a scroll. `tests/test_game_skin_overlays_a.gd` checks.
- **Step 2, overlays part B:** the chronicle's Statistics and Ages tabs are stacks of parchment cards, each with a small crimson ribbon heading
  and inset rows (name at the left, numbers right-aligned in a column, a segmented bar for causes of death and gold); the Creatures tab has an
  inset slot per creature and raised keys (and the market's); the tavern's Hire, Skill tree and Dismiss keys are raised and a member's health and
  mana are slim segmented bars; the quest board's kill progress is a segmented bar. The skill tree canvas is a shaded-parchment bed with plate
  node cards (a lit gold-edged plate for a node open to buy or taken, tinted gold once taken; a plain plate when open but not affordable; a dimmed
  one when locked; a crimson ribbon with light words for a keystone) and ink right-angled links (heavy crimson where learned); the wooden tabs
  and keys match the other panels, and the side column's key to the cards is reworded for the new colours. Node tints are in `skin.json` `tree`
  and checked by `UiSkin.validate` (ink on the tinted card 4.5 to 1, 7 to 1 in high contrast). Compact windows and touch wear it too.
  Not done: the smithy, ranch pens, hatchery and nursery screens named in the brief do not exist as panels in this tree (shops and the chronicle's
  creature tab were already slot rows); the night-sky option for the tree.
- **The battle screen's frame:** `ui/play/battle_skin.gd` puts the skin on what is round the battle view (the figures, effects and
  animation are untouched). The arena has the wooden frame; the log, the command panel, the skill, spell, feat and poison lists and the
  result are parchment panels. The command panel's title (whose move is asked, or the reaction question) is a crimson ribbon, and the
  result's verdict a ribbon of its own (gold for a win or an escape, the red of the wood face for a defeat; the word says it too).
  Buttons are parchment keys of the button family (a lit face, an ink outline, a gold stud in each corner, lit gold studs and frame when
  pointed at, a gold ring for the keyboard or a pad, flat and dim when not available). The rows of a list are inset slots. The log is ink
  on parchment with the newest line on a gold highlight (ink on gold, not gold on parchment, which cannot be read). The bars on the
  plates and the party strip's chips are slim segmented bars, red for health and blue for mana (no picture at this size: the numbers are
  on the plate). A compact window and a touch screen wear it too, with the same pieces at
  thinner margins (`BattleSkin.small`), so the arena is as high as it was in the older dark frame. Not done: the party strip's chip faces
  (they keep their state colours as edges on a slot-coloured face), the top bar's title and Auto-battle row, the foe name plates.
- **Step 2, the full-screen text screens:** the title, the life screen, the succession and ending screens and the menu and controls panels wear the
  skin on every device (`SkinScreen.apply`, `UiSkin.screen_active`, the data's `screens`): a night-sky backdrop (colour bands, a tile of stars, a
  strip of hills; still, so nothing to turn off for reduced motion), parchment panels with ink text, crimson ribbon titles, wooden planks of the
  button family (a gold frame when pointed at, crimson when chosen, flat and dark when shut, a gold ring for the keyboard or a pad), light text fields,
  segmented bars for health, mana and experience, and a dark well for the journal. A phone gets it as well, with whole-pixel art at 4 screen pixels
  at 125%; the buttons keep their fingertip height. The contrast of headings on the sky, coloured news on the well and the text of planks and
  fields is checked in both palettes by `UiSkin.validate`. The overlay panels opened from the life screen (shops, the chronicle, the house)
  are scrolls (below).
- **Every window a scroll:** a window that was black with a gold border is a parchment sheet between an upper and a lower roll with wooden
  knobs, the tooltip's scroll at window size, over the dimmed screen, on every device. `Kit.overlay` makes it for the panels and
  `Kit.scroll_sheet` for the windows that build their own box (menu, controls, about, pause, saves, report, map, world map, a fight's lists and
  result). The picture is a nine patch (`UiSkin.window_box`, `window` in `skin.json`): one small texture for each roll size, whatever the window.
  Rolls and shadow are drawn outside the panel, in the gap to the screen's edge, and are thin where the gap is, so lists keep their height on a
  phone. Titles are ribbons, keys and tabs the button family's, headings crimson; the paper's grain is faint under small print and absent in high
  contrast. Toasts, the name box, the goal line, the tutorial tip, the pad hints, the lesson offer and the "Saved" note are plates or small
  scrolls. Panes over the open world keep their studded frame: they can be moved and sized by their edges and stand side by side, where rolls
  would lie over the neighbour. **Dark for a reason:** the minimap and the world map's picture, the battle scene and its frame on touch, bars,
  inset slots and wells, the action bar and party strip, the wooden header, the touch ring, loot chips and sound captions.
  `tests/test_game_scroll_windows.gd` opens every window (desktop, phone, high contrast of both, panes, both colour-blind palettes, Plain font, small and very large text) and measures the
  contrast of every word on the box really behind it.
- **Town walls along one line:** the wall that blocks is still a ring of tiles (`GameWalls`), but it is drawn along one line worked out from them
  (`ui/play/wall_line.gd`, `WallLine`, a pure function, kept for each town): a smooth curve with a turret now and then on a `round` or `oval` town, straight sides
  with a turret at each corner on a `square` or `octagon` one and on a settlement's ring; gates and towers stay square to the map. From above
  `ui/play/wall_paint.gd` paints it a stretch at a time in whole art pixels (nothing is turned or smoothed); in 2.5D `ui/play/world3d_walls.gd` builds
  mitred stretches with `WallArt`'s pictures. A palisade is the same line stake by stake. The line stays within 0.75 of a tile of the tiles that block and its stone
  never takes in the middle of an open tile (`tests/test_game_wall_line.gd`). The minimap still shows the tiles.
- **Not built yet:** icon outlines for items and creatures, panel buttons in the header (the ring and the Menu slot open the panels), a
  touch version of the skin for the world's controls and the battle frame, and the parts each step above lists as not done. Built since the earlier lists: the title and life screens,
  the header and action bar, the ring and thing menu, the overlay panels and the pixel font.

The touch controls (stick, buttons, ring) and the battle frame keep their current look until a touch version is designed
(`docs/MOBILE.md`); the windows opened over them are scrolls.

## Open questions

- **Which font?** Decided: **Silkscreen** (Jason Kottke, SIL Open Font License 1.1, from the Google Fonts repository; licence text and
  README in `assets/fonts/`). A capitals-style 8-pixel font, so it is for short text only: ribbon titles, bar words, plates, badges,
  buttons, tabs and headings. Paragraphs, the log, tips and tooltips stay in the engine's font (readability). It is crisp at 8, 16 and 24
  at 100% text size, 16 and 32 at 150% and 32 at 125%; where no crisp size is near the text keeps the engine's font. Still open: a
  second, lower-case pixel font for longer text (Pixelify Sans or m6x11 are candidates), and sizes for 125%, where phones start.
- **Where does the art come from?** Code can make the interface and clean generated sprites, as now. A real step up in the
  world's look wants hand-drawn or licensed tiles and figures, which the game can take in place of the generated ones without
  other changes. Generative tools are also a choice, with a licence and a consistency cost; The Shattered Isles' page says it
  used them, and that is a decision for the project, not for this document.
- **Is the pixel 2 screen pixels?** It suits a 1280 by 720 window. A 4K display or a phone wants 3 or 4, chosen by the window,
  never a fraction.
- **Does the header stay at the top?** The mock-up keeps today's layout to show the skin alone. A hotbar at the bottom, as in
  Minecraft, is a separate layout decision.
