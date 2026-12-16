module v3d

import math

pub struct Lens {
pub:
	ortho_height f32 // World units across the vertical field. Zero selects perspective.
	fov     f32 = 60 // Vertical field of view in degrees.
	near    f32 = 0.2
	far     f32 = 20000
	shift_y f32 // Optical center offset in frame heights. Positive moves the image down.
}

pub struct Camera {
pub mut:
	position Vec3
	lens     Lens
mut:
	yaw   f32 // Radians. Zero looks down -Z. Positive yaw turns right.
	pitch f32 // Radians. Positive pitch looks up.
	roll  f32
	invalid_orientation bool
}

// look_at uses zero roll, including for vertical views. Invalid inputs fail at view creation.
pub fn look_at(position Vec3, target Vec3, lens Lens) Camera {
	delta := target - position
	horizontal := math.sqrt(f64(delta.x) * delta.x + f64(delta.z) * delta.z)
	mut camera := Camera{ position: position, lens: lens }
	if !delta.finite() || (horizontal == 0 && delta.y == 0) {
		camera.invalid_orientation = true
		return camera
	}
	yaw := if horizontal > 0 { f32(math.atan2(delta.x, -delta.z)) } else { f32(0) }
	camera.turn(yaw, f32(math.atan2(delta.y, horizontal)))
	return camera
}

// look_at_checked reports invalid geometry or lens settings immediately.
pub fn look_at_checked(position Vec3, target Vec3, lens Lens) !Camera {
	camera := look_at(position, target, lens)
	camera.projection_scale(1)!
	return camera
}

// look_at_with_up keeps the view aligned to the supplied up direction.
pub fn look_at_with_up(position Vec3, target Vec3, up Vec3, lens Lens) Camera {
	mut camera := look_at(position, target, lens)
	// Scale before projecting so the parallelism test is independent of up's magnitude.
	size := math.max(math.abs(up.x), math.max(math.abs(up.y), math.abs(up.z)))
	if camera.invalid_orientation || !up.finite() || size == 0 {
		camera.invalid_orientation = true
		return camera
	}
	scaled := vec3(up.x / size, up.y / size, up.z / size)
	right, upright, _ := camera.basis()
	x, y := -scaled.dot(right), scaled.dot(upright)
	if x * x + y * y <= 1e-12 * scaled.dot(scaled) {
		camera.invalid_orientation = true
		return camera
	}
	camera.roll = f32(math.atan2(x, y))
	return camera
}

// look_at_with_up_checked also rejects zero, nonfinite or parallel up vectors.
pub fn look_at_with_up_checked(position Vec3, target Vec3, up Vec3, lens Lens) !Camera {
	camera := look_at_with_up(position, target, up, lens)
	camera.projection_scale(1)!
	return camera
}

// turn applies a relative yaw and pitch in radians while keeping the camera upright.
pub fn (mut c Camera) turn(yaw f32, pitch f32) {
	if math.is_finite(yaw) {
		c.yaw = f32(math.fmod(f64(c.yaw) + yaw, 2 * math.pi))
	}
	if math.is_finite(pitch) {
		c.pitch = f32(math.clamp(f64(c.pitch) + pitch, -math.pi / 2, math.pi / 2))
	}
}

pub fn (c Camera) forward() Vec3 {
	level := math.cosf(c.pitch)
	return vec3(math.sinf(c.yaw) * level, math.sinf(c.pitch), -math.cosf(c.yaw) * level)
}

pub fn (c Camera) right() Vec3 {
	right, _, _ := c.basis()
	return right
}

pub fn (c Camera) up() Vec3 {
	_, up, _ := c.basis()
	return up
}

fn (c Camera) basis() (Vec3, Vec3, Vec3) {
	right := vec3(math.cosf(c.yaw), 0, math.sinf(c.yaw))
	level := math.cosf(c.pitch)
	forward := vec3(right.z * level, math.sinf(c.pitch), -right.x * level)
	up := right.cross(forward)
	if c.roll == 0 {
		return right, up, forward
	}
	sine, cosine := math.sinf(c.roll), math.cosf(c.roll)
	return right.scale(cosine) + up.scale(sine), up.scale(cosine) - right.scale(sine), forward
}

// local_delta maps right, up and forward movement to world space.
pub fn (c Camera) local_delta(right_up_forward Vec3) Vec3 {
	right, up, forward := c.basis()
	return right.scale(right_up_forward.x) + up.scale(right_up_forward.y) +
		forward.scale(right_up_forward.z)
}

pub fn (mut c Camera) move_local(right_up_forward Vec3) {
	c.position = c.position + c.local_delta(right_up_forward)
}

struct View {
	eye         Vec3
	right       Vec3
	up          Vec3
	forward     Vec3
	near        f32
	far         f32
	orthographic bool
	focal       f32
	center_x    f32
	center_y    f32
	half_height f32
}

fn (camera Camera) projection_scale(half_height f32) !f32 {
	if camera.invalid_orientation {
		return error('invalid camera direction or up vector')
	}
	lens := camera.lens
	if !camera.position.finite() || !math.is_finite(lens.fov) || lens.fov <= 0 || lens.fov >= 180
		|| !math.is_finite(lens.near) || !math.is_finite(lens.far) || lens.near <= 0 || lens.far <= lens.near
		|| !math.is_finite(lens.shift_y) || math.abs(lens.shift_y) > 0.5 {
		return error('invalid camera or perspective lens')
	}
	if !math.is_finite(lens.ortho_height) || lens.ortho_height < 0 { return error('invalid orthographic height') }
	scale := if lens.ortho_height > 0 { 2 * half_height / lens.ortho_height } else {
		half_height / math.tanf(lens.fov * f32(math.pi / 360))
	}
	if !math.is_finite(scale) || scale <= 0 || !math.is_finite(f32(1) / lens.near) {
		return error('invalid projection scale')
	}
	return scale
}

fn make_view(camera Camera, width int, height int) !View {
	half_height := f32(height) * 0.5
	scale := camera.projection_scale(half_height)!
	lens := camera.lens
	right, up, forward := camera.basis()
	return View{
		eye:         camera.position
		right:       right
		up:          up
		forward:     forward
		near:        lens.near
		far:         lens.far
		orthographic: lens.ortho_height > 0
		focal:       scale
		center_x:    f32(width) * 0.5
		center_y:    half_height + lens.shift_y * f32(height)
		half_height: half_height
	}
}

fn (v View) transform(point Vec3) Vec3 {
	delta := point - v.eye
	return vec3(delta.dot(v.right), delta.dot(v.up), delta.dot(v.forward))
}

pub struct Projection {
pub:
	x     f32
	y     f32
	depth f32
}

fn (v View) screen(point Vec3) ?Projection {
	w := if v.orthographic { f32(1) } else { point.z }
	x := v.center_x + (point.x / w) * v.focal
	y := v.center_y - (point.y / w) * v.focal
	if math.is_finite(x) && math.is_finite(y) {
		return Projection{x, y, point.z}
	}
	return none
}

// bank rotates the camera about its forward axis by radians.
pub fn (mut c Camera) bank(radians f32) {
	if math.is_finite(radians) {
		c.roll = f32(math.fmod(f64(c.roll) + radians, 2 * math.pi))
	}
}

fn (v View) screen_direction(x f32, y f32) Vec3 {
	return v.forward + v.right.scale((x - v.center_x) / v.focal) + v.up.scale((v.center_y - y) / v.focal)
}

fn (v View) screen_offset(x f32, y f32) Vec3 {
	return v.right.scale((x - v.center_x) / v.focal) + v.up.scale((v.center_y - y) / v.focal)
}

// Orthographic rays start on the camera plane. Use x + 0.5 and y + 0.5 to target a pixel center.
pub fn (c Camera) ray(width int, height int, x f32, y f32) !Ray {
	if width <= 0 || height <= 0 { return error('invalid viewport') }
	view := make_view(c, width, height)!
	if view.orthographic {
		origin := view.eye + view.screen_offset(x,y)
		if !origin.finite() { return error('invalid screen coordinates') }
		return Ray{origin,view.forward}
	}
	direction := view.screen_direction(x, y).normalized()
	if direction == (Vec3{}) { return error('invalid screen coordinates') }
	return Ray{c.position, direction}
}

// unproject reverses project using view depth, not radial distance.
pub fn (f &Frame) unproject(p Projection) ?Vec3 {
	if f.width == 0 || p.depth < f.view.near || p.depth > f.view.far { return none }
	point := if f.view.orthographic {
		f.view.eye + f.view.screen_offset(p.x,p.y) + f.view.forward.scale(p.depth)
	} else { f.view.eye + f.view.screen_direction(p.x, p.y).scale(p.depth) }
	if !point.finite() { return none }
	return point
}
