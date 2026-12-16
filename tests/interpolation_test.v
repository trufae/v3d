module main

import v3d

fn test_short_arc_and_easing() ! {
	a := v3d.Transform{ rotation: v3d.vec3(0, 0, 3) }
	b := v3d.Transform{ position: v3d.vec3(4, 0, 0), rotation: v3d.vec3(0, 0, -3) }
	track := v3d.animation([v3d.Keyframe{ time: 0, transform: a }, v3d.Keyframe{ time: 1, transform: b }], false)!
	assert track.sample(0.5).rotation.z == 0
	short := track.with_interpolation(.quaternion, [v3d.Easing.linear])!
	assert short.sample(0.5).point(v3d.vec3(1, 0, 0)).x < 1.01
	eased := track.with_interpolation(.euler, [v3d.Easing.ease_in])!
	assert eased.sample(0.5).position.x == 1
	blend := short.blend(&eased, 0, 1, 0.5)!
	assert blend.position.x == 2 && blend.point(v3d.vec3(1, 0, 0)).x < 1.01
	held := track.with_interpolation(.quaternion, [v3d.Easing.hold])!
	assert held.sample(0.9) == a && held.sample(1) == b
}
