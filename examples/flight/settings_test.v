module main

import term.ui as tui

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
