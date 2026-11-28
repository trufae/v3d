# V3D Flight

Fly a chase-camera plane over procedurally generated terrain and sea. Shoot down enemy aircraft and collect the shield, gas, and ammo they drop. You have three lives per game.

## Run locally

Run these commands from the repository root with V 0.5.2.

| Frontend | Run | Build only |
| --- | --- | --- |
| STIV terminal | `make flight` | `make build/flight` |
| SDL2 | `make flight-sdl` | `make build/flight-sdl` |
| V UI | `make flight-vui` | `make build/flight-vui` |

SDL2 needs its development headers and library. For a native build, check that `pkg-config --cflags --libs sdl2` resolves the SDL2 installation for your host. V UI needs the `ui` module, installed with `v install ui`. The terminal build uses V's standard library and an interactive terminal.

## Configure SDL2 for a handheld

Edit [sdl_config_d_v3d_sdl.c.v](sdl_config_d_v3d_sdl.c.v) and rebuild the SDL binary.

- Set `sdl_window_width` and `sdl_window_height` to choose the initial window size. Set `sdl_fullscreen = true` to fill the display using its current video mode.
- Set `sdl_frame_width` and `sdl_frame_height` to choose the software framebuffer and its aspect ratio. For a 640×480 display, try a 320×240 framebuffer. SDL scales it to fit. The framebuffer supports widths from 240 to 4096 and heights from 160 to 4096.
- Edit `sdl_flight_keys` for controls that emit SDL keyboard events, or `sdl_flight_buttons` for an SDL-recognized GameController. The left side is the physical key or button, and the right side is the flight control from the table below. For example, to move fire to X, bind `int(C.SDL_CONTROLLER_BUTTON_X)` to `.f` and move or remove the old X binding. Update `sdl_restart_label` if you change the restart bindings.
- Lower raster scale in the graphics menu to reduce rendering work while keeping the HUD at framebuffer resolution.

Flight uses the first SDL GameController it finds and supports plugging it in after launch. For a controller that exposes only a joystick interface, SDL can load a device mapping from `SDL_GAMECONTROLLERCONFIG`.

## Controls

| Action | Keyboard | Default SDL GameController | Binding |
| --- | --- | --- | --- |
| Pitch up / down | S or J / W or K, or Up / Down | D-pad Up / Down | `.up` / `.down` |
| Turn left / right | A / D, or Left / Right | D-pad Left / Right | `.left` / `.right` |
| Bank left / right | H / L | Left / right shoulder | `.h` / `.l` |
| Fire | F or P | A | `.f` |
| Boost | Hold Space | Hold B | `.space` |
| Raise / lower cruise speed | + or = / - | Right stick click / X | `.equal` / `.minus` |
| Restart after a crash or game over | R | Y | `.r` |
| Open / close graphics settings | Comma | Start | `.comma` |
| Quit | Q | Back | `.q` |
| Close settings or quit | Esc | | `.escape` |

The mouse wheel pitches up or down. Horizontal scrolling or Shift plus the wheel turns left or right. In SDL2 and V UI, use Up/Down to select a graphics setting and Fire or Left/Right to change it. Press 1–4 for reflections, bump mapping, bilinear textures, and fog, 5/6 to decrease/increase raster scale, and 0 to cycle the FPS cap. STIV also has 7–9 for terminal color and glyph settings.
