module v3d

import math

pub struct PixelRect {
pub:
	x      int
	y      int
	width  int
	height int
}

pub struct OverlayOptions {
pub:
	flip_x bool
	tint   Color = Color{1, 1, 1}
}

// overlay composites a texture onto the finished RGB frame with nearest-neighbor
// scaling. The destination is clipped to the frame. Depth and picking are preserved.
// Call after render or finish, since both replace the RGB output.
pub fn (mut f Frame) overlay(texture &Texture, dst PixelRect, options OverlayOptions) {
	if texture.rgb.len == 0 || dst.width <= 0 || dst.height <= 0 {
		return
	}
	x0 := math.max(0, dst.x)
	y0 := math.max(0, dst.y)
	x1 := math.min(i64(f.width), i64(dst.x) + dst.width)
	y1 := math.min(i64(f.height), i64(dst.y) + dst.height)
	if x1 <= x0 || y1 <= y0 {
		return
	}
	red := int(255 * math.min(1, positive(options.tint.r)))
	green := int(255 * math.min(1, positive(options.tint.g)))
	blue := int(255 * math.min(1, positive(options.tint.b)))
	for y in y0 .. int(y1) {
		sy := int((i64(y) - dst.y) * texture.height / dst.height)
		for x in x0 .. int(x1) {
			column := int((i64(x) - dst.x) * texture.width / dst.width)
			sx := if options.flip_x { texture.width - 1 - column } else { column }
			source := sy * texture.width + sx
			alpha := if texture.alpha.len > 0 { int(texture.alpha[source]) } else { 255 }
			if alpha == 0 {
				continue
			}
			at := (y * f.width + x) * 3
			f.pixels[at] = overlay_channel(f.pixels[at], texture.rgb[source * 3], red, alpha)
			f.pixels[at + 1] = overlay_channel(f.pixels[at + 1], texture.rgb[source * 3 + 1], green, alpha)
			f.pixels[at + 2] = overlay_channel(f.pixels[at + 2], texture.rgb[source * 3 + 2], blue, alpha)
		}
	}
}

@[inline]
fn overlay_channel(background u8, foreground u8, tint int, alpha int) u8 {
	return u8((int(foreground) * tint * alpha + int(background) * (255 - alpha) * 255 +
		32512) / 65025)
}
