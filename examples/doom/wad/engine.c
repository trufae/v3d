// The pinned amalgamation keeps its game loop callbacks private. Build it
// here so all frontends can adapt local commands once per simulation tic.
#include "doom.c"

static void ground_strafe(ticcmd_t *cmd, const mobj_t *mo)
{
    // Only adapt the two keyboard speeds. Keep analog strafe input intact.
    const int input = abs(cmd->sidemove);
    if (input != sidemove[0] && input != sidemove[1])
        return;

    // P_MovePlayer adds 2048 units of 16.16 momentum per command unit.
    const int thrust = 2048;
    const int per_unit = 65536 / thrust;
    const int target = input == sidemove[0] ? 12 : 16;
    const int max_accel = 5 * per_unit / 2;

    // Project momentum onto the strafe axis before turning. Doom indexes
    // its sine table with the top 13 bits of a 32-bit yaw or 16-bit turn.
    const int heading = mo->angle >> (32 - 13);
    const int direction = cmd->sidemove < 0 ? -1 : 1;
    const fixed_t lateral = direction * (FixedMul(mo->momx, finesine[heading])
                                       - FixedMul(mo->momy, finecosine[heading]));
    const int needed = target * per_unit - lateral / thrust;

    // Accelerate by up to 2.5 map units per tic, without braking knockback.
    cmd->sidemove = needed > 0 ? direction * (needed < max_accel ? needed : max_accel) : 0;

    // Opposite turn and strafe keys rotate the desired tangent. Cancel the
    // outward component of the old momentum unless the player is using W/S.
    const int turn = direction * cmd->angleturn;
    if (!cmd->forwardmove && lateral > 0 && turn > 0 && turn <= angleturn[1]) {
        const int inward = FixedMul(lateral, finesine[turn >> (16 - 13)]) / thrust;
        cmd->forwardmove = inward < forwardmove[1] ? inward : forwardmove[1];
    }
}

static void run_local_tic(ticcmd_t *cmds, boolean *ingame)
{
    ticcmd_t *cmd = &cmds[consoleplayer];
    const player_t *player = &players[consoleplayer];
    const mobj_t *mo = player->mo;
    if (cmd->sidemove && !netgame && !demoplayback && !demorecording
        && gamestate == GS_LEVEL && player->playerstate == PST_LIVE
        && mo && mo->z <= mo->floorz && !mo->reactiontime)
        ground_strafe(cmd, mo);
    RunTic(cmds, ingame);
}

void v3d_doom_start(int argc, char **argv)
{
    doomgeneric_Create(argc, argv);
    if (!M_CheckParm("-turbo"))
        doom_loop_interface.RunTic = run_local_tic;
}
