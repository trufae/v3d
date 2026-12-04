module vtkshared

@[typedef]
struct C.vtk_app_info {
	name        &char
	version     &char
	icon        &char
	description &char
	category    &char
	author      &char
	copyright   &char
	licenses    &char
}

fn C.vtk_app_info_query(&C.vtk_app_info, i32, &&char) bool
fn C.vtk_dialog_about(&C.vtk_app, &C.vtk_control, &C.vtk_app_info)

pub struct AppInfo {
pub:
	name        string
	version     string
	icon        string
	description string
	category    string
	author      string
	copyright   string
	licenses    string
}

fn (info AppInfo) c_info() C.vtk_app_info {
	return C.vtk_app_info{
		name:        &char(info.name.str)
		version:     &char(info.version.str)
		icon:        &char(info.icon.str)
		description: &char(info.description.str)
		category:    &char(info.category.str)
		author:      &char(info.author.str)
		copyright:   &char(info.copyright.str)
		licenses:    &char(info.licenses.str)
	}
}

pub fn run_program(args []string, info AppInfo, run fn ([]string)) {
	details := info.c_info()
	argv := args.map(&char(it.str))
	if !C.vtk_app_info_query(&details, i32(argv.len), &&char(argv.data)) {
		run(args)
	}
}

pub fn (mut app App) about_app_for(owner &Ctl, info AppInfo) {
	details := info.c_info()
	C.vtk_dialog_about(app.handle, owner.handle, &details)
}
