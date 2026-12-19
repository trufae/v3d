# V3D

V3D is a software 3D engine for V. Its core depends only on the V standard library and renders to an RGB framebuffer. Optional presenter modules write PPM, PNG, and JPEG or display frames through STIV, SDL2, `gg`, or V UI.

![V3D demo with a donut, teapot, and red-and-white Amiga Boing Ball reflected in a checkerboard floor](v3d.jpg)

Terminal output and the C bindings use [V Image Terminal](https://github.com/trufae/vit).
Make looks for `vit/`, `../vit/` and installed V modules, then clones VIT into
`build/deps/vit` if needed. Set `VIT_DIR=/path/to/vit` for an offline build.
The shared library includes its terminal renderer. Neither VTK nor a separate
VIT library is required at runtime.

Run `make lib` to build the [C API](doc/c-api.md), `make test-lib` to test it
and `make install-lib PREFIX="$HOME/.local"` to install it. Run `make c-example`
to render a scene from C to `build/v3d-c.ppm`. The default build is headless.
Use `make build/native` for the graphical viewer.

## Build all three libraries

With V, Make, a C compiler and pkg-config on your PATH, keep the checkouts
side by side and run the integration test from the parent directory.

```sh
make -C v3d test-stack
```

This stages the three libraries in `v3d/build/sdk` and runs a
[headless C client](tests/shared/stack.c) against their installed headers.
It compares VIT and V3D terminal output and draws the same RGB frame into VTK.
On Linux it also tests V3D worker threads with all three libraries loaded.
Use VTK's standalone `make lib` for this combination. The full desktop runs
its own workers and can compete with V3D for process signals.

```sh
export PKG_CONFIG_PATH="$PWD/v3d/build/sdk/lib/pkgconfig:$PKG_CONFIG_PATH"
cc demo.c $(pkg-config --cflags --libs v3d vit vtk) -o demo
```

## Documentation

- [Build and run the examples](doc/examples.md)
- [Play the STIV promo in your terminal](examples/promo/README.md) with `make play-promo`
- [Spin the r2ai logo in 3D](examples/r2ai/README.md) with `make play-r2ai`
- [Render a scene and attach a frontend](doc/rendering.md)
- [Measure rendering performance](doc/rendering.md#rendering-benchmark) with `make bench`
- [Materials and reflections](doc/materials.md)
- [Animation and movement](doc/animation-and-movement.md)
