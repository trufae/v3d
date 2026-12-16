module v3d

import math

pub enum DebugMode {
	wireframe
	normals
	bounds
}

// draw_debug overlays depth-tested lines in linear color before finish.
// The depth and picking buffers are left intact.
pub fn (mut f Frame) draw_debug(scene &Scene, mode DebugMode, tint Color, normal_length f32) ! {
	if f.width == 0 { return error('missing frame') }
	if mode == .normals && (normal_length <= 0 || !math.is_finite(normal_length)) {
		return error('expected positive normal length')
	}
	if scene.parents.len > 0 {
		resolved := scene.world_scene()!
		f.draw_debug(&resolved,mode,tint,normal_length)!
		return
	}
	f.debug_lines = true
	defer { f.debug_lines = false }
	stroke := Stroke{ color: tint }
	for obj in scene.objects {
		pose := obj.pose()
		if mode == .bounds {
			b := pose.bounds(obj.mesh.bounds() or { continue })
			mut corners := [8]Vec3{}
			for i in 0 .. 8 {
				corners[i] = vec3(if i & 1 == 0 { b.min.x } else { b.max.x }, if i & 2 == 0 {
					b.min.y
				} else {
					b.max.y
				}, if i & 4 == 0 { b.min.z } else { b.max.z })
				for bit in [1, 2, 4]! {
					if i & bit != 0 { f.draw_line(corners[i], corners[i - bit], 1, stroke) }
				}
			}
			continue
		}
		for i in 0 .. obj.mesh.triangle_count() {
			t := pose.triangle(obj.mesh.triangle(i))
			vs := [t.a, t.b, t.c]!
			for j, v in vs {
				end := if mode == .normals {
					v.position + v.normal.normalized().scale(normal_length)
				} else {
					vs[(j + 1) % 3].position
				}
				f.draw_line(v.position, end, 1, stroke)
			}
		}
	}
}

// visualize_depth writes an RGB preview directly. Near is white and far black.
pub fn (mut f Frame) visualize_depth(near f32, far f32) ! {
	if !math.is_finite(near) || !math.is_finite(far) || near < 0 || far <= near {
		return error('invalid depth interval')
	}
	for i, z in f.depths {
		value := linear_byte((far - z) / (far - near))
		f.pixels[i * 3] = value
		f.pixels[i * 3 + 1] = value
		f.pixels[i * 3 + 2] = value
	}
}

// visualize_ids assigns a stable false color to each nonzero picking ID.
pub fn (mut f Frame) visualize_ids() {
	for i, id in f.ids {
		c := id * u32(2654435761)
		f.pixels[3 * i] = u8(c >> 24)
		f.pixels[3 * i + 1] = u8(c >> 16)
		f.pixels[3 * i + 2] = u8(c >> 8)
	}
}
