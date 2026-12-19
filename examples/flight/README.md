# V3D Flight

Fly a chase-camera plane over procedurally generated terrain and sea. Shoot down enemy aircraft and collect the shield, gas, and ammo they drop. Enemy shots cost one shield point and ramming costs two. You have three lives per game.

## Run locally

Run these commands from the repository root with V 0.5.2.

| Frontend | Run | Build only |
| --- | --- | --- |
| STIV terminal | `make flight` | `make build/flight` |
| SDL2 | `make flight-sdl` | `make build/flight-sdl` |
| V UI | `make flight-vui` | `make build/flight-vui` |

SDL2 needs its development headers and library. For a native build, check that `pkg-config --cflags --libs sdl2` resolves the SDL2 installation for your host. V UI needs the `ui` module, installed with `v install ui`. The terminal build uses V's standard library and an interactive terminal.

## Run in a browser

With Emscripten's `emcc` on your path, run `make flight-web` from the repository root. The build uses V's `wasm32_emscripten` target and writes `flight.wasm` and its loader into `examples/flight/web/`. Serve the folder over HTTP and open `http://localhost:4001/`.

```sh
cd examples/flight/web
v -http
```

On a phone or tablet, tap **Touch controls** to show the steering and action buttons. Hold a direction while firing or boosting, and use **Menu** to open or close graphics settings.

## Configure SDL2 for a handheld

The Linux ARM64 build uses fullscreen and a 320×240 framebuffer for 4:3 handheld displays such as the GKD Bubble. Lower **Raster scale** in the graphics menu to reduce rendering work while keeping the HUD at framebuffer resolution.

Press **Start** or **Menu** to open graphics settings. Use the **D-pad** or **left stick** to navigate, **A** to change the selected setting, and **B** to return to flight. On the Bubble, Menu is the Function1 button under the stock-kernel controller mapping. [PlumOS Bubble physical controls](https://github.com/game-de-it/plumOS-Bubble/blob/main/docs/validation/2026-09-02-bubble-physical-input-map.md)

Flight accepts connected SDL GameControllers, including devices plugged in after launch. It includes the [PlumOS mapping for the Bubble's built-in controller](https://github.com/game-de-it/plumOS-Bubble/blob/main/package/portmaster-bubble/plumos/bin/plumos-portmaster-runtime). For other handhelds or firmware layouts, the launcher can supply a standard SDL mapping through `SDL_GAMECONTROLLERCONFIG` or point `SDL_GAMECONTROLLERCONFIG_FILE` to a controller database. [PortMaster packaging guide](https://portmaster.games/packaging)

## Build for Linux arm64

The GKD Bubble workflow in `../cheapbin/Makefile.sdl` targets AArch64 Linux with an SDL2 development sysroot. Use an SDK or sysroot compatible with your firmware. The build uses SDL2 headers from that SDK or compatible upstream headers and links against an AArch64 Linux SDL2 library. Only the runtime library must be on the handheld. Flight has no direct ALSA dependency.

With an AArch64 GNU toolchain and the target `pkg-config` wrapper from the Cheapbin workflow:

```sh
make flight-sdl-arm64
```

With Zig and a sysroot containing the SDL2 headers in `usr/include/SDL2` and the library in `usr/lib/aarch64-linux-gnu` or `usr/lib`:

```sh
make flight-sdl-arm64 \
  ARM64_CC='zig cc -target aarch64-linux-gnu' \
  SYSROOT=/path/to/gkd-sysroot
```

The target looks for `libSDL2.so` or the versioned `libSDL2-2.0.so.0` in those directories. You can override `ARM64_SDL_CFLAGS` and `ARM64_SDL_LIBS` for a different SDK layout. Use the same firmware-compatible libc and dynamic loader as your working handheld build.

Copy `build/flight-sdl-aarch64` to the handheld and run it from the same SDL environment as Cheapbin. Flight generates its assets at runtime. If your launcher bundles shared libraries in a sibling `lib` directory, set `LD_LIBRARY_PATH` to include that directory before launching, as Cheapbin's launcher does.

## Controls

| Action | Keyboard | Default SDL GameController | Binding |
| --- | --- | --- | --- |
| Pitch up / down | S, K, or Down / W, J, or Up | D-pad or left stick Up / Down | `.s` / `.w` |
| Turn left / right | A / D, or Left / Right | D-pad or left stick Left / Right | `.left` / `.right` |
| Bank left / right | H / L | Left / right shoulder | `.h` / `.l` |
| Fire | F or P | A | `.f` |
| Boost | Hold Space | Hold B | `.space` |
| Raise / lower cruise speed | + or = / - | Right stick click / X | `.equal` / `.minus` |
| Restart after a crash or game over | R | Y | `.r` |
| Open / close graphics settings | Comma. SDL also accepts Enter, F1, and the Menu key. | Start or Guide/Menu | `.comma` |
| Close the menu or quit from flight | Esc | Back/Select | `.escape` |
| Quit | Q | | `.q` |

The mouse wheel pitches up or down. Horizontal scrolling or Shift plus the wheel turns left or right. In graphics settings, select the previous or next row with Up/Down, W/S, or K/J. Use Fire, Left/Right, A/D, or H/L to change the selected setting. Press 1–4 for reflections, bump mapping, bilinear textures, and fog, 5/6 to decrease/increase raster scale, and 0 to cycle the FPS cap.

In terminal Flight and VTK Flight, press **8** to cycle Braille, ASCII, half blocks and mosaic (when supported by Vit). Press **7** to toggle background color for Braille or ASCII, or grayscale for half blocks. Press **9** to switch between truecolor and ANSI 256 colors. This key also selects monochrome when using Braille or ASCII.
