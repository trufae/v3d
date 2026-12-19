# radare2 cinematic promo

A silent 30-second animation in V. All 900 frames are drawn by v3d at 30 fps.
The terminal output and iaito views are illustrative. Rendering requires no
radare2 installation, external footage, or Python environment.

## Play in the terminal

From the repository root, run `make play-promo`. This builds the V program
and starts the animation in STIV. After building, `./build/promo` plays it
again. Playback needs a terminal and the fonts listed below.

If you're already inside `examples/promo/`, build the whole directory so V includes
the other scene files that define types like `Key`.

```sh
v -prod -o promo .
./promo
```

You can also build and play in one step with `v -prod run .`.

### Choose the STIV renderer

```sh
./promo blocks
./promo braille
./promo --256 ascii-bg
```

Press **M** while playing or paused to cycle through glyph styles. The bottom line shows the current mode. You can also launch
any available mode directly, e.g. `./promo stiv gray-blocks`.

| Mode | Appearance |
| --- | --- |
| `ascii-color` | Colored ASCII on the terminal background (default) |
| `ascii-bg` | ASCII with foreground and background colors |
| `ascii` | Plain ASCII |
| `blocks` | Colored upper and lower half blocks |
| `gray-blocks` | Grayscale half blocks |
| `mosaic` | Two-color Unicode blocks with 2 × 4 samples per cell (requires mosaic support in Vit) |
| `braille` | Braille dots with foreground and background colors |
| `fg` | Colored Braille on the terminal background |
| `mono` | Monochrome Braille |

The 30-second animation loops until you quit. Enlarge the terminal for
more detail. The picture stays centered when the window changes size.

| Key | Action |
| --- | --- |
| M / 8 | Cycle ASCII, half blocks, mosaic and Braille |
| 7 | Toggle the background, or grayscale in block mode |
| 9 | Cycle truecolor, ANSI 256 and, for ASCII and Braille, monochrome |
| Space | Pause or resume |
| Left / Right | Seek backward or forward one second |
| R | Restart and play |
| H | Hide or show the controls |
| Q / Esc / Ctrl+C | Quit |

Use `--256` for terminals with a limited palette. Setting `NO_COLOR`
selects plain ASCII by default. An explicit mode overrides this.
Use `./promo --help` for a quick reference.
Redirecting input or output prints one frame, as does `./promo --once`.
Single frames default to plain ASCII. Choose a mode and frame number
with `./promo --once blocks 390`.

## Export images or video

From the repository root, use V and Make to build the renderer. The shell
script also needs Bash and FFmpeg with libx264 to encode an MP4.

```sh
make promo
./build/promo frame 142 build/title.png
PW=640 PH=360 ./build/promo sheet build/shots.png 0.6 4.7 9 14.1 17.1 19 21.9 26 28.5 29.9667
PW=1280 PH=720 ./examples/promo/build.sh 450 600 build/morph.mp4
./examples/promo/build.sh
```

The last command writes `examples/promo/radare2_cinematic_promo_30s.mp4` at 1920×1080.
MP4 dimensions must be even. Use a 16:9 size for the intended framing.
Frame numbers start at zero and the end of a range is exclusive. The
`frame` command accepts PNG, JPEG, or PPM. The two-column `sheet` command
takes timestamps in seconds. Its total dimensions must fit within
v3d's 4096×4096 limit. Set `PW` and `PH` to the size of each tile.

`./build/promo raw START END` streams packed RGB24 to standard output.
Frame generation is deterministic for fixed fonts and dimensions, so
independent ranges can be rendered in any order. Run `make check-promo`
to check the timeline and replay frames in reverse order.

## Fonts

The optional v3d font module reads trusted TrueType files through V's
`x.ttf`. The renderer searches common Linux, macOS and Windows font
locations. Override any face with the path to a local .ttf file.

| Variable | Use | Original face |
| --- | --- | --- |
| `PROMO_TITLE` | Extruded title | Archivo Black |
| `PROMO_SANS` | Captions and dock headings | Fira Sans ExtraBold |
| `PROMO_MONO` | Listings | DejaVu Sans Mono |
| `PROMO_BOLD` | Commands and key legends | DejaVu Sans Mono Bold |

## Edit the sequence

`Movie.render` in [main.v](main.v) dispatches on absolute time. Each shot
sets its camera, draws into `frame`, and returns parameters for the shared
transition and grading code in [stage.v](stage.v). The smaller `layer`
frame is reused for reflections, haze, the grid glow and bloom.

| Seconds | Source | Visuals |
| --- | --- | --- |
| 0–5 | [keyboard.v](keyboard.v), [titles.v](titles.v) | Key presses, sparks, camera dive and title reveal |
| 5–10 | [listing.v](listing.v) | Terminal typing, scrolling, analysis output |
| 10–15 | [listing.v](listing.v) | Moving hex stream, decoding listing and highlights |
| 15–20 | [morph.v](morph.v) | 22,000 particles move between glyph masks |
| 20–25 | [graph.v](graph.v) | Camera splines, graph growth and moving pulses |
| 25–30 | [iaito.v](iaito.v), [titles.v](titles.v) | Linked selections, pullback, tagline and light sweep |

The command windows, graph nodes, key legends and titles are textures on
oriented world-space panels. The captions use screen-space sprites in
1920×1080 design coordinates. See [compositing](../../doc/rendering.md#compositing-and-captions)
and [camera paths](../../doc/animation-and-movement.md#camera-paths-and-easing)
for the reusable APIs.
