//
// state.c bridges the Doom engine's runtime state to the V host.
//
// The engine headers are only included here, never in V's generated C, so the
// host gets plain float/int views of the player, sectors and HUD.
//

#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "d_event.h"
#include "doomstat.h"
#include "i_system.h"
#include "i_video.h"
#include "info.h"
#include "r_main.h"
#include "r_state.h"
#include "st_stuff.h"
#include "v_video.h"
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

void v3d_doom_on_quit(void (*callback)(void))
{
    extern int show_endoom;
    // Let the frontend restore the terminal when Doom quits.
    show_endoom = 0;
    I_AtExit(callback, false);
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

// v3d_doom_view returns x, y, eye height and yaw in map units and radians.
int v3d_doom_view(float *out)
{
    player_t *p;
    mobj_t *mo;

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
    return 1;
}

int v3d_doom_level_time(void)
{
    return leveltime;
}

int v3d_doom_can_look(void)
{
    player_t *p = &players[consoleplayer];
    return !v3d_doom_show_engine_screen() && !demoplayback
        && p->mo != NULL && p->playerstate == PST_LIVE;
}

int v3d_doom_can_pause(void)
{
    return !netgame;
}

void v3d_doom_mouse_turn(int delta)
{
    if (delta != 0 && v3d_doom_can_look()) {
        event_t event = { .type = ev_mouse, .data2 = delta };
        D_PostEvent(&event);
    }
}

#ifndef V3D_DOOM_NO_JUMP
void v3d_doom_jump(void)
{
    mobj_t *mo = players[consoleplayer].mo;

    // Vanilla demo and network tic commands have no jump input.
    if (netgame || demorecording || !v3d_doom_can_look() || mo->reactiontime
        || mo->z != mo->floorz || mo->momz != 0
        || mo->ceilingz <= mo->z + mo->height)
        return;

    // Doom's gravity takes one unit per tic, giving 55 units of rise with headroom.
    mo->momz = 10 * V3D_FIXED_ONE;
}
#endif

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

// Each thing has x, y, z, light, a mirror flag and an eight-byte WAD lump name.
int v3d_doom_things(float *out, int max_things, unsigned char *names)
{
    int sector_index;
    int count = 0;
    player_t *self;

    if (out == NULL || names == NULL || numsectors <= 0)
        return 0;
    self = &players[consoleplayer];
    for (sector_index = 0; sector_index < numsectors && count < max_things; sector_index++) {
        mobj_t *mo;

        for (mo = sectors[sector_index].thinglist; mo != NULL; mo = mo->snext) {
            spriteframe_t *sprframe;
            int lump_index;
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
            rot = sprframe->rotate ? rot & 7 : 0;
            lump_index = firstspritelump + sprframe->lump[rot];
            if (lump_index < firstspritelump || lump_index > lastspritelump)
                continue;
            out[count * 5] = v3d_fixed(mo->x);
            out[count * 5 + 1] = v3d_fixed(mo->y);
            out[count * 5 + 2] = v3d_fixed(mo->z);
            out[count * 5 + 3] = mo->frame & FF_FULLBRIGHT ? 255.0f
                : (mo->subsector != NULL && mo->subsector->sector != NULL
                    ? (float)mo->subsector->sector->lightlevel : 128.0f);
            out[count * 5 + 4] = sprframe->flip[rot] != 0;
            memcpy(names + count * 8, lumpinfo[lump_index].name, 8);
            count++;
        }
    }
    return count;
}

int v3d_doom_sector_count(void)
{
    return numsectors;
}

// Report the engine's first-person layers in draw order: weapon, then flash.
void v3d_doom_player_sprites(float *out, unsigned char *names, int count)
{
    player_t *p = &players[consoleplayer];
    int i, light;

    if (count > NUMPSPRITES)
        count = NUMPSPRITES;
    memset(names, 0, (size_t)count * 8);
    if (p->mo == NULL || p->mo->subsector == NULL)
        return;
    light = p->mo->subsector->sector->lightlevel + p->extralight * 16;
    for (i = 0; i < count; i++) {
        pspdef_t *psp = &p->psprites[i];
        spritedef_t *sprite;
        spriteframe_t *frame;
        int lump;

        if (psp->state == NULL || (unsigned)psp->state->sprite >= (unsigned)numsprites)
            continue;
        sprite = &sprites[psp->state->sprite];
        if ((psp->state->frame & FF_FRAMEMASK) >= sprite->numframes)
            continue;
        frame = &sprite->spriteframes[psp->state->frame & FF_FRAMEMASK];
        lump = firstspritelump + frame->lump[0];
        if (lump < firstspritelump || lump > lastspritelump)
            continue;
        out[i * 4] = v3d_fixed(psp->sx);
        out[i * 4 + 1] = v3d_fixed(psp->sy);
        out[i * 4 + 2] = psp->state->frame & FF_FULLBRIGHT || p->fixedcolormap
            ? 255.0f : (float)light;
        out[i * 4 + 3] = frame->flip[0] != 0;
        memcpy(names + i * 8, lumpinfo[lump].name, 8);
    }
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

// Draw with the engine's own status-bar widgets and WAD patches onto a scratch
// screen. ST_refreshBackground calls V_RestoreBuffer, which uses I_VideoBuffer.
void v3d_doom_status_bar(unsigned char *out)
{
    static unsigned char scratch[SCREENWIDTH * SCREENHEIGHT];
    unsigned char *screen = I_VideoBuffer;

    I_VideoBuffer = scratch;
    V_UseBuffer(scratch);
    ST_Drawer(false, true);
    I_VideoBuffer = screen;
    V_RestoreBuffer();
    memcpy(out, scratch + ST_Y * SCREENWIDTH, ST_WIDTH * ST_HEIGHT);
}

int v3d_doom_show_engine_screen(void)
{
    return gamestate != GS_LEVEL || automapactive || menuactive || paused;
}
