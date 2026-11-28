#include <stdint.h>
#include <stdlib.h>
#include <gc.h>

static void *flight_calloc(size_t count, size_t size) {
	if (size && count > SIZE_MAX / size) {
		return NULL;
	}
	return GC_malloc(count * size);
}

static void *flight_realloc(void *pointer, size_t size) {
	if (pointer && !GC_base(pointer)) {
		return realloc(pointer, size);
	}
	return GC_realloc(pointer, size);
}

static void flight_free(void *pointer) {
	if (pointer && GC_base(pointer)) {
		GC_free(pointer);
	} else {
		free(pointer);
	}
}

#define malloc GC_malloc
#define calloc flight_calloc
#define realloc flight_realloc
#define free flight_free
