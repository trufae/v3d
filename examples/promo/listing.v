module main

import math
import v3d { vec3, color, progress }

const amber = u32(0xffbf52)
const accent = u32(0xff871e)
const gray = u32(0xa6a6ac)
const dim = u32(0x706f76)
const prompt = '[0x00001060]>'

// Illustrative screen copy shared by the terminal, graph and iaito docks.
const analysis_lines = [
	'Analyze all flags starting with sym. and entry0 (aa)',
	'Analyze function calls (aac)',
	'Analyze len bytes of instructions for references (aar)',
	'Check for objc references',
	'Check for vtables',
	'Type matching analysis for all functions (aaft)',
	'Propagate noreturn information (aanr)',
	'Use -AA or aaaa to perform additional experimental analysis',
]

struct FunctionRow {
	address string
	blocks  int
	size    int
	name    string
}

const functions = [
	FunctionRow{'0x00001000', 3, 27, 'sym._init'},
	FunctionRow{'0x00001030', 1, 6, 'sym.imp.strlen'},
	FunctionRow{'0x00001060', 1, 37, 'entry0'},
	FunctionRow{'0x00001090', 4, 34, 'sym.deregister_tm_clones'},
	FunctionRow{'0x000010c0', 4, 51, 'sym.register_tm_clones'},
	FunctionRow{'0x00001100', 5, 54, 'entry.fini0'},
	FunctionRow{'0x00001140', 1, 9, 'entry.init0'},
	FunctionRow{'0x00001149', 4, 53, 'main'},
	FunctionRow{'0x0000117e', 1, 26, 'sym.process_input'},
	FunctionRow{'0x000011a0', 1, 13, 'sym._fini'},
]

struct Row {
	address string
	bytes   string
	op      string
}

const listing = [
	Row{'0x00001149', 'f30f1efa', 'endbr64'},
	Row{'0x0000114d', '55', 'push rbp'},
	Row{'0x0000114e', '4889e5', 'mov rbp, rsp'},
	Row{'0x00001151', '4883ec20', 'sub rsp, 0x20'},
	Row{'0x00001155', '897dec', 'mov dword [var_14h], edi'},
	Row{'0x00001158', '488975e0', 'mov qword [var_20h], rsi'},
	Row{'0x0000115c', '837dec01', 'cmp dword [var_14h], 1'},
	Row{'0x00001160', '7e15', 'jle 0x1177'},
	Row{'0x00001162', '488b45e0', 'mov rax, qword [var_20h]'},
	Row{'0x00001166', '4883c008', 'add rax, 8'},
	Row{'0x0000116a', '488b00', 'mov rax, qword [rax]'},
	Row{'0x0000116d', '4889c7', 'mov rdi, rax'},
	Row{'0x00001170', 'e809000000', 'call sym.process_input'},
	Row{'0x00001175', 'eb05', 'jmp 0x117c'},
	Row{'0x00001177', 'b800000000', 'mov eax, 0'},
	Row{'0x0000117c', 'c9', 'leave'},
	Row{'0x0000117d', 'c3', 'ret'},
]

fn outline(mut c v3d.Canvas, x int, y int, w int, h int, th int, rgb u32) {
	c.rect(x, y, w, th, rgb, 255)
	c.rect(x, y + h - th, w, th, rgb, 255)
	c.rect(x, y, th, h, rgb, 255)
	c.rect(x + w - th, y, th, h, rgb, 255)
}

fn dark_panel(w int, h int, border u32, alpha u8) v3d.Canvas {
	mut c := canvas(w, h)
	c.rect(0, 0, w, h, 0x0c0b0b, alpha)
	outline(mut c, 0, 0, w, h, 3, border)
	return c
}

fn (mut p Movie) window(mut c v3d.Canvas, left int, w int, title string) {
	c.rect(left, 0, w, c.height, 0x0c0b0b, 240)
	outline(mut c, left, 0, w, c.height, 3, accent)
	c.rect(left, 0, w, 56, 0x211c1a, 255)
	for i, col in [accent, 0xaaaaaa, 0x707070] {
		for y in -9 .. 10 {
			r := int(math.sqrt(81 - y * y))
			c.rect(left + 32 + i * 31 - r, 28 + y, 2 * r + 1, 1, col, 255)
		}
	}
	x := left + (w - p.mono.width(title, 24)) * 0.5
	p.mono.draw(mut c, title, x, 36, 24, 0xd4d4d4)
}

fn typed(s string, k f32) string {
	return s[..int(s.len * unit(k) + 0.0001)]
}

fn (mut p Movie) command(mut c v3d.Canvas, x int, y int, text string, k f32, size int) {
	s := typed(text, k)
	n := math.min(s.len, prompt.len)
	pen := p.bold.draw(mut c, s[..n], x, y, size, accent)
	p.bold.draw(mut c, s[n..], pen, y, size, white)
}

fn (mut p Movie) strip(text string, k f32, width int) v3d.Texture {
	mut c := dark_panel(width, 80, accent, 235)
	p.command(mut c, 34, 54, text, k, 40)
	return c.take_texture()
}

fn (mut p Movie) terminal_texture(u f32) v3d.Texture {
	mut c := canvas(1600, 900)
	p.window(mut c, 0, c.width, 'r2 — ./sample_binary')
	mut lines := []string{}
	if u >= 0.35 { lines << '$ ' + typed('r2 ./sample_binary', (u - 0.5) * 2) }
	if u >= 1.1 { lines << prompt + ' ' + typed('aaa', (u - 1.35) / 0.3) }
	for i, s in analysis_lines {
		if u >= 1.78 + 0.1 * i { lines << '[x] ' + s }
	}
	if u >= 2.7 { lines << prompt + ' ' + typed('afl', (u - 2.75) * 4) }
	for i, f in functions {
		if u >= 3.12 + i * 0.075 { lines << '${f.address}  ${f.blocks:3} ${f.size:6} ${f.name}' }
	}
	if u >= 3.97 { lines << prompt + ' ' }
	for i, line in lines[math.max(0, lines.len - 18)..] {
		y := 110 + i * 42
		head := line.all_before(' ')
		x := p.mono.draw(mut c, head, 48, y, 32, if head == '$' { dim } else { accent })
		rest := line[head.len..]
		end := p.mono.draw(mut c, rest, x, y, 32, if rest.ends_with(' main') {
			amber
		} else if head == '[x]' {
			gray
		} else {
			white
		})
		if y == 110 + (math.min(18, lines.len) - 1) * 42 && int((u + 5) * 2.6) % 2 == 0 && head in [
			prompt,
			'$',
		] {
			c.rect(int(end) + 1, y - 28, 18, 35, accent, 255)
		}
	}
	return c.take_texture()
}

fn (mut p Movie) halo(panel v3d.Panel, gain f32) {
	if 'halo' !in p.textures {
		mut c := canvas(160, 90)
		for y in 0 .. 90 {
			for x in 0 .. 160 {
				dx := unit((80 - math.abs(x - 80)) / f32(36))
				dy := unit((45 - math.abs(y - 45)) / f32(22))
				c.paint(x, y, 0xff6e14, u8(255 * dx * dx * dy * dy))
			}
		}
		p.textures['halo'] = c.take_texture()
	}
	p.frame.draw_panel(p.textures['halo'],
		v3d.Panel{ ...panel, width: panel.width * 1.35, height: panel.height * 1.52 },
		opacity:  gain
		additive: true
	)
}

fn (mut p Movie) screen(tex v3d.Texture, panel v3d.Panel, gain f32, reflection f32) {
	if gain <= 0 { return }
	p.halo(panel, 0.5 * gain)
	c := panel.center
	p.clear_layer()
	p.layer.draw_panel(tex, v3d.Panel{ ...panel, center: vec3(c.x, -c.y, c.z), up: vec3(0, -1, 0) }, v3d.Blend{})
	p.layer.soften(math.max(1, int(3 * p.scale)))
	p.frame.composite(p.layer, opacity: reflection * gain, additive: true)
	p.frame.draw_panel(tex, panel, opacity: gain)
}

fn (mut p Movie) terminal(t f32) Effects {
	u := t - 5
	a := progress(u, 0, 4.8, .out_cubic)
	b := progress(u, 0, 4.8, .in_out_cubic)
	p.camera(vec3(mix(-9.5, -5.2, a), 2.2 + a, mix(5.5, 4, b)), vec3(0.2 * a, 3.8 + 0.2 * unit(u / 4.8), -12), 0.06 * (1 - progress(u, 0, 1, .out_quint)), 58)
	p.environment(t, 1, 2, 1.2, 0.55)
	tex := p.terminal_texture(u)
	window := v3d.Panel{ center: vec3(2.6, 4.2 + 0.08 * math.sinf(t * 1.3), -12), width: 12, height: 6.75, right: right(-0.14) }
	p.screen(tex, window, unit(u * 4), 0.22)
	sweep := wrap(u * 0.5, 2.2) - 0.6
	if sweep > 0 && sweep < 1.6 {
		if 'gloss' !in p.textures {
			mut c := canvas(320, 180)
			for y in 0 .. 180 {
				for x in 0 .. 320 {
					c.paint(x, y, 0xffcc99, u8(55 * bell((f32(x) / 320 + f32(y) * 0.35 / 180 - 0.675) / 0.06)))
				}
			}
			p.textures['gloss'] = c.take_texture()
		}
		p.frame.draw_panel(p.textures['gloss'],
			v3d.Panel{ ...window, center: window.center + window.right.scale((sweep - 0.675) * 12) },
			additive: true
		)
	}
	p.label(t, 5.55, 9.35, 'DEEP BINARY ANALYSIS', '', 90, 930, 64)
	return Effects{
		shake:  3 * decay(math.max(f32(0), u - 0.3), 4)
		glitch: if (u >= 1.78 && u < 1.9) || (u >= 3.12 && u < 3.24) {
			0.5
		} else {
			0
		}
		split:  1.6
	}
}

const headers = [
	'            ; DATA XREF from entry0 @ 0x107d',
	'┌ 53: int main (int argc, char **argv);',
	'│           ; arg int argc @ rdi',
	'│           ; arg char **argv @ rsi',
	'│           ; var int64_t var_20h @ rbp-0x20',
	'│           ; var int64_t var_14h @ rbp-0x14',
]

fn scramble(text string, k f32, i int) string {
	if k >= 1 { return text }
	mut rng := Random{u32(i * 131 + int(k * 12))}
	mut chars := text.runes()
	for j in int(chars.len * k) .. chars.len {
		if chars[j] != ` ` { chars[j] = rune('0123456789abcdef'[int(rng.next() * 16)]) }
	}
	return chars.string()
}

fn gutter(i int) string {
	return match i {
		7 { '┌─<' }
		8...12 { '│' }
		13 { '┌──<' }
		14 { '│└─>' }
		15 { '└──>' }
		else { '' }
	}
}

fn (mut p Movie) instruction(mut c v3d.Canvas, text string, x int, y int, size int) {
	mn := text.all_before(' ')
	end := p.mono.draw(mut c, mn, x, y, size, if mn in ['jmp', 'jle', 'call'] {
		accent
	} else {
		white
	})
	rest := text[mn.len..]
	p.mono.draw(mut c, rest, end, y, size, if rest.contains('sym.') || rest.contains('0x') {
		amber
	} else if rest.contains('var_') {
		0xffda90
	} else {
		gray
	})
}

fn (mut p Movie) listing_texture(u f32) v3d.Texture {
	mut c := canvas(2300, 1250)
	mut rng := Random{4}
	for j in 0 .. 33 {
		y := 24 + 38 * j
		address := 0x1100 + (j + int(u * 6)) * 16
		p.mono.draw(mut c, '${address:08x}', 10, y, 24, 0x8c4710)
		mut row := ''
		for _ in 0 .. 8 {
			b := int(rng.next() * 256)
			row += '${b:02x} '
		}
		p.mono.draw(mut c, row, 154, y, 24, pack(color(0.82, 0.58, 0.4).scale(f32(70 + j * 37 % 120) / 255)))
	}
	p.window(mut c, 644, 1636, 'r2 — sample_binary')
	p.command(mut c, 680, 106, prompt + ' pdf @ main', (u - 0.25) / 0.55, 30)
	for i, h in headers {
		k := unit((u - 1.05 - f32(i) * 0.085) / 0.38)
		if k > 0 {
			p.mono.draw(mut c, scramble(h, k, i), 680, 148 + 42 * i, 30, if i == 1 {
				accent
			} else {
				gray
			})
		}
	}
	g := progress(u, 3, 3.5, .smooth)
	for i, line in listing {
		k := unit((u - 1.05 - f32(i + 6) * 0.085) / 0.38)
		if k <= 0 { continue }
		y := 400 + i * 42
		if g > 0 && i in [6, 7, 12] {
			c.rect(672, y - 31, 1568, 42, pack(color(0.05, 0.04, 0.04) + color(0.11, 0.04, 0).scale(g)), 240)
		}
		p.mono.draw(mut c, if i == 16 { '└' } else { '│' }, 680, y, 30, accent)
		p.mono.draw(mut c, gutter(i), 806, y, 30, accent)
		if k > 0.15 { p.mono.draw(mut c, line.address, 896, y, 30, accent) }
		p.mono.draw(mut c, line.bytes, 1112, y, 30, if k < 1 { amber } else { gray })
		if k >= 1 {
			p.instruction(mut c, line.op, 1382, y, 30)
		} else {
			p.mono.draw(mut c, scramble(line.op, unit((k - 0.2) / 0.8), i), 1382, y, 30, accent)
		}
	}
	if g > 0 {
		border := pack(orange.scale(g))
		outline(mut c, 672, 621, 1568, 84, 4, border)
		outline(mut c, 672, 873, 1568, 42, 4, border)
	}
	return c.take_texture()
}

fn listing_pos(x f32, y f32) v3d.Vec3 {
	return vec3((x - 0.5) * 14, 4.2 + (0.5 - y) * 14 * 1250 / 2300, -11)
}

fn (mut p Movie) disassembly(t f32) Effects {
	u := t - 10
	a, b := progress(u, 0, 2.6, .in_out_cubic), progress(u, 2.6, 4.7, .in_out_cubic)
	aim := listing_pos(0.14, 0.1).lerp(listing_pos(0.58, 0.52), a).lerp(listing_pos(0.52, 0.5), b)
	eye := aim + vec3(mix(mix(-1.6, 2.5, a), -2, b), mix(0.3, -0.6, a) + b * 0.4, mix(5.2 + a, 10.5, b))
	p.camera(eye, aim, 0.07 * (1 - a) - 0.03 * b, 58)
	p.environment(t, 0.95, 1, 1, 0.35)
	tex := p.listing_texture(u)
	p.screen(tex, v3d.Panel{ center: listing_pos(0.5, 0.5), width: 14, height: 14.0 * 1250 / 2300 }, unit(u * 4), 0.2)
	mut rng := Random{9}
	for i in 0 .. 46 {
		k := unit((u - 1 - f32(i) * 0.045) / 0.7)
		from := listing_pos(rng.between(0.08, 0.18), rng.between(0.1, 0.9))
		to := listing_pos(rng.between(0.44, 0.48), 0.13 + f32(i % 23) * 0.034)
		if k == 0 || k == 1 { continue }
		e := progress(k, 0, 1, .in_out_cubic)
		pos := from.lerp(to, e) + vec3(0, 0.6, 0.35).scale(math.sinf(e * pi))
		p.billboard(listing[i % listing.len].bytes, pos, 0.2, math.sqrtf(math.sinf(k * pi)))
	}
	p.label(t, 10.55, 14.35, 'PRECISE ASSEMBLY DISASSEMBLY', 'PDF — PRINT DISASSEMBLY FUNCTION', 110, 890, 64)
	return Effects{ shake: 4 * decay(u, 5), glitch: if u >= 1.05 && u < 1.15 { 0.5 } else { 0 }, split: 1.6 }
}
