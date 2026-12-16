module v3d

import math

pub struct Keyframe {
pub:
	time      f64 // Seconds from the start of the clip.
	transform Transform
}

pub struct Animation {
	frames []Keyframe
	loop   bool
	rotation RotationMode
	easing []Easing
}

// animation creates a transform track from strictly increasing keys starting at zero.
pub fn animation(frames []Keyframe, loop bool) !Animation {
	if frames.len == 0 || frames[0].time != 0 {
		return error('animation needs a keyframe at time zero')
	}
	for i, key in frames {
		if !math.is_finite(key.time) || (i > 0 && key.time <= frames[i - 1].time) {
			return error('keyframe times must be finite and strictly increasing')
		}
		if !key.transform.position.finite() || !key.transform.rotation.finite()
			|| !key.transform.effective_scale().finite() {
			return error('keyframe transforms must be finite')
		}
	}
	return Animation{frames:frames.clone(),loop:loop}
}

pub fn (a &Animation) duration() f64 {
	return if a.frames.len == 0 { 0.0 } else { a.frames.last().time }
}

// sample interpolates position, rotation and scale at an absolute clip time.
pub fn (a &Animation) sample(seconds f64) Transform {
	if a.frames.len == 0 {
		return Transform{}
	}
	end := a.duration()
	if a.frames.len == 1 || !math.is_finite(seconds) {
		return a.frames[0].transform
	}
	mut time := seconds
	if a.loop {
		time = math.fmod(time, end)
		if time < 0 {
			time += end
		}
	} else if time >= end {
		return a.frames.last().transform
	}
	if time <= 0 {
		return a.frames[0].transform
	}
	mut lo, mut hi := 0, a.frames.len - 1
	for hi - lo > 1 {
		mid := lo + (hi - lo) / 2
		if a.frames[mid].time <= time {
			lo = mid
		} else {
			hi = mid
		}
	}
	start, stop := a.frames[lo], a.frames[hi]
	fraction := (time - start.time) / (stop.time - start.time)
	t := if a.easing.len > 0 { a.easing[lo].apply(fraction) } else { fraction }
	if a.rotation == .quaternion { return blend_poses(start.transform,stop.transform,t) }
	return interpolate_transform(start.transform, stop.transform, t)
}

fn interpolate_transform(a Transform, b Transform, t f64) Transform {
	// Interpolate the actual size even if the two keys use different scale fields.
	return transform_xyz(interpolate_vec3(a.position, b.position, t),
		interpolate_vec3(a.rotation, b.rotation, t),
		interpolate_vec3(a.effective_scale(), b.effective_scale(), t))
}

fn interpolate_vec3(a Vec3, b Vec3, t f64) Vec3 {
	return vec3(f32((1 - t) * a.x + t * b.x), f32((1 - t) * a.y + t * b.y), f32((1 - t) * a.z + t * b.z))
}

// animate samples visible objects and shadow-only casters at the same clip time.
pub fn (mut s Scene) animate(seconds f64) {
	animate_objects(mut s.objects, seconds)
	animate_objects(mut s.shadow_objects, seconds)
}

fn animate_objects(mut objects []Object, seconds f64) {
	for mut obj in objects {
		if clip := obj.animation {
			obj.transform = clip.sample(seconds)
		}
	}
}
