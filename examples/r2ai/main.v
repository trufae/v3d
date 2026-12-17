module main

import math
import os
import strconv
import v3d
import v3d.image

const fps = 30
const frames = 240
const usage = 'Play the r2ai animation in your terminal

  ./r2ai                 Play the 8-second loop in colored blocks
  ./r2ai ascii-color     Play with colored ASCII
  ./r2ai braille         Play with colored Braille dots
  ./r2ai --256 blocks    Use the ANSI 256-color palette

Choose a display mode
  ascii-color   ascii-bg      ascii        Color, background, or plain ASCII
  braille       fg            mono         Color, foreground, or plain Braille
  blocks        gray-blocks                Color or grayscale half blocks

While playing
  M or 8   Switch between ASCII, blocks, and Braille
  7        Toggle background color or grayscale blocks
  9        Cycle color depth
  Space    Pause or resume      Left/Right    Seek one second
  R        Restart              H             Hide or show controls
  Q / Esc  Quit

Optional exports
  ./r2ai --once [MODE] [N]          Print one terminal frame (default 0)
  ./r2ai frame N FILE.png           Save a still image
  ./r2ai sheet FILE.png SECONDS...  Save a contact sheet
  ./r2ai raw START END              Stream RGB24, excluding END

Frames run from 0 to 239 at 30 fps. Redirected playback prints one frame.'

fn index_of(s string, limit int) !int {
	n := strconv.atoi(s)!
	if n < 0 || n > limit { return error('expected 0 to ${limit}, got ${s}') }
	return n
}

fn save(f &v3d.Frame, path string) ! {
	mut out := image.Presenter{ path: path }
	f.present(mut out)!
}

fn run(args []string) ! {
	if args.len == 1 && args[0] in ['--help', '-h', 'help'] {
		println(usage.replace('./r2ai', os.args[0]))
		return
	}
	if args.len == 0 || args[0] !in ['frame', 'sheet', 'raw'] {
		play(args)!
		return
	}
	if args.len < 3 || (args[0] != 'sheet' && args.len != 3) {
		return error(usage.replace('./r2ai', os.args[0]))
	}
	w := index_of(os.getenv_opt('PW') or { '1920' }, 4096)!
	h := index_of(os.getenv_opt('PH') or { '1080' }, 4096)!
	mut p := movie(w, h)!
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
				tex := v3d.texture(w, h, p.frame.rgb())!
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
		else { return error(usage) }
	}
}

fn main() {
	run(os.args[1..]) or {
		eprintln(err)
		exit(1)
	}
}
