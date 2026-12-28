# The world look (what is built)

This is step 5 of the art direction, "the world": how the open-world map's ground, water and light are drawn. It is rendering only. The world's rules and every seeded result are as they were (`GameWorldGen`, `GameRelief`), and no die is drawn. (`docs/ART_DIRECTION.md`, on the art-direction branch, holds the brief; fold a pointer to this page into its step 5 when that branch is merged.)

## Built

- **Ground with texture.** Each ground kind has 2 to 4 variants (specks, tufts, pebbles, cracks, flakes) drawn in code from `data/art/ground.json` and chosen by a hash of the tile, so a tile always looks the same and its neighbours differ. They live in a second atlas source of the tile set; the flat atlas is unchanged.
- **Soft edges.** Where two land kinds meet, the kind of higher rank bleeds a ragged, fading band onto the other; the ranks and the band's shape are in the data. A per-chunk `edges` layer holds them, chosen by the neighbours (`GroundArt.edge_for`), and takes the relief's brightness step.
- **Water that moves.** Four frames of drifting glints per water variant, played as a tile animation. Reduced motion holds the first frame. A light foam edge runs along every shore.
- **Shadows that follow the sun.** Under trees, rocks, ruins, tents, buildings and people, in both views: long and to the west in the morning, short at noon, long and to the east in the evening, a faint one from the moon by night, paler under cloud (`data/art/seasons.json` `cast`, `SeasonLook.cast`). The Low graphics preset has none in the 2.5D view.
- **Seasons.** Spring is the look of `ground.json`; in summer the grass is drier, in autumn the grass turns, leaves lie on the ground and the trees that shed go gold and red, in winter the plains, hills and woods are snowed over, those trees are bare and the evergreens carry snow. The pictures are painted over a little a frame as the season turns.
- **Light.** The overlay lays the colour of the light from `GameDay.look(d)` over the map: the tint as the light fails, a warm sun by day. Hearths, anvils, forges, camp fires and lit windows glow at night on an additive layer, flickering a little (still with reduced motion). A fog greys the view; rain and snow fall from `look["precip"]` (off with reduced motion); a soft vignette darkens the edge, a little more at night.

## Where

`ui/play/ground_art.gd` (variants, edges, atlases, textures, the data check), `ui/play/season_look.gd` (the sun's shadows and the seasons), `ui/play/world3d_shadows.gd` (the shadows in 2.5D), `ui/play/world_look.gd` (what is drawn over the map), `ui/play/tile_view.gd` (the layers), `ui/play/sandbox_screen.gd` (the `glow_layer` and `sky_layer` and the calls), `data/art/ground.json`, `data/art/light.json`, `tests/test_game_world_look.gd`.

## Not built

Foam that moves; wind in the trees; snow on roofs; 2.5D shadows of the family's own pieces and of the town walls; lit windows placed from each building's own art. (Weather sound is built: rain, wind and snow beds in `data/ui/soundscape.json`.)
