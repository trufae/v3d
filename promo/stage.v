module main

import math
import v3d { color, progress, vec3 }

const pi = f32(math.pi)

fn unit(x f32) f32 { return f32(math.clamp(x, 0, 1)) }

fn mix(a f32, b f32, t f32) f32 { return a + (b - a) * t }

fn wrap(x f32, n f32) f32 { return x - math.floorf(x / n) * n }

fn bell(x f32) f32 { return f32(math.exp(-x * x)) }

fn decay(t f32, k f32) f32 { return if t < 0 { f32(0) } else { f32(math.exp(-k * t)) } }

struct Random {
mut:
	state u32
}

fn (mut r Random) next() f32 {
	r.state = r.state * 1664525 + 1013904223
	return f32(r.state >> 8) / 16777216
}

fn (mut r Random) between(lo f32, hi f32) f32 { return mix(lo, hi, r.next()) }

fn (mut r Random) offset() v3d.Vec3 {
	return vec3(r.between(-1, 1), r.between(-1, 1), r.between(-1, 1))
}

fn canvas(w int, h int) v3d.Canvas {
	return v3d.new_canvas(w, h) or { panic(err) }
}

fn right(yaw f32) v3d.Vec3 {
	return vec3(math.cosf(yaw), 0, -math.sinf(yaw))
}

fn (mut p Movie) camera(eye v3d.Vec3, target v3d.Vec3, roll f32, hfov f32) {
	fov := f32(360 / math.pi * math.atan(math.tan(hfov * math.pi / 360) * p.frame.height / p.frame.width))
	p.cam = v3d.look_at(eye, target, v3d.Lens{ fov: fov, near: 0.15 })
	p.cam.bank(-roll)
	p.frame.begin(p.cam, v3d.Color{}) or { panic(err) }
	p.clear_layer()
}

fn (mut p Movie) clear_layer() {
	p.layer.begin(p.cam, v3d.Color{}) or { panic(err) }
}

fn (mut p Movie) fragment(s string) v3d.Texture {
	if tex := p.textures[s] { return tex }
	tex := p.bold.label(s, 56, white, 5) or { panic(err) }
	p.textures[s] = tex
	return tex
}

fn (mut p Movie) billboard(s string, pos v3d.Vec3, h f32, opacity f32) {
	t := p.fragment(s)
	p.frame.draw_panel(t,
		v3d.Panel{ center: pos, width: h * t.width / t.height, height: h, right: p.cam.right(), up: p.cam.up() },
		opacity:  opacity
		additive: true
		tint:     hot
	)
}

// A low resolution light pass gives the beams and horizon a soft edge.
fn (mut p Movie) environment(t f32, gain f32, scroll f32, drift f32, haze f32) {
	eye := p.cam.position
	horizon := p.layer.project(vec3(eye.x, 0, eye.z - 400)) or { return }
	w, h := f32(p.layer.width), f32(p.layer.height)
	hy := horizon.y / h
	mut beams := []v3d.Vec3{}
	for i, x in [f32(-0.35), 0.18, 0.62] {
		beams << vec3(0.5 + x * 0.8 + 0.04 * math.sinf(t * 0.5 + i), -x * 0.28 + 0.063 * math.sinf(t * 0.3 + i * 2), 0.055 + 0.027 * math.sinf(t * 0.8 + i))
	}
	p.layer.filter(fn [hy, h, w, gain, haze, beams] (x int, y int, _ v3d.Color) v3d.Color {
		u, v := x / w, y / h
		dx, dy := (u - 0.5) * 1.2, v - hy + 0.05
		r := unit(1 - math.sqrtf(dx * dx + dy * dy) / 0.85)
		mut light := haze * bell((v - hy) / 0.16)
		for b in beams {
			light += b.z * bell((u - b.x - v * b.y) / (0.02 + 0.07 * v)) * unit((0.88 - v) * 6)
		}
		return (color(0.016, 0.012, 0.012) + color(0.25, 0.066, 0.006).scale(r * r) + color(0.9, 0.27, 0.04).scale(light)).scale(gain)
	})
	// The vanishing grid moves independently of the drifting code.
	z0 := math.floorf(eye.z / 2) * 2 + wrap(t * scroll, 2)
	for i in -17 .. 18 {
		x := (math.floorf(eye.x * 0.5) + i) * 2
		for j in 0 .. 18 {
			z := z0 + 2 - j * 3
			p.grid_line(vec3(x, 0, z), vec3(x, 0, z - 3), gain * unit(1 - f32(j) / 18), int(x) % 10 == 0)
		}
	}
	for i in -1 .. 28 {
		z := z0 - i * 2
		g := unit(1 - (eye.z - z) / 55)
		p.grid_line(vec3(eye.x - 38, 0, z), vec3(eye.x + 38, 0, z), gain * g, int(math.floorf(eye.z / 2) - i) % 5 == 0)
	}
	p.layer.soften(math.max(1, int(2 * p.scale)))
	p.frame.composite(p.layer, additive: true)
	mut rng := Random{5}
	for i in 0 .. 38 {
		x := rng.between(-14, 14) + math.sinf(t * 0.6 + i) * 0.35
		y := rng.between(0.6, 7) + math.sinf(t * 0.5 + i) * 0.25
		z := wrap(rng.between(4, 70) + eye.z - t * drift, 70) + 1.5
		yaw := rng.between(-0.7, 0.7)
		size := rng.between(1.7, 3.91)
		alpha := rng.between(0.35, 0.9) * unit((70 - z) / 22) * unit((z - 2) / 6) * gain
		if alpha <= 0 { continue }
		tex := p.fragment(code_lines[i % code_lines.len])
		p.frame.draw_panel(tex,
			v3d.Panel{ center: vec3(x, y, eye.z - z), width: size, height: size * tex.height / tex.width, right: right(yaw) },
			opacity:  alpha
			additive: true
			tint:     if i % 4 == 0 { color(0.8, 0.8, 0.8) } else { orange }
		)
	}
	for _ in 0 .. 1400 {
		r := rng.offset()
		ph := rng.next() * 6.28
		z := wrap(r.z * 72 + eye.z, 36)
		pos := vec3(r.x * 16 + 0.25 * math.sinf(ph + t * 0.6), wrap(r.y * 12 + t * 0.25 - eye.y, 12) + eye.y - 6, eye.z - z)
		br := (0.6 + 0.4 * math.sinf(ph * 3 + t * 5)) * unit(1.2 - z / 46) * gain
		p.frame.draw_point(pos, 0.75 * p.scale, color: orange.scale(br), additive: true)
	}
}

fn (mut p Movie) grid_line(a v3d.Vec3, b v3d.Vec3, gain f32, strong bool) {
	width := if strong { 2 * p.scale } else { p.scale }
	brightness := gain * gain * (if strong { f32(0.94) } else { f32(0.55) })
	// Thick additive strokes cover each interior sample multiple times.
	coverage := 2 * int(width * 0.5) + 1
	p.layer.draw_line(a, b, 1, color: orange.scale(brightness * 0.34), additive: true)
	p.frame.draw_line(a, b, width, color: orange.scale(brightness / coverage), additive: true)
}

const code_lines = ['push rbp', 'mov rbp, rsp', 'sub rsp, 0x20', 'xor eax, eax', 'call sym.imp.strlen',
	'cmp dword [var_14h], 1', 'jle 0x1177', 'lea rdi, [0x00002004]', 'mov eax, 0', 'leave', 'ret',
	'endbr64', 'nop word [rax+rax]', '0x00001149', '0x0000117e', 'f30f1efa 55 4889e5', '4883ec20 897dec',
	'e8 b8 ff ff ff', '7e15 eb05 b800000000', 'sym.process_input', 'main', 'entry0', 'fcn.00001149',
	'0100 1000 1000 1001 1110', '0x7ffd 0x55 0x48 0x89', '1011010010101', '0x00 0x01 0x02',
	'xref.main @ 0x1060', 'mov rax, qword [var_20h]']

struct Effects {
mut:
	flash  f32
	shake  f32
	glitch f32
	split  f32 = 1.5
	bloom  f32 = 1
}

fn (mut p Movie) finish(index int, t f32, mut fx Effects) {
	// Each cut occupies the last 220 ms of one shot and the first 280 ms of the next.
	for i, cut in [f32(5), 10, 15, 20, 25] {
		if t < cut - 0.22 || t >= cut + 0.28 { continue }
		out := t < cut
		a := if out {
			progress(t, cut - 0.22, cut, .in_cubic)
		} else {
			1 - progress(t, cut, cut + 0.28, if i == 1 {
				v3d.Ease.linear
			} else if i == 2 {
				v3d.Ease.out_cubic
			} else {
				v3d.Ease.out_quint
			})
		}
		if i in [0, 3, 4] {
			extent := if i == 3 { p.frame.height } else { p.frame.width }
			sign := if (i == 4) == out { 1 } else { -1 }
			p.frame.pan_blur(int(sign * extent * a * 0.55), int(a * 95 * p.scale), i == 3)
			fx.glitch = math.max(fx.glitch, a * a * 0.5)
			fx.flash = math.max(fx.flash, a * a * a * 0.25)
		} else {
			zoom := if i == 1 { f32(0.08) } else { f32(0.42) }
			p.frame.zoom_blur(1 + a * zoom, a * (zoom * 0.6 + 0.06), 0, 0)
			fx.flash = math.max(fx.flash, a * a * 0.65)
			if i == 1 { fx.glitch = math.max(fx.glitch, 1.3 * a) }
		}
	}
	mut rng := Random{u32(index + 99)}
	if fx.glitch > 0.01 {
		for _ in 0 .. 2 + int(fx.glitch * 6) {
			y := int(rng.next() * p.frame.height)
			p.frame.shift_rows(y, y + 1 + int(rng.between(6, 84) * p.scale * fx.glitch), int(rng.between(-128, 128) * fx.glitch * p.scale))
		}
	}
	p.layer.highlights(p.frame, 0.43)
	for j, radius in [3, 9, 21] {
		p.layer.soften(math.max(1, int(radius * p.scale)))
		p.frame.composite(p.layer, additive: true, opacity: fx.bloom * (0.54 - 0.07 * j))
	}
	if fx.shake > 0.08 {
		p.frame.zoom_blur(1 + fx.shake * 0.002, 0, rng.between(-1, 1) * fx.shake * p.scale, rng.between(-1, 1) * fx.shake * p.scale)
	}
	// Film grain would force STIV to repaint otherwise unchanged terminal cells.
	grain := if p.captions.columns > 0 { f32(0) } else { f32(0.028) }
	p.frame.finish_linear(
		flash:    color(1.12, 0.96, 0.71).scale(fx.flash)
		vignette: 1
		grain:    grain
		seed:     u32(index % 6)
		split:    int((fx.split + 1.25 * fx.glitch) * p.scale)
	)
}
