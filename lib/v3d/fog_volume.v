module v3d

import math

// FogVolume is a sphere of fog in world space.
pub struct FogVolume {
pub:
	position   Vec3
	radius     f32   = 1
	density    f32   = 0.3
	color      Color = Color{0.6, 0.7, 0.8}
	soft_edges bool // Fade density from the center to the surface.
}

struct FogSphere {
	offset     Vec3
	radius     f32
	radius_sq  f32
	density    f32
	color      Color
	soft_edges bool
}

fn (mut f Frame) apply_fog_volumes(volumes []FogVolume) {
	view := f.view
	mut spheres := []FogSphere{cap: volumes.len}
	for volume in volumes {
		if volume.radius <= 0 || volume.density <= 0 {
			continue
		}
		spheres << FogSphere{
			offset:     volume.position - view.eye
			radius:     volume.radius
			radius_sq:  volume.radius * volume.radius
			density:    volume.density
			color:      volume.color
			soft_edges: volume.soft_edges
		}
	}
	if spheres.len == 0 {
		return
	}
	// Per-pixel distance through each sphere, limited by the nearest surface.
	for y in 0 .. f.height {
		vertical := view.up.scale((view.center_y - (f32(y) + 0.5)) / view.focal)
		for x in 0 .. f.width {
			horizontal := view.right.scale((f32(x) + 0.5 - view.center_x) / view.focal)
			ray := if view.orthographic { view.forward } else { (view.forward + vertical + horizontal).normalized() }
			at := y * f.width + x
			limit := math.min(f.depths[at], view.far) / ray.dot(view.forward)
			mut total := f32(0)
			mut tint := Color{}
			for sphere in spheres {
				offset := if view.orthographic { sphere.offset - vertical - horizontal } else { sphere.offset }
				along := offset.dot(ray)
				if along + sphere.radius <= 0 || along - sphere.radius >= limit {
					continue
				}
				perpendicular := offset - ray.scale(along)
				chord := sphere.radius_sq - perpendicular.dot(perpendicular)
				if chord <= 0 { continue }
				half := math.sqrtf(chord)
				start := math.max(f32(0), along - half)
				end := math.min(limit, along + half)
				length := end - start
				if length > 0 {
					mut amount := length * sphere.density
					if sphere.soft_edges {
						// Integrate parabolic density over the visible segment.
						a, b := start - along, end - along
						mean_sq := (a * a + a * b + b * b) / 3
						amount *= math.max(f32(0), (chord - mean_sq) / sphere.radius_sq)
					}
					total += amount
					tint = tint + sphere.color.scale(amount)
				}
			}
			if total > 0 {
				f.colors[at] = f.colors[at].mix(tint.scale(1 / total), f32(1 - math.exp(-total)))
			}
		}
	}
}
