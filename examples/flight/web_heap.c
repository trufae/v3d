#include <gc.h>

extern char __global_base, __data_end;

__attribute__((constructor)) static void flight_heap_init(void) {
	// Collect only between calls from JavaScript, when V has no live stack frames.
	GC_set_disable_automatic_collection(1);
	GC_INIT();
	GC_add_roots(&__global_base, &__data_end);
}

void flight_collect(void) {
	if (GC_get_bytes_since_gc() >= 8 * 1024 * 1024) {
		GC_gcollect();
	}
}
