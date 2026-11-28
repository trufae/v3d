# Build and run the examples

Run these commands from the repository root with V 0.5.2.

```sh
make check
make ppm
make native
```

## Colored cube

```sh
v run examples/cube
v run examples/cube /tmp/cube.png
```

The example writes `cube.png` by default. It builds a cube from eight shared corner positions and gives each face two triangles and its own solid material. The camera shows three faces at a time. [Cube source](../examples/cube/main.v)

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
./build/stiv mono 1.1
```

The interactive viewer starts with animation running and fits the scene to the terminal as you resize it. The footer shows the measured render FPS. Hold **W/S** to move, **A/D** to turn, **Q/E** to strafe, and **N/P** to change altitude. Use **K/J** to look up/down, or use the arrow keys. **Space** jumps, **T** toggles animation, and **Escape** quits.

Movement uses key press and release events on Windows and terminals that support the Kitty keyboard protocol. On legacy terminals, auto-repeat keeps movement active and a short timeout stops it. The terminal patch updates changed spans on each row and keeps the controls in place. [Kitty keyboard protocol](https://sw.kovidgoyal.net/kitty/keyboard-protocol/)

Press **`,`** to open render options. Press **1** to toggle reflections, **2** for bump mapping, **3** for bilinear texture filtering, or **4** for fog. Press **5** for a smaller raster or **6** for a larger one. The presets wrap through 100%, 90%, 80%, 75%, 67%, 60%, 50%, 40%, 33%, and 25%. STIV scales the framebuffer to the same terminal area. Changes appear immediately. Press **`,`** or **Escape** to close the menu.

Press **7** to toggle background color for truecolor Braille and ASCII, **8** to switch between Braille and ASCII, and **9** to switch between truecolor and monochrome.

Press **0** to cycle the FPS cap through **Max**, **10**, **20**, **30**, and **60**. The viewer starts capped at 30 FPS and sleeps between capped frames. Max renders as fast as the renderer and terminal can keep up.

Use `--once` to print a single frame. STIV also prints a single frame automatically when running without an interactive terminal. The default uses ANSI 24-bit color with Unicode Braille. Use `fg` for foreground-only Braille, `mono` for monochrome Braille, `ascii` for monochrome ASCII, `ascii-color` for foreground-only ASCII, or `ascii-bg` for ASCII with both colors.

```sh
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
