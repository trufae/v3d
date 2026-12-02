module v3d

import math

// FogVolume is a sphere of constant-density fog in world space.
pub struct FogVolume {
pub:
	position Vec3
	radius   f32   = 1
	density  f32   = 0.3
	color    Color = Color{0.6, 0.7, 0.8}
}

fn (mut f Frame) apply_fog_volumes(volumes []FogVolume) {
	view := f.view
	// Per-pixel distance through each sphere, limited by the nearest surface.
	for y in 0 .. f.height {
		vertical := view.up.scale((view.center_y - (f32(y) + 0.5)) / view.focal)
		for x in 0 .. f.width {
			ray := (view.forward + vertical + view.right.scale((f32(x) + 0.5 - view.center_x) / view.focal)).normalized()
			at := y * f.width + x
			limit := math.min(f.depths[at], view.far) / ray.dot(view.forward)
			mut total := f32(0)
			mut tint := Color{}
			for volume in volumes {
				offset := volume.position - view.eye
				along := offset.dot(ray)
				chord := volume.radius * volume.radius - (offset - ray.scale(along)).dot(offset - ray.scale(along))
				if chord <= 0 || volume.density <= 0 || volume.radius <= 0 { continue }
				half := math.sqrtf(chord)
				length := math.min(limit, along + half) - math.max(f32(0), along - half)
				if length > 0 {
					amount := length * volume.density
					total += amount
					tint = tint + volume.color.scale(amount)
				}
			}
			if total > 0 {
				f.colors[at] = f.colors[at].mix(tint.scale(1 / total), f32(1 - math.exp(-total)))
			}
		}
	}
}
