module main

import v3d { vec3 }

// Dark-background lockup from r2ai/doc/images/r2ai.svg (c) 2024 pancake, MIT.
// Keep the original SVG coordinates here and put the pivot at the mark's center.
fn point(x f32, y f32) v3d.Vec3 {
	return vec3(x - 252.5, 213.5 - y, 0)
}

fn curve(mut path []v3d.Vec3, b v3d.Vec3, c v3d.Vec3, d v3d.Vec3) {
	a := path.last()
	for i in 1 .. 13 {
		t := f32(i) / 12
		s := 1 - t
		path << a.scale(s * s * s) + b.scale(3 * s * s * t) + c.scale(3 * s * t * t) + d.scale(t * t * t)
	}
}

fn letter() []v3d.Vec3 {
	mut r := [point(201.61, 169.93), point(201.61, 261.43), point(213.02, 261.43),
		point(213.02, 266.6), point(133.36, 266.6), point(133.36, 261.43), point(148.65, 261.43),
		point(148.65, 211.91)]
	curve(mut r, point(148.65, 203.08), point(149.29, 195.33), point(146.28, 186.93))
	curve(mut r, point(145.63, 184.78), point(139.18, 172.51), point(135.94, 177.89))
	curve(mut r, point(136.81, 181.12), point(137.24, 184.78), point(137.24, 188.01))
	curve(mut r, point(137.24, 202.44), point(127.33, 211.69), point(113.12, 211.69))
	curve(mut r, point(98.27, 211.69), point(87.93, 201.36), point(87.93, 186.5))
	curve(mut r, point(87.93, 171), point(101.5, 162.61), point(115.71, 162.61))
	curve(mut r, point(130.99, 162.61), point(143.26, 170.79), point(150.8, 183.92))
	r << point(150.8, 162.17)
	curve(mut r, point(171.47, 162.82), point(192.35, 164.76), point(213.02, 164.76))
	r << point(213.02, 169.93)
	return r.reverse()
}

fn logo() !v3d.Scene {
	mut red := []v3d.Triangle{}
	for offset in [v3d.Vec3{}, vec3(110.88, 0.61, 0)] {
		for path in [
			[point(306.19, 160.96), point(243.65, 192.81), point(253.10, 210.65),
				point(306.19, 210.65)],
			[point(201.43, 213.78), point(238.16, 232.14), point(247.63, 214.26),
				point(237.84, 195.75)],
			[point(253.47, 217.18), point(244, 235.06), point(306.19, 266.6), point(306.19, 217.18)],
		] {
			red << extrude(path.map(it + offset), 1.65)!
		}
	}
	return v3d.Scene{
		objects: [
			v3d.Object{ id: 1, mesh: v3d.Mesh{ triangles: extrude(letter(), 1.25)! } },
			v3d.Object{ id: 2, mesh: v3d.Mesh{ triangles: red } },
		]
	}
}

const depth = f32(12)

// Store local X and depth in UVs so stripes and side trim follow the spin.
fn vertex(p v3d.Vec3, n v3d.Vec3) v3d.Vertex {
	return v3d.Vertex{p, n, p.x, p.z}
}

fn extrude(path []v3d.Vec3, bevel f32) ![]v3d.Triangle {
	mut tris := []v3d.Triangle{}
	mut inset := []v3d.Vec3{}
	z := vec3(0, 0, 1)
	for i, p in path {
		a := z.cross(p - path[(i + path.len - 1) % path.len]).normalized()
		b := z.cross(path[(i + 1) % path.len] - p).normalized()
		inset << p + (a + b).scale(bevel / (1 + a.dot(b)))
	}
	// Clip ears from the concave letter. All contours wind counterclockwise.
	mut ring := inset.clone()
	for ring.len >= 3 {
		mut found := false
		for i, b in ring {
			a, c := ring[(i + ring.len - 1) % ring.len], ring[(i + 1) % ring.len]
			if (b - a).cross(c - a).z <= 0 { continue }
			mut clear := true
			for p in ring {
				if p == a || p == b || p == c { continue }
				if (b - a).cross(p - a).z >= 0 && (c - b).cross(p - b).z >= 0 && (a - c).cross(p - c).z >= 0 {
					clear = false
					break
				}
			}
			if !clear { continue }
			h := z.scale(depth)
			tris << v3d.Triangle{vertex(a + h, z), vertex(b + h, z), vertex(c + h, z)}
			back := z.scale(-1)
			tris << v3d.Triangle{vertex(c - h, back), vertex(b - h, back), vertex(a - h, back)}
			ring.delete(i)
			found = true
			break
		}
		if !found { return error('Invalid logo contour') }
	}
	h := z.scale(depth)
	k := z.scale(depth - bevel)
	for i, a in path {
		j := (i + 1) % path.len
		b := path[j]
		left := [inset[i] - h, a - k, a + k, inset[i] + h]!
		right := [inset[j] - h, b - k, b + k, inset[j] + h]!
		for s in 0 .. 3 {
			n := (b - a).cross(left[s + 1] - left[s]).normalized()
			u, v := vertex(left[s], n), vertex(right[s], n)
			w, x := vertex(right[s + 1], n), vertex(left[s + 1], n)
			tris << v3d.Triangle{u, v, w}
			tris << v3d.Triangle{u, w, x}
		}
	}
	return tris
}
