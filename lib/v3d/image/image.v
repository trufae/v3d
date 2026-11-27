module image

import os
import stbi
import v3d

pub struct Presenter {
pub:
	path         string
	jpeg_quality int = 90
}

// present writes a rendered frame in the format selected by the path extension.
pub fn (mut p Presenter) present(frame &v3d.Frame) ! {
	if frame.width <= 0 || frame.height <= 0 {
		return error('create a frame before writing an image')
	}
	rgb := frame.rgb()
	match os.file_ext(p.path).to_lower() {
		'', '.ppm' {
			mut file := os.create(p.path)!
			defer { file.close() }
			file.write_string('P6\n${frame.width} ${frame.height}\n255\n')!
			if file.write(rgb)! != rgb.len {
				return error('could not write every pixel to ${p.path}')
			}
		}
		'.png' {
			stbi.stbi_write_png(p.path, frame.width, frame.height, 3, &rgb[0], frame.width * 3)!
		}
		'.jpg', '.jpeg' {
			if p.jpeg_quality < 1 || p.jpeg_quality > 100 {
				return error('JPEG quality must be between 1 and 100')
			}
			stbi.stbi_write_jpg(p.path, frame.width, frame.height, 3, &rgb[0], p.jpeg_quality)!
		}
		else {
			return error('image path must end in .ppm, .png, .jpg, or .jpeg')
		}
	}
}
