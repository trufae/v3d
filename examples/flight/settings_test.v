module main

import term.ui as tui
import vit

fn test_desktop_settings_keyboard_navigation() {
	mut flight := DesktopFlight{
		game: &Flight{ menu_open: true }
	}
	mut now := u64(1)
	for key in [tui.KeyCode.w, .k, .up] {
		flight.key_down(key, false, now) or { panic(err) }
		now++
	}
	assert flight.selection == 3
	for key in [tui.KeyCode.s, .j, .down] {
		flight.key_down(key, false, now) or { panic(err) }
		now++
	}
	assert flight.selection == 0
	flight.key_down(.k, true, now) or { panic(err) }
	assert flight.selection == desktop_settings_keys.len - 1
	flight.key_down(.w, false, now) or { panic(err) }
	assert flight.selection == 4
	for key in [tui.KeyCode.d, .l] {
		flight.key_down(key, false, now) or { panic(err) }
	}
	assert flight.game.settings.scale() == 80
	for key in [tui.KeyCode.a, .h] {
		flight.key_down(key, false, now) or { panic(err) }
	}
	assert flight.game.settings.scale() == 100
}

fn test_terminal_graphics_controls_select_all_rasterizers_and_palette() {
	mut flight := Flight{}
	assert flight.settings.mode() == .braille
	flight.settings_key(.right, 7, terminal_settings_keys) or { panic('missing color setting') }
	assert flight.settings.color_depth() == .ansi256
	flight.settings_key(.right, 5, terminal_settings_keys) or { panic('missing background setting') }
	assert flight.settings.mode() == .braille_foreground
	flight.settings_key(.right, 6, terminal_settings_keys) or { panic('missing glyph setting') }
	assert flight.settings.mode() == .ascii_color
	flight.settings.adjust(._7)
	assert flight.settings.mode() == .ascii_background
	flight.settings.adjust(._8)
	assert flight.settings.mode() == .blocks
	flight.settings.adjust(._7)
	assert flight.settings.mode() == .blocks_gray
	assert flight.settings.color_depth() == .ansi256
	flight.settings.adjust(._9)
	assert flight.settings.color_depth() == .truecolor
	flight.settings.adjust(._8)
	if mosaic := vit.Mode.from('mosaic') {
		assert flight.settings.mode() == mosaic
		assert flight.settings.mode_name() == 'mosaic'
		flight.settings.adjust(._7)
		flight.settings.adjust(._9)
		assert flight.settings.mode() == mosaic
		assert flight.settings.color_depth() == .ansi256
		flight.settings.adjust(._9)
		flight.settings.adjust(._8)
	}
	assert flight.settings.mode() == .braille
	flight.settings.adjust(._9)
	flight.settings.adjust(._9)
	assert flight.settings.mode() == .braille_mono
	flight.settings.adjust(._8)
	assert flight.settings.mode() == .ascii
}
