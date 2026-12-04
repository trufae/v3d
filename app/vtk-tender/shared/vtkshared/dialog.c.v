module vtkshared

fn C.vtk_dialog_message(&C.vtk_app, &C.vtk_control, &char, &char)
fn C.vtk_dialog_confirm(&C.vtk_app, &C.vtk_control, &char, &char) bool
fn C.vtk_dialog_prompt(&C.vtk_app, &C.vtk_control, &char, &char, &char, &char, uint) i64
fn C.vtk_dialog_choice(&C.vtk_app, &C.vtk_control, &char, &&char, i32, i32) i32
fn C.vtk_dialog_list_choice(&C.vtk_app, &C.vtk_control, &char, &&char, i32, i32) i32
fn C.vtk_dialog_color(&C.vtk_app, &C.vtk_control, &char, i32) i32
fn C.vtk_dialog_open_file(&C.vtk_app, &C.vtk_control, &char, &char, uint) i64
fn C.vtk_dialog_save_file(&C.vtk_app, &C.vtk_control, &char, &char, &char, uint) i64

// Allow space for a Windows extended path, including UTF-16 to UTF-8 expansion.
const dialog_capacity = 128 * 1024

fn dialog_text(buffer []u8, length i64) ?string {
	if length < 0 || length >= buffer.len {
		return none
	}
	return buffer[..int(length)].bytestr()
}

pub fn (mut app App) msgbox_for(owner &Ctl, title string, message string) {
	C.vtk_dialog_message(app.handle, owner.handle, &char(title.str), &char(message.str))
}

pub fn (mut app App) confirm_for(owner &Ctl, title string, message string) bool {
	return C.vtk_dialog_confirm(app.handle, owner.handle, &char(title.str), &char(message.str))
}

pub fn (mut app App) prompt_for(owner &Ctl, title string, message string, initial string) ?string {
	mut buffer := []u8{len: dialog_capacity}
	n := C.vtk_dialog_prompt(app.handle, owner.handle, &char(title.str), &char(message.str),
		&char(initial.str), &char(buffer.data), uint(buffer.len))
	return dialog_text(buffer, n)
}

pub fn (mut app App) choice_for(owner &Ctl, title string, items []string, columns int) int {
	labels := items.map(&char(it.str))
	return int(C.vtk_dialog_choice(app.handle, owner.handle, &char(title.str),
		&&char(labels.data), i32(labels.len), i32(columns)))
}

pub fn (mut app App) list_choice_for(owner &Ctl, title string, items []string, selected int) int {
	labels := items.map(&char(it.str))
	return int(C.vtk_dialog_list_choice(app.handle, owner.handle, &char(title.str),
		&&char(labels.data), i32(labels.len), i32(selected)))
}

pub fn (mut app App) color_pick(owner &Ctl, title string, rgb int) ?int {
	color := C.vtk_dialog_color(app.handle, owner.handle, &char(title.str), i32(rgb))
	if color < 0 {
		return none
	}
	return int(color)
}

pub fn (mut app App) file_pick_for(owner &Ctl, directory string) ?string {
	mut buffer := []u8{len: dialog_capacity}
	n := C.vtk_dialog_open_file(app.handle, owner.handle, &char(directory.str),
		&char(buffer.data), uint(buffer.len))
	return dialog_text(buffer, n)
}

pub fn (mut app App) file_save_for(owner &Ctl, title string, initial string) ?string {
	mut buffer := []u8{len: dialog_capacity}
	n := C.vtk_dialog_save_file(app.handle, owner.handle, &char(title.str), &char(initial.str),
		&char(buffer.data), uint(buffer.len))
	return dialog_text(buffer, n)
}
