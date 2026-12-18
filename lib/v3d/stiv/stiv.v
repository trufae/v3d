module stiv

import os
import v3d
import vit

// Presenter writes a V3D frame to stdout using V Image Terminal.
pub struct Presenter {
pub:
	mode        vit.Mode = .braille
	color_depth vit.ColorDepth
}

pub fn (mut p Presenter) present(frame &v3d.Frame) ! {
	output := vit.render(frame.rgb(), frame.width, frame.height, p.mode, color_depth: p.color_depth)!
	mut stdout := os.stdout()
	stdout.write_string(output)!
}
