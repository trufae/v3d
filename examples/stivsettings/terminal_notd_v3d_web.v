module stivsettings

import math
import time
import v3d.stiv

pub fn from_mode(mode stiv.Mode) Settings {
	return Settings{
		ascii:            mode.is_ascii()
		color:            mode !in [.braille_mono, .ascii]
		background_color: mode !in [.braille_foreground, .ascii_color]
	}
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

pub fn (mut settings Settings) frame_due(now u64) bool {
	if settings.begin_frame(now) {
		return true
	}
	// Wake periodically to service input even at low frame rates.
	time.sleep(math.max(time.millisecond, math.min(settings.frame_wait(now), 10 * time.millisecond)))
	return false
}
