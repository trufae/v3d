module demo

import math
import v3d

fn icing() !(v3d.Texture, v3d.Texture) {
	width, height := 128, 64
	mut colors := []u8{cap: 3 * width * height}
	mut heights := []u8{cap: 3 * width * height}
	for y in 0 .. height {
		for x in 0 .. width {
			a := 2 * math.pi * x / width
			b := 2 * math.pi * y / height
			ripple := math.sin(11 * a + 3 * math.sin(b)) * math.cos(19 * b)
			if math.sin(b) > 0.02 + 0.14 * math.sin(9 * a) {
				cell := (x / 5) * 13 + (y / 5) * 29
				if cell % 7 < 2 && (x + y + cell) % 5 == 1 && x % 5 < 4 {
					colors << [u8(250), 205, 89]
				} else {
					colors << [u8(175 + 10 * ripple), 35, 63]
				}
			} else {
				colors << [u8(148 + 22 * ripple), 69, 24]
			}
			elevation := u8(128 + 26 * ripple)
			heights << [elevation, elevation, elevation]
		}
	}
	return v3d.texture(width, height, colors)!, v3d.texture(width, height, heights)!
}

fn studio() !v3d.Texture {
	width, height := 128, 64
	mut rgb := []u8{cap: 3 * width * height}
	for y in 0 .. height {
		for x in 0 .. width {
			u, v := f64(x) / width, f64(y) / height
			if (u > 0.07 && u < 0.25 && v > 0.18 && v < 0.51)
				|| (u > 0.58 && u < 0.71 && v > 0.23 && v < 0.48) {
				rgb << [u8(235), 242, 255]
			} else {
				rgb << [u8(29 + 34 * (1 - v)), u8(36 + 43 * (1 - v)), u8(48 + 51 * (1 - v))]
			}
		}
	}
	return v3d.texture(width, height, rgb)
}
