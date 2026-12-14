module main

import v3d

const doom_screen_width = 320
const doom_screen_height = 200
const hud_height = 32
const hud_top = doom_screen_height - hud_height

fn C.v3d_doom_status_bar(out &u8)
fn C.v3d_doom_show_engine_screen() int

struct StatusBar {
mut:
	indices [doom_screen_width * hud_height]u8
	last    [doom_screen_width * hud_height]u8
	texture v3d.Texture
	changed bool
	ready   bool
}

fn (mut bar StatusBar) read(palette []u8) ! {
	C.v3d_doom_status_bar(&bar.indices[0])
	bar.changed = !bar.ready || bar.indices != bar.last
	if !bar.changed {
		return
	}
	mut rgb := []u8{len: bar.indices.len * 3}
	for i, index in bar.indices {
		from := int(index) * 3
		rgb[i * 3] = palette[from]
		rgb[i * 3 + 1] = palette[from + 1]
		rgb[i * 3 + 2] = palette[from + 2]
	}
	bar.texture = v3d.texture(doom_screen_width, hud_height, rgb)!
	bar.last = bar.indices
	bar.ready = true
}

fn (renderer &DoomRenderer) screen_rect(x int, y int, width int, height int) v3d.PixelRect {
	x0 := x * renderer.frame.width / doom_screen_width
	y0 := y * renderer.frame.height / doom_screen_height
	return v3d.PixelRect{
		x:      x0
		y:      y0
		width:  (x + width) * renderer.frame.width / doom_screen_width - x0
		height: (y + height) * renderer.frame.height / doom_screen_height - y0
	}
}

fn (mut renderer DoomRenderer) draw_engine_screen() ! {
	width, height := int(C.DOOMGENERIC_RESX), int(C.DOOMGENERIC_RESY)
	if renderer.engine_rgb.len == 0 {
		renderer.engine_rgb = []u8{len: width * height * 3}
	}
	read_framebuffer(mut renderer.engine_rgb)
	texture := v3d.texture(width, height, renderer.engine_rgb)!
	renderer.frame.overlay(&texture, renderer.screen_rect(0, 0, doom_screen_width,
		doom_screen_height), v3d.OverlayOptions{})
}
