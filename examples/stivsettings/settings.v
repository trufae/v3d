module stivsettings

import math
import term.ui as tui
import time
import v3d
import v3d.stiv

pub const menu_rows = 10
const raster_scales = [100, 90, 80, 75, 67, 60, 50, 40, 33, 25]!
const fps_caps = [0, 10, 20, 30, 60]!

pub struct Settings {
pub mut:
	options v3d.RenderOptions
mut:
	ascii            bool
	color            bool = true
	background_color bool = true
	scale_index      int
	cap_index        int = 3
	next_frame       u64
}

pub fn from_mode(mode stiv.Mode) Settings {
	return Settings{
		ascii:            mode.is_ascii()
		color:            mode !in [.braille_mono, .ascii]
		background_color: mode !in [.braille_foreground, .ascii_color]
	}
}

pub fn (settings &Settings) scale() int {
	return raster_scales[settings.scale_index]
}

pub fn (settings &Settings) fps_cap() int {
	return fps_caps[settings.cap_index]
}

pub fn (settings &Settings) mode() stiv.Mode {
	if !settings.color {
		return if settings.ascii { .ascii } else { .braille_mono }
	}
	if settings.ascii {
		return if settings.background_color { .ascii_background } else { .ascii_color }
	}
	return if settings.background_color { .braille } else { .braille_foreground }
}

pub fn (mut settings Settings) adjust(code tui.KeyCode) bool {
	match code {
		._0 {
			settings.cap_index = (settings.cap_index + 1) % fps_caps.len
			settings.next_frame = 0
		}
		._1 { settings.options.reflections = !settings.options.reflections }
		._2 { settings.options.bump_mapping = !settings.options.bump_mapping }
		._3 { settings.options.bilinear_textures = !settings.options.bilinear_textures }
		._4 { settings.options.fog = !settings.options.fog }
		._5 { settings.scale_index = (settings.scale_index + 1) % raster_scales.len }
		._6 {
			settings.scale_index = (settings.scale_index + raster_scales.len - 1) % raster_scales.len
		}
		._7 { settings.background_color = !settings.background_color }
		._8 { settings.ascii = !settings.ascii }
		._9 { settings.color = !settings.color }
		else { return false }
	}
	return true
}

pub fn (settings &Settings) lines() []string {
	glyphs := if settings.ascii { 'ASCII' } else { 'Braille' }
	color := if settings.color { 'truecolor' } else { 'monochrome' }
	cap := settings.fps_cap()
	cap_label := if cap == 0 { 'Max' } else { cap.str() }
	return [
		'1  Reflections: ${on_off(settings.options.reflections)}',
		'2  Bump mapping: ${on_off(settings.options.bump_mapping)}',
		'3  Bilinear textures: ${on_off(settings.options.bilinear_textures)}',
		'4  Fog: ${on_off(settings.options.fog)}',
		'5/6  Raster scale: ${settings.scale()}%  (smaller/larger)',
		'7  Background color: ${on_off(settings.background_color)}',
		'8  Glyphs: ${glyphs}',
		'9  Color: ${color}',
		'0  FPS cap: ${cap_label}',
	]
}

pub fn (settings &Settings) frame_wait(now u64) time.Duration {
	if settings.fps_cap() == 0 || now >= settings.next_frame {
		return 0
	}
	return time.Duration(settings.next_frame - now)
}

pub fn (mut settings Settings) begin_frame(now u64) bool {
	cap := settings.fps_cap()
	if cap == 0 {
		return true
	}
	if now < settings.next_frame {
		return false
	}
	interval := u64(time.second) / u64(cap)
	if settings.next_frame == 0 || now - settings.next_frame >= interval / 2 {
		settings.next_frame = now + interval
	} else {
		settings.next_frame += interval
	}
	return true
}

pub fn (mut settings Settings) frame_due(now u64) bool {
	if settings.begin_frame(now) {
		return true
	}
	// Wake periodically to service input even at low frame rates.
	time.sleep(math.max(time.millisecond, math.min(settings.frame_wait(now), 10 * time.millisecond)))
	return false
}

fn on_off(enabled bool) string {
	return if enabled { 'on' } else { 'off' }
}
