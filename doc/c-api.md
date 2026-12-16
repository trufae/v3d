# V3D C API

The [public header](../include/v3d.h) exposes the software renderer to C99 and
C++ clients. The library needs no display server or windowing toolkit.

## Build and test

Run these commands from the checkout with V, GNU Make and a C compiler
installed. On Windows use MinGW GCC in an MSYS2 shell.

```sh
make shared
make test-shared
make c-example
```

`make lib` and `make test-lib` are equivalent to the first two commands.
The tests compare C and V record sizes and field offsets, then run a linked
C client. The [example](../examples/c/render.c) writes `build/v3d-c.ppm`.

| Platform | Output |
| --- | --- |
| macOS | `build/libv3d.dylib` |
| Linux | `build/libv3d.so` |
| Windows | `build/v3d.dll` and `build/libv3d.dll.a` |

On macOS or Linux, compile a client directly against the checkout with

```sh
cc -std=c99 -Iinclude examples/c/render.c -Lbuild -lv3d \
    -Wl,-rpath,"$PWD/build" -o build/render-c
./build/render-c build/scene.ppm
```

On Windows, keep the DLL beside the client or on `PATH`.

```sh
gcc -std=c99 -Iinclude examples/c/render.c -Lbuild -lv3d -o build/render-c.exe
./build/render-c.exe build/scene.ppm
```

## Install and link with pkg-config

```sh
make install PREFIX="$HOME/.local"
export PKG_CONFIG_PATH="$HOME/.local/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
cc -std=c99 examples/c/render.c $(pkg-config --cflags --libs v3d) -o render-c
```

The default prefix is `/usr/local`. Set `DESTDIR` to stage a package. Installed
headers go in `include`, libraries in `lib`, and the Windows DLL in `bin`.

## Render a frame

The main thread has a default context. A frame owns its output buffers and a scene
owns its objects and lights. Reuse both between renders. Pass live handles to
the functions below and free each handle once. Both free functions accept
`NULL`. Use V's default garbage collector for native builds so released
storage can be reclaimed.

```c
#include <v3d.h>

bool draw(void (*present)(const uint8_t *, int, int)) {
    v3d_frame *frame = v3d_frame_new(640, 480);
    v3d_scene *scene = v3d_scene_new();
    v3d_camera camera = v3d_look_at((v3d_vec3){3, 2, 4}, (v3d_vec3){0, 0, 0});
    bool ok = frame && scene &&
        v3d_scene_add_box(scene, 1, (v3d_vec3){2, 2, 2}, (v3d_color){0.2f, 0.6f, 1}) &&
        v3d_frame_render(frame, scene, &camera, NULL);
    if (ok) present(v3d_frame_rgb(frame), 640, 480);
    v3d_scene_free(scene);
    v3d_frame_free(frame);
    return ok;
}
```

- Width and height must each be 1 through 4096. An invalid size returns
  `NULL` from creation or `false` from resize and leaves an existing frame intact.
- The RGB view is read-only, with three bytes per pixel, red first, no padding,
  and the top row first. Copy or upload it before the next draw, resize or free.
- Use unique nonzero object IDs. Mesh counts are in triangles. Texture lengths
  are in bytes and must equal `width * height * 3`. Both inputs are copied.
  Colors and RGB8 texture samples represent linear light. Material reflection
  ranges from 0 to 1 and traces one bounce. Setting a material keeps the texture.
- Use `v3d_scene_set_transform` each frame to animate an object. Start with
  scale `{1, 1, 1}`. Removing an object releases its ID. Clearing a scene resets
  objects, lights, background, ambient light and fog.
- `v3d_look_at` uses Y up and chooses a perpendicular up vector for vertical
  or nearly vertical views. Adjust the vertical field of view in degrees,
  clipping distances and optical shift in frame heights before rendering.
  Call `v3d_camera_validate(&camera)` to check a camera before use. The eye and
  target must define a finite, nonzero direction. An explicit up vector must be
  finite, nonzero and neither parallel nor nearly parallel to that direction.
  Rendering, rays and movement reject invalid cameras with `V3D_INVALID_ARGUMENT`
  and leave the camera unchanged.
- For render options, pass `NULL` or start with `v3d_render_options_default()`. Zero exposure in
  this record selects 1 so designated initializers work. For a fade to black,
  `v3d_frame_finish` accepts literal zero exposure.
- `v3d_frame_project` gives top-left-relative pixel coordinates and view depth.
  Coordinates may lie outside the frame. `v3d_frame_pick` reports the opaque
  surface ID and depth at a pixel. Both return `false` when no result is available.

For immediate drawing, call `v3d_frame_begin`, draw world-space triangles,
lines or points, then call `v3d_frame_finish(frame, 1, 0)`. This path needs
only a frame and camera. Each begin clears color, depth and picking.

## Binary compatibility

Compare `v3d_abi_major()` with `V3D_ABI_MAJOR` and require
`v3d_abi_minor() >= V3D_ABI_MINOR` before using the API. A loader that
cannot resolve the version functions is using the original 1.0 API.
These numbers describe the C interface independently of the package version.
Only the `v3d_*` entries declared in the header are public. V also exports an
internal `_v_interface_exports` table on some platforms when the model loaders
use standard-library interfaces. Clients should ignore it.

Within a major release, keep all published function signatures and record
layouts fixed, including records passed by pointer. Add a new record and
entry point for extra settings. Keep the original entry point as a wrapper
using the old defaults. Increment the minor version for additive releases
and the major version for incompatible changes.

## Errors

On a failed operation, inspect `v3d_last_error_code()` or print
`v3d_last_error()`. Copy the string before another failure or
`v3d_clear_error()`. Successful calls leave the last error intact.
A query with no matching surface or object reports `V3D_NOT_FOUND`.
Each context has its own diagnostic state.

## Contexts and worker threads

To parallelize one scene, call `v3d_frame_set_workers(frame, 4)`.
The limit includes the caller (1–64, default 1) and survives resize.
The call to render or draw remains synchronous. Internal workers need
no additional contexts. Scenes with shader callbacks and immediate
draws always execute on the calling thread.

A single-threaded client can use the implicit main-thread context. To isolate
assets and diagnostics or render concurrently, call `v3d_context_new()` on
each worker before calling any other V3D function. Check for `NULL` and
return from the worker on failure. Creation selects the new context.

```c
v3d_context *ctx = v3d_context_new();
if (ctx) {
    v3d_frame *frame = v3d_frame_new(320, 240);
    /* Create the scene and render on this thread. */
    v3d_frame_free(frame);
    v3d_context_free(ctx);
}
```

Only the creating thread may select a context with `v3d_context_make_current`
or destroy it. Handles belong to the context current at creation. Passing
them to another context reports `V3D_INVALID_ARGUMENT`. Copy RGB data before
sending it to another thread. Freeing a context invalidates all its handles
and borrowed views. Freeing the active context restores the most recently
active remaining context. Free every worker context before the thread exits.
The final free detaches a worker registered by V3D. See the [threaded
test](../tests/shared/threads.c) for a complete example.

See [Loading geometry](rendering.md#loading-geometry) for OBJ, glTF and GLB.

## Sharing assets

Create a mesh with `v3d_mesh_new` or `v3d_mesh_box` and a material with
`v3d_material_new`. Attach an optional `v3d_texture_new` with
`v3d_material_set_texture`. Call `v3d_scene_add_instance` with a different
ID for each placement, even across scenes. Instances share immutable buffers
and take a snapshot of material settings. Use `v3d_scene_apply_material` to
replace a snapshot. Release each handle once using the matching `_free` call
as soon as the caller is done with it. Existing instances keep their buffers.
See `test_resources` in [the C tests](../tests/shared/smoke.c).

## Movement and animation

`v3d_camera_turn` and `v3d_camera_bank` take relative angles in radians.
Use `v3d_camera_move_local` for free movement or `v3d_scene_move_camera`
for sliding against colliders. Both move the eye and target together.
The latter returns whether contact occurred, including initial overlap.
A clear path still applies the full movement.

Attach a local AABB with `v3d_scene_set_collider`. To animate a mesh and
its collider together, attach a copied array of `v3d_keyframe` values
with `v3d_scene_set_animation`. Use strictly increasing times starting at
zero and scale `{1,1,1}` for normal size. Call `v3d_scene_animate` with
absolute seconds before rendering or querying the scene. Detaching a track
keeps the most recently sampled transform.

## Inspecting a scene

Use `v3d_scene_has_object` for indexed membership tests. Enumerate visible IDs
with `v3d_scene_object_id(scene, i)` for indices below
`v3d_scene_object_count(scene)`. Store IDs across edits because removing an
object shifts the following indices. The [V helpers](rendering.md#managing-scene-objects)
use the same ID and ordering rules.

## Full render options

Start with `v3d_render_options_v2_default()` and pass the result by address to
`v3d_frame_render_v2` or `v3d_frame_draw_scene_v2`. Both accept `NULL` for the
V `RenderOptions{}` defaults. Reflections, bump mapping, bilinear filtering
and fog are enabled. Shadows, depth prepass and triangle tracking are disabled.
Set `track_triangles` to query a zero-based mesh index with `v3d_frame_triangle_at`.
Exposure defaults to one. Zero gives black in a full render. When drawing
between begin and finish, finish supplies exposure and bloom.

## Material descriptors

```c
v3d_material_desc d = v3d_material_desc_default();
d.color = (v3d_color){0.2f, 0.6f, 1};
d.reflection = 0.25f;
v3d_material *material = v3d_material_create(&d);
```

The [material defaults](materials.md) match V. Initialize the descriptor
before setting fields because zero opacity means invisible. Reflection traces
one scene bounce. Supply optional color and height textures through `texture`
and `bump_texture`. The library retains their data when it copies the descriptor.
To replace all settings on an existing instance use
`v3d_scene_set_material_desc(scene, id, &d)`. Invalid values leave it unchanged.
Release a created handle with `v3d_material_free`.

## Transform scale

Use `v3d_scene_set_uniform_scale` for one factor or `v3d_scene_set_scale` for
three. Both replace the existing scale and preserve position and rotation.
`v3d_scene_get_transform` fills a `v3d_transform_update` with the current
values, including the sampled scale of an animated object.

## Limits

Query `v3d_limits limits = v3d_get_limits();` before allocating a frame
or choosing mesh subdivisions. The [renderer limits table](rendering.md#renderer-limits)
describes which requests fail, which clamp and which draw nothing.

## Linear RGB conversions

Use `v3d_color_rgb8(255, 128, 0)` or `v3d_color_rgb24(0xff8000)` for the
same linear color. See the [conversion table](materials.md#linear-rgb-conversions)
for packing order, rounding and HDR behavior.

## Reflections

Set an equirectangular texture with `v3d_scene_set_environment` and a world
plane with `v3d_scene_set_mirror`. Pass `NULL` to clear either setting.
Use `v3d_material_set_reflection` before instancing or reapplying a material.
Choose `V3D_REFLECTION_ENVIRONMENT`, `V3D_REFLECTION_SCENE` (one bounce)
or `V3D_REFLECTION_PLANAR` (the shared mirror plane), with strength in [0, 1].

## Frustum queries

Create a `v3d_frustum_new` snapshot for each camera and viewport change.
Use `v3d_frustum_intersects` to conservatively test world-space bounds,
including flat panels. A miss leaves the previous error unchanged.
Release the snapshot with `v3d_frustum_free`.

## Panels, sprites and overlays

Draw world-space panels with a center, size and right/up axes. Draw sprites
with a pixel center and size, plus a horizontal tilt in radians. Call both
before finish. Panels test depth by default and sprites ignore it. Neither
changes picking. Start with `v3d_blend_default()` or pass `NULL`.
After finish, use `v3d_frame_overlay` for a clipped, nearest-filtered HUD.
Use a white tint to preserve the texture colors.

## Painting textures

Start with `v3d_canvas_new`. Paint individual pixels or rectangles with
packed RGB and an alpha byte. A mask uses one coverage byte per input
pixel, including clipped pixels. Use `v3d_canvas_take_texture` once to
transfer the buffers, then free the emptied canvas. The texture stays
usable until `v3d_texture_free`. Query alpha with `v3d_texture_coverage`.

## Compositing and blur

Work on linear frame colors before finishing. For glow, extract
`v3d_frame_highlights` into a smaller frame, soften it and use
`v3d_frame_composite` with additive blending. Layers scale to fit.
Depth blur uses view depth for focus and range. Blur radii, pan and zoom
offsets are in pixels. Row shifts wrap horizontally over a half-open
range of rows. These operations preserve depth and picking.

## Linear output

Use `v3d_frame_finish_linear(frame, NULL)` for clamped, rounded RGB8
without tone mapping or gamma correction. Start with `v3d_grade_default()`
to adjust gain, flash color, vignette, seeded grain and channel split in pixels.
Both finishing functions write the buffer returned by `v3d_frame_rgb`.

## Paths

`v3d_spline_new` fits a natural cubic through at least two waypoints with
strictly increasing times. `v3d_polyline_new` copies vertices and skips
repeated corners. Sample splines by time and polylines by fraction of total
length. Use the same fraction in `v3d_frame_draw_polyline` to draw through
the sampled point. Free paths with their respective `_free` functions.

## Fragment shaders

Use `v3d_material_set_shader` to replace the linear base color after sampling
the texture and before lighting, reflections and fog. A callback runs on
the rendering thread and may also run on reflected surfaces. Read the
fragment only during the call. Avoid calling the renderer from a callback.
The caller owns userdata and must keep it and the callback alive for every
material snapshot in use. Pass a null callback to detach and reapply the
material to update existing instances.

## Saving images

Call `v3d_frame_save_image(frame, "scene.png", 0)` after finishing or adding a
HUD. The file extension selects PNG, binary PPM or JPEG. For JPEG, pass
quality 1 through 100 or use zero for 90. File errors report `V3D_IO_ERROR`.

## Terminal rendering

`v3d_frame_stiv(frame, NULL, 80, 24, V3D_STIV_BRAILLE, false)` returns
a complete UTF-8 image at the requested terminal cell dimensions. Pass true
for ANSI 256 colors. For animation, pass a `v3d_stiv_new()` screen to receive
only changed cells with cursor positioning. An empty string means no change,
and `NULL` signals failure. After clearing the terminal invalidate the screen.
Copy the text before the next STIV render or context destruction. Release the
screen with `v3d_stiv_free`. The library writes nothing to stdout.

## Frame statistics

Call `v3d_frame_enable_stats(frame, true)` before begin or render, then
`v3d_frame_get_stats(frame, &stats)` after finishing. Counters reset on
each successful begin. See [frame statistics](rendering.md#frame-statistics)
for what the counts include.

## Culling

`v3d_frame_set_culling(frame, frustum, backfaces)` controls scene frustum
rejection (on by default) and backface rejection for all triangle draws
(off by default). Counterclockwise faces viewed from the camera are front
faces. Settings persist across resize.

## Caller-owned pixels

After begin and draw, use `v3d_frame_finish_into(frame, exposure, bloom, dst,
length, stride, format)` to tone map straight to your display buffer. The
previous `v3d_frame_rgb` image remains unchanged. To include overlays or
linear grading, finish normally, apply overlays, then call
`v3d_frame_copy_pixels(frame, dst, length, stride, format)`.

Use `V3D_RGB8`, `V3D_RGBA8` or `V3D_BGRA8`. Alpha is 255. Stride is the
byte distance between row starts (zero means tightly packed). Allocate at
least `(height - 1) * stride + row_bytes` bytes for a padded image. Both
sizes must fit in INT32_MAX. Both functions validate the layout before
writing, preserve padding and release the pointer on return.

## Orthographic cameras

Use `v3d_frame_render_ortho` or `v3d_frame_begin_ortho` with a positive
vertical span in world units. Pass the same span to `v3d_camera_ray_ortho`
and `v3d_frustum_new_ortho`. Frame project and unproject use the active view.

## Render targets and viewports

Use `v3d_frame_draw_view` between begin and finish. Pass zero for
perspective or the vertical span for orthographic projection. An optional
scissor clips writes in frame coordinates. Call `v3d_frame_to_texture`
after finish for a snapshot owned by the caller. Release it with
`v3d_texture_free`.

## Groups and parent transforms

Groups use the same IDs, transforms and animation functions as meshes.
Call `v3d_scene_set_parent(scene, child, group)` to attach. A zero parent
detaches. Both operations preserve local transforms. Groups participate in
object enumeration. Use `v3d_scene_local_to_world` and
`v3d_scene_world_to_local` for coordinate conversion.

## Animation interpolation and blending

Call `v3d_scene_set_interpolation` on an installed track. Use one easing
per key interval. `v3d_scene_blend_animations` samples two tracks and
writes the destination local transform once. Source tracks stay attached.
Apply the blend after regular animation each frame.

## Texture sampling

`v3d_texture_with_sampling` returns a new handle sharing the source bytes.
Configure the axes independently and select linear or sRGB data. The optional
mip chain uses alpha-weighted linear colors. Attach the returned texture
to a material and free the handle when done.

## Spotlights and specular highlights

Set `v3d_material_set_specular` on a material before attaching it.
Use `v3d_scene_add_spot_light` with an outward direction and half-angles
in radians, or `v3d_scene_add_point_light_ex` for custom point attenuation.
An exponent of zero keeps brightness constant inside the light range.
