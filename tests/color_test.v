module main

import math
import v3d

fn test_linear_rgb_conversions() {
	for i in 0 .. 256 {
		c := v3d.rgb8(u8(i), u8(255 - i), 37)
		assert c.rgb8() == [u8(i), u8(255 - i), 37]!
		assert v3d.rgb24(c.rgb24()) == c
	}
	assert v3d.rgb24(0xff123456) == v3d.rgb8(0x12, 0x34, 0x56)
	assert v3d.color(1.5, 0.5, -0.5).rgb24() == 0xff8000
	assert v3d.color(f32(math.nan()), f32(math.inf(1)), f32(math.inf(-1))).rgb24() == 0
}
