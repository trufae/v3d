//
// state.c bridges the Doom engine's runtime state to the V host.
//
// The engine headers are only included here, never in V's generated C, so the
// host gets plain float/int views of the player, sectors and HUD.
//

#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "doomstat.h"
#include "info.h"
#include "r_main.h"
#include "r_state.h"
#include "w_wad.h"

#include "host.h"

// The engine requires these platform hooks; the v3d host only needs the directory one.
int DG_MakeDirectory(const char *path)
{
    return v3d_doom_make_dir((char *)path);
}

void DG_SetWindowTitle(const char *title)
{
    (void)title;
}

// fixed_t is 16.16 unless the engine is rebuilt with a different FRACBITS.
#define V3D_FIXED_SHIFT 16
#define V3D_FIXED_ONE (1 << V3D_FIXED_SHIFT)

static float v3d_fixed(fixed_t value)
{
    return (float)value / (float)V3D_FIXED_ONE;
}

// v3d_doom_map_name writes the lump name of the loaded map, for example E1M1.
int v3d_doom_map_name(unsigned char *out, int capacity)
{
    char name[16];

    if (out == NULL || capacity < 9)
        return 0;
    if (gamemode == commercial)
        snprintf(name, sizeof(name), "MAP%02d", gamemap);
    else
        snprintf(name, sizeof(name), "E%dM%d", gameepisode, gamemap);
    if (strlen(name) >= (size_t)capacity)
        return 0;
    strcpy((char *)out, name);
    return 1;
}

// v3d_doom_view returns x, y, eye height, yaw and pitch in map units and radians.
// It also reports the player's floor and ceiling so the host can place the eye.
int v3d_doom_view(float *out)
{
    player_t *p;
    mobj_t *mo;
    sector_t *sector;

    if (out == NULL || numsectors <= 0)
        return 0;
    p = &players[consoleplayer];
    mo = p->mo;
    if (mo == NULL)
        return 0;

    out[0] = v3d_fixed(mo->x);
    out[1] = v3d_fixed(mo->y);
    out[2] = p->viewz != 0 ? v3d_fixed(p->viewz)
                           : v3d_fixed(mo->z) + v3d_fixed(p->viewheight);
    // Doom angles are full turns over the unsigned 32-bit range.
    out[3] = (float)((double)mo->angle * 6.28318530717958647692 / 4294967296.0);
    out[4] = 0.0f;
    sector = mo->subsector != NULL ? mo->subsector->sector : NULL;
    out[5] = sector != NULL ? v3d_fixed(sector->floorheight) : 0.0f;
    out[6] = sector != NULL ? v3d_fixed(sector->ceilingheight) : 0.0f;
    return 1;
}

// v3d_doom_sector_heights writes floor, ceiling and light for every sector.
// Each sector takes three floats; out must hold three times the requested count.
int v3d_doom_sector_heights(float *out, int count)
{
    int i;
    int written = 0;

    if (out == NULL || count <= 0)
        return 0;
    if (count > numsectors)
        count = numsectors;
    for (i = 0; i < count; i++) {
        out[i * 3] = v3d_fixed(sectors[i].floorheight);
        out[i * 3 + 1] = v3d_fixed(sectors[i].ceilingheight);
        out[i * 3 + 2] = (float)sectors[i].lightlevel;
        written++;
    }
    return written;
}

// v3d_doom_things writes x, y, z and light for every map thing, plus the sprite
// lump name that the current view angle selects. It returns the number written.
int v3d_doom_things(float *out, int max_things, unsigned char *names, int name_size)
{
    int sector_index;
    int count = 0;
    player_t *self;

    if (out == NULL || names == NULL || name_size < 6 || numsectors <= 0)
        return 0;
    self = &players[consoleplayer];
    for (sector_index = 0; sector_index < numsectors && count < max_things; sector_index++) {
        mobj_t *mo;

        for (mo = sectors[sector_index].thinglist; mo != NULL; mo = mo->snext) {
            spriteframe_t *sprframe;
            short lump_index;
            angle_t ang;
            unsigned rot;

            if (count >= max_things)
                break;
            if (mo == self->mo)
                continue;
            if (mo->flags & MF_NOSECTOR)
                continue;
            if (mo->sprite < 0 || mo->sprite >= numsprites)
                continue;
            if ((int)(mo->frame & FF_FRAMEMASK) >= sprites[mo->sprite].numframes)
                continue;
            ang = self->mo != NULL
                      ? R_PointToAngle2(self->mo->x, self->mo->y, mo->x, mo->y)
                      : 0;
            rot = (ang - mo->angle + (unsigned)(ANG45 / 2) * 9) >> 29;
            sprframe = &sprites[mo->sprite].spriteframes[mo->frame & FF_FRAMEMASK];
            // Mirrored rotations share one lump, so use the name the engine resolved.
            // Sprite frames store lump indices relative to the first sprite lump.
            lump_index = sprframe->lump[sprframe->rotate ? (rot & 7) : 0] + firstspritelump;
            out[count * 4] = v3d_fixed(mo->x);
            out[count * 4 + 1] = v3d_fixed(mo->y);
            out[count * 4 + 2] = v3d_fixed(mo->z);
            out[count * 4 + 3] = (float)(mo->subsector != NULL && mo->subsector->sector != NULL
                                             ? mo->subsector->sector->lightlevel
                                             : 128);
            memset(names + count * name_size, 0, (size_t)name_size);
            strncpy((char *)(names + count * name_size), lumpinfo[lump_index].name,
                    (size_t)name_size - 1);
            count++;
        }
    }
    return count;
}

int v3d_doom_sector_count(void)
{
    return numsectors;
}

// v3d_doom_hud fills health, armor, ready weapon and the six key cards.
void v3d_doom_hud(int *out)
{
    player_t *p;

    if (out == NULL || numsectors <= 0)
        return;
    p = &players[consoleplayer];
    out[0] = p->health;
    out[1] = p->armorpoints;
    out[2] = (int)p->readyweapon;
    out[3] = p->ammo[0];
    out[4] = p->ammo[1];
    out[5] = p->ammo[2];
    out[6] = p->ammo[3];
    out[7] = p->cards[0] != 0;
    out[8] = p->cards[1] != 0;
    out[9] = p->cards[2] != 0;
    out[10] = p->cards[3] != 0;
    out[11] = p->cards[4] != 0;
    out[12] = p->cards[5] != 0;
}
