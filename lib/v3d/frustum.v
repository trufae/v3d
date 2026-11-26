module v3d

struct Plane {
	normal Vec3
	offset f32
}

fn (p Plane) distance(point Vec3) f64 {
	return f64(p.normal.x) * point.x + f64(p.normal.y) * point.y + f64(p.normal.z) * point.z + p.offset
}

fn (v View) planes() [6]Plane {
	horizontal := v.center_x / v.focal
	vertical := v.center_y / v.focal
	return [Plane{vec3(0, 0, 1), -v.near}, Plane{vec3(0, 0, -1), v.far},
		Plane{vec3(1, 0, horizontal), 0}, Plane{vec3(-1, 0, horizontal), 0},
		Plane{vec3(0, 1, vertical), 0}, Plane{vec3(0, -1, vertical), 0}]!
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
