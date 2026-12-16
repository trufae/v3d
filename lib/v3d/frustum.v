module v3d

struct Plane {
	normal Vec3
	offset f32
}

pub struct Frustum {
	view   View
	planes [6]Plane
}

// frustum returns the same viewing volume used to rasterize a frame of this size.
pub fn (camera Camera) frustum(width int, height int) !Frustum {
	if width <= 0 || height <= 0 {
		return error('frustum dimensions must be positive')
	}
	view := make_view(camera, width, height)!
	return Frustum{view, view.planes()}
}

// intersects conservatively tests a world-space box against the six clip planes.
// Flat boxes are supported, including the bounds of a billboard.
pub fn (f &Frustum) intersects(bounds Aabb) bool {
	if !bounds.min.finite() || !bounds.max.finite() || bounds.min.x > bounds.max.x
		|| bounds.min.y > bounds.max.y || bounds.min.z > bounds.max.z {
		return false
	}
	mut outside := u8(0x3f)
	for corner in 0 .. 8 {
		point := f.view.transform(vec3(if corner & 1 == 0 { bounds.min.x } else { bounds.max.x },
			if corner & 2 == 0 { bounds.min.y } else { bounds.max.y },
			if corner & 4 == 0 { bounds.min.z } else { bounds.max.z }))
		outside &= outcode(f.planes, point)
		if outside == 0 {
			return true
		}
	}
	return false
}

fn (p Plane) distance(point Vec3) f64 {
	return f64(p.normal.x) * point.x + f64(p.normal.y) * point.y + f64(p.normal.z) * point.z + p.offset
}

fn (v View) planes() [6]Plane {
	horizontal := v.center_x / v.focal
	above := v.center_y / v.focal
	below := (2 * v.half_height - v.center_y) / v.focal
	if v.orthographic {
		return [Plane{vec3(0, 0, 1), -v.near}, Plane{vec3(0, 0, -1), v.far},
			Plane{vec3(1,0,0),horizontal}, Plane{vec3(-1,0,0),horizontal},
			Plane{vec3(0,1,0),below}, Plane{vec3(0,-1,0),above}]!
	}
	return [Plane{vec3(0, 0, 1), -v.near}, Plane{vec3(0, 0, -1), v.far},
		Plane{vec3(1, 0, horizontal), 0}, Plane{vec3(-1, 0, horizontal), 0},
		Plane{vec3(0, 1, below), 0}, Plane{vec3(0, -1, above), 0}]!
}

// frustum_outcode identifies the planes outside a view-space point.
@[inline]
fn (f &Frame) frustum_outcode(point Vec3) u8 {
	return outcode(f.planes, point)
}

@[inline]
fn outcode(planes [6]Plane, point Vec3) u8 {
	if planes[2].normal.z == 0 {
		return u8(point.z < -planes[0].offset) | (u8(point.z > planes[1].offset) << 1) |
			(u8(point.x < -planes[2].offset) << 2) | (u8(point.x > planes[3].offset) << 3) |
			(u8(point.y < -planes[4].offset) << 4) | (u8(point.y > planes[5].offset) << 5)
	}
	x := f64(planes[2].normal.z) * point.z
	bottom := f64(planes[4].normal.z) * point.z
	top := f64(planes[5].normal.z) * point.z
	return u8(point.z < -planes[0].offset) | (u8(point.z > planes[1].offset) << 1) |
		(u8(point.x < -x) << 2) | (u8(point.x > x) << 3) |
		(u8(point.y < -bottom) << 4) | (u8(point.y > top) << 5)
}

fn intersection(a Vec3, b Vec3, da f64, db f64) Vec3 {
	// Evaluate from both endpoints so the smaller weight survives long segments.
	span := da - db
	return vec3(f32((da * b.x - db * a.x) / span), f32((da * b.y - db * a.y) / span),
		f32((da * b.z - db * a.z) / span))
}

fn clip_segment(planes [6]Plane, start Vec3, end Vec3) ?[2]Vec3 {
	mut a, mut b := start, end
	for plane in planes {
		da, db := plane.distance(a), plane.distance(b)
		if da < 0 && db < 0 {
			return none
		}
		if da < 0 {
			a = intersection(a, b, da, db)
		} else if db < 0 {
			b = intersection(a, b, da, db)
		}
	}
	return [a, b]!
}
