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

// A failed C constructor returns NULL. Keep V references non-null internally.
fn invalid_handle(message string) voidptr {
	fail(.invalid_argument, message)
	return unsafe { nil }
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
