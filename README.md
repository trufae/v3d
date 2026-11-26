# V3D

V3D is a software 3D engine for V. The library lives in `lib/v3d/` and depends only on the V standard library. The host owns input, the event loop, and display or file output.

From `r3c/`, using V 0.5.2:

```sh
make -C v3d check
make -C v3d ppm
make -C v3d native
```

Both examples show a textured donut, a glazed teapot, and a bouncing red-and-white Amiga Boing Ball over a black-and-white checkerboard floor. The floor reflects all three objects. The PPM example writes `v3d/build/demo.ppm`. Pass an output path and clip time to render another pose, for example `v3d/build/ppm /tmp/gallery.ppm 1.1`.

In the native `gg` example, W/S move forward and backward, A/D turn left and right, Q/E strafe, and N/P descend and rise. J looks up and K looks down. The arrow keys also look around. Space toggles animation and Escape closes the window. The viewer starts paused and renders again on a camera or animation change. Resizing reuses the uploaded texture. Active rendering targets 30 fps.

Press F to switch between pixelated nearest-neighbor scaling and smooth linear filtering. Nearest is the default. To start with linear filtering, build the viewer and run `v3d/build/native --filter linear`.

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
	frame.render(&scene, camera, v3d.PostProcess{bloom: 0.3})!
	return frame
}
```

Reuse the frame between renders. `resize` takes pixel dimensions, and projection uses the frame's aspect ratio. Set `Transform` on an object to translate, rotate, or uniformly scale its mesh and collider. Keep separate `Camera` values for different views and pass the one you want to render.

For immediate-mode rendering, call `begin`, issue `draw_triangle`, `draw_line`, or `draw_point` calls, and call `finish`. `project` maps a world position to pixel coordinates. `pick` returns the depth and object ID of the opaque surface at a pixel. Use nonzero object IDs to identify scene objects. Additive lines and points blend into the color buffer and leave depth and picking intact.

## Attach a frontend

Import `v3d` and add its library directory to the V module search path with `-path '/path/to/r3c/v3d/lib|@vlib|@vmodules'`.

Define `fn (mut your_frontend YourFrontend) present(frame &v3d.Frame) !` in your application and call `frame.present(mut your_frontend)!` after rendering. V specializes `present` for the concrete frontend type at compile time. You can also consume `frame.rgb()` directly from your host's draw callback. The pixels are packed RGB8 in row-major order from the top-left, with no row padding. Treat the returned buffer as read-only and upload or copy it before rendering again if the host needs to retain it.

The `examples/native` presenter uploads an RGBA texture using a reusable conversion buffer and scales its 480×320 render with the selected display filter. A VUI host can use the same boundary in its viewport's draw callback and delegate windowing and input to the application.

## Materials and reflections

A `Material.shader` is a V function `fn (v3d.Fragment, v3d.Color) v3d.Color`. It receives perspective-correct world position, normal, UV, view depth, and object ID, plus the base color after texture sampling. Return linear RGB. Scene lighting, reflections, and fog follow the shader. `Material.unlit` skips lighting. Colors above 1 can contribute to bloom.

Use `v3d.texture(width, height, rgb)!` to create a texture from packed linear RGB8 pixels. UVs repeat. `Material.filter` defaults to `.nearest` and accepts `.linear` for bilinear filtering. Set `Material.bump` to a `BumpMap{texture: heights, strength: 0.02}` to derive normals from the height texture's red channel. The altered normal reaches the shader, lighting, and reflection. Bump mapping leaves mesh geometry, picking, and collision bounds intact.

Set `Material.reflection` to a `Reflection{strength: 0.4}` to blend in the equirectangular `Scene.environment` texture. The map is centered on −Z and starts at +Y on the top row. Use `mode: .scene` to trace a single bounce against scene meshes, including objects outside the camera view. A missed ray samples the environment or the scene background. Environment-only reflections are cheaper for complex scenes.

For a flat mirror or floor, set `Scene.mirror` to a world-space `MirrorPlane` and use `mode: .planar` on surfaces that lie on that plane. V3D renders a single reflected view, clips geometry at the mirror plane, and blends that view into the surface. `MirrorPlane{}` uses the horizontal plane at Y=0.

## Animation and movement

Create an `Animation` with `v3d.animation(keys, loop)!` and assign it to `Object.animation`. The first `Keyframe.time` is zero, and later times increase in seconds. `animation.sample(seconds)` linearly interpolates position, Euler angles, and uniform scale. `scene.animate(seconds)` applies the sampled transforms to all attached objects so their meshes and colliders move together. The host controls time, including pausing and scrubbing.

`Camera.turn` takes yaw and pitch deltas in radians. `Camera.move_local` takes right, up, and forward distances. For movement with collisions, use `scene.move_camera(mut camera, movement, half_extents)`. It sweeps a world-aligned body, slides at contacts, and returns the first hit if one occurred. For a query without movement, call `scene.sweep(start, displacement, half_extents)` with a world-space displacement. Zero half extents sweep a point. Starting inside a collider returns `started_inside` so the caller can reposition before moving again.

Colliders are optional local AABBs with positive volume. Rotated colliders use the enclosing world-space AABB, so collision can occur before the visible surface of a rotated mesh. Use `object.collision_bounds()` and `Aabb.overlaps` to check two objects independently of rendering.
