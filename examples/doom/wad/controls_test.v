module main

import gg
import math
import os
import time
import vit

fn test_terminal_cell_modes() {
	mut viewer := TerminalViewer{}
	assert viewer.mode == .blocks
	viewer.mode = next_cell_mode(viewer.mode)
	if mosaic := vit.Mode.from('mosaic') {
		assert viewer.mode == mosaic
		width, height := viewer.frame_size(80, 32)
		assert width == 160 && height == 120
		viewer.mode = next_cell_mode(viewer.mode)
	}
	assert viewer.mode == .braille
	assert next_cell_mode(.braille) == .ascii_background
	assert next_cell_mode(.ascii_background) == .blocks
}

fn pistol_ammo() int {
	mut hud := [13]i32{}
	C.v3d_doom_hud(&hud[0])
	return int(hud[3])
}

fn (mut viewer WindowViewer) run_ticks(count int) {
	// A display tick can return before the next 35 Hz game tick is due.
	end := C.v3d_doom_level_time() + count
	for _ in 0 .. count * 4 {
		viewer.renderer.tick()
		if C.v3d_doom_level_time() >= end {
			break
		}
	}
	assert C.v3d_doom_level_time() >= end
	viewer.renderer.read_view()
}

fn test_controls_in_e1m1() ! {
	// Use a single game since Doom owns process-wide state.
	iwad := os.join_path(@VMODROOT, 'examples', 'doom', 'build', 'doom1.wad')
	os.chdir(os.dir(iwad))!
	options := parse_options(['-warp', '1', '1', '-nomonsters', '-config', 'controls-test.cfg'], iwad)!
	mut viewer := &WindowViewer{
		renderer: prepare_doom(options, 160, 100)!
	}
	viewer.renderer.advance(400)!
	viewer.run_ticks(20)
	assert C.v3d_doom_can_look() != 0

	// Centering cancels a held look key without waiting for its release.
	viewer.key_down(.k, false)
	assert viewer.renderer.look_pitch > 0
	viewer.key_down(.period, false)
	assert viewer.renderer.look_pitch == 0
	assert !viewer.look_up
	viewer.release_key(.period)
	viewer.release_key(.k)

	// The low ceiling at spawn limits the jump to 16 map units.
	ground := viewer.renderer.view.z
	assert viewer.renderer.settings.jump == jump_supported
	viewer.key_down(.space, false)
	viewer.run_ticks(2)
	if jump_supported {
		// The camera follows the first 10-unit impulse one tic later.
		assert viewer.renderer.view.z >= ground + 10
		viewer.run_ticks(2)
		assert viewer.renderer.view.z == ground + 16
	} else {
		assert viewer.renderer.view.z == ground
	}
	viewer.run_ticks(24)
	viewer.release_key(.space)
	assert viewer.renderer.view.z == ground

	ammo := pistol_ammo()
	assert ammo > 0

	// Both edges of a quick tap can arrive before the next game tick.
	window_event(&gg.Event{ typ: .key_down, key_code: .p }, viewer)
	window_event(&gg.Event{ typ: .key_up, key_code: .p }, viewer)
	viewer.run_ticks(20)
	assert pistol_ammo() == ammo - 1

	angle := viewer.renderer.view.angle
	motion := gg.Event{ typ: .mouse_move, mouse_dx: 40, mouse_dy: -15 }
	window_event(&motion, viewer)
	assert viewer.renderer.look_pitch == 0
	window_event(&gg.Event{ typ: .mouse_down, mouse_button: .left }, viewer)
	window_event(&motion, viewer)
	window_event(&gg.Event{ typ: .mouse_up, mouse_button: .left }, viewer)
	viewer.run_ticks(20)
	assert pistol_ammo() == ammo - 2
	assert viewer.renderer.view.angle < angle
	assert viewer.renderer.look_pitch > 0

	// Releasing the mouse while P is held must keep firing until focus is lost.
	window_event(&gg.Event{ typ: .mouse_down, mouse_button: .left }, viewer)
	viewer.key_down(.p, false)
	window_event(&gg.Event{ typ: .mouse_up, mouse_button: .left }, viewer)
	viewer.run_ticks(36)
	assert pistol_ammo() < ammo - 3
	window_event(&gg.Event{ typ: .unfocused }, viewer)
	viewer.run_ticks(20)
	stopped := pistol_ammo()
	viewer.run_ticks(20)
	assert pistol_ammo() == stopped
	assert !viewer.mouse_look

	// Right click captures without firing. Opening settings releases capture.
	window_event(&gg.Event{ typ: .mouse_down, mouse_button: .right }, viewer)
	assert viewer.mouse_look
	assert !viewer.buttons.mouse_down
	viewer.key_down(.comma, false)
	assert viewer.menu.open && !viewer.mouse_look
	viewer.release_key(.comma)
	viewer.key_down(.escape, false)
	viewer.release_key(.escape)

	// Terminal and VTK share these keyboard and drag controls.
	mut input := DoomInput{}
	input.hold_key(mut viewer.renderer, .u, 0)
	assert viewer.renderer.look_pitch == 0
	input.hold_key(mut viewer.renderer, .j, 1)
	assert viewer.renderer.look_pitch < 0
	input.hold_key(mut viewer.renderer, .period, 2)
	input.look(mut viewer.renderer, true)
	assert viewer.renderer.look_pitch == 0
	input.hold_key(mut viewer.renderer, .p, 0)
	input.release_stale_keys(u64(200 * time.millisecond), false)
	assert input.held.len == 0
	viewer.run_ticks(20)
	assert pistol_ammo() == stopped - 1
	pitch := viewer.renderer.look_pitch
	input.mouse(mut viewer.renderer, 10, 10, true, false)
	input.mouse(mut viewer.renderer, 13, 12, true, true)
	input.mouse(mut viewer.renderer, 13, 12, false, false)
	viewer.run_ticks(20)
	assert pistol_ammo() == stopped - 2
	assert viewer.renderer.look_pitch < pitch

	// The spawn room has space for the first part of a circle. Track a point
	// straight ahead without a target actor or any mouse correction.
	start := viewer.renderer.view
	viewer.key_down(.d, false)
	viewer.key_down(.q, false)
	viewer.run_ticks(20)
	viewer.release_key(.q)
	viewer.release_key(.d)
	end := viewer.renderer.view
	left := (end.y - start.y) * math.cosf(start.angle) - (end.x - start.x) * math.sinf(start.angle)
	assert left > 140
	assert start.angle - end.angle > 0.9
	dx := start.x + 200 * math.cosf(start.angle) - end.x
	dy := start.y + 200 * math.sinf(start.angle) - end.y
	assert math.abs(dx - 200 * math.cosf(end.angle)) < 12
	assert math.abs(dy - 200 * math.sinf(end.angle)) < 12
}
