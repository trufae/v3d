module image

import math
import os
import stbi
import v3d

fn test_present_writes_ppm_png_and_jpeg() {
	mut frame := v3d.new_frame(3, 5)!
	frame.begin(v3d.Camera{}, v3d.color(1, 0, 0))!
	frame.finish(v3d.PostProcess{})
	mut ppm := Presenter{ path: os.join_path(os.temp_dir(), 'v3d-${os.getpid()}.ppm') }
	mut png := Presenter{ path: os.join_path(os.temp_dir(), 'v3d-${os.getpid()}.PNG') }
	mut jpg := Presenter{ path: os.join_path(os.temp_dir(), 'v3d-${os.getpid()}.jpeg') }
	defer {
		os.rm(ppm.path) or {}
		os.rm(png.path) or {}
		os.rm(jpg.path) or {}
	}
	frame.present(mut ppm)!
	frame.present(mut png)!
	frame.present(mut jpg)!
	mut ppm_bytes := 'P6\n3 5\n255\n'.bytes()
	ppm_bytes << frame.rgb()
	assert os.read_bytes(ppm.path)! == ppm_bytes
	for path in [png.path, jpg.path] {
		decoded := stbi.load(path, desired_channels: 3)!
		defer { decoded.free() }
		assert decoded.width == frame.width && decoded.height == frame.height
		for i in 0 .. frame.rgb().len {
			value := unsafe { decoded.data[i] }
			assert if path == png.path {
				value == frame.rgb()[i]
			} else {
				math.abs(int(value) - int(frame.rgb()[i])) <= 2
			}
		}
	}
}
