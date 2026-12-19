module playback

import examples.stivsettings
import math
import os
import strconv
import v3d
import v3d.image
import vit

pub const fps = 30

@[params]
pub struct Config {
pub:
	title  string
	frames int
	mode   vit.Mode = .blocks
	poster int
}

fn (c Config) usage() string {
	cmd := os.args[0]
	mode := stivsettings.from_mode(c.mode, .truecolor).mode_name()
	mosaic := if 'mosaic' in stivsettings.modes { '  mosaic                                 Two-color Unicode blocks\n' } else { '' }
	return 'Play the ${c.title} animation in your terminal

  ${cmd}                 Play the ${c.frames / fps}-second loop (default mode ${mode})
  ${cmd} ascii-color     Play with colored ASCII
  ${cmd} blocks          Play with colored half blocks
  ${cmd} braille         Play with colored Braille dots
  ${cmd} --256 blocks    Use the ANSI 256-color palette

Choose a display mode
  ascii-color   ascii-bg      ascii        Color, background, or plain ASCII
  braille       fg            mono         Color, foreground, or plain Braille
  blocks        gray-blocks                Color or grayscale half blocks
${mosaic}
While playing
  M or 8   Cycle through glyph styles
  7        Toggle background color or grayscale blocks
  9        Cycle color depth
  Space    Pause or resume      Left/Right    Seek one second
  R        Restart              H             Hide or show controls
  Q / Esc  Quit

Optional exports
  ${cmd} --once [MODE] [N]          Print one terminal frame (default ${c.poster})
  ${cmd} frame N FILE.png           Save a still image
  ${cmd} sheet FILE.png SECONDS...  Save a contact sheet
  ${cmd} raw START END              Stream RGB24, excluding END

Frames run from 0 to ${c.frames - 1} at ${fps} fps. Redirected playback prints one frame.'
}

fn index_of(s string, limit int) !int {
	n := strconv.atoi(s)!
	if n < 0 || n > limit { return error('expected 0 to ${limit}, got ${s}') }
	return n
}

fn save(f &v3d.Frame, path string) ! {
	mut out := image.Presenter{ path: path }
	f.present(mut out)!
}

// run creates one Movie at the preview or export size and reuses it for every frame.
pub fn run[T](create fn (int, int) !T, config Config) ! {
	args := os.args[1..]
	frames := config.frames
	if config.poster < 0 || config.poster >= frames {
		return error('poster frame must be inside the animation')
	}
	if args.len == 1 && args[0] in ['--help', '-h', 'help'] {
		println(config.usage())
		return
	}
	if args.len == 0 || args[0] !in ['frame', 'sheet', 'raw'] {
		interactive := os.is_atty(0) > 0 && os.is_atty(1) > 0 && os.getenv('TERM') != 'dumb'
		opts := config.play_options(args, interactive)!
		play(create(preview_width, preview_height)!, config, opts)!
		return
	}
	if args.len < 3 || (args[0] != 'sheet' && args.len != 3) {
		return error(config.usage())
	}
	w := index_of(os.getenv_opt('PW') or { '1920' }, v3d.max_dimension)!
	h := index_of(os.getenv_opt('PH') or { '1080' }, v3d.max_dimension)!
	mut p := create(w, h)!
	match args[0] {
		'frame' {
			p.render(index_of(args[1], frames - 1)!)
			save(p.frame, args[2])!
		}
		'sheet' {
			rows := (args.len - 1) / 2
			mut sheet := v3d.new_frame(w * 2, h * rows)!
			for i, s in args[2..] {
				seconds := strconv.atof64(s)!
				if !math.is_finite(seconds) || seconds < 0 || seconds >= frames / fps {
					return error('seconds must be in [0, ${frames / fps})')
				}
				p.render(int(seconds * fps))
				tex := p.frame.to_texture()!
				sheet.overlay(tex, v3d.PixelRect{(i % 2) * w, (i / 2) * h, w, h}, v3d.OverlayOptions{})
			}
			save(sheet, args[1])!
		}
		'raw' {
			start, end := index_of(args[1], frames - 1)!, index_of(args[2], frames)!
			if start >= end { return error('empty frame range') }
			mut out := os.stdout()
			for i in start .. end {
				p.render(i)
				if out.write(p.frame.rgb())! != w * h * 3 { return error('short frame write') }
			}
		}
		else { return error(config.usage()) }
	}
}
