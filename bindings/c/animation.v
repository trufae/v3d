module v3d_c

import math
import v3d

struct CKeyframe {
	time f64
	position v3d.Vec3
	rotation v3d.Vec3
	scale v3d.Vec3
}

@[export: 'v3d_scene_set_animation']
fn set_animation(mut scene CScene, id u32, keys &CKeyframe, count uint, loop bool) bool {
	i := object_index(scene, id) or { return false }
	if count == 0 && isnil(keys) {
		scene.data.objects[i].animation = none
		return true
	}
	if isnil(keys) || count == 0 || count > uint(max_i32) / sizeof(v3d.Keyframe) {
		return fail(.invalid_argument, 'invalid keyframe array')
	}
	mut frames := []v3d.Keyframe{cap: int(count)}
	for j in 0 .. int(count) {
		k := unsafe { keys[j] }
		frames << v3d.Keyframe{
			time: k.time
			transform: v3d.Transform{ position: k.position, rotation: k.rotation, scale_xyz: k.scale }
		}
	}
	clip := v3d.animation(frames, loop) or { return fail(.invalid_argument, err.msg()) }
	scene.data.objects[i].animation = clip
	return true
}

@[export: 'v3d_scene_animate']
fn animate(mut scene CScene, seconds f64) bool {
	if isnil(&scene) || !math.is_finite(seconds) { return fail(.invalid_argument, 'invalid scene or time') }
	scene.data.animate(seconds)
	return true
}
