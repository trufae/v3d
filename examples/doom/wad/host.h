#ifndef V3D_DOOM_HOST_H
#define V3D_DOOM_HOST_H

#include <string.h>

#include "doomgeneric.h"

// Implemented by the V host through @[export] functions.
int v3d_doom_make_dir(char *path);

// Implemented in state.c, which reads the engine's globals for the v3d scene.
int v3d_doom_map_name(unsigned char *out, int capacity);
int v3d_doom_view(float *out);
int v3d_doom_sector_heights(float *out, int count);
int v3d_doom_sector_count(void);
int v3d_doom_things(float *out, int max_things, unsigned char *names, int name_size);
void v3d_doom_hud(int *out);

#endif
