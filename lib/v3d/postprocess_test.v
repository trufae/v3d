module v3d

import math

// Full-frame separable blur, independent of the optimized highlight spans.
fn reference_bloom(colors []Color, width int, height int) []Color {
	mut src := []Color{len: colors.len}
	for i, pixel in colors {
		peak := pixel.peak()
		if peak > 0.7 { src[i] = pixel.scale((peak - 0.7) / peak) }
	}
	for vertical in [false, true] {
		mut dst := []Color{len: src.len}
		for i in 0 .. src.len {
			x, y := i % width, i / width
			mut sum := Color{}
			for d in -2 .. 3 {
				sx := if vertical { x } else { math.max(0, math.min(x + d, width - 1)) }
				sy := if vertical { math.max(0, math.min(y + d, height - 1)) } else { y }
				sum = sum + src[sy * width + sx]
			}
			dst[i] = sum.scale(0.2)
		}
		src = dst.clone()
	}
	return src
}

fn test_bloom_spans_match_full_blur_and_clear_old_highlights() ! {
	for width in [1, 2, 13] {
		for height in [1, 2, 11] {
			mut f := new_frame(width, height)!
			last := width * height - 1
			for hot in [0, last, last / 2, -1, 0] {
				f.clear(color(0.1, 0.2, 0.3))
				if hot >= 0 { f.colors[hot] = color(4, 1, 0) }
				if hot == 0 { f.colors[last] = color(0, 1, 2) }
				assert f.prepare_bloom() == (hot >= 0)
				assert f.bloom == reference_bloom(f.colors, width, height)
			}
		}
	}
}
