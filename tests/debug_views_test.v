module main

import v3d

fn test_debug_views() ! {
	s := v3d.Scene{ objects: [v3d.Object{ id: 7, mesh: v3d.box(v3d.vec3(1, 1, 1)), transform: v3d.Transform{ position: v3d.vec3(0, 0, -3) } }] }
	mut f := v3d.new_frame(64, 64)!
	for mode in [v3d.DebugMode.wireframe, .normals, .bounds] {
		f.begin(v3d.Camera{}, v3d.Color{})!
		f.draw_debug(&s, mode, v3d.color(1, 0, 0), 0.2)!
		f.finish(v3d.PostProcess{})
		assert f.rgb().any(it > 0)
		assert f.pick(32, 32) == none
	}
	f.render(&s, v3d.Camera{}, v3d.RenderOptions{})!
	f.visualize_depth(2, 3)!
	assert f.rgb()[3 * (32 * 64 + 32)] in [127, 128]
	f.visualize_ids()
	assert f.rgb()[0] == 0 && f.rgb().any(it > 0)
	assert f.pick(32, 32)?.object_id == 7
}
