#include "v3d.h"

#include <stdio.h>

static bool save_ppm(const char *path, const v3d_frame *frame) {
    FILE *file = fopen(path, "wb");
    if (!file) return false;
    int w = v3d_frame_width(frame), h = v3d_frame_height(frame);
    size_t pixels = (size_t)w * h;
    bool ok = fprintf(file, "P6\n%d %d\n255\n", w, h) > 0 &&
              fwrite(v3d_frame_rgb(frame), 3, pixels, file) == pixels;
    return fclose(file) == 0 && ok;
}

static bool render(v3d_frame *frame, v3d_scene *scene) {
    const v3d_vec3 origin = {0, 0, 0}, unit = {1, 1, 1};
    const v3d_color floor_color = {0.19f, 0.23f, 0.3f};
    v3d_camera camera = v3d_look_at((v3d_vec3){3, 2, 5}, origin);
    camera.fov = 40;
    v3d_scene_set_background(scene, (v3d_color){0.025f, 0.05f, 0.1f});
    v3d_scene_add_directional_light(scene, (v3d_vec3){-1, 2, 1}, (v3d_color){1, 1, 1}, 1.6f);

    if (!v3d_scene_add_box(scene, 1, (v3d_vec3){2, 2, 2}, (v3d_color){0.03f, 0.45f, 1}) ||
        !v3d_scene_set_transform(scene, 1, (v3d_vec3){-0.7f, 0, 0}, origin, unit) ||
        !v3d_scene_add_box(scene, 2, unit, (v3d_color){1, 0.22f, 0.02f}) ||
        !v3d_scene_set_transform(scene, 2, (v3d_vec3){1.2f, -0.5f, 0.5f},
                                 (v3d_vec3){0, -0.4f, 0}, unit) ||
        !v3d_scene_add_box(scene, 3, (v3d_vec3){14, 0.2f, 14}, floor_color) ||
        !v3d_scene_set_transform(scene, 3, (v3d_vec3){0, -1.1f, 0}, origin, unit) ||
        !v3d_scene_set_material(scene, 3, floor_color, false, 0.4f))
        return false;

    const v3d_render_options options = {.exposure = 1, .shadows = true};
    return v3d_frame_render(frame, scene, &camera, &options);
}

int main(int argc, char **argv) {
    const char *path = argc > 1 ? argv[1] : "scene.ppm";
    v3d_frame *frame = v3d_frame_new(640, 480);
    v3d_scene *scene = v3d_scene_new();
    bool ok = frame && scene && render(frame, scene) && save_ppm(path, frame);
    v3d_scene_free(scene);
    v3d_frame_free(frame);
    if (!ok) fprintf(stderr, "Could not render or write %s\n", path);
    return ok ? 0 : 1;
}
