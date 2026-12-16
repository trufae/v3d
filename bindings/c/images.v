module v3d_c

import os
import v3d
import v3d.image

@[export: 'v3d_frame_save_image']
fn save_image(f &v3d.Frame, path &char, quality i32) bool {
	if !owns_frame(f) { return false }
	if isnil(path) { return fail(.invalid_argument, 'missing output path') }
	name := unsafe { cstring_to_vstring(path) }
	ext := os.file_ext(name).to_lower()
	if ext !in ['.png', '.ppm', '.jpg', '.jpeg'] {
		return fail(.invalid_argument, 'expected a PNG, PPM or JPEG extension')
	}
	if ext in ['.jpg', '.jpeg'] && (quality < 0 || quality > 100) {
		return fail(.invalid_argument, 'JPEG quality must be 0 through 100')
	}
	mut presenter := image.Presenter{
		path: name
		jpeg_quality: if quality == 0 { 90 } else { int(quality) }
	}
	presenter.present(f) or { return fail(.io_error, err.msg()) }
	return true
}
