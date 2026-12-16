module v3d_c

import v3d

@[export:'v3d_scene_set_interpolation']
fn interpolation(mut s CScene, id u32, spherical bool, values &i32, count uint) bool {
	i := object_index(s, id) or { return false }
	clip := s.data.objects[i].animation or { return fail(.not_found, 'missing track') }
	if (count > 0 && isnil(values)) || count > uint(max_i32) / sizeof(i32) {
		return fail(.invalid_argument, 'invalid easing array')
	}
	mut easing := []v3d.Easing{}
	for j in 0 .. int(count) {
		value := unsafe { values[j] }
		easing << match value {
			0 { v3d.Easing.linear }
			1 { v3d.Easing.smoothstep }
			2 { v3d.Easing.ease_in }
			3 { v3d.Easing.ease_out }
			4 { v3d.Easing.hold }
			else { return fail(.invalid_argument, 'unknown easing') }
		}
	}
	mode := if spherical { v3d.RotationMode.quaternion } else { v3d.RotationMode.euler }
	next := clip.with_interpolation(mode, easing) or { return fail(.invalid_argument, err.msg()) }
	s.data.objects[i].animation = next
	return true
}

@[export:'v3d_scene_blend_animations']
fn blend_animations(mut s CScene, dst u32, first u32, second u32, t f64, u f64, weight f64) bool {
	i := object_index(s, dst) or { return false }
	j := object_index(s, first) or { return false }
	k := object_index(s, second) or { return false }
	a := s.data.objects[j].animation or { return fail(.not_found, 'missing first track') }
	b := s.data.objects[k].animation or { return fail(.not_found, 'missing second track') }
	pose := a.blend(&b, t, u, weight) or { return fail(.invalid_argument, err.msg()) }
	s.data.objects[i].transform = pose
	return true
}
