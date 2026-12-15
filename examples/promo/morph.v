module main

import math
import v3d { vec3, progress }

const pixels_per_unit = f32(105)
const particle_count = 22000

// Alternating color markers and text keep syntax highlighting identical
// between the morph destination and the decompiler dock.
const pseudocode = [
	'oint |wmain|g(|oint |wargc, |ochar |w**argv)',
	'g{',
	'w    |oif |w(argc > |a1|w) {',
	'w        |oreturn |hprocess_input|w(argv[|a1|w]);',
	'w    }',
	'w    |oreturn |a0|w;',
	'g}',
]

fn (mut p Movie) pseudo_text(mut c v3d.Canvas, x int, y int, size int, lh int) {
	for i, row in pseudocode {
		mut pen := f32(x)
		for token in row.split('|') {
			ink := match token[0] {
				`o` { accent }
				`g` { gray }
				`a` { amber }
				`h` { u32(0xffda86) }
				else { white }
			}
			pen = p.bold.draw(mut c, token[1..], pen, y + i * lh, size, ink)
		}
	}
}

struct Particle {
	from     v3d.Vec3
	to       v3d.Vec3
	scatter  v3d.Vec3
	twist    f32
	start    f32
	duration f32
}

struct Sample {
	pos   v3d.Vec3
	order f32
}

fn sample_letters(tex &v3d.Texture, mut rng Random) []Sample {
	mut ink := []v3d.Vec3{}
	for y in 0 .. tex.height {
		for x in 0 .. tex.width {
			if tex.coverage(x, y) > 110 {
				ink << vec3((x - tex.width / 2) / pixels_per_unit, (tex.height / 2 - y) / pixels_per_unit, 0)
			}
		}
	}
	mut samples := []Sample{cap: particle_count}
	for _ in 0 .. particle_count {
		point := ink[int(rng.next() * ink.len)]
		samples << Sample{point, point.x + rng.between(-0.57, 0.57)}
	}
	samples.sort(a.order < b.order)
	return samples
}

fn (mut p Movie) code_textures() {
	if 'pseudo' in p.textures { return }
	mut src := canvas(1500, 740)
	for i, row in listing {
		y := 70 + i * 39
		p.mono.draw(mut src, row.address, 60, y, 28, accent)
		p.mono.draw(mut src, row.bytes, 262, y, 28, gray)
		p.mono.draw(mut src, row.op, 464, y, 28, white)
	}
	p.textures['source'] = src.take_texture()
	mut dst := canvas(1500, 740)
	p.pseudo_text(mut dst, 105, 202, 50, 75)
	p.textures['pseudo'] = dst.take_texture()
	mut bg := dark_panel(1540, 770, accent, 215)
	p.textures['backing'] = bg.take_texture()
}

fn (mut p Movie) prepare_particles() {
	if p.particles.len > 0 { return }
	mut rng := Random{12}
	from := sample_letters(p.textures['source'], mut rng)
	to := sample_letters(p.textures['pseudo'], mut rng)
	for i, a in from {
		noise := rng.offset() + rng.offset() + rng.offset()
		p.particles << Particle{a.pos, to[i].pos, noise.scale(rng.between(0.4, 3.2)), rng.between(1.44, 2.4), 1.05 + f32(i) / particle_count * 0.9 + rng.next() * 0.19, rng.between(0.85, 1.25)}
	}
}

fn (mut p Movie) swarm(u f32) {
	fade := unit((u - 1.03) / 0.14) * (1 - unit((u - 3.15) / 0.4))
	if fade <= 0 { return }
	p.prepare_particles()
	for i, a in p.particles {
		t := unit((u - a.start) / a.duration)
		s := math.sinf(pi * t)
		q := a.from.lerp(a.to, t * t * (3 - 2 * t))
		theta := a.twist * s
		noise := a.scatter
		jit := if t == 0 {
			unit((u - 1.05) / math.max(f32(0.05), a.start - 1.05)) * 0.075
		} else {
			f32(0)
		}
		pos := vec3(q.x * math.cosf(theta) + noise.x * (0.9 * s + jit * math.sinf(u * 40 + i)),
			4.1 + q.y + noise.y * (0.9 * s + jit * 0.5) + s * 0.8 * math.sinf(noise.z * 3 + u * 2),
			-12 + 0.3 * s - q.x * math.sinf(theta) - noise.z * (1.4 * s + jit * 2.5))
		br := fade * (0.9 + 1.15 * s) * math.min(f32(1), p.scale * 2.4)
		p.frame.draw_point(pos, math.max(f32(0.75), 1.38 * p.scale),
			color:    orange.mix(hot, s * 0.68).scale(br)
			additive: true
		)
	}
}

fn code_panel(scale f32, back bool) v3d.Panel {
	return v3d.Panel{
		center: vec3(0, 4.1, if back { -12.4 } else { -12 })
		width:  (if back { 1540 } else { 1500 }) * scale / pixels_per_unit
		height: (if back { 770 } else { 740 }) * scale / pixels_per_unit
	}
}

fn (mut p Movie) morph(t f32) Effects {
	p.code_textures()
	u := t - 15
	k := unit(u / 4.8)
	eye := vec3(math.sinf(u * 0.55) * 2.6 - 0.4 * math.sinf(k * 3), 4.4 + math.sinf(u * 0.8) * 0.35, mix(5.5, 3.4, progress(k, 0, 1, .in_out_cubic)))
	p.camera(eye, vec3(0, 4.3, -12), 0.015 * math.sinf(u * 0.9), 60)
	p.environment(t, 0.8, 0.8, 0.8, 0.3)
	back := code_panel(1, true)
	front := code_panel(1, false)
	p.halo(back, 0.55 * unit(u / 0.4))
	p.frame.draw_panel(p.textures['backing'], back, opacity: unit(u / 0.3))
	strip := p.strip(prompt + ' pdg @ main', (u - 0.25) / 0.65, 1500)
	p.frame.draw_panel(strip,
		v3d.Panel{ center: vec3(0, 8.6, -12.2), width: front.width, height: 80 / pixels_per_unit },
		opacity: unit(u / 0.3)
	)
	p.frame.draw_panel(p.textures['source'], front,
		opacity: unit((u - 0.05) / 0.3) * (1 - unit((u - 1.05) / 0.18))
	)
	p.swarm(u)
	p.frame.draw_panel(p.textures['pseudo'], front, opacity: unit((u - 3.05) / 0.45))
	scan := unit((u - 3.7) / 0.8)
	if scan > 0 && scan < 1 {
		mut bar := canvas(1, 1)
		bar.paint(0, 0, accent, 255)
		p.frame.draw_panel(bar.take_texture(),
			v3d.Panel{ center: vec3(0, 4.1 + (0.32 - 0.72 * scan) * front.height, -11.95), width: front.width * 0.92, height: 0.18 },
			additive: true
			opacity:  0.55 * math.sinf(scan * pi)
		)
	}
	p.label(t, 16, 19.35, 'FROM ASSEMBLY TO PSEUDOCODE', 'PDG — DECOMPILATION', 80, 930, 58)
	p.caption('ILLUSTRATIVE OUTPUT  ·  PDG REQUIRES A DECOMPILER PLUGIN, E.G. r2ghidra', t, 18.55,
		19.35,
		x:         1290
		y:         1020
		size:      27
		mono:      true
		tint:      hot
		spacing:   0
		stagger:   0.006
		center:    true
		max_width: 1120
	)
	return Effects{
		shake:  7 * decay(u - 0.95, 9) + 6 * decay(u - 3.1, 9)
		glitch: if u >= 0.95 && u < 1.05 {
			0.6
		} else {
			0
		}
		flash:  if u >= 3.1 { 0.25 * unit((3.25 - u) / 0.15) } else { 0 }
		split:  1.6
		bloom:  1.1
	}
}
