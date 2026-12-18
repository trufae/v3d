module vtkcolor

import vit

// encode converts packed RGB to the color value accepted by VTK screen cells.
pub fn encode(rgb u32, depth vit.ColorDepth) int {
	// The VTK C interface accepts the same tagged color values as the V interface.
	return if depth == .ansi256 {
		0x2000000 | int(vit.ansi256_index(rgb))
	} else {
		0x1000000 | int(rgb)
	}
}
