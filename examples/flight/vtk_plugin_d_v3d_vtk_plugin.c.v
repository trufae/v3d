module main

@[export: 'vtk_plugin_open_v1']
fn vtk_flight_plugin_open(app &C.vtk_app, argc i32, argv &&char, _ &char) {
	fullscreen := argc == 1 && unsafe { cstring_to_vstring(argv[0]) } == '--fullscreen'
	if argc > 0 && !fullscreen {
		C.vtk_app_notify(app, vtk_flight_usage.str, 4000)
		return
	}
	open_vtk_flight(app, fullscreen) or { C.vtk_app_notify(app, err.msg().str, 4000) }
}
