# V3D

V3D is a software 3D engine for V. Its core depends only on the V standard library and renders to an RGB framebuffer. Optional presenter modules write PPM, PNG, and JPEG or display frames through STIV, SDL2, `gg`, or V UI.

![V3D demo with a donut, teapot, and red-and-white Amiga Boing Ball reflected in a checkerboard floor](v3d.jpg)

Terminal output and the C bindings use [V Image Terminal](https://github.com/trufae/vit).
For a local build, keep the `vit` checkout beside `v3d` or install it on the V module path.

Run `make shared` to build the [C API](doc/c-api.md) in `build/`. Run
`make c-example` to render a scene from C to `build/v3d-c.ppm`.

## Documentation

- [Build and run the examples](doc/examples.md)
- [Play the STIV promo in your terminal](examples/promo/README.md) with `make play-promo`
- [Spin the r2ai logo in 3D](examples/r2ai/README.md) with `make play-r2ai`
- [Render a scene and attach a frontend](doc/rendering.md)
- [Measure rendering performance](doc/rendering.md#rendering-benchmark) with `make bench`
- [Materials and reflections](doc/materials.md)
- [Animation and movement](doc/animation-and-movement.md)
