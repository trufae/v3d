module main

import math
import v3d

const player_sprite_count = 2

fn C.v3d_doom_player_sprites(out &f32, names &u8, count int)

struct PlayerSprite {
	name  string
	x     f32
	y     f32
	light f32
	flip  bool
}

fn (mut renderer DoomRenderer) read_player_sprites() {
	mut data := [player_sprite_count * 4]f32{}
	mut names := [player_sprite_count * thing_name_size]u8{}
	C.v3d_doom_player_sprites(&data[0], &names[0], player_sprite_count)
	for i in 0 .. player_sprite_count {
		start := i * thing_name_size
		name := names[start..start + thing_name_size].bytestr().trim('\x00')
		sprite := PlayerSprite{name, data[i * 4], data[i * 4 + 1], data[i * 4 + 2], data[i * 4 + 3] != 0}
		if sprite != renderer.player_sprites[i] {
			renderer.player_sprites[i] = sprite
			renderer.refresh()
		}
	}
}

fn (mut renderer DoomRenderer) draw_player_sprites() {
	for sprite in renderer.player_sprites {
		if sprite.name == '' {
			continue
		}
		patch := renderer.textures.sprite(sprite.name)
		x := int(math.floor(sprite.x - patch.left))
		// The engine's y coordinates use the center of the 200-line screen.
		// Place that center at the middle of the view above the status bar.
		y := int(math.floor(sprite.y - patch.top)) - hud_height / 2
		bright := f32(0.55 + 0.45 * math.clamp(sprite.light, f32(0), f32(255)) / 255)
		renderer.frame.overlay(&patch.tex, renderer.screen_rect(x, y, patch.width, patch.height),
			flip_x: sprite.flip
			tint:   v3d.color(bright, bright, bright)
		)
	}
}
