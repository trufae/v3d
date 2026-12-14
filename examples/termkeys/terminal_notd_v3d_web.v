module termkeys

import term.ui as tui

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
	if !keys.releases && event.utf8.len > 0 && (event.utf8.len > 1 || event.ascii == 13)
		&& event.ascii > 0 && event.ascii < 128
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
		if byte in [u8(9), 10, 13, 127] {
			presses << unsafe { tui.KeyCode(if byte == 13 { u8(10) } else { byte }) }
			continue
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
