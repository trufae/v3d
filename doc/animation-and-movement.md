# Animation and movement

## Animate objects

Create an `Animation` with `v3d.animation(keys, loop)!` and assign it to `Object.animation`. The first `Keyframe.time` is zero, and later times increase in seconds. `animation.sample(seconds)` linearly interpolates position, Euler angles, and effective per-axis scale. `scene.animate(seconds)` samples tracks on both `scene.objects` and `scene.shadow_objects` so visible meshes, colliders and shadow-only casters move together. The host controls time, including pausing and scrubbing.

## Move the camera and query collisions

Use `v3d.look_at_checked(eye, target, lens)!` or
`v3d.look_at_with_up_checked(eye, target, up, lens)!` to catch invalid inputs
before moving the camera. The eye and target must define a finite, nonzero
direction. A vertical view works with the default roll. An explicit up vector
must be finite, nonzero and independent of the viewing direction. The original
`look_at` and `look_at_with_up` defer errors to frame setup, rays or frustum creation.

`Camera.turn` takes yaw and pitch deltas in radians. `Camera.move_local` takes right, up, and forward distances. For movement with collisions, use `scene.move_camera(mut camera, movement, half_extents)`. It sweeps a world-aligned body, combines simultaneous contacts from separate colliders, and slides along the free axes. It returns the first hit if one occurred. For a query without movement, call `scene.sweep(start, displacement, half_extents)` with a world-space displacement. Zero half extents sweep a point. Starting inside a collider returns `started_inside` so the caller can reposition before moving again.

Colliders are optional local AABBs with positive volume. Rotated colliders use the enclosing world-space AABB, so collision can occur before the visible surface of a rotated mesh. Use `object.collision_bounds()` and `Aabb.overlaps` to check two objects independently of rendering.

## Camera paths and easing

`v3d.spline` fits a natural cubic through two or more `Waypoint{time, point}`
values with strictly increasing times. Build separate paths for the eye and
target, then pass their `sample(seconds)` results to `v3d.look_at`. Sampling
outside the interval holds the closest endpoint. Apply `camera.bank(radians)`
for a relative roll. For a single move, `a.lerp(b, v3d.progress(t, 0, 2,
.in_out_cubic))` interpolates two vectors with acceleration and deceleration.

For a path with sharp corners, construct `path := v3d.polyline(points)!`.
`path.sample(0.5)` returns the halfway point by distance. Use the same
fraction in `frame.draw_polyline(path, 0.5, 2, stroke)` to draw a line up
to that point, preserving each corner.

## Scale a transform

Use `v3d.transform_xyz(position, rotation, scale)` to specify three local
scale factors. On an existing transform, `t.set_uniform_scale(2)` doubles
the original dimensions and `t.set_scale(v3d.vec3(2, 1, 1))` doubles only X.
Each setter replaces the previous scale. Read `t.effective_scale()` for the
combined XYZ factors, including older transforms with both `scale` and
`scale_xyz` set. Animation interpolates those factors directly.
