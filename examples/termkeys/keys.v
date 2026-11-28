module termkeys

import term.ui as tui
import time

const repeat_window = u64(120 * time.millisecond)

pub struct Keys {
mut:
	releases bool
	pressed  map[int]u64
	taps     map[int]bool
}

pub fn (mut keys Keys) start(mut terminal tui.Context) {
	terminal.hide_cursor()
	$if windows {
		keys.enable_releases()
	} $else {
		// Request focus events and query the Kitty keyboard flags set by term.ui.
		terminal.write('\x1b[?1004h\x1b[?u')
	}
	terminal.flush()
}

pub fn stop(mut terminal tui.Context) {
	$if !windows {
		terminal.write('\x1b[?1004l')
		terminal.flush()
	}
}

pub fn (mut keys Keys) enable_releases() {
	if !keys.releases {
		keys.pressed.clear()
		keys.releases = true
	}
}

pub fn (mut keys Keys) up(code tui.KeyCode) {
	keys.pressed.delete(int(code))
}

pub fn (mut keys Keys) clear() {
	keys.pressed.clear()
	keys.clear_taps()
}

// down returns true for a new press. Legacy repeats renew the hold timeout.
pub fn (mut keys Keys) down(code tui.KeyCode, now u64) bool {
	was_held := keys.held(code, now)
	keys.pressed[int(code)] = now
	return !was_held
}

pub fn (keys &Keys) held(code tui.KeyCode, now u64) bool {
	last := keys.pressed[int(code)] or { return false }
	return keys.releases || now - last < repeat_window
}

pub fn (mut keys Keys) tap(code tui.KeyCode) {
	keys.taps[int(code)] = true
}

pub fn (keys &Keys) active(code tui.KeyCode, now u64) bool {
	return keys.taps[int(code)] || keys.held(code, now)
}

pub fn (mut keys Keys) clear_taps() {
	keys.taps.clear()
}

pub fn (mut keys Keys) stop_movement(codes []tui.KeyCode) {
	for code in codes {
		keys.pressed.delete(int(code))
	}
	keys.clear_taps()
}

// event handles releases and focus changes and returns Ctrl-C and any key presses.
pub fn (mut keys Keys) event(event &tui.Event, mut terminal tui.Context) (bool, []tui.KeyCode) {
	if event.code == .null {
		if event.utf8 == '\x1b[O' {
			keys.clear()
		} else if event.utf8 == '\x1b[I' {
			terminal.hide_cursor()
			terminal.flush()
		} else if event.utf8.starts_with('\x1b[?') && event.utf8.ends_with('u') {
			flags := event.utf8[3..event.utf8.len - 1].int()
			if flags & 10 == 10 {
				keys.enable_releases()
			}
		}
		return false, []tui.KeyCode{}
	}
	if event.typ == .key_up {
		keys.enable_releases()
		keys.up(event.code)
		return false, []tui.KeyCode{}
	}
	if event.typ != .key_down {
		return false, []tui.KeyCode{}
	}
	if event.code == .c && event.modifiers.has(.ctrl) {
		return true, []tui.KeyCode{}
	}
	if !keys.releases && event.utf8.len > 1 && event.ascii > 0 && event.ascii < 128
		&& event.utf8[0] == event.ascii {
		return legacy_presses(event.utf8)
	}
	if event.modifiers.has(.ctrl) || event.modifiers.has(.alt) {
		return false, []tui.KeyCode{}
	}
	return false, [event.code]
}

// term.ui can deliver several legacy keypresses in one text event.
fn legacy_presses(text string) (bool, []tui.KeyCode) {
	mut presses := []tui.KeyCode{}
	mut i := 0
	for i < text.len {
		byte := text[i]
		i++
		if byte == 3 {
			return true, presses
		}
		if byte == 27 {
			if i == text.len {
				presses << .escape
				break
			}
			prefix := text[i]
			i++
			if prefix in [`[`, `O`] {
				for i < text.len && text[i] >= 0x20 && text[i] < 0x40 {
					i++
				}
				if i < text.len {
					code := match text[i] {
						`A` { tui.KeyCode.up }
						`B` { tui.KeyCode.down }
						`C` { tui.KeyCode.right }
						`D` { tui.KeyCode.left }
						else { tui.KeyCode.null }
					}
					presses << code
					i++
				}
			}
		} else if byte >= 32 && byte < 127 {
			ascii := if byte >= `A` && byte <= `Z` { byte + 32 } else { byte }
			presses << unsafe { tui.KeyCode(ascii) }
		}
	}
	return false, presses
}
