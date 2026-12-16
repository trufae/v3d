module main

import v3d

fn test_pixel_destinations() ! {
	mut f := v3d.new_frame(5, 3)!
	f.begin(v3d.Camera{}, v3d.color(1, 0.2, 0))!
	f.draw_triangle(v3d.face(v3d.vec3(-2, -2, -2), v3d.vec3(2, -2, -2), v3d.vec3(0, 1, -2)), v3d.Material{ color: v3d.color(0, 0, 1) }, 1)
	options := v3d.PostProcess{ exposure: 1.5, bloom: 0.3 }
	f.finish(options)
	rgb := f.rgb().clone()
	for format in [v3d.PixelFormat.rgb8, .rgba8, .bgra8] {
		n := if format == .rgb8 { 3 } else { 4 }
		for gap in [0, 5] {
			step := f.width * n + gap
			stride := if gap == 0 { 0 } else { step }
			mut out := []u8{len: step * f.height - gap, init: 99}
			mut direct := out.clone()
			f.copy_pixels(mut out, stride, format)!
			f.finish_into(options, mut direct, stride, format)!
			assert out == direct
			for i in 0 .. f.width * f.height {
				at := (i / f.width) * step + (i % f.width) * n
				assert out[at] == rgb[3 * i + if format == .bgra8 { 2 } else { 0 }]
				assert out[at + 1] == rgb[3 * i + 1]
				assert out[at + 2] == rgb[3 * i + if format == .bgra8 { 0 } else { 2 }]
				if n == 4 {
					assert out[at + 3] == 255
				}
			}
			for i in step - gap .. step {
				assert out[i] == 99
			}
		}
	}
	tex := v3d.texture(1, 1, [u8(1), 2, 3])!
	f.overlay(&tex, v3d.PixelRect{0, 0, 1, 1}, v3d.OverlayOptions{})
	mut copied := []u8{len: rgb.len}
	f.copy_pixels(mut copied, 0, .rgb8)!
	assert copied[..3] == [u8(1), 2, 3]
	f.finish_into(options, mut copied, 0, .rgb8)!
	assert copied == rgb
	assert f.rgb()[..3] == [u8(1), 2, 3]
}
