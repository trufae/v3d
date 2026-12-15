module main

import math
import v3d { vec3, color, progress }

struct Key {
	name  string
	pos   v3d.Vec3
	width f32
	time  f32
}

fn keyboard() []Key {
	rows := [
		'Esc _ F1 F2 F3 F4 _:0.5 F5 F6 F7 F8 _:0.5 F9 F10 F11 F12 _:0.5 Prt Scr Pau',
		'` 1 2 3 4 5 6 7 8 9 0 - = Bksp:2 _:0.5 Ins Hm PU',
		r'Tab:1.5 Q W E R T Y U I O P [ ] \:1.5 _:0.5 Del End PD',
		"Caps:1.75 A S D F G H J K L ; ' Enter:2.25",
		'Shift:2.25 Z X C V B N M , . / Shift:2.75 _:1.5 ↑',
		'Ctrl:1.25 Win:1.25 Alt:1.25 :6.25 Alt:1.25 Win:1.25 Fn:1.25 Ctrl:1.25 _:0.5 ← ↓ →',
	]
	heights := [f32(0.55), 0.62, 0.6, 0.57, 0.55, 0.6]
	mut keys := []Key{}
	mut rng := Random{3}
	for i, row in rows {
		mut x := f32(0)
		z := if i == 0 { f32(-6) } else { f32(i) - 5.5 }
		for spec in row.split(' ') {
			name := spec.all_before(':')
			w := if spec.contains(':') { spec.all_after(':').f32() } else { f32(1) }
			cx := x + w * 0.5
			x += w
			if name == '_' { continue }
			wave := 0.95 + (cx - 3) * 1.35 / 14.5 + rng.next() * 0.12 - 0.05 * i
			time := match name {
				'R' { f32(0.62) }
				'2' { f32(0.82) }
				'Enter' { f32(2.55) }
				else {
					if wave < 0.9 { f32(100) } else { wave }
				}
			}
			keys << Key{name, vec3(cx, heights[i], z), w, time}
		}
	}
	return keys
}

fn (mut p Movie) key_face(corners [4]v3d.Vec3, n v3d.Vec3, lit f32, press f32) {
	center := (corners[0] + corners[1] + corners[2] + corners[3]).scale(0.25)
	eye := p.cam.position
	view := (eye - center).normalized()
	if view.dot(n) < 0 { return }
	key := vec3(eye.x + 1.2, 5, eye.z - 3) - center
	rim := vec3(eye.x + 3, 2.5, -11) - center
	light := key.normalized()
	top := n.y > 0.8
	diff := math.max(f32(0), n.dot(light)) * lit * 1.92 / (1 + key.dot(key) / 49)
	edge := math.max(f32(0), n.dot(rim.normalized())) * lit * 1.8 / (1 + rim.dot(rim) / 36)
	spec := math.powf(unit(n.dot((light + view).normalized())), if top { 22 } else { 12 }) * lit / (1 + key.dot(key) / 64)
	base := if top { f32(0.12) } else { f32(0.068) }
	c := color(1, 0.75, 0.55).scale(base * (0.1 + diff)) + color(0.49, 0.16, 0.025).scale(edge) + orange.scale(spec + press * 0.9)
	for tri in v3d.quad(corners[0], corners[1], corners[2], corners[3]) {
		p.frame.draw_triangle(tri, v3d.Material{ color: c }, 0)
	}
}

fn (mut p Movie) keycap(k Key, t f32, lit f32) {
	d := t - k.time
	press := unit(d / 0.05) * math.powf(1 - unit((d - 0.05) / 0.29), 1.5)
	x, z := k.pos.x, k.pos.z
	h := k.pos.y - 0.28 * press
	b := k.width * 0.5 - 0.05
	a := b - 0.16
	base := [vec3(x - b, -0.02, z + 0.45), vec3(x + b, -0.02, z + 0.45), vec3(x + b, -0.02, z - 0.45),
		vec3(x - b, -0.02, z - 0.45)]!
	top := [vec3(x - a, h - 0.07, z + 0.333), vec3(x + a, h - 0.07, z + 0.333),
		vec3(x + a, h + 0.05, z - 0.294), vec3(x - a, h + 0.05, z - 0.294)]!
	for i in 0 .. 4 {
		j := (i + 1) % 4
		n := (base[j] - base[i]).cross(top[i] - base[i]).normalized()
		p.key_face([base[i], base[j], top[j], top[i]]!, n, lit, press)
	}
	p.key_face(top, vec3(0, 1, 0.19).normalized(), lit, press)
	if k.name == '' { return }
	tex := p.fragment(k.name)
	height := if k.name.runes().len == 1 { f32(0.235) } else { f32(0.175) }
	w := math.min(a * 1.8, height * tex.width / tex.height)
	p.frame.draw_panel(tex,
		v3d.Panel{ center: vec3(x, h - 0.006, z + 0.0195), width: w, height: height, up: vec3(0, 0.12, -0.627).normalized() },
		opacity: unit(0.25 + lit * 0.9)
		tint:    if press > 0.2 { color(1, 0.83, 0.68) } else { color(0.65, 0.63, 0.63) }
	)
}

fn (mut p Movie) sparks(k Key, i int, t f32) {
	age := t - k.time - 0.03
	if age < 0 || age > 1.3 { return }
	mut rng := Random{u32(i * 821 + 11)}
	n := if k.name in ['R', '2', 'Enter'] { 26 } else { 12 }
	for _ in 0 .. n {
		angle := rng.next() * 2 * pi
		speed := rng.between(0.2, 2.2)
		v := vec3(math.cosf(angle) * speed, rng.between(1, 4.5), math.sinf(angle) * speed)
		start := k.pos + vec3(rng.between(-0.3, 0.3) * k.width, 0.05, rng.between(-0.3, 0.3))
		life := rng.between(0.35, 0.9)
		if age >= life { continue }
		prev := math.max(f32(0), age - 0.045)
		a := start + v.scale(age) - vec3(0, 3.5 * age * age, 0)
		b := start + v.scale(prev) - vec3(0, 3.5 * prev * prev, 0)
		g := 1 - age / life
		p.frame.draw_line(a, b, 1.9 * p.scale * g, color: hot.scale(g), additive: true)
	}
	if rng.next() < 0.45 {
		pos := k.pos + vec3(rng.between(-0.4, 0.4) * age, rng.between(0.8, 1.8) * age + 0.1, rng.between(-0.3, 0.3) * age)
		q := p.frame.project(pos) or { return }
		if q.depth > 1.2 {
			words := ['0x41', 'push', 'mov', '1011', 'jmp', 'ret', '0f1e', 'call', 'xor', 'r2',
				'lea', 'cmp', 'e8', '55', '89']
			p.billboard(words[i % words.len], pos, 0.14, math.sinf(age * pi / 1.3))
		}
	}
}

fn (mut p Movie) opening(t f32) Effects {
	a := unit(t / 0.9)
	b := progress(t, 0.85, 2.45, .in_out_cubic)
	c := progress(t, 2.45, 2.88, .in_cubic)
	enter := vec3(13.875, 0.7, -2.5)
	eye := vec3(mix(4.1 + 0.25 * a, 13.5, b), mix(1.45, 2.6, b) - 0.03 * math.sinf(t * 9) * b, mix(-0.7, 1.6, b))
	aim := vec3(mix(5 + 0.15 * a, 15.3, b) + math.sinf(b * pi) * 3.5, 0.4, mix(-3, -2.3, b))
	p.camera(eye.lerp(enter + vec3(0, 0.9, 1 - c), c), aim.lerp(enter, c), math.sinf(t * 2) * 0.03 + math.sinf(b * pi) * 0.14, mix(46, 58, b) - 12 * c)
	lit := f32(0.34 + 0.56 * progress(t, 0, 1.1, .smooth) + 0.1 * progress(t, 0.9, 1.4, .smooth))
	w, h := p.frame.width, p.frame.height
	p.frame.filter(fn [w, h, lit] (x int, y int, _ v3d.Color) v3d.Color {
		return color(0.42, 0.13, 0.018).scale(lit * bell((f32(x) / w - 0.4) * 3) * bell(f32(y) / h * 4)) + color(0.016, 0.012, 0.01)
	})
	for tri in v3d.quad(vec3(-0.9, -0.05, -7.1), vec3(19.4, -0.05, -7.1), vec3(19.4, -0.05, 0.7), vec3(-0.9, -0.05, 0.7)) {
		p.frame.draw_triangle(tri, v3d.Material{ color: color(0.028, 0.022, 0.021) }, 0)
	}
	for k in p.keys { p.keycap(k, t, lit) }
	focus := if t < 0.85 { f32(3) } else { mix(3.2, 4, unit((t - 0.85) / 1.55)) }
	p.frame.depth_blur(focus, focus, int(26 * p.scale))
	for i, k in p.keys { p.sparks(k, i, t) }
	return Effects{
		shake:  5 * progress(t, 2.5, 2.85, .in_cubic)
		flash:  progress(t, 2.6, 2.85, .in_cubic)
		glitch: if t > 2.8 {
			0.7
		} else {
			0
		}
		split:  1.2 + 1.5 * c
	}
}
