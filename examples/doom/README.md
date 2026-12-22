# Doom shareware and Relay Drift

## Play the Doom WAD

The terminal and native window use v3d to render the level. The example rebuilds the subsector outlines from the WAD's BSP and submits walls, floors and ceilings with their WAD textures and sector light levels. Doom's C engine runs the game and supplies the camera, sector state, sprites and status bar. It also supplies the title screen, menus, automap and intermissions.

```sh
make -C examples/doom run-wad          # play in the terminal through Vit
make -C examples/doom doom-cfabric     # build with CFabric and play in the Vit terminal
make -C examples/doom run-wad-window   # the same scene in a native gg window
make -C examples/doom wad-snapshot     # one v3d frame to build/doom-scene.png
make -C examples/doom wad-bench FRAMES=96  # time the WAD renderer without a window
make -C examples/doom check-wad        # test the controls in E1M1 without a window
```

The play targets download and verify Doom 1.9 shareware on first use, then start E1M1. **Press P or left-click to fire.** Hold either for continuous fire with automatic weapons.

`doom-cfabric` compiles the V renderer and Vit frontend with CFabric and links the same C game engine. It needs V’s standard library. The build adapts a temporary copy of `term.ui` for CFabric and leaves the installed library untouched. Use `run-wad-window`, `wad-snapshot` or `wad-bench` for the other modes.

- In the native window, left-click also captures the mouse. Right-click to capture it without firing. Move the mouse to turn and look up or down. Esc opens Doom's menu and releases the mouse. Ctrl also fires and Shift runs.
- In the terminal and VTK, drag with the left button to look while firing. F also fires and R runs. Press **M** once for mosaic, then again for Braille, ASCII and back to half blocks. Builds with older versions of Vit skip mosaic. Ctrl-C quits the terminal version.

Use W/S or Up/Down to move, A/D or Left/Right to turn, and Q/E to strafe. J looks down and K looks up. Press **.** (period) or **U** to level the view. Tab opens the automap, Esc opens Doom's menu, and number keys select weapons.

To circle a target, face it from about 200 map units away and hold **D + Q** (turn right and strafe left) or **A + E** (turn left and strafe right). Hold Shift in the window or R in the terminal for a tighter circle. W/S lets you adjust the distance. The faster ground strafe and drift correction apply in local play. Demos, network games and explicit `-turbo` settings keep Doom's movement.

Press comma to open Settings. Use J/K or the arrow keys to select a row, then press Enter or the setting's number to toggle it.

**Space** opens doors, operates switches and jumps when grounded. Jumping is on by default in local games outside demo playback and recording. Each press jumps up to 55 map units where the ceiling allows. Turn off **Space jump** in Settings to use Space only for doors and switches, or build with `WAD_JUMP=0` to omit jumping and its settings row.

Kitty keyboard mode and the Windows console report independent key releases, so movement, turning and firing can be held together. Other terminals send key presses and repeats. The terminal viewer handles those as timed holds.

Doors, lifts and light changes rebuild the affected sectors. Monsters, items and projectiles are depth-tested billboards with the patch offsets and mirrored rotations selected by Doom. The first-person weapon uses the engine's active animation and muzzle flash. v3d composites both of those layers and the graphical status bar over the world.

Wall and ceiling panels, torches, projectiles and muzzle flashes produce colored highlights against darker shadows cast by walls and cutout sprites. Bloom softens the brightest fixtures. Smoke rises from muzzle flashes and impacts, mist drifts over liquids, and glossy floors and liquids reflect nearby geometry on the selected floor plane. The window renders at 320 × 200 and snapshots render at 640 × 400. The comma panel lets you toggle each effect during play.

```sh
make -C examples/doom run-wad WAD_ARGS='--no-shadows'
make -C examples/doom wad-snapshot WAD_ARGS='--no-lights --no-fog --no-smoke --no-reflections'
make -C examples/doom run-wad-window WAD_JUMP=0
```

Set `IWAD=/path/to/doom.wad` for a local IWAD and use `WAD_ARGS` to pass extra arguments. Set `WAD_START=''` to start at the title screen.

The WAD renderer uses up to six CPU workers, including the calling thread. Set `VJOBS=1` to render on a single thread, for example `VJOBS=1 make -C examples/doom run-wad-window`.

`wad-bench` freezes E1M1 at game tic 24 without monsters. It reports the RGB checksum of eight warmup views, then repeats the same pitch changes at 320 × 200 to measure median and 95th percentile frame times. Timings include scene updates, rendering and overlays. They exclude game ticks, display and checksum calculation. Use `VJOBS=1` or `WAD_ARGS='--no-shadows'` to compare costs.

The WAD frontends use the engine's silent host.

### Compare triangle coverage

```sh
make -C examples/doom wad-bench-edges FRAMES=192 | grep 'v3d-doom:'
VJOBS=1 make -C examples/doom wad-bench-edges FRAMES=192 | grep 'v3d-doom:'
make -C examples/doom run-wad-window EDGES=fixed
```

`wad-bench-edges` builds and runs three separate executables. The default `v3d-doom` evaluates edges directly. The `-step` and `-fixed` binaries use the same subpixel grid and advance edges using floating-point and integer additions respectively. Compare those last two times to isolate the effect of integer arithmetic. Their checksums should match each other. Small differences from the default are possible.

Select `EDGES=direct` (default), `EDGES=step` or `EDGES=fixed` for `run-wad`, `run-wad-window`, `wad-snapshot` and `wad-bench`. The [fixed-point experiment](../../doc/rendering.md#comparing-triangle-edge-arithmetic) keeps projection, depth and lighting in floating point.

## Play in VTK

With the VTK checkout next to this repository, build and run from the repository root.

```sh
make -C ../vtk shared
make vtk-doom
make doom-vtk
make doom-vtk ARGS=--fullscreen
```

`make vtk-doom` builds `build/vtk-doom` and its desktop metadata and places the verified shareware IWAD beside the binary. Run the binary directly to open the title screen, or use `make doom-vtk` to start E1M1. To launch from VTK Desktop, put `build` on `PATH` and select **V3D Doom** from the Start menu. Set `VTK_DIR` if the checkout is elsewhere.

The VTK window uses the terminal controls above. Press **Ctrl-Q** to close the window. Use `IWAD=/path/to/doom.wad` with `make doom-vtk` or `-iwad /path/to/doom.wad` with the binary to load another WAD.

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
- **Visibility and cutouts.** Relay Drift owns its portal traversal. The Doom WAD renderer uses v3d's frustum to cull sector and sprite bounds. Doom world sprites and masked walls use `v3d.texture_alpha` and `Material.alpha_test`.

## Doom engine and data

The build uses the pinned [ANSI Doom](https://github.com/GroundUpCoder/ansi-doom/tree/a4db9215283af4ed5587f24b89cb6cd5480e0c7a) engine and the [Doom 1.9 shareware IWAD](https://legacy.doomworld.com/idgames/idstuff/doom/doom19s). The Makefile caches both in the ignored local `build/` directory.
