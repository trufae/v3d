module demo

import math
import v3d

fn boing_ball() !v3d.Object {
	radius := f32(0.84)
	mesh := v3d.Mesh{
		triangles: surface(40, 24, fn [radius] (u f32, v f32) v3d.Vertex {
			longitude, latitude := u * f32(2 * math.pi), v * f32(math.pi)
			ring := math.sinf(latitude)
			normal := v3d.vec3(ring * math.cosf(longitude), math.cosf(latitude), ring * math.sinf(longitude))
			return v3d.Vertex{normal.scale(radius), normal, u, v}
		})
	}
	mut keys := []v3d.Keyframe{cap: 17}
	for i in 0 .. 17 {
		phase := f32(i) / 16
		fall := 2 * math.min(phase, 1 - phase)
		height := radius + 0.66 * (1 - fall * fall)
		keys << v3d.Keyframe{
			time:      f64(phase) * 2.2
			transform: v3d.Transform{
				position: v3d.vec3(2.62, height, 0.26)
				rotation: v3d.vec3(0.2, 0.12 + phase * f32(2 * math.pi), -0.34)
			}
		}
	}
	clip := v3d.animation(keys, true)!
	return v3d.Object{
		id:        4
		mesh:      mesh
		transform: clip.sample(0)
		animation: clip
		collider:  mesh.bounds()
		material:  v3d.Material{ shader: ball_checks, reflection: v3d.Reflection{ strength: 0.08 } }
	}
}

fn ball_checks(f v3d.Fragment, _ v3d.Color) v3d.Color {
	return if dark_tile(f.u * 12, f.v * 8) {
		v3d.color(0.94, 0.014, 0.024)
	} else {
		v3d.color(0.91, 0.91, 0.91)
	}
}
