# Rendering and frontends

The library lives in `lib/v3d/`. Import `v3d` and add the repository's `lib/` directory to the V module search path with `-path '/path/to/v3d/lib|@vlib|@vmodules'`.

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

Define `fn (mut your_frontend YourFrontend) present(frame &v3d.Frame) !` in your application and call `frame.present(mut your_frontend)!` after rendering. V specializes `present` for the concrete frontend type at compile time. You can also consume `frame.rgb()` directly from your host's draw callback. The pixels are packed RGB8 in row-major order from the top-left, with no row padding. Treat the returned buffer as read-only and upload or copy it before rendering again if the host needs to retain it.

The native example uploads an RGBA texture using a reusable conversion buffer and scales its 480×320 render with the selected display filter. A VUI host can use the same boundary in its viewport's draw callback and delegate windowing and input to the application. [Native presenter source](../examples/native/presenter.v)
