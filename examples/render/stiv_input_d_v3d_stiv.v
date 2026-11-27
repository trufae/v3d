module main

import term.ui as tui
import time

const stiv_repeat_window = u64(120 * time.millisecond)
const stiv_movement_keys = [tui.KeyCode.w, .s, .q, .e, .n, .p, .a, .d, .j, .k, .up, .down, .left,
	.right]!

struct StivInput {
mut:
	releases bool
	pressed  map[int]u64
	taps     map[int]bool
}

fn (mut input StivInput) enable_releases() {
	if !input.releases {
		input.pressed.clear()
		input.releases = true
	}
}

// press returns true for a new press. A legacy repeat refreshes its deadline.
fn (mut input StivInput) press(code tui.KeyCode, now u64) bool {
	was_down := input.held(code, now)
	input.pressed[int(code)] = now
	return !was_down
}

fn (input &StivInput) held(code tui.KeyCode, now u64) bool {
	last := input.pressed[int(code)] or { return false }
	return input.releases || now - last < stiv_repeat_window
}

fn (input &StivInput) active(code tui.KeyCode, now u64) bool {
	return input.taps[int(code)] || input.held(code, now)
}

fn (mut input StivInput) stop_movement() {
	for code in stiv_movement_keys {
		input.pressed.delete(int(code))
	}
	input.taps.clear()
}

fn stiv_init(data voidptr) {
	mut viewer := unsafe { &StivViewer(data) }
	viewer.terminal.hide_cursor()
	$if windows {
		viewer.input.enable_releases()
	} $else {
		// Ask for focus events and query the keyboard flags enabled by term.ui.
		viewer.terminal.write('\x1b[?1004h\x1b[?u')
	}
	viewer.terminal.flush()
}

fn stiv_cleanup(data voidptr) {
	$if !windows {
		mut viewer := unsafe { &StivViewer(data) }
		viewer.terminal.write('\x1b[?1004l')
		viewer.terminal.flush()
	}
}

fn stiv_event(event &tui.Event, data voidptr) {
	mut viewer := unsafe { &StivViewer(data) }
	if event.code == .null {
		if event.utf8 == '\x1b[O' {
			viewer.input.pressed.clear()
			viewer.input.taps.clear()
		} else if event.utf8 == '\x1b[I' {
			viewer.terminal.hide_cursor()
			viewer.terminal.flush()
		} else if event.utf8.starts_with('\x1b[?') && event.utf8.ends_with('u') {
			flags := event.utf8[3..event.utf8.len - 1].int()
			if flags & 10 == 10 {
				viewer.input.enable_releases()
			}
		}
		return
	}
	if event.typ == .key_up {
		viewer.input.enable_releases()
		viewer.input.pressed.delete(int(event.code))
		return
	}
	if event.typ != .key_down {
		return
	}
	if event.code == .c && event.modifiers.has(.ctrl) {
		stiv_cleanup(data)
		exit(0)
	}
	now := time.sys_mono_now()
	if !viewer.input.releases && event.utf8.len > 1 && event.ascii > 0 && event.ascii < 128
		&& event.utf8[0] == event.ascii {
		viewer.legacy_keys(event.utf8, now)
	} else if !event.modifiers.has(.ctrl) && !event.modifiers.has(.alt) {
		viewer.key_down(event.code, now)
	}
}

// term.ui can deliver several legacy keypresses in one text event.
fn (mut viewer StivViewer) legacy_keys(text string, now u64) {
	mut i := 0
	for i < text.len {
		byte := text[i]
		i++
		if byte == 3 {
			stiv_cleanup(viewer)
			exit(0)
		}
		if byte == 27 {
			if i == text.len {
				viewer.key_down(.escape, now)
				return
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
					viewer.key_down(code, now)
					i++
				}
			}
		} else if byte >= 32 && byte < 127 {
			ascii := if byte >= `A` && byte <= `Z` { byte + 32 } else { byte }
			viewer.key_down(unsafe { tui.KeyCode(ascii) }, now)
		}
	}
}
