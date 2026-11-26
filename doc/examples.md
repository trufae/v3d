# Build and run the examples

Run these commands from the repository root with V 0.5.2.

```sh
make check
make ppm
make native
```

Both examples show a textured donut, a glazed teapot, and a bouncing red-and-white Amiga Boing Ball over a black-and-white checkerboard floor that reflects all three objects.

## PPM renderer

`make ppm` writes `build/demo.ppm`. Pass an output path and a clip time in seconds to render another pose.

```sh
./build/ppm /tmp/gallery.ppm 1.1
```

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
