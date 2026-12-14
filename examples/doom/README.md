# Doom shareware and Relay Drift

## Play the Doom WAD

The WAD is rendered as a **v3d scene** in the terminal, not as a framebuffer copy. The example parses the map lumps, rebuilds every subsector outline by splitting the map bounds along the BSP, turns segs into wall quads, floors and ceilings, and submits them to v3d with the WAD's own textures and sector light levels. Doom's C engine still runs the game logic; a small bridge in `wad/state.c` reports the player's eyes, sector heights, HUD state and the sprite list.

```sh
make -C examples/doom run-wad          # play in the terminal through stiv
make -C examples/doom run-wad-window   # the same scene in a native gg window
make -C examples/doom wad-snapshot     # one v3d frame to build/doom-scene.png
make -C examples/doom wad-blit-snapshot # Doom's own framebuffer, for comparison
```

`run-wad` downloads and verifies Doom 1.9 shareware on first use, then starts E1M1. Move with WASD or the arrow keys, F fires, Space opens doors and switches, R runs, M cycles the cell style, Esc opens the menu and Ctrl-C quits. The two rows above the viewport are the HUD: health, armor, weapon, ammo, keys, frame rate, submitted triangles and the player position.

Doors, lifts and light changes rebuild only the sectors they touch. Sprites (monsters, items, projectiles) are depth-tested billboards drawn with v3d's alpha-tested materials, and the first-person weapon is a billboard pinned in front of the camera.

Set `IWAD=/path/to/doom.wad` for a local IWAD and `WAD_ARGS` for extra engine arguments. `WAD_START` defaults to `-warp 1 1`; set it to an empty value to start at the title screen.

Measured on an Apple M1 with V 0.5.3 and `-prod`: 35 frames per second at 120 × 40 terminal cells (240 × 160 pixels), about 0.9 k submitted triangles, and ~20 ms per 640 × 400 snapshot frame. Rendering runs only when the view, sector heights or a thing moved, so idle tics cost nothing.

Not implemented yet: the status bar art and automap (the HUD is text), sound, and Doom's own menu drawing. Middle textures and sprites only look right where the WAD marks them masked.

## Relay Drift

Relay Drift is an original first-person sector demo and benchmark written in V. It renders a 34-room maintenance deck through v3d's software triangle renderer at 320 × 200. Collect the three relays and return to the exit marked in orange on the map.

From the repository root:

```sh
make -C examples/doom run
make -C examples/doom snapshot
make -C examples/doom bench
make -C examples/doom check
```

WASD moves and the left and right arrows turn. Tab switches between full scene submission and portal culling. F switches between nearest and bilinear filtering. R restarts and Esc quits. The HUD shows the renderer time, submitted rooms, and submitted triangles. The viewer uses V's `gg` and the existing v3d presenter. The snapshot and benchmark run headless. Set `FRAMES` to change the number of timed frames per mode or `SNAPSHOT` to change the image path.

## Renderer workload

The deck has stepped floors, variable ceilings, two moving shutters, animated relays, and repeating 48 × 32 procedural textures. Each doorway gives the example a horizontal view interval. The example traverses connected rooms through those intervals and submits potentially visible rooms to v3d. Shared walls are submitted when either adjacent room is visible. v3d handles clipping, texturing, fog, and depth testing.

The benchmark compares full and culled rendering byte for byte at 344 viewpoints for each filter, including poses with doorways inside the near plane. It then times scene submission and rendering through RGB conversion. The timings exclude window upload and display.

| Filter | Full scene | Portal culling |
| --- | ---: | ---: |
| Nearest | 5.60 ms/frame | 4.44 ms/frame |
| Bilinear | 8.49 ms/frame | 7.01 ms/frame |
| Mean rooms submitted | 34.0 | 4.5 |
| Mean triangles submitted | 1,044.0 | 151.1 |

These are sample results from 344 timed frames per mode on an Apple M1 Max with V 0.5.3 and `-prod`.

- **Texture sampling.** A six-second sample during the bilinear portion put 2,222 of 4,861 leaf samples in `Texture.bilinear` and `Texture.texel` combined. Measure a four-texel sampling path that reuses row offsets and interpolates RGB before conversion to float. See [texture.v](../../lib/v3d/texture.v).
- **Rasterization and shading.** Portal culling cut submitted triangles by about 86% and nearest frame time by about 21%. Incremental edge equations would reduce work across a triangle's bounding box. An unlit path could also skip world-position interpolation and normal normalization when no shader, bump map, or reflections need them. The sample also showed the fog exponential in the per-fragment path. See [triangles.v](../../lib/v3d/triangles.v), [material.v](../../lib/v3d/material.v), and [lighting.v](../../lib/v3d/lighting.v).
- **Missing renderer features.** The example owns the visibility pass; object or group bounds culling would give v3d callers a reusable coarse rejection stage. Alpha-tested cutouts now exist (`v3d.texture_alpha` plus `Material.alpha_test`), which the Doom sprites, the weapon and masked mid textures use. The relay pickups still use opaque meshes and could switch to cutouts.

## Doom reference

The Makefile also builds the upstream SDL3 host for comparison. That build requires a C compiler, `pkg-config`, and the SDL3 development libraries. The pinned source, binaries, and checksum-verified shareware WAD are cached in the ignored local `build/` directory.

```sh
make -C examples/doom reference-wad
make -C examples/doom run-reference
```

The reference also supports a headless demo run:

```sh
SDL_VIDEODRIVER=dummy make -C examples/doom run-reference \
  REFERENCE_ARGS='-timedemo demo1 -nosound -config reference.cfg'
```

The reference reports `timed 5026 gametics` at completion and exits with status 255 through Doom's error-reporting routine.

- [ANSI Doom](https://github.com/GroundUpCoder/ansi-doom/tree/a4db9215283af4ed5587f24b89cb6cd5480e0c7a) packages the DoomGeneric engine in one C translation unit with a small platform interface.
- [PureDOOM](https://github.com/Daivuk/PureDOOM) packages a C port as a single header.
- [vlang/doom](https://github.com/vlang/doom) is a C-to-V translation demo that builds with Chocolate Doom and SDL dependencies.
- [Doom 1.9 shareware archive](https://legacy.doomworld.com/idgames/idstuff/doom/doom19s) documents the original shareware release.
