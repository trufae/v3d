module main

import encoding.hex
import math
import v3d { vec3, progress }

fn (mut p Movie) dock(mut c v3d.Canvas, x int, y int, w int, h int, title string, tabs string) {
	c.rect(x, y, w, h, 0x1a191b, 255)
	outline(mut c, x, y, w, h, 1, 0x343232)
	c.rect(x, y, w, 38, 0x262425, 255)
	end := p.sans.draw(mut c, title, x + 16, y + 27, 21, white)
	c.rect(x + 8, y + 34, int(end) - x, 4, accent, 255)
	p.mono.draw(mut c, tabs, end + 36, y + 27, 21, dim)
}

fn (mut p Movie) chrome(mut c v3d.Canvas) {
	c.rect(0, 0, 2000, 1125, 0x121214, 255)
	c.rect(18, 15, 16, 16, accent, 255)
	p.mono.draw(mut c, 'iaito — sample_binary', 850, 32, 25, white)
	p.mono.draw(mut c, '—   □   ×', 1840, 32, 23, gray)
	c.rect(0, 46, 2000, 38, 0x181718, 255)
	p.mono.draw(mut c, 'File   Edit   View   Windows   Debug   Help', 24, 73, 23, white)
	c.rect(0, 84, 2000, 42, 0x1e1d1e, 255)
	for i, s in ['>', '>>', '<', '+'] {
		c.rect(16 + i * 54, 90, 42, 30, 0x343234, 255)
		p.bold.draw(mut c, s, 26 + i * 54, 112, 22, if i == 0 { accent } else { white })
	}
	c.rect(1130, 90, 370, 30, 0x101011, 255)
	p.bold.draw(mut c, '0x00001149', 1148, 112, 21, accent)
	p.mono.draw(mut c, 'main', 1300, 112, 21, white)
	c.rect(1520, 90, 380, 30, 0x101011, 255)
	p.mono.draw(mut c, 'Search / command…', 1538, 112, 21, dim)
	p.dock(mut c, 10, 134, 410, 952, 'Functions', '')
	p.dock(mut c, 430, 134, 900, 566, 'Disassembly', 'Hexdump   Strings')
	p.dock(mut c, 1340, 134, 650, 426, 'Graph', 'Call Graph')
	p.dock(mut c, 430, 710, 900, 376, 'Hexdump', 'Entropy')
	p.dock(mut c, 1340, 570, 650, 516, 'Decompiler', 'Console')
	c.rect(20, 182, 390, 34, 0x101011, 255)
	p.mono.draw(mut c, 'Quick filter', 34, 206, 21, dim)
	p.mono.draw(mut c, 'Offset      Size  Name', 24, 245, 19, gray)
	for i, row in functions {
		y := 279 + 38 * i
		selected := row.name == 'main'
		if selected { c.rect(12, y - 22, 406, 32, accent, 255) }
		p.mono.draw(mut c, row.address[2..], 24, y, 18, if selected { 0x141414 } else { accent })
		p.mono.draw(mut c, row.size.str(), 160, y, 18, if selected { 0x141414 } else { gray })
		p.mono.draw(mut c, row.name.trim_string_left('sym.'), 225, y, 16, if selected {
			0x141414
		} else {
			white
		})
	}
	c.rect(18, 1099, 12, 12, accent, 255)
	p.mono.draw(mut c, 'Analysis complete', 44, 1113, 21, white)
	p.mono.draw(mut c, 'x86 · 64-bit · ELF · main @ 0x00001149', 1520, 1113, 19, gray)
}

fn mini_graph(mut c v3d.Canvas, active int) {
	nodes := [v3d.PixelRect{1540, 186, 250, 96}, v3d.PixelRect{1375, 336, 230, 96},
		v3d.PixelRect{1745, 364, 210, 40}, v3d.PixelRect{1565, 468, 200, 62}]
	for pair in [[0, 2]!, [2, 3]!, [0, 1]!, [1, 3]!] {
		a, b := nodes[pair[0]], nodes[pair[1]]
		col := if 2 in pair { dim } else { accent }
		x0, y0 := a.x + a.width / 2, a.y + a.height
		x1, y1 := b.x + b.width / 2, b.y
		m := (y0 + y1) / 2
		c.rect(x0, y0, 4, m - y0, col, 255)
		c.rect(math.min(x0, x1), m, math.abs(x0 - x1) + 4, 4, col, 255)
		c.rect(x1, m, 4, y1 - m, col, 255)
		for j in 0 .. 12 { c.rect(x1 - j / 2, y1 - j, j + 2, 1, col, 255) }
	}
	for i, r in nodes {
		col := if i == 2 && active != i { dim } else { accent }
		c.rect(r.x, r.y, r.width, r.height, if i == active { 0x46260e } else { 0x101011 }, 255)
		outline(mut c, r.x, r.y, r.width, r.height, 3, col)
		if i == active { outline(mut c, r.x - 5, r.y - 5, r.width + 10, r.height + 10, 3, amber) }
		c.rect(r.x + 3, r.y + 3, r.width - 6, 16, col, 255)
		for j in 0 .. (r.height - 20) / 14 {
			c.rect(r.x + 12, r.y + 26 + j * 14, (r.width - 24) * (8 - j * 3 % 5) / 10, 5, if j % 3 == 0 {
				amber
			} else {
				gray
			}, 255)
		}
	}
}

fn (mut p Movie) hexdump(mut c v3d.Canvas, selected int) {
	// The rows start nine bytes after the first visible address.
	mut data := hex.decode('f30f1efae977ffffff') or { panic(err) }
	mut first, mut end := 0, 0
	for i, row in listing {
		if i == selected { first = data.len }
		data << hex.decode(row.bytes) or { panic(err) }
		if i == selected { end = data.len }
	}
	data << hex.decode('f30f1efa554889e548897df8488b45f84889c7e89afeffff5dc30f1f840000000000f30f1efa4883ec084883c408c3') or { panic(err) }
	p.mono.draw(mut c, 'Offset', 446, 773, 18, dim)
	p.mono.draw(mut c, 'ASCII', 1138, 773, 18, dim)
	for j in 0 .. 16 { p.mono.draw(mut c, '${j:X}', 584 + j * 33, 773, 18, dim) }
	for i in 0 .. 9 {
		y := 807 + 32 * i
		addr := 0x1140 + i * 16
		p.mono.draw(mut c, '0x${addr:08x}', 446, y, 19, accent)
		mut ascii := ''
		for j in 0 .. 16 {
			at := i * 16 + j
			x := 579 + j * 33
			sel := at >= first && at < end
			if sel { c.rect(x - 4, y - 21, 32, 28, accent, 255) }
			b := if at < data.len { data[at] } else { u8(0) }
			p.mono.draw(mut c, if at < data.len { '${b:02x}' } else { '..' }, x, y, 19, if sel {
				u32(0x121212)
			} else if b == 0 {
				dim
			} else {
				white
			})
			ascii += if b >= 32 && b < 127 { b.ascii_str() } else { '.' }
		}
		p.mono.draw(mut c, ascii, 1138, y, 18, gray)
	}
}

fn (mut p Movie) gui(selected int) v3d.Texture {
	if selected == p.current_row && 'gui' in p.textures { return p.textures['gui'] }
	mut c := canvas(2000, 1125)
	p.chrome(mut c)
	p.mono.draw(mut c, 'main:', 446, 191, 21, amber)
	p.mono.draw(mut c, '; int main (int argc, char **argv);', 550, 191, 19, dim)
	for i, row in listing {
		y := 222 + 29 * i
		if i == selected {
			c.rect(432, y - 21, 896, 28, 0x552f10, 255)
			c.rect(432, y - 21, 6, 28, accent, 255)
		}
		p.mono.draw(mut c, gutter(i), 446, y, 19, accent)
		p.mono.draw(mut c, row.address[2..], 512, y, 20, accent)
		p.mono.draw(mut c, row.bytes, 662, y, 20, gray)
		p.instruction(mut c, row.op, 840, y, 20)
	}
	block := if selected <= 7 {
		0
	} else if selected <= 13 {
		1
	} else if selected == 14 {
		2
	} else {
		3
	}
	mini_graph(mut c, block)
	p.hexdump(mut c, selected)
	line := if block == 1 {
		3
	} else if block >= 2 {
		5
	} else {
		2
	}
	c.rect(1342, 634 + line * 44, 646, 40, 0x512b15, 255)
	p.pseudo_text(mut c, 1366, 662, 25, 44)
	p.mono.draw(mut c, '// decompiled with r2ghidra (illustrative)', 1366, 1054, 18, dim)
	p.current_row = selected
	p.textures['gui'] = c.take_texture()
	return p.textures['gui']
}

fn (mut p Movie) cursor(u f32, screen v3d.Panel, gain f32) {
	if 'cursor' !in p.textures {
		mut c := canvas(26, 38)
		for i in 0 .. 30 {
			w := if i < 21 { i + 1 } else { 29 - i }
			c.rect(0, i, w + 3, 1, 0x080808, 255)
			c.rect(1, i, w, 1, white, 255)
		}
		for j in 0 .. 16 { c.rect(7 + j / 2, 20 + j, 6, 1, white, 255) }
		p.textures['cursor'] = c.take_texture()
	}
	a, b := progress(u, 0.4, 1.8, .smooth), progress(u, 2.4, 3.2, .smooth)
	x, y := 1180 + 380 * a + 90 * b, 860 - 530 * a + 430 * b
	pos := screen.center + screen.right.scale(screen.width * (x / 2000 - 0.5)) + vec3(0, screen.height * (0.5 - y / 1125), 0)
	p.frame.draw_panel(p.textures['cursor'],
		v3d.Panel{ center: pos, width: 0.19, height: 0.28, right: screen.right },
		opacity: gain
	)
}

fn (mut p Movie) closing_copy(t f32) {
	if t <= 27.9 { return }
	g := 0.55 * unit((t - 27.9) / 0.3)
	h := p.frame.height
	p.frame.filter(fn [g, h] (_ int, y int, c v3d.Color) v3d.Color {
		v := f32(y) / h
		return c.scale(1 - g * unit((v - 0.665) / 0.05) * unit((0.93 - v) / 0.05))
	})
	words := ['ANALYZE.', 'DISASSEMBLE.', 'DECOMPILE.', 'UNDERSTAND.']
	mut widths := []f32{}
	mut total := f32(0)
	for word in words {
		w := p.sans.width(word, 50) + (word.len - 1) * 5
		widths << w
		total += w
	}
	scale := math.min(f32(1), 1660 / total)
	mut x := (1920 - total * scale - 72) * 0.5
	for i, word in words {
		p.caption(word, t, 27.95 + f32(i) * 0.25, 30,
			x:         x
			y:         805
			size:      50
			spacing:   0.1
			stagger:   0.014
			max_width: widths[i] * scale
		)
		x += widths[i] * scale + 24
	}
	p.caption('POWERFUL OPEN-SOURCE REVERSE ENGINEERING', t, 29.05, 30,
		x:       960
		y:       923
		size:    34
		center:  true
		spacing: 0.2
		stagger: 0.012
		tint:    v3d.color(1, 0.6, 0.16)
	)
	w := 384 * progress(t, 29.1, 29.5, .out_quint)
	p.bar(960 - w, 880, 2 * w, 3)
	k := progress(t, 29.3, 29.97, .smooth)
	if k > 0 && k < 1 {
		width := p.frame.width
		p.frame.filter(fn [width, h, k] (px int, py int, c v3d.Color) v3d.Color {
			d := (px + 0.55 * (py - f32(h) / 2)) / width + 0.3 - 1.6 * k
			return c + hot.scale((bell(d / 0.035) + 0.35 * bell(d / 0.12)) * 0.8 * math.sinf(k * pi))
		})
	}
}

fn (mut p Movie) finale(t f32) Effects {
	u := t - 25
	k := progress(u, 0.5, 2.7, .in_out_cubic)
	p.camera(vec3(math.sinf(u * 0.8) * k, mix(4.4, 2.5, k), 0.2 + 0.4 * u + 13 * k), vec3(0, mix(4.4, 3.5, k), -12), 0.02 * math.sinf(u * 1.1), 60)
	p.environment(t, unit(0.55 + k * 0.5), 1.2, 1, 0.5)
	selected := 6 + int(math.max(f32(0), u - 0.9) * 5) % 11
	tex := p.gui(selected)
	gui_panel := v3d.Panel{ center: vec3(0, 4.4 + 0.2 * k, -12 - 5 * k), width: 14.5, height: 14.5 * 1125 / 2000, right: right(-0.42 * k) }
	fade := progress(u, 2.35, 2.75, .smooth)
	gain := (1 - 0.78 * fade) * unit(u / 0.15)
	p.screen(tex, gui_panel, gain * (1 - fade), 0.18)
	if fade > 0 {
		p.clear_layer()
		p.layer.draw_panel(tex, gui_panel, v3d.Blend{})
		p.layer.soften(math.max(1, int(3 * p.scale)))
		p.frame.composite(p.layer, additive: true, opacity: gain * fade)
	}
	p.cursor(u, gui_panel, gain)
	p.label(t, 25.55, 27.1, 'iaito', 'DISASSEMBLY · GRAPH · HEX · DECOMPILER', 90, 890, 104)
	mut fx := Effects{ glitch: if u < 0.12 { 0.7 } else { 0 } }
	p.title(t, 27.5, 2.7, mut fx)
	p.closing_copy(t)
	return fx
}
