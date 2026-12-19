# Rendering and frontends

Install the engine from GitHub with `v install https://github.com/trufae/v3d`. The library lives in `lib/v3d/`. Code in this repository can use `import v3d` through the [module alias](../v3d/alias.v). To use a manual checkout, add its `lib/` directory to the V module search path with `-path '/path/to/v3d/lib|@vlib|@vmodules'`.

## Render a scene

```v
import v3d

fn draw() !v3d.Frame {
	mut frame := v3d.new_frame(640, 480)!
	mesh := v3d.box(v3d.vec3(2, 2, 2))
	scene := v3d.Scene{
		objects: [v3d.Object{
			id: 1
			mesh: mesh
			material: v3d.Material{color: v3d.color(0.2, 0.6, 1.0)}
			collider: mesh.bounds()
		}]
		lights: [v3d.Light{direction: v3d.vec3(1, 2, 1)}]
		fog: v3d.Fog{color: v3d.color(0.05, 0.06, 0.09), density: 0.04}
	}
	camera := v3d.look_at(v3d.vec3(3, 2, 4), v3d.Vec3{}, v3d.Lens{})
	frame.render(&scene, camera, v3d.RenderOptions{post_process: v3d.PostProcess{bloom: 0.3}})!
	return frame
}
```

Reuse the frame between renders. `resize` takes pixel dimensions, and projection uses the frame's aspect ratio. Set `Transform` on an object to translate, rotate, or uniformly scale its mesh and collider. Keep separate `Camera` values for different views and pass the one you want to render.

Call `frame.render(&scene, camera, v3d.RenderOptions{reflections: false})!` to skip planar, environment, and ray-traced reflections for a frame. `RenderOptions` also controls bump mapping, bilinear material texture filtering, fog, and post-processing. These switches leave scene material settings intact, so you can restore an effect on the next frame.

When distance fog reaches full opacity, v3d skips fragment shading, including shader callbacks, lighting and reflection sampling. This happens at roughly `4.163 / density` units of view depth. Geometry still contributes to depth, picking, alpha coverage and shadows. Local fog volumes are applied separately.

Existing calls using `render_with_options` or passing just a `PostProcess` to `render` still work.

For immediate-mode rendering, call `begin`, issue `draw_triangle`, `draw_line`, or `draw_point` calls, and call `finish`. `project` maps a world position to pixel coordinates. `pick` returns the depth and object ID of the opaque surface at a pixel. Use nonzero object IDs to identify scene objects. Additive lines and points blend into the color buffer and leave depth and picking intact.

For HUDs and other screen-space graphics, call `frame.overlay` after rendering.
It scales a texture into a `PixelRect` and uses the texture's alpha for
compositing. `camera.frustum(width, height)` can test world-space object bounds
before scene submission. `Lens.shift_y` moves the optical center vertically,
which lets a HUD reserve space without changing the camera angle.

Scene draws cache mesh bounds and skip objects outside each camera's frustum
before submitting triangles. These objects still cast shadows and appear in
reflections. The object and submission counters exclude skipped geometry.
The renderer ignores collision boxes when testing visibility.

`frame.set_culling(frustum, backfaces)` defaults to `(true, false)` and
survives resize. Enable backface culling on consistently wound meshes.
Counterclockwise faces as seen by the camera are front-facing. A negative
scale on one axis flips winding. This affects immediate triangles and scene
draws, including mirror views. Ray queries remain two-sided.

With `RenderOptions.shadows` enabled, cutouts cast shadows using their alpha
coverage. `Scene.shadow_objects` supplies additional casters outside the draw
list, and `Material.no_shadow` prevents a surface from blocking a light.
`RenderOptions.depth_prepass` can reduce lighting work when a scene draws
many overlapping surfaces.

## Attach a frontend

Call `frame.present(mut presenter)!` after rendering. V specializes the call for the concrete presenter type at compile time. Each presenter lives in a separate V module. Import the one your application uses.

| Module | Output |
| --- | --- |
| [`v3d.image`](../lib/v3d/image/image.v) | PPM, PNG, and JPEG files |
| [`v3d.stiv`](../lib/v3d/stiv/stiv.v) | Braille and ASCII with truecolor, ANSI 256 colors, or monochrome, plus half blocks and two-color mosaics |
| [`v3d.sdl`](../lib/v3d/sdl/sdl.c.v) | Resizable SDL2 window |
| [`v3d.vui`](../lib/v3d/vui/vui.v) | Canvas widget for a `gg`-backed V UI window |
| [`v3d.ggframe`](../lib/v3d/ggframe/ggframe.v) | Texture presenter used by the native `gg` example and V UI |

### Save a rendered scene

```v
import v3d.image

fn save_scene() ! {
	frame := draw()!
	mut output := image.Presenter{path: 'scene.png'}
	frame.present(mut output)!
}
```

PPM uses the binary P6 format. V ships PNG and JPEG writers in its `stbi` standard-library module, backed by the bundled stb C library. Set `jpeg_quality` from 1 to 100 for JPEG output. The default is 90. [V `stbi` documentation](https://modules.vlang.io/stbi.html)

### Embed or display a frame

The `v3d.stiv` module supplies the V3D presenter. Import
[`vit`](https://github.com/trufae/vit) for the rendering functions, modes,
colors, viewports, and screen cache. For development keep `vit` beside `v3d`.

- For terminal output, use `stiv.Presenter{}` for truecolor Braille or set its `mode` to `.ascii_background` for truecolor ASCII with a background. Use `.braille_foreground` or `.ascii_color` for foreground-only color, and `.braille_mono` or `.ascii` for monochrome text. `vit.render(frame.rgb(), frame.width, frame.height, .braille)` returns the text for embedding. Use `vit.render_scaled` to sample a smaller RGB framebuffer at the display dimensions. The pure-V implementation follows radare2's `r_cons_image` Braille rendering. [radare2 STIV source](https://github.com/radareorg/radare2/blob/master/libr/cons/stiv.c)
- For ANSI 256 colors, set `color_depth: .ansi256` on the presenter or pass it as the final option to `vit.render`, `vit.render_scaled`, `vit.Screen.update`, or `vit.Screen.update_at`.
- Use `area := vit.fit(frame.width, frame.height, columns, rows)!` and `screen.update_viewport(frame.rgb(), frame.width, frame.height, area, .ascii_color)!` to center an animation. Write the returned ANSI patch on each tick. Clear the terminal and call `screen.invalidate()` when it resizes. Pass `text: [vit.Text{column: 2, row: 1, text: 'V3D'}]` to overlay printable ASCII in viewport cells. The screen tracks changes to the text and restores the underlying image when a label disappears.
- Use `.blocks` for color half blocks or `.blocks_gray` for grayscale half blocks. Each character uses a pair of vertically adjacent pixels.
- With a version of Vit that includes mosaic, use `stiv.Presenter{ mode: .mosaic }` to fit a two-color Unicode block glyph to each 2 × 4 group of pixels.
- For SDL2, call `sdl.open(title, width, height)!` on the main thread, present the frame, and `defer` a call to `window.close()`. For an SDL2 viewer displaying a single frame, call `window.wait_until_closed()!`. In an interactive loop, use `window.wait_event(timeout_ms)!` for input and call `window.repaint()!` on `.redraw` and `.restored` events.
- For V UI, create a `&vui.Presenter{}` and place `presenter.canvas('scene')` in the window layout. `frame.present` stages the latest pixels for the next draw. Call it on the UI thread and refresh the window when you have new content.

To write your own presenter, define `fn (mut p YourPresenter) present(frame &v3d.Frame) !`. `frame.rgb()` returns packed RGB8 in row-major order from the top-left. Treat the buffer as read-only and copy or upload it before the next render if the presenter needs to retain it.

## Compositing and captions

Use `v3d.new_canvas(width, height)!` to paint into a transparent texture. Its
`rect` and `paint` methods replace pixels with a packed RGB color and a byte
of alpha. `mask` draws a colored coverage mask over existing pixels.
`take_texture()` transfers the buffers and empties the canvas.

The optional `v3d.font` module uses V's `x.ttf` to rasterize trusted TrueType
fonts. Reuse a face to cache glyphs. `face.draw` takes a baseline in pixels
and returns the next horizontal pen position for multicolored text.

```v
import v3d
import v3d.font

fn caption(mut frame v3d.Frame, path string) ! {
    mut face := font.load(path)!
    label := face.label('Welcome', 64, 0xff8822, 6)!
    frame.draw_panel(label, v3d.Panel{
        center: v3d.vec3(0, 0, -4)
        width: 3
        height: 3 * f32(label.height) / label.width
    }, opacity: 0.9)
}
```

Draw opaque objects first, then panels back to front, between `begin` and
`finish`. Set the panel's right and up vectors to orient it. For a billboard
use `camera.right()` and `camera.up()`. Panels test opaque depth by default
and preserve picking. Use `draw_sprite` for a screen-space center, pixel
dimensions and a tilt angle in radians. Both accept `Blend` for opacity,
tint and additive rendering. For opaque geometry, `quad` returns two
triangles with UVs spanning the four corners.

Use a smaller second frame for soft reflections or bloom. Extract light with
`layer.highlights(frame, 0.7)`, call `layer.soften(5)`, then add the result
with `frame.composite(layer, additive: true, opacity: 0.5)`. These operations,
`filter`, `depth_blur`, `pan_blur`, `shift_rows` and `zoom_blur` change the
color buffer only. For artwork already authored in display colors, end with
`finish_linear(v3d.Grade{})` to clamp directly to RGB8. Grade can also add
grain, a vignette, a flash color and red/blue separation. The usual `finish`
path still handles HDR lighting and tone mapping.

## Combining a scene with immediate drawing

Use `frame.begin(camera, scene.background)!`, then
`frame.draw_scene(&scene, options)!`, issue more drawing commands, and
call `frame.finish(options.post_process)` once. The C equivalent is
`v3d_frame_begin`, `v3d_frame_draw_scene`, drawing calls, and
`v3d_frame_finish`. Draws share depth and picking. Scene lights and
reflection geometry belong to that scene. Volume fog affects the accumulated
frame, so draw HUDs afterwards.

## Indexed meshes

Use `v3d.indexed_mesh(vertices, indices)!` or `v3d_mesh_indexed` to share
vertices between triangles. Both copy the input and validate zero-based
index triples. Reuse a mesh across objects with independent transforms.
Use `mesh.triangle_count()` and `mesh.triangle_at(i)` for either storage
format. The `triangles` field contains only directly supplied triangles.

## Primitive meshes

`sphere`, `capsule`, `cylinder`, `cone`, `torus`, `plane` and `grid`
create centered indexed meshes with normals and UVs. In C use the matching
`v3d_mesh_*` constructors. The axis is Y and the ground plane is XZ.
Capsule height excludes its rounded ends and rings are per hemisphere.
Torus radii measure center-to-tube and tube thickness (radius), respectively.
Use positive sizes, at least three radial segments and at least two sphere
stacks. Invalid or excessive subdivisions return an error.

## World-space picking

`frame.unproject(projection)` reverses projection using camera-space depth.
For a pixel hit use its depth and add 0.5 to both integer coordinates.
For geometry queries without rendering, use `camera.ray(width, height, x, y)!`
and `scene.raycast(ray, max_distance)`. The nearest hit includes the object ID,
zero-based mesh triangle, world-space position and interpolated normal, UVs,
and distance along the normalized ray. Distances must exceed 0.0001 and be
below the limit. The C equivalents are `v3d_frame_unproject`,
`v3d_camera_ray` and `v3d_scene_raycast`.

## Loading geometry

Import `v3d.obj` and use `obj.load(path)!` or `obj.parse(text)!` for Wavefront
OBJ. Positions, normals, texture coordinates, relative indices and convex
polygon faces are supported. V texture coordinates are flipped vertically
from OBJ convention. Groups are combined and missing normals are generated
per triangle.

Import `v3d.gltf` for `gltf.load(path, mesh_index, primitive_index)!` or
`gltf.parse(bytes, mesh_index, primitive_index)!`. Select a triangle primitive
in a glTF 2.0 or GLB file by its zero-based indices. Positions, normals and
the first UV set support float32 data, including interleaved buffers. Indices
may be unsigned 8, 16 or 32 bit or omitted. File loading supports relative
local buffers. Memory loading supports GLB binary chunks and embedded base64.
Sparse and compressed attributes are unsupported.

These loaders extract local geometry only. Supply transforms, materials and
textures separately. They do not import scene graphs, skeletons or animations.
The C equivalents are `v3d_mesh_load_obj`, `v3d_mesh_parse_obj`,
`v3d_mesh_load_gltf` and `v3d_mesh_parse_gltf`. Release results with
`v3d_mesh_free`.

## Managing scene objects

Use `scene.add_object(obj)!` with a unique, nonzero ID. Read a snapshot with
`scene.object(id)?`, replace its transform or material with `set_transform`
or `set_material`, and call `scene.remove_object(id)!` to release the ID.
`scene.clear()` restores all defaults. These methods operate on visible objects.
`scene.object_index(id)?` scans in insertion order so changes made directly to
`scene.objects` are visible. Keep IDs unique when editing that array directly.

## Rendering on worker threads

Use `frame.set_workers(4)!` to rasterize a scene in 32×32 pixel tiles.
The count includes the caller and ranges from 1 (default, serial) to 64.
The setting survives resize. Each tile preserves triangle order. The draw
returns after all workers join. Small frames and simple scenes may be faster
with a single worker. Immediate draws and the Emscripten build use one thread.

V shader callbacks run on the caller by default. Set `shader_thread_safe: true`
on a material only if its shader can run concurrently in any order. A single
shader without this opt-in keeps the entire scene on the caller.

Each V `Frame` owns its buffers, camera view and render caches. Give each
worker a separate frame. Keep scene data immutable during rendering, or
give workers independent scenes and assets. Shader callbacks that share
mutable state need their own synchronization. For C callers see
[contexts and worker threads](c-api.md#contexts-and-worker-threads).

## Renderer limits

V exports the constants below. In C, `v3d_get_limits()` returns fields with
the same names. Radii are in screen pixels and distances are in world units.

| Name | Value | Behavior |
| --- | ---: | --- |
| `max_dimension` | 4096 | Frame and canvas width and height must each be 1 through this value. |
| `max_point_radius` | 8 | Larger radii clamp. Zero draws a single pixel. Negative or nonfinite radii draw nothing. |
| `max_line_radius` | 5 | The line brush uses the smaller of this value and half the requested width rounded down. The largest brush is 11 pixels across. Nonpositive or nonfinite widths draw nothing. |
| `max_subdivisions` | 4096 | Maximum rows or columns of the grid used by a primitive. |
| `max_grid_cells` | 1,048,576 | Larger products of rows and columns are rejected. |
| `max_capsule_rings` | 2047 | Each hemisphere has at least one ring. The middle adds one row. |
| `min_ray_distance` | 0.0001 | Ray hits must be strictly beyond this distance and closer than the requested maximum. |

Vertical field of view must be strictly between 0 and 180 degrees, clip
distances must satisfy `0 < near < far`, and optical shift must lie in
`[-0.5, 0.5]`. Pitch clamps to ±90 degrees. Negative or nonfinite bloom
and exposure become zero during finishing. Reflection strength clamps to
`[0, 1]` during shading. Checked material descriptors reject out-of-range
strength, opacity and alpha thresholds before drawing.

## Frame statistics

Call `frame.enable_stats(true)` before rendering and read a snapshot with
`frame.render_stats()`. Statistics default to off. Toggling them or beginning
a frame clears the previous counters. Resizing preserves the setting.

- `draw_calls` counts scene, triangle, line, point, panel and sprite calls.
  A polyline contributes one call per submitted line segment.
- `object_draws` counts mesh submissions per pass. Triangle counters include
  immediate triangles, mirror geometry and depth prepasses. Rejected triangles
  are discarded before rasterization. Clipped triangles survive partial clipping.
  Rasterized triangles count nondegenerate faces that pass the winding test after clipping.
- `shaded_pixels` counts triangle fragment shading operations, including
  overdraw and translucent contributions. Depth-only tests are excluded.
- `frame_ns` measures wall time from clearing the frame through the latest
  finish, including intervening host work. `finish_ns` covers just that finish.
  Both use a monotonic clock and exclude overlays applied afterwards.

## Rendering benchmark

Run `make bench` to build the headless benchmark with the project's
default production flags. All six workloads use a fixed camera at
320×180. The baseline draws 40 indexed spheres and a ground plane. The
offscreen case adds 80 invisible spheres to measure rejection cost. The
other cases enable depth prepass, shadows, scene reflections or transparency
one at a time.

For longer runs and machine-readable output, use

```sh
make build/v3d-bench
./build/v3d-bench 100 > build/results.csv
```

The optional frame count defaults to 30 per workload. The Make target
accepts `BENCH_FRAMES=100`. To measure tiled rendering, use `make bench BENCH_WORKERS=4` or `./build/v3d-bench 100 4`. Each case warms the frame and caches with
three renders. A monotonic timer covers each complete render including
RGB conversion. Setup, RGB comparisons and a separate instrumented pass
are outside the timing interval. The CSV gives nearest-rank median and
95th percentile in nanoseconds, work counters and a CRC32 of the RGB bytes.
The program fails if a repeated or instrumented frame differs from the
warmup image.

Compare repeated runs on the same machine with the same compiler, build
flags and frame count. Check the image checksum before interpreting speed
changes. Different floating-point implementations can change the checksum
across platforms.

### Comparing triangle edge arithmetic

`make bench-edges BENCH_FRAMES=100 BENCH_WORKERS=1` builds three binaries
and runs the same six scenes in each. The two experimental builds isolate
the cost of integer arithmetic by using the same sample grid and edge steps.

| Binary | V build flag | Triangle coverage |
| --- | --- | --- |
| `v3d-bench` | Default | Evaluate three floating-point edge functions at every pixel center |
| `v3d-bench-step` | `-d v3d_step_edges` | Increment the three edge values using `f64` additions |
| `v3d-bench-fixed` | `-d v3d_fixed_edges` | Increment the three edge values using signed `i64` additions |

Both stepped builds round projected vertices to 1/16384 of a pixel after
clipping. At the maximum viewport size the edge determinants fit exactly in
both types. The two stepped builds should agree on coverage and RGB checksums.
Rounding can change the default renderer's results at triangle edges, depth
ties and texture boundaries.

Only triangle coverage and the unnormalized barycentric numerators use the
selected arithmetic. Projection, perspective correction, depth, shading,
ray queries and post-processing still use floating point. The build flags
leave the V and C interfaces unchanged.

## Caller-owned pixels

Use `frame.finish_into(options, mut bytes, stride, .bgra8)!` after drawing
to tone map straight to an external buffer. This leaves `frame.rgb()` intact.
To include overlays, finish normally and call
`frame.copy_pixels(mut bytes, stride, .rgba8)!` after compositing.
Both support `.rgb8`, `.rgba8` and `.bgra8`, with opaque alpha, top row
first. Stride is measured in bytes. Use zero for tightly packed rows.
Padding is preserved. Neither method retains the destination.

## Mesh editing

Use `v3d.triangulate(vertices)!` to split a simple planar polygon into
triangles. Supply the vertices in order around the outline, omitting the
repeated closing vertex. The result preserves winding, UVs and vertex
normals. Missing normals come from the face. The [r2ai logo](../examples/r2ai/logo.v)
uses this for the concave outline of the letter.

Use `mesh.with_normals(false)` for flat faces or pass true to average
area-weighted normals at identical positions, including UV seams.
`reversed_winding()` flips faces and normals. `merge_meshes([a, b])`
preserves triangle order. These operations produce direct triangles from
either storage format. Use `transformed(t)` to bake a transform and
`bounds()` to recalculate the local box. Inputs stay unchanged.

## Orthographic cameras

Set `Lens{ortho_height: 4}` to show four world units vertically.
Zero keeps perspective. Aspect ratio sets the horizontal span. The near
and far planes and vertical shift apply in both modes. Parallel picking
rays start on the camera plane at the requested screen position.

## Debug views

Call `frame.draw_debug(&scene, .wireframe, tint, 0)!` between begin and
finish. Use `.bounds` for world boxes or `.normals` with a positive length
in world units. Lines test depth without changing picks. For a grayscale
depth image use `frame.visualize_depth(near, far)!`. For false-color
picking IDs use `frame.visualize_ids()`. Both write RGB directly, leaving
the linear image available for another finish.

## Supersampling

Call `frame.set_supersampling(2)!` or `v3d_frame_set_supersampling(frame, 2)`
for four samples per pixel on full renders. Factors 1–4 specify samples
per axis. One is the default. The enlarged dimensions must fit the frame
limit. Color is averaged in linear space before post-processing. The nearest
sample supplies depth and picking. Manual begin/draw/finish stays at the
requested resolution.

## Render targets and viewports

Use a frame as an offscreen target. After render or finish,
`frame.to_texture()!` snapshots the RGB image, including overlays.
The texture survives subsequent renders and resizes.

For split screens, call begin once, then
`frame.draw_view(&scene, camera, options, viewport, scissor)!` per camera,
and finish once. The viewport determines aspect ratio. An optional scissor
in destination coordinates restricts the copy of linear color, depth and
picking, including the view's background. Later views replace overlaps.
The original frame camera stays active. Use viewport-local coordinates
with the corresponding camera for picking rays.

## Groups and parent transforms

Add a transform-only node with `scene.add_group(id)!` and attach any
visible object or group with `scene.set_parent(child, parent)!`. IDs must
be unique and nonzero. Use zero as parent to detach. Cycles are rejected.
Removal detaches direct children. Transforms and animation keys stay local.
Use scene methods for removal so links stay consistent.

`local_to_world(id, point)!` and `world_to_local(id, point)!` convert
points through the whole chain. The inverse rejects zero scales. Use
`scene.collision_bounds(id)` for the transformed box of a child. The object
method sees only the object's own transform. Shadow-only objects remain
independent.

## Animation interpolation and blending

Tracks default to linear timing and Euler interpolation, which allows full
spins. Use `clip.with_interpolation(.quaternion, [v3d.Easing.smoothstep])!`
for a two-key shortest-arc rotation. Supply one easing per interval or an
empty array for linear timing. Choices are linear, smoothstep, quadratic
ease-in or ease-out, and hold. `a.blend(&b, time_a, time_b, weight)!`
samples each track separately and blends local poses using quaternion
rotation. Weight zero selects A and one selects B.

## Texture sampling

Use `tex.with_sampling(.repeat, .clamp, .srgb, true)` to configure U and
V independently, decode sRGB before filtering and build mipmaps. The
defaults are repeat on both axes, linear RGB and no mipmaps. Mirror wrapping
reflects alternate tiles. Alpha remains linear. Mesh rasterization chooses
a mip level per sample from the perspective-correct UV gradients, including
the depth prepass. Rays and manual samples use the base level. Inspect
smaller images with `mip_level(index)`, starting at zero.

## Spotlights and specular highlights

For `Light{kind: .spot}`, direction points away from the source. Set
`inner_angle` and `outer_angle` in radians. The intensity fades smoothly
between the cone half-angles. Equal angles give a hard edge. Point and
spot lights multiply intensity by `(1 - distance / range)^attenuation`
inside the range. Two preserves the original quadratic falloff.

Set `Material.specular` above zero to add Blinn–Phong highlights.
`roughness` controls their width. Both values range from zero to one.
Highlights follow the incident ray in reflections and respect shadows.
Call `light.validate()!` when accepting external light settings.
