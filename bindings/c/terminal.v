module v3d_c

import v3d
import vit

struct CScreen {
mut:
	screen vit.Screen
}

fn owns_screen(p &CScreen) bool {
	if uint(p) in current_context().screens { return true }
	return fail(.invalid_argument, 'expected a live STIV screen in the current context')
}

@[export: 'v3d_stiv_new']
fn stiv_new() &CScreen {
	handle := &CScreen{}
	mut ctx := current_context()
	ctx.screens[uint(handle)] = handle
	return handle
}

@[export: 'v3d_stiv_free']
fn stiv_free(screen &CScreen) {
	if isnil(screen) || !owns_screen(screen) { return }
	mut ctx := current_context()
	ctx.screens.delete(uint(screen))
}

@[export: 'v3d_stiv_invalidate']
fn stiv_invalidate(mut s CScreen) {
	if owns_screen(s) { s.screen.invalidate() }
}

fn terminal_text(mut screen CScreen, f &v3d.Frame, columns i32, rows i32, mode i32, ansi256 bool) !string {
	kind := match mode {
		0 { vit.Mode.braille }
		1 { vit.Mode.braille_mono }
		2 { vit.Mode.ascii }
		3 { vit.Mode.braille_foreground }
		4 { vit.Mode.ascii_color }
		5 { vit.Mode.ascii_background }
		6 { vit.Mode.blocks }
		7 { vit.Mode.blocks_gray }
		else { return error('unknown terminal mode') }
	}
	scale := kind.cell_width()
	if columns < 1 || rows < 1 || columns > v3d.max_dimension / scale
		|| rows > v3d.max_dimension / (2 * scale) {
		return error('invalid terminal dimensions')
	}
	options := vit.RenderOptions{color_depth: if ansi256 { vit.ColorDepth.ansi256 } else { .truecolor }}
	if isnil(&screen) {
		return vit.render_scaled(f.rgb(), f.width, f.height, columns * scale, rows * 2 * scale, kind, options)
	}
	return screen.screen.update_viewport(f.rgb(), f.width, f.height, vit.Viewport{columns: columns, rows: rows}, kind, options)
}

@[export: 'v3d_frame_stiv']
fn frame_stiv(f &v3d.Frame, mut screen CScreen, columns i32, rows i32, mode i32, ansi256 bool) &char {
	if !owns_frame(f) || (!isnil(&screen) && !owns_screen(screen)) { return unsafe { nil } }
	text := terminal_text(mut screen, f, columns, rows, mode, ansi256) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	mut ctx := current_context()
	ctx.terminal_text = text
	return if text.len == 0 { c'' } else { unsafe { &char(text.str) } }
}
