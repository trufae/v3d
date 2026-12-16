@[has_globals]
module v3d_c

import v3d

#include "@DIR/context.h"

fn C.v3d_tls_current() voidptr
fn C.v3d_tls_select(voidptr)
fn C.v3d_tls_registered() i32
fn C.v3d_tls_register(i32)
fn C.GC_thread_is_registered() i32

struct CContext {
mut:
	previous &CContext = unsafe { nil }
	frames map[uint]&v3d.Frame
	scenes map[uint]&CScene
	meshes map[uint]&v3d.Mesh
	textures map[uint]&v3d.Texture
	materials map[uint]&v3d.Material
	frustums map[uint]&v3d.Frustum
	canvases map[uint]&v3d.Canvas
	splines map[uint]&v3d.Spline
	polylines map[uint]&v3d.Polyline
	screens map[uint]&CScreen
	terminal_text string
	code ErrorCode
	message string
}

// Existing single-threaded clients use the implicit main-thread context.
__global (
	c_default_context = &CContext{}
)

fn current_context() &CContext {
	ctx := C.v3d_tls_current()
	if isnil(ctx) { return c_default_context }
	return unsafe { &CContext(ctx) }
}

@[export: 'v3d_context_new']
fn context_new() &CContext {
	// Foreign worker stacks must be registered before any V allocation.
	$if gcboehm ? {
		if C.GC_thread_is_registered() == 0 {
			mut stack := C.GC_stack_base{}
			if C.GC_get_stack_base(&stack) != 0 || C.GC_register_my_thread(&stack) != 0 {
				return unsafe { nil }
			}
			C.v3d_tls_register(1)
		}
	}
	// TLS and C client storage are not guaranteed to be scanned by the GC.
	ctx := unsafe { &CContext(malloc_uncollectable(int(sizeof(CContext)))) }
	unsafe { *ctx = CContext{previous: &CContext(C.v3d_tls_current())} }
	C.v3d_tls_select(ctx)
	return ctx
}

// Move an owned context to the front, preserving the previous selection.
@[export: 'v3d_context_make_current']
fn make_current(ctx &CContext) bool {
	mut head := unsafe { &CContext(C.v3d_tls_current()) }
	if !isnil(ctx) && !isnil(head) {
		if voidptr(head) == voidptr(ctx) { return true }
		mut node := head
		for !isnil(node.previous) {
			if voidptr(node.previous) == voidptr(ctx) {
				mut selected := node.previous
				node.previous = selected.previous
				selected.previous = head
				C.v3d_tls_select(selected)
				return true
			}
			node = node.previous
		}
	}
	return fail(.invalid_argument, 'context does not belong to this thread')
}

@[export: 'v3d_context_free']
fn context_free(ctx &CContext) bool {
	if isnil(ctx) { return true }
	if !make_current(ctx) { return false }
	previous := ctx.previous
	C.v3d_tls_select(previous)
	$if gcboehm ? {
		C.GC_FREE(ctx)
		if isnil(previous) && C.v3d_tls_registered() != 0 {
			C.v3d_tls_register(0)
			C.GC_unregister_my_thread()
		}
	} $else {
		unsafe { free(ctx) }
	}
	return true
}

fn owns_frame(p &v3d.Frame) bool {
	if uint(p) in current_context().frames { return true }
	return fail(.invalid_argument, 'expected a live frame in the current context')
}

fn owns_scene(p &CScene) bool {
	if uint(p) in current_context().scenes { return true }
	return fail(.invalid_argument, 'expected a live scene in the current context')
}

fn owns_mesh(p &v3d.Mesh) bool {
	if uint(p) in current_context().meshes { return true }
	return fail(.invalid_argument, 'expected a live mesh in the current context')
}

fn owns_texture(p &v3d.Texture) bool {
	if uint(p) in current_context().textures { return true }
	return fail(.invalid_argument, 'expected a live texture in the current context')
}

fn owns_material(p &v3d.Material) bool {
	if uint(p) in current_context().materials { return true }
	return fail(.invalid_argument, 'expected a live material in the current context')
}

fn owns_frustum(p &v3d.Frustum) bool {
	if uint(p) in current_context().frustums { return true }
	return fail(.invalid_argument, 'expected a live frustum in the current context')
}

fn owns_canvas(p &v3d.Canvas) bool {
	if uint(p) in current_context().canvases { return true }
	return fail(.invalid_argument, 'expected a live canvas in the current context')
}

fn owns_spline(p &v3d.Spline) bool {
	if uint(p) in current_context().splines { return true }
	return fail(.invalid_argument, 'expected a live spline in the current context')
}

fn owns_polyline(p &v3d.Polyline) bool {
	if uint(p) in current_context().polylines { return true }
	return fail(.invalid_argument, 'expected a live polyline in the current context')
}
