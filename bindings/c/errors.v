module v3d_c

enum ErrorCode {
	ok
	invalid_argument
	duplicate_id
	not_found
	render_error
	io_error
}

fn fail(code ErrorCode, message string) bool {
	mut ctx := current_context()
	ctx.code = code
	ctx.message = message
	return false
}

@[export: 'v3d_last_error_code']
fn last_error_code() i32 {
	return i32(current_context().code)
}

@[export: 'v3d_last_error']
fn last_error() &char {
	message := current_context().message
	if message.len == 0 { return c'' }
	return unsafe { &char(message.str) }
}

@[export: 'v3d_clear_error']
fn clear_error() {
	mut ctx := current_context()
	ctx.code = .ok
	ctx.message = ''
}
