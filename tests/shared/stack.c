#include <v3d.h>
#include <vit.h>
#include <vtk.h>
#include <assert.h>
#include <string.h>

static void paint(vtk_control *canvas, vtk_screen *screen, void *data) {
    vtk_rect area = vtk_control_content_rect(canvas);
    const vtk_image_draw_options options = {
        VTK_IMAGE_BLOCKS, VTK_IMAGE_TRUECOLOR, VTK_IMAGE_STRETCH, 15, 0
    };
    assert(vtk_screen_draw_image(screen, area, v3d_frame_rgb(data), 16 * 16 * 3,
                                 16, 16, VTK_IMAGE_RGB8, &options));
}

int main(void) {
    v3d_frame *frame = v3d_frame_new(16, 16);
    v3d_scene *scene = v3d_scene_new();
    v3d_camera camera = v3d_look_at((v3d_vec3){0, 0, 3}, (v3d_vec3){0});
    assert(frame && scene);
    assert(v3d_scene_add_box(scene, 1, (v3d_vec3){1, 1, 1}, (v3d_color){1, 0, 0}));
    assert(v3d_frame_render(frame, scene, &camera, NULL));

    char *text = vit_render(v3d_frame_rgb(frame), 16 * 16 * 3, 16, 16, VIT_BLOCKS, VIT_TRUECOLOR);
    const char *terminal = v3d_frame_stiv(frame, NULL, 16, 8, V3D_STIV_BLOCKS, false);
    assert(text && terminal && !strcmp(text, terminal));
    vit_free(text);

    vtk_app *app = vtk_app_new();
    assert(app && vtk_app_init(app, true));
    vtk_control *window = vtk_app_window(app, "V3D", 28, 12);
    assert(window && vtk_canvas(window, 16, 8, paint, frame));
    assert(vtk_app_step(app, 0));
    char snapshot[8192];
    assert(vtk_app_copy_snapshot(app, snapshot, sizeof snapshot) < sizeof snapshot);
    assert(strstr(snapshot, "▀"));
    assert(vtk_app_free(app));
    v3d_scene_free(scene);
    v3d_frame_free(frame);
    return 0;
}
