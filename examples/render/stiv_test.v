// vtest vflags: -d v3d_stiv
module main

import v3d

fn test_stereo_renders_parallel_views_without_moving_the_camera() ! {
	mut viewer := new_stiv_viewer(.braille, .truecolor, 1.1, true)!
	viewer.settings.adjust(._5) // 90% scale would give an odd width if applied to the pair.
	camera := viewer.camera
	width, height := viewer.render(96, 25)!
	assert width == 188 && height == 62
	assert viewer.frame.width == 168 && viewer.frame.height == 55
	assert viewer.camera == camera

	mut expected := v3d.new_frame(84, 55)!
	stride := expected.width * 3
	for i, side in [-1, 1] {
		mut eye := camera
		eye.position = camera.position + camera.right().scale(side * stiv_eye_offset)
		expected.render(&viewer.scene, eye, viewer.settings.options)!
		for y in 0 .. expected.height {
			start := (2 * y + i) * stride
			assert viewer.frame.rgb()[start..start + stride] == expected.rgb()[y * stride..(y + 1) * stride]
		}
	}
}
