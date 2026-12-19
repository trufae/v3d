module stivsettings

import term.ui as tui
import time
import v3d

pub const menu_rows = 10
const raster_scales = [100, 90, 80, 75, 67, 60, 50, 40, 33, 25]!
const fps_caps = [0, 10, 20, 30, 60]!

enum TerminalColor {
	truecolor
	ansi256
	monochrome
}

enum TerminalGlyphs {
	braille
	ascii
	blocks
	mosaic
}

pub struct Settings {
pub mut:
	options v3d.RenderOptions
mut:
	glyphs           TerminalGlyphs
	gray_blocks      bool
	color            TerminalColor
	background_color bool = true
	scale_index      int
	cap_index        int = 3
	next_frame       u64
}

pub fn (settings &Settings) scale() int {
	return raster_scales[settings.scale_index]
}

pub fn (settings &Settings) fps_cap() int {
	return fps_caps[settings.cap_index]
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
		._7 {
			if settings.glyphs == .blocks {
				settings.gray_blocks = !settings.gray_blocks
			} else if settings.glyphs != .mosaic {
				settings.background_color = !settings.background_color
			}
		}
		._8 {
			settings.glyphs = match settings.glyphs {
				.braille { .ascii }
				.ascii { .blocks }
				.blocks {
					$if v3d_web ? {
						.braille
					} $else {
						if 'mosaic' in modes { .mosaic } else { .braille }
					}
				}
				.mosaic { .braille }
			}
		}
		._9 {
			if settings.glyphs in [.blocks, .mosaic] {
				settings.color = if settings.color == .ansi256 { .truecolor } else { .ansi256 }
			} else {
				settings.color = match settings.color {
					.truecolor { .ansi256 }
					.ansi256 { .monochrome }
					.monochrome { .truecolor }
				}
			}
		}
		else { return false }
	}
	return true
}

pub fn (settings &Settings) lines() []string {
	glyphs := match settings.glyphs {
		.braille { 'Braille' }
		.ascii { 'ASCII' }
		.blocks { 'Half blocks' }
		.mosaic { 'Mosaic' }
	}
	row7 := if settings.glyphs == .blocks {
		'7  Grayscale blocks: ${on_off(settings.gray_blocks)}'
	} else if settings.glyphs == .mosaic {
		'   Mosaic always uses both colors'
	} else {
		'7  Background color: ${on_off(settings.background_color)}'
	}
	color := match settings.color {
		.truecolor { 'truecolor' }
		.ansi256 { '256 colors' }
		.monochrome {
			if settings.glyphs in [.blocks, .mosaic] { 'truecolor' } else { 'monochrome' }
		}
	}
	cap := settings.fps_cap()
	cap_label := if cap == 0 { 'Max' } else { cap.str() }
	return [
		'1  Reflections: ${on_off(settings.options.reflections)}',
		'2  Bump mapping: ${on_off(settings.options.bump_mapping)}',
		'3  Bilinear textures: ${on_off(settings.options.bilinear_textures)}',
		'4  Fog: ${on_off(settings.options.fog)}',
		'5/6  Raster scale: ${settings.scale()}%  (smaller/larger)',
		row7,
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

fn on_off(enabled bool) string {
	return if enabled { 'on' } else { 'off' }
}
