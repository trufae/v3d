module v3d

import math

// to_texture snapshots the last finished image, including overlays.
pub fn (f &Frame) to_texture() !Texture {
	return texture(f.width, f.height, f.pixels)
}

// draw_view renders a separate camera into a subrectangle of this frame.
// Scissor coordinates are absolute. Outside pixels keep all their attachments.
pub fn (mut f Frame) draw_view(scene &Scene, camera Camera, options RenderOptions, viewport PixelRect, scissor ?PixelRect) ! {
	if f.width == 0 || viewport.width < 1 || viewport.height < 1 || viewport.width > max_dimension || viewport.height > max_dimension {
		return error('invalid viewport dimensions')
	}
	clip := scissor or { viewport }
	if clip.width < 0 || clip.height < 0 { return error('invalid scissor dimensions') }
	x0 := math.max(0, math.max(viewport.x, clip.x))
	y0 := math.max(0, math.max(viewport.y, clip.y))
	x1 := int(math.min(i64(f.width), math.min(i64(viewport.x) + viewport.width, i64(clip.x) + clip.width)))
	y1 := int(math.min(i64(f.height), math.min(i64(viewport.y) + viewport.height, i64(clip.y) + clip.height)))
	if x0 >= x1 || y0 >= y1 { return }
	f.prepare_target(viewport.width, viewport.height)!
	mut src := f.target
	src.begin(camera, scene.background)!
	src.draw_scene(scene, options)!
	if f.collect_stats {
		f.stats.draw_calls += src.stats.draw_calls
		f.stats.object_draws += src.stats.object_draws
		f.stats.submitted_triangles += src.stats.submitted_triangles
		f.stats.clipped_triangles += src.stats.clipped_triangles
		f.stats.rejected_triangles += src.stats.rejected_triangles
		f.stats.rasterized_triangles += src.stats.rasterized_triangles
		f.stats.shaded_pixels += src.stats.shaded_pixels
	}
	if options.track_triangles && f.triangles.len == 0 { f.triangles = []int{len: f.colors.len} }
	for y in y0 .. y1 {
		for x in x0 .. x1 {
			at := y * f.width + x
			i := (y - viewport.y) * viewport.width + (x - viewport.x)
			f.colors[at] = src.colors[i]
			f.depths[at] = src.depths[i]
			f.ids[at] = src.ids[i]
			if f.triangles.len > 0 {
				f.triangles[at] = if options.track_triangles { src.triangles[i] } else { 0 }
			}
		}
	}
}
