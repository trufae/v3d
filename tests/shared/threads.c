#include "v3d.h"
#include <assert.h>
#ifdef _WIN32
#include <windows.h>
static DWORD WINAPI render_worker(void *foreign) {
#else
#include <pthread.h>
static void *render_worker(void *foreign) {
#endif
    v3d_context *ctx = v3d_context_new();
    assert(ctx && v3d_last_error_code() == V3D_OK);
    assert(!v3d_context_make_current(foreign));
    assert(!v3d_context_free(foreign));
    assert(v3d_last_error_code() == V3D_INVALID_ARGUMENT);
    v3d_clear_error();
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, (v3d_vec3){0});
    v3d_scene *s = v3d_scene_new();
    assert(v3d_scene_add_box(s, 1, (v3d_vec3){1,1,1}, (v3d_color){1,0,0}));
    for (int i = 0; i < 80; ++i) {
        v3d_frame *f = v3d_frame_new(64, 64);
        assert(f && v3d_frame_set_workers(f, 2));
        assert(v3d_frame_render(f, s, &c, NULL));
        assert(v3d_frame_rgb(f)[3 * (32 * 64 + 32)] > 0);
        v3d_frame_free(f);
    }
    assert(v3d_last_error_code() == V3D_OK);
    assert(v3d_context_free(ctx));
    return 0;
}

int main(void) {
    v3d_context *ctx = v3d_context_new();
    assert(ctx);
#ifdef _WIN32
    HANDLE workers[3];
    for (int i = 0; i < 3; ++i) {
        workers[i] = CreateThread(NULL, 0, render_worker, ctx, 0, NULL);
        assert(workers[i]);
    }
    assert(WaitForMultipleObjects(3, workers, TRUE, INFINITE) == WAIT_OBJECT_0);
    for (int i = 0; i < 3; ++i) CloseHandle(workers[i]);
#else
    pthread_t workers[3];
    for (int i = 0; i < 3; ++i) assert(!pthread_create(&workers[i], NULL, render_worker, ctx));
    for (int i = 0; i < 3; ++i) assert(!pthread_join(workers[i], NULL));
#endif
    assert(v3d_last_error_code() == V3D_OK);
    assert(v3d_context_free(ctx));
    return 0;
}
