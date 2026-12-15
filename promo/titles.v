module main

import math
import v3d { vec3, color, progress }

struct Caption {
	x         f32
	y         f32
	size      int
	spacing   f32 = 0.05
	stagger   f32 = 0.025
	mono      bool
	center    bool
	tint      v3d.Color = v3d.Color{1, 1, 1}
	max_width f32       = 1740
}

fn (mut p Movie) caption(text string, t f32, start f32, end f32, c Caption) {
	if t < start || t > end + 1 { return }
	chars := text.runes()
	mut widths := []f32{}
	mut total := f32(0)
	for ch in chars {
		w := if c.mono { p.bold.width(ch.str(), c.size) } else { p.sans.width(ch.str(), c.size) }
		widths << w
		total += w + c.spacing * c.size
	}
	total -= c.spacing * c.size
	scale := math.min(f32(1), c.max_width / total)
	mut x := if c.center { c.x - total * scale * 0.5 } else { c.x }
	for i, ch in chars {
		elapsed := t - start - c.stagger * i
		opacity := unit(elapsed * 11) * (1 - unit((t - end - c.stagger * i * 0.5) * 4))
		if ch != ` ` && opacity > 0 {
			key := 'caption-${c.mono}-${c.size}-${ch}'
			if key !in p.textures {
				p.textures[key] = if c.mono {
					p.bold.label(ch.str(), c.size, white, 2) or { panic(err) }
				} else {
					p.sans.label(ch.str(), c.size, white, 2) or { panic(err) }
				}
			}
			tex := p.textures[key]
			fly := 1 - progress(elapsed, 0, 0.35, .out_quint)
			s := p.scale * (1 + 0.9 * fly)
			cy := c.y - 60 * fly + if ch in [`.`, `,`] { c.size * f32(0.28) } else { f32(0) }
			p.frame.draw_sprite(tex, (x + widths[i] * scale * 0.5) * p.scale, cy * p.scale,
				tex.width * s * scale, tex.height * s, 1.2 * fly,
				opacity: opacity
				tint:    c.tint
			)
		}
		x += (widths[i] + c.spacing * c.size) * scale
	}
}

fn (mut p Movie) bar(x f32, y f32, w f32, h f32) {
	if w <= 0 { return }
	if 'bar' !in p.textures {
		p.textures['bar'] = v3d.texture(1, 1, [u8(255), 120, 20]) or { panic(err) }
	}
	p.frame.draw_sprite(p.textures['bar'], (x + w / 2) * p.scale, y * p.scale, w * p.scale, math.max(f32(1), h * p.scale), 0, v3d.Blend{})
}

fn (mut p Movie) label(t f32, start f32, end f32, title string, sub string, x f32, y f32, size int) {
	if t < start - 0.05 || t > end + 0.7 { return }
	g := unit((t - start + 0.05) / 0.35) * (1 - unit((t - end) / 0.4))
	s := p.scale
	p.frame.filter(fn [g, s] (a int, b int, c v3d.Color) v3d.Color {
		return c.scale(1 - 0.86 * g * unit(1 - a / (s * 1490)) * unit((b / s - 660) / 285))
	})
	p.caption(title, t, start, end, x: x, y: y, size: size)
	u := progress(t, start + 0.1, start + 0.4, .out_quint)
	v := progress(t, end, end + 0.25, .in_cubic)
	p.bar(x + 120 * v, y + f32(size) * 0.68, 120 * (u - v), 8)
	if sub != '' {
		p.caption(sub, t, start + 0.22, end,
			x:       x + 150
			y:       y + f32(size) * 0.78
			size:    30
			mono:    true
			tint:    color(1, 0.63, 0.24)
			spacing: 0.02
			stagger: 0.012
		)
	}
}

fn pack(c v3d.Color) u32 {
	return (u32(unit(c.r) * 255) << 16) | (u32(unit(c.g) * 255) << 8) | u32(unit(c.b) * 255)
}

fn (mut p Movie) title_glyph(ch rune) v3d.Texture {
	name := 'title-${ch}'
	if tex := p.textures[name] { return tex }
	mask := p.display.label(ch.str(), 300, white, 3) or { panic(err) }
	mut c := canvas(mask.width, mask.height)
	for y in 0 .. mask.height {
		k := f32(y) / mask.height
		base := color(1, 0.91, 0.73).mix(orange, unit(k * 1.9)).mix(color(0.88, 0.23, 0.01), unit(k * 2 - 1))
		for x in 0 .. mask.width {
			a := mask.coverage(x, y)
			if a == 0 { continue }
			edge := mask.coverage(x - 2, y) == 0 || mask.coverage(x, y - 2) == 0 || mask.coverage(x + 2, y) == 0 || mask.coverage(x, y + 2) == 0
			c.paint(x, y, pack(if edge { base + color(0.18, 0.18, 0.18) } else { base }), a)
		}
	}
	tex := c.take_texture()
	p.textures[name] = tex
	return tex
}

fn (mut p Movie) title(t f32, impact f32, y f32, mut fx Effects) {
	age := t - impact
	if age < -0.55 { return }
	text := 'RADARE2'
	step := f32(2) / 300
	width := p.display.width(text, 300) * step
	disturb := math.abs(age - 0.32) < 0.07
	p.clear_layer()
	mut rng := Random{u32(t * 30)}
	mut x := -width / 2
	for i, ch in text.runes() {
		u := (age + 0.55 - f32(i) * 0.06) / 0.5
		if u <= 0 { break }
		tex := p.title_glyph(ch)
		adv := p.display.width(ch.str(), 300) * step
		k := 1 - progress(u, 0, 1, .out_back)
		a := (1 - progress(u, 0, 1, .out_quint)) * 1.35
		cx := x + adv / 2 + if disturb { rng.between(-0.4, 0.4) } else { f32(0) }
		center := vec3(cx, y + k * 1.2, -4 + k * 6)
		panel := v3d.Panel{ center: center, width: tex.width * step, height: tex.height * step, up: vec3(0, math.cosf(a), math.sinf(a)) }
		p.layer.draw_panel(tex,
			v3d.Panel{ ...panel, center: vec3(cx, -center.y, center.z), up: vec3(0, -panel.up.y, panel.up.z) },
			opacity: unit(u * 3)
		)
		for j := 10; j >= 0; j-- {
			tint := if j == 0 {
				color(1, 1, 1)
			} else {
				color(0.57, 0.24, 0.1).scale(1 - f32(j) * 0.05)
			}
			p.frame.draw_panel(tex,
				v3d.Panel{ ...panel, center: center - vec3(0, 0, f32(j) * 0.07) },
				tint:    tint
				opacity: unit(u * 3)
			)
		}
		x += adv
	}
	p.layer.soften(math.max(1, int(3 * p.scale)))
	p.frame.composite(p.layer, additive: true, opacity: 0.26)
	p.burst(vec3(0, y, -4), age - 0.05)
	if disturb { fx.glitch = 0.7 }
	if age < 0 { return }
	fx.flash = 0.65 * unit(1 - age / 0.2)
	fx.shake = 16 * decay(age, 7)
	if age < 0.6 { fx.split = 2.5 }
	st := age - 0.19
	if st > 0 && st < 0.9 {
		length := progress(st, 0, 0.5, .out_quint) * 0.58
		strength := decay(st, 3)
		w, h := p.frame.width, p.frame.height
		p.frame.filter(fn [length, strength, w, h] (px int, py int, c v3d.Color) v3d.Color {
			u := math.abs(f32(px) / w - 0.5)
			v := f32(py) / h - 0.46
			return c + hot.scale(unit((length - u) * 10) * strength * (0.6 * bell(v / 0.005) + 0.25 * bell(v / 0.028)))
		})
	}
}

fn (mut p Movie) burst(center v3d.Vec3, t f32) {
	if t <= 0 || t >= 1 { return }
	mut rng := Random{9}
	prev := math.max(f32(0), t - 0.04)
	for _ in 0 .. 300 {
		v := rng.offset().normalized().scale(rng.between(4, 15) / 3.2)
		a := center + v.scale(1 - decay(t, 3.2)) - vec3(0, t * t, 0)
		b := center + v.scale(1 - decay(prev, 3.2)) - vec3(0, prev * prev, 0)
		p.frame.draw_line(a, b, 1.9 * p.scale, color: hot.scale(1 - t), additive: true)
	}
}

fn (mut p Movie) reveal(t f32) Effects {
	k := progress(t, 2.85, 5, .in_out_cubic)
	p.camera(vec3(math.sinf(t * 0.9) * 1.3, mix(1.7, 2.1, k), mix(12.5, 8.6, k)), vec3(0, 2.4, -4), 0.012 * math.sinf(t * 0.9), 58)
	p.environment(t, unit(0.25 + (t - 2.85) * 2), 3, 3, 0.55)
	mut fx := Effects{ flash: 0.9 * unit((3.15 - t) / 0.3), glitch: if t < 3.07 { 0.7 } else { 0 } }
	p.title(t, 100.0 / 30, 2.45, mut fx)
	p.caption('OPEN-SOURCE REVERSE ENGINEERING FRAMEWORK', t, 4, 5,
		x:       960
		y:       837
		size:    44
		center:  true
		spacing: 0.2
		stagger: 0.018
	)
	w := 615 * progress(t, 4.05, 4.5, .out_quint)
	for y in [783, 891] { p.bar(960 - w, y, w * 2, 3) }
	return fx
}

fn (mut p Movie) render(index int) {
	t := f32(index) / fps
	mut fx := if t < 2.85 {
		p.opening(t)
	} else if t < 5 {
		p.reveal(t)
	} else if t < 10 {
		p.terminal(t)
	} else if t < 15 {
		p.disassembly(t)
	} else if t < 20 {
		p.morph(t)
	} else {
		p.flow(t)
	}
	p.finish(index, t, mut fx)
}
