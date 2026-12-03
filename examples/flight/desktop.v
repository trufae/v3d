module main

import math
import term.ui as tui

$if v3d_sdl ?|| v3d_vui ?|| v3d_web ? {
	const desktop_width = 384
	const desktop_height = 256
}

$if v3d_sdl ?|| v3d_vui ? {
	const desktop_window_width = 960
	const desktop_window_height = 640
}

const desktop_settings_keys = [tui.KeyCode._1, ._2, ._3, ._4, ._5, ._0]

struct DesktopFlight {
	width         int
	height        int
	restart_label string
mut:
	game      &Flight
	pixels    []u8
	hidden    bool
	dirty     bool = true
	selection int
}

$if v3d_sdl ?|| v3d_vui ?|| v3d_web ? {
	fn new_desktop_flight(width int, height int, restart_label string) !DesktopFlight {
		if width < 240 || height < 160 || width > 4096 || height > 4096 {
			return error('Flight framebuffer must be between 240x160 and 4096x4096')
		}
		mut game := new_flight(fresh_seed()!)!
		game.keys.enable_releases()
		return DesktopFlight{
			width:         width
			height:        height
			restart_label: restart_label
			game:          game
			pixels:        []u8{len: width * height * 3}
		}
	}
}

fn (flight &DesktopFlight) active() bool {
	return !flight.hidden && (!flight.game.menu_open || flight.dirty)
}

fn (mut flight DesktopFlight) set_hidden(hidden bool) {
	flight.hidden = hidden
	flight.game.keys.clear()
	flight.game.last_tick = 0
}

fn (mut flight DesktopFlight) key_down(code tui.KeyCode, repeated bool, now u64) !bool {
	if code == .null {
		return false
	}
	if flight.game.menu_open {
		direction := settings_direction(code)
		if repeated && direction !in [.up, .down] {
			return false
		}
		flight.dirty = true
		if selection := flight.game.settings_key(direction, flight.selection, desktop_settings_keys) {
			flight.selection = selection
			return false
		}
		if code in [._7, ._8, ._9] {
			return false
		}
	} else if repeated && code !in [.plus, .equal, .minus] {
		return false
	}
	quit := flight.game.key_down(code, now)!
	flight.dirty = true
	return quit
}

fn (mut flight DesktopFlight) scroll(x f32, y f32, shift bool) {
	turn := if shift && x == 0 { -y } else { x }
	pitch := if shift { f32(0) } else { y }
	if turn != 0 {
		flight.game.turn_with_wheel(if turn > 0 { tui.Direction.right } else { .left })
	}
	if pitch != 0 {
		flight.game.turn_with_wheel(if pitch > 0 { tui.Direction.up } else { .down })
	}
}

fn (mut flight DesktopFlight) draw[T](mut output T, now u64) ! {
	flight.draw_frame(now)!
	output.present_rgb(flight.pixels, flight.width, flight.height)!
}

fn (mut flight DesktopFlight) draw_frame(now u64) ! {
	if !flight.game.menu_open {
		flight.game.advance(now)
	}
	scale := flight.game.settings.scale()
	width := flight.width * scale / 100
	height := flight.height * scale / 100
	flight.game.render_at(width, height, now)!
	if scale == 100 {
		copy(mut flight.pixels, flight.game.pixels)
	} else {
		for y in 0 .. flight.height {
			row := (y * height / flight.height) * width
			for x in 0 .. flight.width {
				src := (row + x * width / flight.width) * 3
				dst := (y * flight.width + x) * 3
				flight.pixels[dst] = flight.game.pixels[src]
				flight.pixels[dst + 1] = flight.game.pixels[src + 1]
				flight.pixels[dst + 2] = flight.game.pixels[src + 2]
			}
		}
	}
	flight.draw_hud()
	flight.dirty = false
}

fn (mut flight DesktopFlight) draw_hud() {
	mut counts := flight.game.hud_text(false)
	if counts.len * 6 > flight.width - 12 {
		counts = flight.game.hud_text(true)
	}
	flight.hud_line(6, 6, counts)
	flight.draw_minimap()
	if flight.game.menu_open {
		lines := flight.game.settings.lines()
		y := flight.height - 84
		flight.hud_line(6, y, 'Graphics  Up/Down  Fire to change')
		for i in 0 .. desktop_settings_keys.len {
			index := if i < 5 { i } else { lines.len - 1 }
			marker := if i == flight.selection { '> ' } else { '  ' }
			flight.hud_line(6, y + 12 + i * 10, marker + lines[index].all_before('  ('))
		}
		return
	}
	if flight.game.combat.lives == 0 {
		flight.hud_line(6, flight.height - 26, 'GAME OVER  Score ${flight.game.combat.score}')
		flight.hud_line(6, flight.height - 15, '${flight.restart_label} new game')
		return
	}
	if flight.game.plane.crashed() {
		flight.hud_line(6, flight.height - 26, flight.game.status_message())
		flight.hud_line(6, flight.height - 15, '${flight.restart_label} restart')
		return
	}
	flight.hud_line(6, flight.height - 26, flight.game.telemetry_text())
	flight.hud_line(6, flight.height - 15, flight.game.status_message())
}

fn (mut flight DesktopFlight) draw_minimap() {
	width, height := minimap_width * 6, minimap_height * 9
	x, y := flight.width - width - 6, 19
	flight.hud_rectangle(x - 1, y - 1, width + 2, height + 2, 0xa2b7c8)
	for row in 0 .. minimap_height * 3 {
		for column in 0 .. minimap_width * 3 {
			// Each marker cell covers three by three terrain samples.
			tile := flight.game.minimap_tile(f32(column - 1) / 3, f32(row - 1) / 3)
			flight.hud_rectangle(x + column * 2, y + row * 3, 2, 3, tile.rgb)
		}
	}
	for i, glyph in flight.game.minimap() {
		if glyph in [` `, `+`, `-`, `|`] {
			continue
		}
		flight.hud_line(x + i % minimap_width * 6, y + i / minimap_width * 9 + 1, glyph.ascii_str(),
			keep_case: true
		)
	}
}

fn (mut flight DesktopFlight) hud_rectangle(x int, y int, width int, height int, rgb u32) {
	for row in y .. y + height {
		for column in x .. x + width {
			at := (row * flight.width + column) * 3
			flight.pixels[at] = u8(rgb >> 16)
			flight.pixels[at + 1] = u8(rgb >> 8)
			flight.pixels[at + 2] = u8(rgb)
		}
	}
}

@[params]
struct HudLineConfig {
	keep_case bool
}

fn (mut flight DesktopFlight) hud_line(x int, y int, value string, config HudLineConfig) {
	limit := math.min(value.len, (flight.width - x - 2) / 6)
	if limit == 0 {
		return
	}
	for row in y - 1 .. y + 8 {
		start := (row * flight.width + x - 2) * 3
		end := start + (limit * 6 + 4) * 3
		for i in start .. end {
			flight.pixels[i] /= 3
		}
	}
	for i, character in value[..limit].bytes() {
		glyph := hud_glyphs[if !config.keep_case && character >= `a` && character <= `z` {
			character - 32
		} else {
			character
		}]
		for row in 0 .. 7 {
			for column in 0 .. 5 {
				if glyph & (u64(1) << (34 - row * 5 - column)) == 0 {
					continue
				}
				at := ((y + row) * flight.width + x + i * 6 + column) * 3
				flight.pixels[at] = 236
				flight.pixels[at + 1] = 246
				flight.pixels[at + 2] = 255
			}
		}
	}
}
