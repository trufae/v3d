# Build and run the examples

Run these commands from the repository root with V 0.5.2.

```sh
make check
make ppm
make native
```

The examples show a textured donut, a glazed teapot, and a bouncing red-and-white Amiga Boing Ball over a reflective checkerboard floor. White columns recede into the fog on both sides of the gallery.

## Image files

`v run examples/render` writes `v3d.ppm`. Pass an output filename to choose the format by extension. The optional second argument sets the animation pose in seconds. `make ppm` writes `build/demo.ppm`.

```sh
v run examples/render
v run examples/render /tmp/gallery.png 1.1
make render BACKEND=image
./build/image /tmp/gallery.jpg 1.1
```

## Terminal

```sh
make render BACKEND=stiv
./build/stiv
./build/stiv mono 1.1
./build/stiv ascii > /tmp/gallery.txt
```

STIV fits the scene to the terminal. The default uses ANSI 24-bit color with Unicode Braille. Use `mono` for Braille without escape codes or `ascii` for plain text.

## SDL2 and V UI viewers

Install the SDL2 development package and make sure `pkg-config` can find `sdl2`. Close the SDL2 window with Escape or the window close button.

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

## Native viewer

The native `gg` viewer starts paused and renders again when the camera or animation changes. Resizing reuses the uploaded texture. Active rendering targets 30 fps.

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
