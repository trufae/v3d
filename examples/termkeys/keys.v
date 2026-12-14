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

pub fn (mut keys Keys) enable_releases() {
	if !keys.releases {
		keys.pressed.clear()
		keys.releases = true
	}
}

pub fn (keys &Keys) reports_releases() bool {
	return keys.releases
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
