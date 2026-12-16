module v3d_c

import v3d

fn wrap_mode(mode i32) !v3d.WrapMode {
	return match mode {
		0 { v3d.WrapMode.repeat }
		1 { v3d.WrapMode.clamp }
		2 { v3d.WrapMode.mirror }
		else { error('invalid texture wrapping') }
	}
}

@[export:'v3d_texture_with_sampling']
fn texture_sampling(t &v3d.Texture, u i32, v i32, space i32, mips bool) &v3d.Texture {
	if !owns_texture(t) { return unsafe { nil } }
	x := wrap_mode(u) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	y := wrap_mode(v) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	color_space := match space {
		0 { v3d.ColorSpace.linear }
		1 { v3d.ColorSpace.srgb }
		else {
			fail(.invalid_argument, 'invalid color space')
			return unsafe { nil }
		}
	}
	return retain_texture(t.with_sampling(x, y, color_space, mips))
}

@[export:'v3d_texture_mip_count']
fn mip_count(t &v3d.Texture) i32 {
	if !owns_texture(t) { return 0 }
	return t.mip_count()
}

@[export:'v3d_texture_mip_level']
fn mip_level(t &v3d.Texture, level i32) &v3d.Texture {
	if !owns_texture(t) { return unsafe { nil } }
	m := t.mip_level(level) or {
		fail(.invalid_argument, 'invalid texture level')
		return unsafe { nil }
	}
	return retain_texture(m)
}
