module v3d

import math

pub struct BumpMap {
pub:
	texture  Texture // Height is read from the red channel.
	strength f32 = 1 // Negative values invert the relief.
}

fn (b &BumpMap) active() bool {
	return b.texture.rgb.len > 0 && b.strength != 0 && math.is_finite(b.strength)
}

struct TangentFrame {
	u Vec3
	v Vec3
}

fn (t Triangle) bump_frame(b &BumpMap) TangentFrame {
	if !b.active() {
		return TangentFrame{}
	}
	ab, ac := t.b.position - t.a.position, t.c.position - t.a.position
	du1, du2 := t.b.u - t.a.u, t.c.u - t.a.u
	dv1, dv2 := t.b.v - t.a.v, t.c.v - t.a.v
	det := du1 * dv2 - du2 * dv1
	if det == 0 || !math.is_finite(det) {
		return TangentFrame{}
	}
	sign := if det < 0 { f32(-1) } else { f32(1) }
	return TangentFrame{
		u: (ab.scale(dv2) - ac.scale(dv1)).normalized().scale(sign)
		v: (ac.scale(du1) - ab.scale(du2)).normalized().scale(sign)
	}
}

fn (b &BumpMap) normal(f Fragment, frame TangentFrame) Vec3 {
	n := f.normal
	if frame.u.dot(frame.u) == 0 || frame.v.dot(frame.v) == 0 || n.dot(n) == 0 {
		return n
	}
	tangent := (frame.u - n.scale(n.dot(frame.u))).normalized()
	bitangent := n.cross(tangent)
	if bitangent.dot(bitangent) == 0 {
		return n
	}
	handedness := if bitangent.dot(frame.v) < 0 { f32(-1) } else { f32(1) }
	u_slope, v_slope := b.texture.height_gradient(f.u, f.v)
	altered := (n - tangent.scale(u_slope * b.strength) -
		bitangent.scale(v_slope * b.strength * handedness)).normalized()
	return if altered.dot(altered) > 0 { altered } else { n }
}
