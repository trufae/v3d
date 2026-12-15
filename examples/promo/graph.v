module main

import math
import v3d { vec3, color, progress }

struct Node {
	name   string
	lines  []string
	pos    v3d.Vec3
	yaw    f32
	start  f32
	active bool
}

fn graph_nodes() []Node {
	return [
		Node{listing[0].address, listing[..8].map(it.op), vec3(0, 11.4, -12), 0, 0.25, true},
		Node{listing[8].address, listing[8..14].map(it.op), vec3(-4.6, 6.4, -11.2), 0.22, 0.45, true},
		Node{listing[14].address, [listing[14].op], vec3(4.8, 6.4, -13), -0.25, 0.55, false},
		Node{listing[15].address, listing[15..].map(it.op), vec3(0, 2.8, -12), 0, 0.65, true},
		Node{'sym.process_input', ['endbr64', 'push rbp', 'mov rbp, rsp', 'mov qword [var_8h], rdi',
			'call sym.imp.strlen', 'pop rbp', 'ret'], vec3(-10.5, 6.2, -19), 0.55, 1, false},
		Node{'sym.imp.strlen', ['jmp qword [reloc.strlen]'], vec3(-14, 4.2, -27), 0.7, 1.25, false},
	]
}

fn (n Node) height() f32 { return (90 + 38 * n.lines.len) / pixels_per_unit }

fn (mut p Movie) node_texture(n Node) v3d.Texture {
	key := 'node-${n.name}'
	if tex := p.textures[key] { return tex }
	border := if n.active {
		accent
	} else if n.name.starts_with('sym.') {
		u32(0xad6024)
	} else {
		dim
	}
	mut c := dark_panel(700, 90 + 38 * n.lines.len, border, 245)
	c.rect(0, 0, 700, 56, if n.active { accent } else { 0x3c3939 }, 255)
	p.bold.draw(mut c, n.name, 20, 38, 28, if n.active { 0x0b0b0b } else { white })
	for j, line in n.lines {
		y := 98 + j * 38
		if line in [listing[6].op, listing[7].op, listing[12].op] {
			c.rect(8, y - 28, 684, 36, 0x542a0c, 255)
		}
		p.instruction(mut c, line, 20, y, 27)
	}
	tex := c.take_texture()
	p.textures[key] = tex
	return tex
}

struct Edge {
	path   v3d.Polyline
	start  f32
	active bool
	call   bool
}

fn graph_edge(a Node, b Node, call bool) Edge {
	end := b.pos + vec3(0, b.height() / 2, 0)
	mut points := []v3d.Vec3{}
	if call {
		start := a.pos - right(a.yaw).scale(350 / pixels_per_unit)
		points = [start, vec3(end.x, start.y, mix(start.z, end.z, 0.15)), end]
	} else {
		start := a.pos - vec3(0, a.height() / 2, 0)
		y := (start.y + end.y) / 2
		points = [start, vec3(start.x, y, start.z), vec3(end.x, y, end.z), end]
	}
	return Edge{v3d.polyline(points) or { panic(err) }, b.start + 0.3, a.active && b.active, call}
}

struct Graph {
	eye   v3d.Spline
	aim   v3d.Spline
	nodes []Node
	edges []Edge
}

fn graph() !Graph {
	times := [f32(0), 0.55, 1.3, 1.95, 2.6, 3.2, 3.8, 4.4, 5]
	eyes := [vec3(0, 4.6, 3.4), vec3(0, 6, 6), vec3(0, 7.4, 11), vec3(5, 10, 7), vec3(2, 10.4, 1.5),
		vec3(-2.6, 8.4, 0), vec3(1.5, 5.6, -0.5), vec3(-4.5, 6.4, -4), vec3(-8.5, 6.8, -8.5)]
	aims := [vec3(0, 4.2, -12), vec3(0, 6, -12), vec3(0, 7.2, -12), vec3(0, 8, -12),
		vec3(-1.5, 8.2, -12), vec3(-4.2, 6.2, -11.4), vec3(0, 3.4, -12), vec3(-9, 5.5, -19),
		vec3(-13, 4.8, -26)]
	mut eye, mut aim := []v3d.Waypoint{}, []v3d.Waypoint{}
	for i, t in times {
		eye << v3d.Waypoint{t, eyes[i]}
		aim << v3d.Waypoint{t, aims[i]}
	}
	n := graph_nodes()
	return Graph{v3d.spline(eye)!, v3d.spline(aim)!, n, [
		graph_edge(n[0], n[1], false),
		graph_edge(n[0], n[2], false),
		graph_edge(n[1], n[3], false),
		graph_edge(n[2], n[3], false),
		graph_edge(n[1], n[4], true),
		graph_edge(n[4], n[5], true),
	]}
}

fn (mut p Movie) connectors(u f32) {
	for i, e in p.graph.edges {
		grow := progress(u, e.start, e.start + 0.7, .out_cubic)
		if grow <= 0 { continue }
		col := if e.active {
			orange
		} else if e.call {
			color(0.79, 0.43, 0.14)
		} else {
			color(0.39, 0.37, 0.37)
		}
		end := e.path.sample(1)
		width := p.scale * 14 / math.max(f32(6), (p.cam.position - end).length())
		p.frame.draw_polyline(e.path, grow, width * (if e.active { f32(3.5) } else { f32(2.5) }),
			color: col
		)
		if grow > 0.97 {
			tip := end + vec3(0, 0.16, 0)
			r := p.cam.right().scale(0.09)
			p.frame.draw_triangle(v3d.face(end, tip - r, tip + r), v3d.Material{ color: col }, 0)
		}
		if e.active && u > 1.4 {
			for k in 0 .. 3 {
				q := wrap(u * 0.55 + f32(k) / 3 + f32(i) * 0.085, 1)
				p.frame.draw_point(e.path.sample(q), math.max(f32(1), width * 6),
					color:    hot.scale(2)
					additive: true
				)
			}
		}
	}
}

// Distant blocks share a defocused layer behind the six foreground nodes.
fn (mut p Movie) ghost_nodes(t f32, u f32) {
	if u < 0.5 { return }
	p.clear_layer()
	mut rng := Random{31}
	for i in 0 .. 22 {
		pos := vec3(rng.between(-22, 22) + math.sinf(t * 0.4 + i) * 0.3, rng.between(2, 15) + math.sinf(t * 0.5 + i) * 0.25, -rng.between(16, 52))
		yaw := rng.between(-0.8, 0.8)
		tex := p.node_texture(p.graph.nodes[i % 6])
		gain := unit(1 - ((pos - p.cam.position).length() - 14) / 40)
		p.layer.draw_panel(tex,
			v3d.Panel{ center: pos, width: 700 / pixels_per_unit, height: tex.height / pixels_per_unit, right: right(yaw) },
			opacity: gain
			tint:    color(0.5, 0.35, 0.24)
		)
	}
	p.layer.soften(math.max(1, int(2 * p.scale)))
	p.frame.composite(p.layer, opacity: unit((u - 0.5) / 0.9) * 0.55, additive: true)
}

fn (mut p Movie) tag(text string, pos v3d.Vec3, width f32, gain f32, fill bool) {
	key := 'tag-' + text
	if key !in p.textures {
		if fill {
			mut c := canvas(int(p.sans.width(text, 54)) + 36, 76)
			c.rect(0, 0, c.width, c.height, 0xff9628, 255)
			p.sans.draw(mut c, text, 18, 58, 54, 0x141414)
			p.textures[key] = c.take_texture()
		} else {
			p.textures[key] = p.bold.label(text, 44, if text == 'TRUE' { amber } else { white }, 6) or { panic(err) }
		}
	}
	tex := p.textures[key]
	p.frame.draw_panel(tex,
		v3d.Panel{ center: pos, width: width, height: width * tex.height / tex.width },
		opacity:      gain
		additive:     !fill
		ignore_depth: true
	)
}

struct Visible {
	index    int
	distance f32
	center   v3d.Vec3
	amount   f32
}

fn (mut p Movie) flow(t f32) Effects {
	u := t - 20
	eye := p.graph.eye.sample(u)
	p.camera(eye, p.graph.aim.sample(u), 0.05 * math.sinf(u * 1.3), 62)
	p.environment(t, 0.85, 0.6, 0.5, 0.3)
	p.ghost_nodes(t, u)
	if u < 0.55 {
		p.code_textures()
		s := mix(1, 0.25, progress(u, 0, 0.55, .out_quint))
		p.frame.draw_panel(p.textures['backing'], code_panel(s, true),
			opacity: 1 - progress(u, 0, 0.55, .out_cubic)
		)
		p.frame.draw_panel(p.textures['pseudo'], code_panel(s, false),
			opacity: 1 - progress(u, 0, 0.55, .in_cubic)
		)
	}
	p.connectors(u)
	mut visible := []Visible{}
	for i, n in p.graph.nodes {
		a := progress(u, n.start, n.start + 0.7, .out_back)
		if a <= 0 { continue }
		pos := vec3(0, 4.1, -11.4).lerp(n.pos, a)
		visible << Visible{i, (pos - eye).length(), pos, a}
	}
	visible.sort(a.distance > b.distance)
	for item in visible {
		n := p.graph.nodes[item.index]
		tex := p.node_texture(n)
		box := v3d.Panel{ center: item.center, width: 700 / pixels_per_unit, height: n.height(), right: right(n.yaw) }
		if n.active { p.halo(box, 0.55 * item.amount) }
		p.frame.draw_panel(tex, box, ignore_depth: true, opacity: unit(item.amount * 1.4))
		if item.index in [0, 3] && u > n.start + 0.7 {
			entry := item.index == 0
			sign := if entry { 1 } else { -1 }
			p.tag(if entry { 'ENTRY' } else { 'EXIT' }, n.pos + vec3(0, sign * (n.height() / 2 + 0.7), 0), if entry {
				2.4
			} else {
				2
			}, unit((u - n.start - 0.7) / 0.3), true)
		}
	}
	if u > 1.3 {
		p.tag('FALSE', vec3(-2.4, 9, -11.4), 1.3, unit((u - 1.3) / 0.3), false)
		p.tag('TRUE', vec3(2.4, 9, -12.6), 1.3, unit((u - 1.3) / 0.3), false)
	}
	cmd := p.strip('[0x00001149]> agf', (u - 0.1) / 0.35, 700)
	p.frame.draw_sprite(cmd, 1535 * p.scale, 104 * p.scale, 630 * p.scale, 72 * p.scale, 0,
		opacity: unit(u * 5)
	)
	p.label(t, 21.2, 24.35, 'VISUALIZE CONTROL FLOW', 'AGF — CONTROL-FLOW GRAPH', 80, 930, 58)
	return Effects{
		shake:  9 * decay(u - 0.35, 8)
		flash:  0.5 * unit(1 - u / 0.2)
		glitch: if u >= 0.3 && u < 0.38 {
			0.5
		} else {
			0
		}
		split:  1.8
		bloom:  1.1
	}
}
