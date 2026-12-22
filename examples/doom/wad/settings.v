module main

import term.ui as tui

const jump_supported = $if v3d_doom_no_jump ? { false } $else { true }

enum DoomSetting {
	lights
	shadows
	fog
	smoke
	reflections
	jump
}

const settings_rows = 5 + int(jump_supported)

struct DoomSettings {
mut:
	lights      bool = true
	shadows     bool = true
	fog         bool = true
	smoke       bool = true
	reflections bool = true
	jump        bool = jump_supported
}

fn (settings &DoomSettings) line(row int) string {
	label, enabled := match unsafe { DoomSetting(row) } {
		.lights { 'Dynamic lighting and bloom', settings.lights }
		.shadows { 'Cast shadows', settings.shadows }
		.fog { 'Distance fog', settings.fog }
		.smoke { 'Smoke and mist', settings.smoke }
		.reflections { 'Floor reflections', settings.reflections }
		.jump { 'Space jump', settings.jump }
	}
	value := if row == int(DoomSetting.shadows) && !settings.lights {
		'Needs lighting'
	} else if enabled {
		'On'
	} else {
		'Off'
	}
	return '${row + 1}  ${label}  [${value}]'
}

fn (mut settings DoomSettings) toggle(row int) {
	match unsafe { DoomSetting(row) } {
		.lights { settings.lights = !settings.lights }
		.shadows { settings.shadows = !settings.shadows }
		.fog { settings.fog = !settings.fog }
		.smoke { settings.smoke = !settings.smoke }
		.reflections { settings.reflections = !settings.reflections }
		.jump {
			$if !v3d_doom_no_jump ? {
				settings.jump = !settings.jump
			}
		}
	}
}

struct DoomMenu {
mut:
	open      bool
	paused    bool
	selection int
}

fn C.v3d_doom_can_pause() int

fn (mut menu DoomMenu) toggle() {
	menu.open = !menu.open
	// CFabric needs a local mutable receiver for the stopwatch methods.
	mut clock := doom_clock
	if menu.open && C.v3d_doom_can_pause() != 0 {
		clock.pause()
		menu.paused = true
	} else if !menu.open && menu.paused {
		clock.start()
		menu.paused = false
	}
	doom_clock = clock
}

fn (mut menu DoomMenu) key(code tui.KeyCode) bool {
	match code {
		.j, .k, .up, .down {
			step := if code in [.k, .up] { settings_rows - 1 } else { 1 }
			menu.selection = (menu.selection + step) % settings_rows
		}
		.enter, .space, .left, .right, .f { return true }
		else {
			row := int(code) - int(tui.KeyCode._1)
			if row >= 0 && row < settings_rows {
				menu.selection = row
				return true
			}
		}
	}
	return false
}
