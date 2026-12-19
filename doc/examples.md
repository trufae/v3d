# Build and run the examples

Run these commands from the repository root. Terminal examples and tests use
[V Image Terminal](https://github.com/trufae/vit). Keep its checkout at `../vit`
or install it on the V module path.

```sh
make check
make ppm
make native
```

## Terminal promo

```sh
make play-promo
```

Press **M** to cycle through glyph styles, **Space** to
pause, and **Q** to quit. To start in block mode, run `make promo` and
`./build/promo blocks`. [Playback controls and exports](../examples/promo/README.md)

## Colored cube

```sh
v run examples/cube
v run examples/cube /tmp/cube.png
```

The example writes `cube.png` by default. It builds a cube from eight shared corner positions and gives each face two triangles and its own solid material. The camera shows three faces at a time. [Cube source](../examples/cube/main.v)

## VTK Tender scene editor

```sh
make -C app/vtk-tender run
```

Build and edit scenes in a VTK terminal desktop. The editor includes mesh component selection, extrusion, solid Booleans, grouping, and per-axis scaling. The viewport uses v3d for lighting, shadows, and fog, with block, Braille, and ASCII display modes. It supports `.vtk3d` scenes, `.vtk3obj` object bundles, Wavefront OBJ, and CSV geometry export. Place the `vtk` checkout alongside this repository before building. [VTK Tender controls and file formats](../app/vtk-tender/README.md)

## Flight simulator

```sh
make flight
```

The simulator opens in STIV with a chase camera. Use `make flight-sdl` for SDL2, `make flight-vui` for V UI, or `make flight-vtk` to play inside a VTK window. The flight README covers the SDL2 handheld build, resolution, and controller bindings. [Flight README](../examples/flight/README.md) · [VTK Flight](../app/vtk-flight/README.md)

Each new game uses a fresh system seed to generate seas, forests, rocks, snow, and clouds at different altitudes. The sun sits low on the horizon. Terrain and clouds stream in as you fly. The 25 nearest chunks stay in memory, and revisiting an area generates the same landscape for that flight. The sea reflects the plane, and the camera frames the reflection on low approaches.

| Keys | Action |
| --- | --- |
| S / K / Down arrow | Pitch up |
| W / J / Up arrow | Pitch down |
| A / D / Left and Right arrows | Turn left / right |
| H / L | Bank left / right |
| F / P | Fire black-and-yellow tracers |
| `+` / `-` | Raise or lower cruise speed in 10 m/s steps |
| Mouse wheel up / down | Pitch up / down |
| Mouse wheel left / right | Turn left / right |
| Space | Hold to boost and show speed lines |
| `,` | Pause flight and open the graphics settings |
| R | Use the next life or start a new game after game over |
| Q | Quit |
| Escape | Close settings or quit |

The plane starts and respawns on a course with a clear stretch of terrain ahead. It moves forward continuously. A terrain crash produces a red explosion and rising black smoke. A sea crash throws up a white splash. At 320 m the plane stalls and descends 45 m before the controls return.

Hold a pitch key to fly a full vertical loop. Release it to level out. The aircraft descends more slowly near the sea, and the altitude readout shows a LOW WATER warning below 22 m.

Red enemy planes turn toward you and fire red-orange tracers. Each hit takes one shield point, flashes at the impact, and knocks your plane slightly off course. It takes three hits to destroy an enemy and earn 100 points. Ramming destroys the enemy and costs two shield points. Your plane crashes if its shield reaches zero. Each destroyed enemy explodes and drops one to three floating supplies. Fly through cyan boxes for shield, green for gas, and yellow for bullets.

The top row shows shield, gas, bullets, score, and lives. The north-up minimap uses dots for enemies, an arrow for your plane, and `S`, `G`, and `B` for shield, gas, and bullet drops. Gas drains in flight, burns faster during boost, and leaves the plane gliding when empty. You start with three lives and lose one each time the plane is destroyed. A new life starts at a different position in the current world, with replenished supplies and your score and dropped items available. The game ends when the lives counter reaches zero.

The graphics panel uses the same keys as the STIV gallery. On terminals with key-release events, boost ends when you release Space. Other terminals use key repeat and a short timeout. [Flight source](../examples/flight/main.v)

## Gallery

The gallery examples show a textured donut, a glazed teapot, and a bouncing red-and-white Amiga Boing Ball over a reflective checkerboard floor. White columns recede into the fog on both sides of the gallery.

### Image files

`v run examples/render` writes `v3d.ppm`. Pass an output filename to choose the format by extension. The optional second argument sets the animation pose in seconds. `make ppm` writes `build/demo.ppm`.

```sh
v run examples/render
v run examples/render /tmp/gallery.png 1.1
make render BACKEND=image
./build/image /tmp/gallery.jpg 1.1
```

### Terminal

```sh
make render BACKEND=stiv
./build/stiv
./build/stiv --stereo
./build/stiv mono 1.1
./build/stiv --once mosaic
```

Press **V** to toggle side-by-side stereo, or start with `--stereo`. The left eye is on the left and the right eye is on the right. Both views use the same animation pose and keep the gallery's aspect ratio. For a still pair, run `./build/stiv --stereo --once`.

The interactive viewer starts with animation running and fits the scene to the terminal as you resize it. The footer shows the measured render FPS. Hold **W/S** to move, **A/D** to turn, **Q/E** to strafe, and **N/P** to change altitude. Use **K/J** to look up/down, or use the arrow keys. **Space** jumps, **T** toggles animation, and **Escape** quits.

Movement uses key press and release events on Windows and terminals that support the Kitty keyboard protocol. On legacy terminals, auto-repeat keeps movement active and a short timeout stops it. The terminal patch updates changed spans on each row and keeps the controls in place. [Kitty keyboard protocol](https://sw.kovidgoyal.net/kitty/keyboard-protocol/)

Press **`,`** to open render options. Press **1** to toggle reflections, **2** for bump mapping, **3** for bilinear texture filtering, or **4** for fog. Press **5** for a smaller raster or **6** for a larger one. The presets wrap through 100%, 90%, 80%, 75%, 67%, 60%, 50%, 40%, 33%, and 25%. STIV scales the framebuffer to the same terminal area. Changes appear immediately. Press **`,`** or **Escape** to close the menu.

Press **8** to cycle Braille, ASCII, half blocks and mosaic. Older Vit versions skip mosaic. Press **7** to toggle the background for Braille or ASCII, or grayscale for half blocks. Press **9** to switch between truecolor and ANSI 256 colors. Braille and ASCII also offer monochrome through this key.

Press **0** to cycle the FPS cap through **Max**, **10**, **20**, **30**, and **60**. The viewer starts capped at 30 FPS and sleeps between capped frames. Max renders as fast as the renderer and terminal can keep up.

Use `--once` to print a single frame. STIV also prints a single frame automatically when running without an interactive terminal. The default uses ANSI 24-bit color with Unicode Braille. Pass `--256` for ANSI 256-color output in any color mode. Use `fg` for foreground-only Braille, `mono` for monochrome Braille, `ascii` for monochrome ASCII, `ascii-color` for foreground-only ASCII, or `ascii-bg` for ASCII with both colors. Use `blocks` for color half blocks, `gray-blocks` for grayscale half blocks or `mosaic` for two-color blocks sampled at 2 × 4 pixels per cell.

```sh
./build/stiv --256
./build/stiv --once --256 ascii-bg 1.1
./build/stiv --once mono 1.1
./build/stiv ascii > /tmp/gallery.txt
```

### SDL2 and V UI viewers

Both viewers start with animation running. The optional `seconds` argument sets the starting point on the animation timeline.

| Input | Action |
| --- | --- |
| W / S | Move forward / backward |
| A / D | Turn left / right |
| Q / E | Strafe left / right |
| N / P | Descend / rise |
| K / J | Look up / down |
| Arrow keys or left mouse drag | Look around |
| Space | Jump |
| T | Pause or resume animation |
| Escape | Close the window |

Install the SDL2 development package and make sure `pkg-config` can find `sdl2`.

```sh
make render BACKEND=sdl
./build/sdl 1.1
```

The V UI viewer needs the `ui` module from `vlang/ui`. Its Make target omits `-prod` by default because V 0.5.2 treats upstream deprecation warnings as production errors. [V UI installation](https://github.com/vlang/ui#installation)

```sh
v install ui
make render BACKEND=vui
./build/vui 1.1
```

Each build of `examples/render` includes the selected presenter. For direct `v` builds, use `-d v3d_stiv`, `-d v3d_sdl`, or `-d v3d_vui`. The image presenter is the default.

### Native viewer

The native `gg` viewer starts with animation running and renders again when the camera or animation changes. Resizing reuses the uploaded texture. Active rendering targets 30 fps.

| Keys | Action |
| --- | --- |
| W / S | Move forward / backward |
| A / D | Turn left / right |
| Q / E | Strafe left / right |
| N / P | Descend / rise |
| J / K | Look up / down |
| Arrow keys | Look around |
| Space | Toggle animation |
| F | Toggle display filtering |
| Escape | Close the window |

The viewer defaults to pixelated nearest-neighbor scaling. To start with smooth linear filtering, build the viewer and pass `--filter linear`.

```sh
make build/native
./build/native --filter linear
```
