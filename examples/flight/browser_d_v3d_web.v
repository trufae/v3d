module main

import term.ui as tui
import time

__global (
	browser_game  DesktopFlight
	browser_seed  u64
	browser_ready bool
)

fn main() {}

fn fresh_seed() !u64 {
	browser_seed += 0x9e3779b97f4a7c15
	return browser_seed
}

fn browser_ticks(ms f64) u64 {
	return u64(ms * f64(time.millisecond))
}

@[export: 'flight_init']
pub fn flight_init(seed_low u32, seed_high u32, now_ms f64) int {
	browser_seed = (u64(seed_high) << 32) | u64(seed_low)
	browser_game = new_desktop_flight(desktop_width, desktop_height, 'R') or { return -1 }
	browser_game.game.last_tick = browser_ticks(now_ms)
	browser_ready = true
	return 0
}

@[export: 'flight_width']
pub fn flight_width() int {
	return desktop_width
}

@[export: 'flight_height']
pub fn flight_height() int {
	return desktop_height
}

@[export: 'flight_frame']
pub fn flight_frame(now_ms f64) i32 {
	now := browser_ticks(now_ms)
	if !browser_ready || !browser_game.active() || !browser_game.game.settings.begin_frame(now) {
		return 0
	}
	browser_game.draw_frame(now) or { return -1 }
	return i32(uint(browser_game.pixels.data))
}

@[export: 'flight_key']
pub fn flight_key(code int, pressed bool, repeated bool, now_ms f64) int {
	if !browser_ready || browser_game.hidden {
		return 0
	}
	key := unsafe { tui.KeyCode(code) }
	if !pressed {
		browser_game.game.keys.up(key)
		return 0
	}
	quit := browser_game.key_down(key, repeated, browser_ticks(now_ms)) or { return -1 }
	return int(quit)
}

@[export: 'flight_scroll']
pub fn flight_scroll(x f32, y f32, shift bool) {
	if browser_ready && !browser_game.hidden {
		browser_game.scroll(x, y, shift)
	}
}

@[export: 'flight_visibility']
pub fn flight_visibility(hidden bool) {
	if browser_ready {
		browser_game.set_hidden(hidden)
	}
}
