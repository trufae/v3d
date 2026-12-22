#ifndef V3D_DOOM_HOST_H
#define V3D_DOOM_HOST_H

#include <string.h>

#include "doomgeneric.h"

// Implemented by the V host through @[export] functions.
int v3d_doom_make_dir(char *path);

void I_Quit(void);
void v3d_doom_on_quit(void (*callback)(void));

void v3d_doom_start(int argc, char **argv);

// CFabric imports functions but treats C globals as integer constants.
static inline uint32_t *v3d_doom_framebuffer(void) { return DG_ScreenBuffer; }

// Implemented in state.c, which reads the engine's globals for the v3d scene.
int v3d_doom_map_name(unsigned char *out, int capacity);
int v3d_doom_view(float *out);
int v3d_doom_level_time(void);
int v3d_doom_can_look(void);
int v3d_doom_can_pause(void);
void v3d_doom_mouse_turn(int delta);
void v3d_doom_jump(void);
int v3d_doom_sector_heights(float *out, int count);
int v3d_doom_sector_count(void);
int v3d_doom_things(float *out, int max_things, unsigned char *names);
void v3d_doom_player_sprites(float *out, unsigned char *names, int count);
void v3d_doom_hud(int *out);
void v3d_doom_status_bar(unsigned char *out);
int v3d_doom_show_engine_screen(void);

#endif
