module main

import math { cosf, sinf }
import v3d { color, vec3 }

const tau = f32(2 * math.pi)

struct Movie {
mut:
	frame v3d.Frame
	glow  v3d.Frame
	scene v3d.Scene
}

fn movie(w int, h int) !Movie {
	mut frame := v3d.new_frame(w, h)!
	frame.set_culling(true, true)
	return Movie{
		frame: frame
		glow:  v3d.new_frame(math.max(1, w / 4), math.max(1, h / 4))!
		scene: logo()!
	}
}

fn band(x f32) f32 {
	return 1 / (1 + x * x)
}

// Reflected studio lights, a narrow sweep and a luminous seam around the rim.
fn metal(eye v3d.Vec3, t f32, scale f32) v3d.Material {
	sweep := 235 * sinf(2 * t - 0.42)
	return v3d.Material{
		unlit:  true
		shader: fn [eye, sweep, scale] (f v3d.Fragment, _ v3d.Color) v3d.Color {
			view := (eye - f.position).normalized()
			r := f.normal.scale(2 * f.normal.dot(view)) - view
			h := r.y + r.x * 0.15 - f.position.y * 0.003
			light := band((h + 0.15) * 10) + 0.6 * band((h - 0.35) * 6) + 0.9 * band((h - 0.08) * 55)
			shine := band((f.position.x + f.position.y * 0.46 - sweep) * 0.07)
			silver := color(0.82, 0.92, 1)
			red := color(1, 0.055, 0.035)
			z := math.abs(f.v)
			if z > depth - 0.002 {
				if f.object_id == 1 {
					return silver.scale(0.48 + 0.38 * light + 0.32 * shine) + color(0.21, 0.025, 0.06).scale(band((h - 0.17) * 14))
				}
				// Fade the SVG's vertical grooves to their mean at grazing angles.
				contrast := math.min(f32(1), scale * math.abs(view.dot(f.normal)))
				groove := math.clamp(0.53 + 1.25 * cosf(f.u * tau / 3.2925), f32(0), f32(1))
				stripe := f32(0.66 + contrast * 0.75 * (groove - 0.5))
				return red.scale(stripe * (0.99 + 0.26 * light + 0.42 * shine)) + color(1, 0.35, 0.26).scale(0.52 * shine + 0.11 * light)
			}
			tint := if f.object_id == 1 { silver } else { red }
			if z > depth - if f.object_id == 1 { f32(1.25) } else { f32(1.65) } {
				return tint.scale(0.36 + 0.42 * r.y + 0.48 * light) + silver.scale(0.18 + 0.8 * shine + 0.48 * light)
			}
			trim := band((z - 7.5) * 2.5) + 1.4 * band(z * 1.1)
			return tint.scale(0.12 + 0.6 * trim + 0.25 * light) + silver.scale((0.08 + 0.37 * shine + 0.26 * light) * (0.65 + 0.35 * cosf(z * 2)))
		}
	}
}

fn (mut p Movie) backdrop(t f32, scale f32) {
	w, h := f32(p.glow.width), f32(p.glow.height)
	x0 := 0.5 + 0.17 * cosf(t)
	p.glow.filter(fn [w, h, x0] (x int, y int, _ v3d.Color) v3d.Color {
		u, v := x / w, y / h
		a := band((u - x0) * 4)
		return color(0.08, 0.055, 0.19).scale(band((v - 0.45) * 4)) + color(0.76, 0.04, 0.09).scale((0.23 + 0.77 * a) * (0.4 * band((v - 0.69) * 9) + 0.4 * band((v - 0.69) * 100)))
	})
	p.frame.composite(p.glow, v3d.Blend{})
	// The same stars wrap after one revolution.
	mut seed := u32(42)
	for i in 0 .. 920 {
		seed = seed * 1664525 + 1013904223
		angle := tau * f32(seed >> 8) / 16777216 + 0.15 * sinf(t)
		s := f32(i) / 920 + t / tau
		d := s - math.floorf(s)
		radius := 70 + f32(seed & 255)
		a := vec3(radius * cosf(angle), radius * sinf(angle), 500 * d - 330)
		if a.y < -76 { continue }
		c := if i % 4 == 0 { color(1, 0.16, 0.12) } else { color(0.64, 0.74, 1) }
		p.frame.draw_line(a, a + vec3(0, 0, 9), 1, color: c.scale(2 * d * (1 - d)), additive: true)
	}
	// A travelling sine field made of individual perspective-projected dots.
	for j in 0 .. 94 {
		z := f32(j * 9 - 590)
		for i in -53 .. 54 {
			x := f32(i * 9)
			y := -98 + 13 * sinf(x * 0.023 + t * 2 + z * 0.016) + 8 * cosf(z * 0.049 - t * 3)
			k := f32(j) / 94
			c := color(1, 0.055, 0.12).mix(color(0.23, 0.26, 1), 0.5 + 0.5 * sinf(x * 0.013 + t + z * 0.01))
			p.frame.draw_point(vec3(x, y, z), scale * (0.6 + 1.6 * k),
				color:    c.scale((0.16 + k) * (1.3 - (y + 98) * 0.033))
				additive: true
			)
		}
	}
}

fn (mut p Movie) render(index int) {
	t := tau * (index % frames) / frames
	yaw := t - 0.62 * sinf(t)
	tilt := 0.33 * sinf(2 * t + 0.35)
	roll := 0.16 * sinf(2 * t)
	eye := vec3(0, 0, 490 - 72 * sinf(yaw) * sinf(yaw))
	camera := v3d.look_at(eye, v3d.Vec3{}, v3d.Lens{ fov: 27, shift_y: -0.05 })
	scale := f32(p.frame.height) / 720
	p.frame.begin(camera, v3d.Color{}) or { panic(err) }
	p.backdrop(t, scale)
	material := metal(eye, t, scale * 1.5)
	for mut obj in p.scene.objects {
		obj.material = material
		obj.transform = v3d.Transform{ rotation: vec3(tilt, yaw, roll), position: vec3(0, 5 * sinf(2 * t), 0) }
	}
	p.frame.draw_scene(&p.scene, v3d.RenderOptions{}) or { panic(err) }
	p.glow.highlights(p.frame, 0.53)
	for radius in [2, 8, 18] {
		p.glow.soften(math.max(1, int(scale * radius)))
		p.frame.composite(p.glow, additive: true, opacity: 0.35)
	}
	p.frame.finish_linear(vignette: 0.96)
}
