// SPDX-License-Identifier: GPL-3.0-only
// CS2 Smoke AMXX CS 1.6 v1.23b by skuny. Released under GNU GPLv3.
/* Responsive Smoke V23 Prototype for Counter-Strike 1.6 / GoldSrc.
 * Server-side stock-client smoke visuals, retained from the approved V23b
 * prototype. This is a custom approximation, not Source 2 volumetrics.
 * Includes animated smoke, localized game-shot masks and refill, permanent
 * or temporary game-HE dispersion, shared cloud rendering and round limits.
 * All plugin admin commands and registered CVars use ADMIN_RCON protection.
 * Requirements: AMXX Engine, Fakemeta, Cstrike, HamSandwich.
 * See README.md and CVARS.md for deployment and settings.
 */

#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <engine>
#include <cstrike>
#include <hamsandwich>
#pragma tabsize 0
#if !defined CSI_SMOKEGRENADE
#define CSI_SMOKEGRENADE CSW_SMOKEGRENADE
#endif

#if !defined FTRACE_BULLET
#define FTRACE_BULLET (1 << 16)
#endif
#if !defined CONTENTS_SOLID
#define CONTENTS_SOLID -2
#endif

#define PLUGIN_VERSION "1.23b"

new const g_sprite[] = "sprites/responsive_smoke_v22a_dynamic.spr";
new const g_outerSprite[] = "sprites/responsive_smoke_v22a_dynamic.spr";
new const g_organicSprite[] = "sprites/responsive_smoke_v22a_dynamic.spr";
new const g_sliceSprite[]="sprites/responsive_smoke_v18a_slices.spr";
new g_sliceModel,g_cvarSlices,g_sliceAccepted,g_sliceRejected,g_slicePackets,g_sliceHidden;
new g_organicModelIndex,g_cvarOrganicExterior,g_cvarDynamicPuffs,g_cvarUniformTint;
new const g_insideCoreSprite[] = "sprites/responsive_smoke_v22d_small.spr";
new const g_insideOuterSprite[] = "sprites/responsive_smoke_v22d_small.spr";
new const g_midCoreSprite[] = "sprites/responsive_smoke_v22d_mid.spr";
new const g_midOuterSprite[] = "sprites/responsive_smoke_v22d_mid.spr";
new g_midCoreIndex,g_midOuterIndex,g_insideMidPackets;
new const g_exteriorMaskSprite[]="sprites/responsive_smoke_v22n_exterior.spr";
new g_exteriorMaskIndex,g_pulseMaskIndex,g_pulseEnabled;
new g_fineModel,g_fineEnabled;new const g_fineFrames[289]={0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,0,0,2,
    3,4,5,6,7,8,0,0,0,0,0,0,0,0,9,10,11,12,13,14,15,16,17,18,
    19,0,0,0,0,0,20,21,22,23,24,25,26,27,28,29,30,31,32,0,0,0,0,33,
    34,35,36,37,38,39,40,41,42,43,44,45,0,0,0,46,47,48,49,50,51,52,53,54,
    55,56,57,58,59,60,0,0,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,0,
    0,76,77,78,79,80,81,82,83,84,85,86,87,88,89,90,0,91,92,93,94,95,96,97,
    98,99,100,101,102,103,104,105,106,107,0,108,109,110,111,112,113,114,115,116,117,118,119,120,
    121,122,0,0,123,124,125,126,127,128,129,130,131,132,133,134,135,136,137,0,0,138,139,140,
    141,142,143,144,145,146,147,148,149,150,151,152,0,0,0,153,154,155,156,157,158,159,160,161,
    162,163,164,165,0,0,0,0,166,167,168,169,170,171,172,173,174,175,176,177,178,0,0,0,
    0,0,179,180,181,182,183,184,185,186,187,188,189,0,0,0,0,0,0,0,0,190,191,192,
    193,194,195,196,0,0,0,0,0,0,0,0,0,0,0,0,0,197,0,0,0,0,0,0,
    0,0};
new const Float:g_midMaskCore[4]={1.799875,3.108875,4.090625,5.072375};
new const Float:g_baseMaskCore[4]={3.025,5.225,6.875,8.525};
new g_coreModelIndex,g_outerModelIndex,g_insideCoreIndex,g_insideOuterIndex,g_insideAtlasPackets,g_insideAlignFallback,g_insideDepthFallback,g_insideNextSmall;
new const Float:g_smallMaskCore[4]={1.05875,1.82875,2.40625,2.98375};
new const Float:g_smallMaskOuter[4]={3.15,4.83,6.09,7.35};
new const g_classname[] = "smoke_puff_cs2";

const MAX_CLOUDS = 32;
const SLICE_COUNT=3;
new g_sliceEnt[MAX_CLOUDS][SLICE_COUNT];
new Float:g_slicePos[MAX_CLOUDS][SLICE_COUNT][3],Float:g_sliceScale[MAX_CLOUDS][SLICE_COUNT],Float:g_sliceHurt[MAX_CLOUDS];
new Float:g_sliceCheck[33][MAX_CLOUDS];
new bool:g_sliceEnabled[33][MAX_CLOUDS];
const MAX_PUFFS = 64;
const MAX_VISITED = 640;

// Flood fill grid: cell coords -GRID_K..GRID_K on every axis.
const GRID_K = 6;
const GRID_D = 13;
const GRID_VIS = 2197;

const TASK_TICK = 91731;
const Float:TICK_INTERVAL = 0.1;
const Float:FADE_TIME = 2.0;
const Float:HE_HOLD = 0.5;
const Float:HE_RECOVER = 2.2;
const Float:HOLE_RIM = 0.55;    // soft rim width as a fraction of the hole core
const Float:GROW_MIN = 0.35;    // first scale factor of a new cell
const Float:GROW_MIN_ALPHA = 0.55;

// Cloud data.
new g_puffEnt[MAX_CLOUDS][MAX_PUFFS];
new Float:g_puffPos[MAX_CLOUDS][MAX_PUFFS][3];    // sprite centre (used by bullet tests)
new Float:g_puffStart[MAX_CLOUDS][MAX_PUFFS];     // time when this cell starts to grow
new bool:g_puffSeed[MAX_CLOUDS][MAX_PUFFS];
new Float:g_puffGrow[MAX_CLOUDS][MAX_PUFFS];      // grow duration
new Float:g_puffScale[MAX_CLOUDS][MAX_PUFFS];     // final sprite scale
new Float:g_puffBaseAlpha[MAX_CLOUDS][MAX_PUFFS];
new Float:g_puffEnd[MAX_CLOUDS][MAX_PUFFS];
new Float:g_puffLum[MAX_CLOUDS][MAX_PUFFS];
new bool:g_puffBlendOuter[MAX_CLOUDS][MAX_PUFFS];
new bool:g_puffRimTier[MAX_CLOUDS][MAX_PUFFS];
new g_puffToneLevel[MAX_CLOUDS][MAX_PUFFS];
new Float:g_puffPhase[MAX_CLOUDS][MAX_PUFFS];
new Float:g_puffLastAmt[MAX_CLOUDS][MAX_PUFFS];
new Float:g_puffLastScale[MAX_CLOUDS][MAX_PUFFS];
// Per-cell damage state (bullets and HE).
new Float:g_puffHitAt[MAX_CLOUDS][MAX_PUFFS];     // -100 = never hit
new Float:g_puffHitDepth[MAX_CLOUDS][MAX_PUFFS];  // 0..1 amount of density erased
new Float:g_puffHitDelay[MAX_CLOUDS][MAX_PUFFS];  // seconds fully erased before refill
new Float:g_puffHitHeal[MAX_CLOUDS][MAX_PUFFS];   // seconds to refill to full
new g_puffCount[MAX_CLOUDS];
new bool:g_cloudAlive[MAX_CLOUDS];
new Float:g_cloudEnd[MAX_CLOUDS],Float:g_cloudMatureAt[MAX_CLOUDS],Float:g_sourceEnd[MAX_CLOUDS];
new Float:g_sourceBase[MAX_CLOUDS][3];
new g_pruneCursor[MAX_CLOUDS];
new g_statsShared,g_statsPruned,g_statsBudgetEmpty,g_statsLogicalLimit,g_statsPeakPuffs,g_statsPeakLogical;
new g_cvarRoundOnce,g_roundBlocked,g_cvarProfile,g_cvarViewCap;
new g_viewEpoch[33],g_viewAllowed[33][2048],g_viewVisible[33];
new Float:g_viewNext[33],Float:g_viewCheckTime[33],Float:g_viewEye[33][3];
new g_profViewBuilds,g_profViewCandidates,g_profViewOmitted,g_profUngrownOmitted,g_profViewPeak;
const VIEW_BUCKETS=32;
const VIEW_LIST=192;
new g_profPackCalls,g_profPackCandidates,g_profTickPuffs,g_profShareChecks,g_profShareTraces,g_profSpawnCandidates;
new bool:g_roundAcquired[33],bool:g_roundUsed[33];
new Float:g_roundNotice[33];
const TASK_CARRIED=91733;
new Float:g_cloudCenter[MAX_CLOUDS][3];
new Float:g_cloudRadius[MAX_CLOUDS];

// Flood fill scratch space.
new g_qx[MAX_VISITED], g_qy[MAX_VISITED], g_qz[MAX_VISITED];
new Float:g_qd[MAX_VISITED];
new g_pick[MAX_VISITED],g_qparent[MAX_VISITED],g_qpath[MAX_VISITED];
new bool:g_qselected[MAX_VISITED];
new bool:g_vis[GRID_VIS];

new bool:g_taskActive = false;
new g_tickCount = 0;

new g_createSmokeEvent = 0;
new g_exploEvent = 0;

new g_cvarEnabled;
new g_cvarRadius;
new g_cvarLifetime;
new g_cvarPuffs;
new g_cvarSize;
new g_cvarCell;
new g_cvarExpandTime;
new g_cvarHoleRadius;
new g_cvarHoleStrength;
new g_cvarHoleLifetime;
new g_cvarHoleRecovery;
new g_cvarHeRadius;
new g_cvarHeStrength,g_cvarHeEnabled,g_cvarHePersistent,g_cvarHeCentral,g_cvarShareOverlap;
new g_cvarDrift;
new g_cvarMaxClouds;
new g_cvarQuality;
new g_cvarDebug, g_cvarBudget;
new g_cvarWallClip,g_cvarWallMargin,g_cvarHeight,g_cvarSettle,g_cvarSettleTimeout;
const TASK_SETTLE=91732;
new bool:g_settleActive[64],bool:g_settleTask=false,bool:g_replayVanilla=false;
new g_settleEnt[64],g_settleReserve[64],g_settleFlags[64],g_settleB1[64],g_settleI1[64];
new Float:g_settleF1[64],Float:g_settleF2[64],Float:g_settleAngles[64][3];
new Float:g_settleNextLog[64];
new Float:g_settleStart[64],Float:g_settleStill[64],Float:g_settleLast[64][3];
new g_settleQueued,g_settleDone,g_settleFallback;
new g_wallProbes,g_wallTrimmed,g_wallNudges,g_wallSkipped;
const MAX_WALL_REPROBES=16;
new g_shooter, g_shotTraces, g_visualAttackSerial;
new Float:g_eye[3];
new Float:g_managedUntil[64];
new Float:g_managedOrigin[64][3];
new bool:g_managedOk[64];
new g_traceHandle;
new g_statsShots, g_statsCells, g_statsFallback;
const MAX_RAYS=640;
new g_rayCursor, g_raySerial;
new Float:g_rayA[MAX_RAYS][3],Float:g_rayB[MAX_RAYS][3];
new Float:g_rayStart[MAX_RAYS],Float:g_rayHold[MAX_RAYS],Float:g_rayRecover[MAX_RAYS],Float:g_rayRadius[MAX_RAYS];
new g_rayID[MAX_RAYS]; new g_visualAttackID[MAX_RAYS];
const Float:REPLACE_FADE=0.10;
const HISTORY_SLOTS=9;
new bool:g_histAny[MAX_CLOUDS];
new g_histRay[MAX_CLOUDS][HISTORY_SLOTS],g_histID[MAX_CLOUDS][HISTORY_SLOTS];
new g_pendingRay[MAX_CLOUDS][HISTORY_SLOTS],g_pendingID[MAX_CLOUDS][HISTORY_SLOTS];
new Float:g_histBoost[MAX_CLOUDS][HISTORY_SLOTS],Float:g_evictStart[MAX_CLOUDS][HISTORY_SLOTS];
new Float:g_visualEase[MAX_CLOUDS][HISTORY_SLOTS][3],Float:g_visualEaseAt[MAX_CLOUDS][HISTORY_SLOTS];
new g_statsReplace,g_statsOverlap;
new g_cvarFirstGround,g_firstGroundStops;
new bool:g_groundLatch[64];
new Float:g_edgeStill[64],Float:g_edgeNext[64];
new Float:g_groundLatchPos[64][3],Float:g_groundLatchZ[64];
new g_entSlot[2048],g_entPuff[2048]; new bool:g_heFxTriggered[2048];

new const g_maskGrid[4]={5,11,11,7};
new const Float:g_maskStep[4]={30.0,12.0,12.0,20.0};
new const g_maskFrame[4][169]={
{0,0,6,0,0,0,7,8,9,0,10,11,12,13,14,0,15,16,17,0,0,0,18,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
{0,0,0,19,20,21,22,23,0,0,0,0,0,24,25,26,27,28,29,30,0,0,0,31,
    32,33,34,35,36,37,38,39,0,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,
    55,56,57,58,59,60,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,
    79,80,81,82,83,84,85,86,87,88,89,90,91,92,93,94,0,95,96,97,98,99,100,101,
    102,103,0,0,0,104,105,106,107,108,109,110,0,0,0,0,0,111,112,113,114,115,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0},
{0,0,0,116,117,118,119,120,0,0,0,0,0,121,122,123,124,125,126,127,0,0,0,128,
    129,130,131,132,133,134,135,136,0,137,138,139,140,141,142,143,144,145,146,147,148,149,150,151,
    152,153,154,155,156,157,158,159,160,161,162,163,164,165,166,167,168,169,170,171,172,173,174,175,
    176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,0,192,193,194,195,196,197,198,
    199,200,0,0,0,201,202,203,204,205,206,207,0,0,0,0,0,208,209,210,211,212,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0},
{0,0,213,214,215,0,0,0,216,217,218,219,220,0,221,222,223,224,225,226,227,228,229,230,231,232,233,234,235,236,237,238,239,240,241,0,242,243,244,245,246,0,0,0,247,248,249,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0}
};
new g_cvarMask,g_statsPackMask,g_cvarBullets;
new g_cvarInsideMask,g_insideMaskTick[33][MAX_CLOUDS],Float:g_insideMaskVal[33][MAX_CLOUDS];
new g_insideMaskScaled,g_insideMaskClosed,g_edgeMaskScaled,g_outsideMaskScaled,g_closeMaskCapped,g_closeMaskUncut,g_cvarCorePuffs,g_statsCorePuffs;
new g_cvarWallStrip,g_statsWallStrip,g_cvarFloorTier,g_statsFloorLift,g_statsFloorContact;
new g_cvarOuterSprite,g_statsOuterSprite,g_cvarMatureBlend,g_statsMatureBlend,g_cvarUpperOuter,g_cvarWallJoin;
new Float:g_hostViewTime[33];
new Float:g_hostFwd[33][3],Float:g_hostRight[33][3],Float:g_hostUp[33][3],Float:g_hostEye[33][3];
new const Float:g_atlasFeatherRadius[4]={7.5,11.5,14.5,17.5};
new const g_guns[][] = {
 "weapon_p228","weapon_scout","weapon_xm1014","weapon_mac10","weapon_aug",
 "weapon_elite","weapon_fiveseven","weapon_ump45","weapon_sg550","weapon_galil",
 "weapon_famas","weapon_usp","weapon_glock18","weapon_awp","weapon_mp5navy",
 "weapon_m249","weapon_m3","weapon_m4a1","weapon_tmp","weapon_g3sg1",
 "weapon_deagle","weapon_sg552","weapon_ak47","weapon_p90"
};

public plugin_precache()
{
	g_createSmokeEvent = engfunc(EngFunc_PrecacheEvent, 1, "events/createsmoke.sc");
	g_exploEvent = engfunc(EngFunc_PrecacheEvent, 1, "events/createexplo.sc");
	g_coreModelIndex=precache_model(g_sprite);
    g_outerModelIndex=g_coreModelIndex;
    g_organicModelIndex=g_coreModelIndex;
    g_sliceModel=precache_model(g_sliceSprite);
    g_insideCoreIndex=precache_model(g_insideCoreSprite);
    g_insideOuterIndex=g_insideCoreIndex;
    g_midCoreIndex=precache_model(g_midCoreSprite);
    g_midOuterIndex=g_midCoreIndex;
    g_exteriorMaskIndex=precache_model(g_exteriorMaskSprite);
    g_pulseMaskIndex=precache_model("sprites/responsive_smoke_v22u_pulse.spr");
 g_fineModel=precache_model("sprites/responsive_smoke_v23b_close.spr");
}

public plugin_init()
{
	register_plugin("CS2 Smoke AMXX CS 1.6", PLUGIN_VERSION, "skuny");

	g_cvarEnabled = register_cvar("amx_smoke_enable", "1", FCVAR_PROTECTED);
	g_cvarRadius = register_cvar("amx_smoke_radius", "176", FCVAR_PROTECTED);
	g_cvarLifetime = register_cvar("amx_smoke_duration", "21", FCVAR_PROTECTED);
	g_cvarPuffs = register_cvar("amx_smoke_puffs_per_cloud", "64", FCVAR_PROTECTED);
 g_cvarBudget = register_cvar("amx_smoke_global_budget", "144", FCVAR_PROTECTED);
 g_cvarMask = register_cvar("amx_smoke_mask", "1", FCVAR_PROTECTED);
 g_cvarBullets=register_cvar("amx_smoke_bullets","1",FCVAR_PROTECTED);
 g_cvarWallClip=register_cvar("amx_smoke_wallclip", "1", FCVAR_PROTECTED);
 g_cvarWallMargin=register_cvar("amx_smoke_wall_margin", "2", FCVAR_PROTECTED);
 g_cvarHeight=register_cvar("amx_smoke_height", "144", FCVAR_PROTECTED);
 g_cvarSettle=register_cvar("amx_smoke_settle", "1", FCVAR_PROTECTED);
 g_cvarSettleTimeout=register_cvar("amx_smoke_settle_timeout", "5", FCVAR_PROTECTED);
	g_cvarSize = register_cvar("amx_smoke_size", "103", FCVAR_PROTECTED);
	g_cvarCell = register_cvar("amx_smoke_cell", "46", FCVAR_PROTECTED);
	g_cvarExpandTime = register_cvar("amx_smoke_expand_time", "1.45", FCVAR_PROTECTED);
	g_cvarHoleRadius = register_cvar("amx_smoke_hole_radius", "9", FCVAR_PROTECTED);
	g_cvarHoleStrength = register_cvar("amx_smoke_hole_strength", "1", FCVAR_PROTECTED);
	g_cvarHoleLifetime = register_cvar("amx_smoke_hole_hold", "0.45", FCVAR_PROTECTED);
	g_cvarHoleRecovery = register_cvar("amx_smoke_hole_refill", "0.95", FCVAR_PROTECTED);
	g_cvarHeRadius = register_cvar("amx_smoke_he_radius", "125", FCVAR_PROTECTED);
	g_cvarHeStrength = register_cvar("amx_smoke_he_strength", "1", FCVAR_PROTECTED);
 g_cvarHeEnabled=register_cvar("amx_smoke_he_disperse", "1", FCVAR_PROTECTED);
 g_cvarHePersistent=register_cvar("amx_smoke_he_permanent", "1", FCVAR_PROTECTED);
 g_cvarHeCentral=register_cvar("amx_smoke_he_center_clear", "1", FCVAR_PROTECTED);
 g_cvarShareOverlap=register_cvar("amx_smoke_overlap", "1", FCVAR_PROTECTED);
	g_cvarDrift = register_cvar("amx_smoke_drift", "0", FCVAR_PROTECTED);
	g_cvarMaxClouds = register_cvar("amx_smoke_max_clouds", "32", FCVAR_PROTECTED);
	g_cvarQuality = register_cvar("amx_smoke_quality", "1.0", FCVAR_PROTECTED);
	g_cvarDebug = register_cvar("amx_smoke_debug", "0", FCVAR_PROTECTED);

	for (new i = 0; i < sizeof g_guns; i++) {
 RegisterHam(Ham_Weapon_PrimaryAttack,g_guns[i],"attack_pre",0);
 RegisterHam(Ham_Weapon_PrimaryAttack,g_guns[i],"attack_post",1);
 }
 g_traceHandle=create_tr2();
 register_concmd("amx_smoke_stats","cmd_stats",ADMIN_RCON);
 register_concmd("amx_smoke_set","cmd_smoke_set",ADMIN_RCON,"<amx_smoke_cvar> [value]");
 register_forward(FM_AddToFullPack,"smoke_pack_visibility",0);
 register_forward(FM_AddToFullPack,"pack_mask",1);
 g_cvarViewCap=register_cvar("amx_smoke_view_cap", "72", FCVAR_PROTECTED);
 g_cvarRoundOnce=register_cvar("amx_smoke_buy_limit", "1", FCVAR_PROTECTED);
 g_cvarProfile=register_cvar("amx_smoke_profile", "0", FCVAR_PROTECTED);
 register_concmd("amx_smoke_prof_reset","cmd_prof_reset",ADMIN_RCON);
 RegisterHam(Ham_AddPlayerItem,"player","round_smoke_add_pre",0);
 RegisterHam(Ham_AddPlayerItem,"player","round_smoke_add_post",1);
 RegisterHam(Ham_Weapon_PrimaryAttack,"weapon_smokegrenade","round_smoke_attack_pre",0);
 register_forward(FM_SetModel,"round_smoke_setmodel",1);
 RegisterHam(Ham_Think,"grenade","smoke_he_think",0);
 register_clcmd("sgren","round_smoke_buy_cmd");
 register_clcmd("smokegrenade","round_smoke_buy_cmd");
 register_clcmd("buy","round_smoke_buy_cmd"); register_clcmd("menuselect","round_smoke_menu_cmd");
 g_cvarInsideMask=register_cvar("amx_smoke_inside_mask", "1", FCVAR_PROTECTED);
 g_pulseEnabled=register_cvar("amx_smoke_visual_pulse", "1", FCVAR_PROTECTED);
 g_fineEnabled=register_cvar("amx_smoke_close_fine", "1", FCVAR_PROTECTED);
 g_cvarCorePuffs=register_cvar("amx_smoke_core_puffs", "1", FCVAR_PROTECTED);
 g_cvarWallStrip=register_cvar("amx_smoke_wall_strip", "1", FCVAR_PROTECTED);
 g_cvarFloorTier=register_cvar("amx_smoke_floor_tier", "1", FCVAR_PROTECTED);
 g_cvarOuterSprite=register_cvar("amx_smoke_outer_sprite", "1", FCVAR_PROTECTED);
 g_cvarMatureBlend=register_cvar("amx_smoke_mature_blend", "1", FCVAR_PROTECTED);
 g_cvarUpperOuter=register_cvar("amx_smoke_upper_outer", "1", FCVAR_PROTECTED);
 g_cvarWallJoin=register_cvar("amx_smoke_wall_join", "1", FCVAR_PROTECTED);
 g_cvarOrganicExterior=register_cvar("amx_smoke_organic_exterior", "1", FCVAR_PROTECTED);
 g_cvarDynamicPuffs=register_cvar("amx_smoke_dynamic_puffs", "1", FCVAR_PROTECTED);
 g_cvarUniformTint=register_cvar("amx_smoke_uniform_tint", "1", FCVAR_PROTECTED);
 g_cvarSlices=register_cvar("amx_smoke_exterior_slices", "0", FCVAR_PROTECTED);
 g_cvarFirstGround=register_cvar("amx_smoke_first_ground", "1", FCVAR_PROTECTED);
 register_forward(FM_Touch,"ground_touch",0);
 register_forward(FM_StartFrame,"ground_frame",0);
 register_forward(FM_PlaybackEvent, "ev_playback", 0); register_forward(FM_EmitSound,"smoke_he_sound",0);
	register_forward(FM_TraceLine, "traceline_post", 1);
	register_event("HLTV", "event_round_start", "a", "1=0", "2=0");

	register_concmd("amx_smoke", "cmd_smoke", ADMIN_RCON, "<x> <y> <z> [radius]");
	register_concmd("amx_smoke_cut", "cmd_smoke_cut", ADMIN_RCON, "<x1> <y1> <z1> <x2> <y2> <z2>");
	register_concmd("amx_smoke_here", "cmd_smoke_here", ADMIN_RCON, "[dist]");

	if (get_pcvar_num(g_cvarDebug))
		log_amx("smoke events: create %d explo %d", g_createSmokeEvent, g_exploEvent);
}

stock smoke_budget()
{
    new Float:q=get_pcvar_float(g_cvarQuality);if(q<=0.0)q=1.0;
    return clamp(floatround(get_pcvar_float(g_cvarPuffs)*q),16,MAX_PUFFS);
}
stock pending_count(&count,&reserved)
{
    count=0;reserved=0;
    for(new i=0;i<sizeof g_settleActive;i++)if(g_settleActive[i]){count++;reserved+=g_settleReserve[i];}
}
/* Reserve a logical slot, not 56 physical sprites. Actual allocations share
   the hard global cap and may lower fidelity under extreme disjoint load. */
stock bool:reserve_possible(budget)
{
    new count,reserved,active=0;pending_count(count,reserved);
    for(new i=0;i<MAX_CLOUDS;i++)if(g_cloudAlive[i])active++;
    return budget>0&&active+count<clamp(get_pcvar_num(g_cvarMaxClouds),1,MAX_CLOUDS);
}
stock bool:round_smoke_weapon(w)
{
    if(w<=0||!pev_valid(w))return false;
    new cls[32];pev(w,pev_classname,cls,charsmax(cls));return equal(cls,"weapon_smokegrenade");
}
stock round_smoke_notice(id)
{
    // Silent stock-style restriction; no custom center or chat text.
    if(id>=1&&id<=32)g_roundBlocked++;
}
stock bool:round_smoke_owned(id)
{
    return id>=1&&id<=32&&is_user_connected(id)&&(g_roundAcquired[id]||g_roundUsed[id]||user_has_weapon(id,CSW_SMOKEGRENADE));
}
public round_smoke_buy_cmd(id)
{
    if(!get_pcvar_num(g_cvarRoundOnce)||!is_user_alive(id))return PLUGIN_CONTINUE;
    new cmd[24],arg[24];read_argv(0,cmd,charsmax(cmd));read_argv(1,arg,charsmax(arg));
    if(equal(cmd,"buy")&&!equali(arg,"sgren")&&!equali(arg,"smokegrenade"))return PLUGIN_CONTINUE;
    if(round_smoke_owned(id)){round_smoke_notice(id);return PLUGIN_HANDLED;}
    return PLUGIN_CONTINUE;
}
// Stock CS 1.6 equipment menu (m_iMenu=10), item 5 is smoke.
// The local AMXX gamedata records m_iMenu at Windows byte 820 / Linux 840.
public round_smoke_menu_cmd(id)
{
    if(!get_pcvar_num(g_cvarRoundOnce)||!is_user_alive(id)||!round_smoke_owned(id))return PLUGIN_CONTINUE;
    new arg[12];read_argv(1,arg,charsmax(arg));
    if(equal(arg,"5")&&get_pdata_int(id,205,5)==10){round_smoke_notice(id);return PLUGIN_HANDLED;}
    return PLUGIN_CONTINUE;
}
// AMXX cstrike forwards are optional on engines where buy hooks are unavailable.
public CS_OnBuyAttempt(id,item)
{
    if(item==CSI_SMOKEGRENADE&&get_pcvar_num(g_cvarRoundOnce)&&round_smoke_owned(id)){round_smoke_notice(id);return PLUGIN_HANDLED;}
    return PLUGIN_CONTINUE;
}
public CS_OnBuy(id,item)
{
    if(item==CSI_SMOKEGRENADE&&get_pcvar_num(g_cvarRoundOnce)&&round_smoke_owned(id)){round_smoke_notice(id);return PLUGIN_HANDLED;}
    return PLUGIN_CONTINUE;
}
public round_smoke_add_pre(id,w)
{
    if(!get_pcvar_num(g_cvarRoundOnce)||id<1||id>32||!round_smoke_weapon(w))return HAM_IGNORED;
    if(g_roundAcquired[id]||g_roundUsed[id])
    {round_smoke_notice(id);SetHamReturnInteger(0);return HAM_SUPERCEDE;}
    return HAM_IGNORED;
}
public round_smoke_add_post(id,w)
{
    new ret;GetHamReturnInteger(ret);if(id>=1&&id<=32&&round_smoke_weapon(w)&&ret)g_roundAcquired[id]=true;
    return HAM_IGNORED;
}
public round_smoke_attack_pre(w)
{
    if(!get_pcvar_num(g_cvarRoundOnce))return HAM_IGNORED;
    new id=pev(w,pev_owner);
    if(id<1||id>32||!is_user_alive(id))return HAM_IGNORED;
    if(g_roundUsed[id]){round_smoke_notice(id);return HAM_SUPERCEDE;}
    g_roundAcquired[id]=true;return HAM_IGNORED;
}
public round_smoke_setmodel(ent,const model[])
{
    if(ent>0&&ent<sizeof g_heFxTriggered&&equal(model,"models/w_hegrenade.mdl"))g_heFxTriggered[ent]=false;
    if(!get_pcvar_num(g_cvarRoundOnce)||(containi(model,"smokegrenade")<0&&containi(model,"w_smoke")<0)||!smoke_entity(ent))return FMRES_IGNORED;
    new id=pev(ent,pev_owner);
    if(id>=1&&id<=32&&is_user_connected(id)){g_roundAcquired[id]=true;g_roundUsed[id]=true;}
    return FMRES_IGNORED;
}
public round_mark_carried()
{
    for(new id=1;id<=32;id++)if(is_user_connected(id)&&user_has_weapon(id,CSW_SMOKEGRENADE))g_roundAcquired[id]=true;
}
public client_putinserver(id){g_roundAcquired[id]=false;g_roundUsed[id]=false;g_roundNotice[id]=0.0;g_viewNext[id]=0.0;g_viewCheckTime[id]=-1.0;g_viewEpoch[id]++;}
stock bool:smoke_entity(ent)
{
    if(ent<=0||!pev_valid(ent))return false;
    new cls[24],mdl[96];pev(ent,pev_classname,cls,charsmax(cls));pev(ent,pev_model,mdl,charsmax(mdl));
    return equal(cls,"grenade")&&(containi(mdl,"smokegrenade")>=0||containi(mdl,"w_smoke")>=0);
}
stock find_smoke_entity(invoker,const Float:origin[3])
{
    if(smoke_entity(invoker))return invoker;
    new ent=0,best=0;new Float:nearest=32.0,Float:pos[3];
    while((ent=engfunc(EngFunc_FindEntityByString,ent,"classname","grenade"))>0)
    {
        if(!smoke_entity(ent))continue;
        new bool:tracked=false;
        for(new i=0;i<sizeof g_settleActive;i++)if(g_settleActive[i]&&g_settleEnt[i]==ent){tracked=true;break;}
        if(tracked)continue;
        pev(ent,pev_origin,pos);new Float:d=point_distance(origin,pos);
        if(d<nearest){nearest=d;best=ent;}
    }
    return best;
}
// First solid supporting surface below the game grenade or diagnostic origin.
stock bool:ground_support(const Float:pos[3],ent,Float:depth,&Float:floorZ)
{
    new Float:start[3],Float:stop[3],Float:n[3],Float:hit[3],Float:frac;
    for(new j=0;j<3;j++){start[j]=pos[j];stop[j]=pos[j];}
    start[2]+=3.0;stop[2]-=depth;
    engfunc(EngFunc_TraceLine,start,stop,IGNORE_MONSTERS,ent,g_traceHandle);
    get_tr2(g_traceHandle,TR_flFraction,frac);
    if(frac>=0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))return false;
    get_tr2(g_traceHandle,TR_vecPlaneNormal,n);if(n[2]<0.40)return false;
    get_tr2(g_traceHandle,TR_vecEndPos,hit);floorZ=hit[2];return true;
}
stock queue_settle(record,ent,budget,flags,iparam1,bparam1,Float:fparam1,Float:fparam2,const Float:origin[3],const Float:angles[3])
{
    g_settleActive[record]=true;g_settleEnt[record]=ent;g_settleReserve[record]=1;
    new owner=pev(ent,pev_owner);if(get_pcvar_num(g_cvarRoundOnce)&&owner>=1&&owner<=32&&is_user_connected(owner)){g_roundAcquired[owner]=true;g_roundUsed[owner]=true;}
    g_settleStart[record]=get_gametime();g_settleStill[record]=-1.0;g_settleNextLog[record]=g_settleStart[record];
    g_settleFlags[record]=flags;g_settleI1[record]=iparam1;g_settleB1[record]=bparam1;
    g_settleF1[record]=fparam1;g_settleF2[record]=fparam2;
    for(new j=0;j<3;j++){g_settleLast[record][j]=origin[j];g_settleAngles[record][j]=angles[j];}
    g_groundLatch[record]=false;g_edgeStill[record]=-1.0;g_edgeNext[record]=0.0;
    if(get_pcvar_num(g_cvarFirstGround))latch_supported_ground(record,false);
    g_settleQueued++;
    if(get_pcvar_num(g_cvarDebug))log_amx("smoke settle queued ent %d at %.1f %.1f %.1f",ent,origin[0],origin[1],origin[2]);
    if(!g_settleTask){g_settleTask=true;set_task(0.1,"settle_tick",TASK_SETTLE,_,_,"b");}
}
// Failure after suppressing first event: replay the vanilla first event and
// stop suppressing the later native events for this detonation record.
stock bool:finish_settle(record,const Float:where[3],Float:ground,bool:ready)
{
    g_settleActive[record]=false;g_settleReserve[record]=0;g_groundLatch[record]=false;
    if(ready&&get_pcvar_num(g_cvarEnabled)&&spawn_smoke(where,0.0,ground)>0)
    {
        g_managedOk[record]=true;g_settleDone++;
        if(get_pcvar_num(g_cvarDebug))log_amx("smoke settled ent %d after %.2fs final %.1f %.1f %.1f support %.1f",g_settleEnt[record],get_gametime()-g_settleStart[record],where[0],where[1],where[2],ground);
        return true;
    }
    g_managedOk[record]=false;g_settleFallback++;g_statsFallback++;
    if(get_pcvar_num(g_cvarDebug))log_amx("smoke settle fallback ent %d age %.2f",g_settleEnt[record],get_gametime()-g_settleStart[record]);
    g_replayVanilla=true;
    engfunc(EngFunc_PlaybackEvent,g_settleFlags[record],0,g_createSmokeEvent,0.0,where,g_settleAngles[record],g_settleF1[record],g_settleF2[record],g_settleI1[record],1,g_settleB1[record],0);
    g_replayVanilla=false;
    return false;
}
/* Native throw remains intact before smoke activation. After queueing,
   latch a genuinely supported contact, never a wall-only ricochet.
   Process next frame so native SG_Detonate cannot reaccelerate afterwards. */
stock bool:latch_supported_ground(record,bool:floorTouch)
{
    if(g_groundLatch[record])return true;
    new ent=g_settleEnt[record];
    if(!smoke_entity(ent))return false;
    new Float:p[3],Float:v[3],Float:ground;
    pev(ent,pev_origin,p);pev(ent,pev_velocity,v);
    if(!ground_support(p,ent,12.0,ground))return false;
    new Float:gap=p[2]-ground;
    if(gap< -1.0 || gap>8.0)return false;
    new grounded=pev(ent,pev_flags)&FL_ONGROUND;
    // Grounded flag or actual floor impact, or a tightly supported descending
    // activated grenade. No mid-air or pure wall bounce latching.
    if(!grounded&&!floorTouch&&!(gap<=3.5&&v[2]<=0.0))return false;
    g_groundLatch[record]=true;g_groundLatchZ[record]=ground;
    for(new j=0;j<3;j++)g_groundLatchPos[record][j]=p[j];
    if(get_pcvar_num(g_cvarDebug))log_amx("first supported landing ent %d gap %.1f floor %.1f flags %d touch %d vz %.1f",ent,gap,ground,grounded,floorTouch,v[2]);
    return true;
}
public ground_touch(ent,other)
{
    if(!g_settleTask||!get_pcvar_num(g_cvarFirstGround)||ent<=0)return FMRES_IGNORED;
    for(new r=0;r<sizeof g_settleActive;r++)if(g_settleActive[r]&&g_settleEnt[r]==ent&&!g_groundLatch[r])
    {
        // Capture engine impact normal before our support trace changes it.
        new Float:n[3];global_get(glb_trace_plane_normal,n);
        if(n[2]>=0.40)latch_supported_ground(r,true);
        break;
    }
    return FMRES_IGNORED;
}
public ground_frame()
{
    if(!g_settleTask||!get_pcvar_num(g_cvarFirstGround))return FMRES_IGNORED;
    for(new r=0;r<sizeof g_settleActive;r++)if(g_settleActive[r])
    {
        new ent=g_settleEnt[r];
        if(!smoke_entity(ent))continue;
        // Catch engine variants that signal grounded flag rather than floor Touch.
        if(!g_groundLatch[r]&&(pev(ent,pev_flags)&FL_ONGROUND))latch_supported_ground(r,false);
        if(!g_groundLatch[r])continue;
        // Copy before finish clears reservation and latch. Freeze only on
        // successful custom cloud; failure leaves grenade and fallback native.
        new Float:p[3],Float:z=g_groundLatchZ[r],Float:zero[3];
        for(new j=0;j<3;j++)p[j]=g_groundLatchPos[r][j];
        if(finish_settle(r,p,z,true)&&smoke_entity(ent))
        {
            engfunc(EngFunc_SetOrigin,ent,p);
            set_pev(ent,pev_velocity,zero);
            set_pev(ent,pev_avelocity,zero);
            set_pev(ent,pev_movetype,MOVETYPE_NONE);
            g_firstGroundStops++;
            if(get_pcvar_num(g_cvarDebug))log_amx("first landing stop ent %d at %.1f %.1f %.1f",ent,p[0],p[1],p[2]);
        }
    }
    return FMRES_IGNORED;
}
/* Tiny footprint support check for a tracked, activated and stationary
   grenade lodged on a ledge/ramp where the single vertical ray misses. */
stock bool:edge_support(const Float:p[3],ent,&Float:z,&reason)
{
    new const Float:off[17][2]={{0.0,0.0},{4.0,0.0},{-4.0,0.0},{0.0,4.0},{0.0,-4.0},{4.0,4.0},{4.0,-4.0},{-4.0,4.0},{-4.0,-4.0},{8.0,0.0},{-8.0,0.0},{0.0,8.0},{0.0,-8.0},{8.0,8.0},{8.0,-8.0},{-8.0,8.0},{-8.0,-8.0}};
    new Float:best=999.0;
    for(new i=0;i<sizeof off;i++)
    {
        new Float:start[3],Float:stop[3],Float:n[3],Float:hit[3],Float:frac;
        start[0]=stop[0]=p[0]+off[i][0];start[1]=stop[1]=p[1]+off[i][1];
        start[2]=p[2]+10.0;stop[2]=p[2]-14.0;
        engfunc(EngFunc_TraceLine,start,stop,IGNORE_MONSTERS,ent,g_traceHandle);
        get_tr2(g_traceHandle,TR_flFraction,frac);
        if(frac>=0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))continue;
        get_tr2(g_traceHandle,TR_vecPlaneNormal,n);if(n[2]<0.40)continue;
        get_tr2(g_traceHandle,TR_vecEndPos,hit);
        new Float:gap=p[2]-hit[2];if(gap< -3.0||gap>10.0)continue;
        new Float:score=floatabs(gap)+0.15*(floatabs(off[i][0])+floatabs(off[i][1]));
        if(score<best){best=score;z=hit[2];reason=1;}
        if(score<0.1)break;
    }
    if(reason==1)return true;
    // Engine ground flag is the native upward-contact decision. Only trust
    // it after the separate sustained zero-motion check at the caller.
    if(pev(ent,pev_flags)&FL_ONGROUND){z=p[2];reason=2;return true;}
    return false;
}
stock bool:stationary_edge_latch(record,const Float:p[3],ent)
{
    new Float:floorZ;new reason=0;
    if(!edge_support(p,ent,floorZ,reason))return false;
    g_groundLatch[record]=true;g_groundLatchZ[record]=floorZ;
    for(new j=0;j<3;j++)g_groundLatchPos[record][j]=p[j];
    if(get_pcvar_num(g_cvarDebug))log_amx("stationary edge support ent %d reason %d gap %.1f floor %.1f flags %d",ent,reason,p[2]-floorZ,floorZ,pev(ent,pev_flags));
    return true;
}
public settle_tick()
{
    new Float:now=get_gametime(),bool:any=false;
    new Float:timeout=clampf(get_pcvar_float(g_cvarSettleTimeout),2.0,6.0);
    for(new i=0;i<sizeof g_settleActive;i++)
    {
        if(!g_settleActive[i])continue;
        if(g_groundLatch[i]&&get_pcvar_num(g_cvarFirstGround)){any=true;continue;}
        new ent=g_settleEnt[i];new Float:pos[3],Float:vel[3],Float:ground=0.0;
        if(!smoke_entity(ent))
        {
            finish_settle(i,g_settleLast[i],0.0,false);continue;
        }
        pev(ent,pev_origin,pos);pev(ent,pev_velocity,vel);
        new Float:moved=point_distance(pos,g_settleLast[i]);
        new Float:speed2=vel[0]*vel[0]+vel[1]*vel[1]+vel[2]*vel[2];
        for(new j=0;j<3;j++)g_settleLast[i][j]=pos[j];
        new bool:supported=ground_support(pos,ent,20.0,ground);
        new bool:resting=supported&&speed2<=324.0&&moved<=2.4&&pos[2]-ground<=14.0;
        if(get_pcvar_num(g_cvarFirstGround)&&(!supported||pos[2]-ground>14.0)&&speed2<=9.0&&moved<=0.6)
        {
            if(g_edgeStill[i]<0.0)g_edgeStill[i]=now;
            if(now-g_edgeStill[i]>=0.18&&now>=g_edgeNext[i])
            {
                g_edgeNext[i]=now+0.25;
                if(stationary_edge_latch(i,pos,ent)){any=true;continue;}
            }
        } else g_edgeStill[i]=-1.0;
        if(get_pcvar_num(g_cvarDebug)&&now>=g_settleNextLog[i]) {g_settleNextLog[i]=now+0.4;log_amx("settle sample: age %.2f speed %.1f moved %.1f support %d resting %d",now-g_settleStart[i],floatsqroot(speed2),moved,supported,resting);}
        if(resting)
        {
            if(g_settleStill[i]<0.0)g_settleStill[i]=now;
            if(now-g_settleStill[i]>=0.12){finish_settle(i,pos,ground,true);continue;}
        }
        else g_settleStill[i]=-1.0;
        if(now-g_settleStart[i]>=timeout)
        {
            // A moving/unsupported grenade must not fake a final landing.
            finish_settle(i,pos,ground,false);continue;
        }
        any=true;
    }
    if(!any){remove_task(TASK_SETTLE);g_settleTask=false;}
}

public ev_playback(flags, invoker, eventIndex, Float:delay, Float:origin[3], Float:angles[3], Float:fparam1, Float:fparam2, iparam1, iparam2, bparam1, bparam2)
{
    if(g_replayVanilla)return FMRES_IGNORED;
	if (!get_pcvar_num(g_cvarEnabled))
		return FMRES_IGNORED;

	// HE / high-explosive blast: delete a ball of cells, keep the default explosion.
	if (g_exploEvent > 0 && eventIndex == g_exploEvent)
	{
		he_displace(origin);
		return FMRES_IGNORED;
	}

	if (g_createSmokeEvent <= 0 || eventIndex != g_createSmokeEvent)
		return FMRES_IGNORED;

 // Stock and ReGameDLL use a NULL invoker. Repeated events transmit the
 // original detonation position in angles, so key by that exact location.
 new Float:now=get_gametime();
 if(iparam2==1 && bparam2==0) {
   new record=-1;
   for(new i=0;i<sizeof g_managedUntil;i++) {
     if(g_managedUntil[i]<=now&&!g_settleActive[i]) {record=i;break;}
   }
   if(record<0) {g_statsFallback++;return FMRES_IGNORED;}
   g_managedUntil[record]=now+25.0;
   for(new j=0;j<3;j++) g_managedOrigin[record][j]=origin[j];
   if(!get_pcvar_num(g_cvarSettle))
   {
      g_managedOk[record]=(spawn_smoke(origin,0.0)>0);
      if(g_managedOk[record])return FMRES_SUPERCEDE;
   }
   else
   {
      new budget=smoke_budget(),ent=find_smoke_entity(invoker,origin);
      if(ent>0&&reserve_possible(budget))
      {
          g_managedOk[record]=true;
          queue_settle(record,ent,budget,flags,iparam1,bparam1,fparam1,fparam2,origin,angles);
          return FMRES_SUPERCEDE;
      }
      if(ent>0){g_managedOk[record]=true;g_statsLogicalLimit++;return FMRES_SUPERCEDE;}
   }
   g_managedOk[record]=false;
   g_statsFallback++;
   return FMRES_IGNORED;
 }
 if(iparam2==4 && bparam2==6) {
   new bool:matched=false;
   for(new i=0;i<sizeof g_managedUntil;i++) {
     if(g_managedUntil[i]<=now || point_distance(angles,g_managedOrigin[i])>1.0) continue;
     if(!g_managedOk[i]) return FMRES_IGNORED;
     matched=true;
   }
   if(matched) return FMRES_SUPERCEDE;
 }
 return FMRES_IGNORED;
}

public plugin_end() { if(g_traceHandle) free_tr2(g_traceHandle); }
public attack_pre(w) {
 g_shooter=0; g_shotTraces=0;
 if(!g_taskActive || !get_pcvar_num(g_cvarEnabled)) return HAM_IGNORED;
 new p=pev(w,pev_owner);
 if(p<1 || p>get_maxplayers() || !is_user_alive(p)) return HAM_IGNORED;
 new Float:view[3]; pev(p,pev_origin,g_eye); pev(p,pev_view_ofs,view);
 for(new i=0;i<3;i++) g_eye[i]+=view[i];
 g_shooter=p; g_visualAttackSerial++;
 return HAM_IGNORED;
}
public attack_post(w) { g_shooter=0; return HAM_IGNORED; }
new const g_publicSmokeCvars[][]={
"amx_smoke_enable",
"amx_smoke_bullets",
"amx_smoke_mask",
"amx_smoke_radius",
"amx_smoke_height",
"amx_smoke_duration",
"amx_smoke_puffs_per_cloud",
"amx_smoke_global_budget",
"amx_smoke_max_clouds",
"amx_smoke_cell",
"amx_smoke_size",
"amx_smoke_expand_time",
"amx_smoke_hole_radius",
"amx_smoke_hole_strength",
"amx_smoke_hole_hold",
"amx_smoke_hole_refill",
"amx_smoke_wallclip",
"amx_smoke_wall_margin",
"amx_smoke_settle",
"amx_smoke_settle_timeout",
"amx_smoke_drift",
"amx_smoke_debug",
"amx_smoke_first_ground",
"amx_smoke_inside_mask",
"amx_smoke_core_puffs",
"amx_smoke_wall_strip",
"amx_smoke_floor_tier",
"amx_smoke_outer_sprite",
"amx_smoke_mature_blend",
"amx_smoke_buy_limit",
"amx_smoke_profile",
"amx_smoke_view_cap",
"amx_smoke_quality",
"amx_smoke_upper_outer",
"amx_smoke_wall_join",
"amx_smoke_organic_exterior",
"amx_smoke_exterior_slices",
"amx_smoke_dynamic_puffs",
"amx_smoke_uniform_tint",
"amx_smoke_he_radius",
"amx_smoke_he_strength",
"amx_smoke_visual_pulse",
"amx_smoke_close_fine",
"amx_smoke_he_disperse",
"amx_smoke_he_permanent",
"amx_smoke_he_center_clear",
"amx_smoke_overlap"
};
public cmd_smoke_set(id,level,cid)
{
    if(id&&!(get_user_flags(id)&ADMIN_RCON))return PLUGIN_HANDLED;
    if(!cmd_access(id,ADMIN_RCON,cid,2))return PLUGIN_HANDLED;
    new name[32],value[32];read_argv(1,name,charsmax(name));
    new bool:valid=false;for(new i=0;i<sizeof g_publicSmokeCvars;i++)if(equal(name,g_publicSmokeCvars[i])){valid=true;break;}
    if(!valid){console_print(id,"[smoke] Unknown setting. See CVARS.md.");return PLUGIN_HANDLED;}
    new ptr=get_cvar_pointer(name);if(!ptr)return PLUGIN_HANDLED;
    if(read_argc()>2)
    {
        read_argv(2,value,charsmax(value));new digits=0,points=0;
        for(new i=0;value[i];i++){
            if(value[i]>='0'&&value[i]<='9')digits++;
            else if(value[i]=='.')points++;
            else {console_print(id,"[smoke] Numeric value required.");return PLUGIN_HANDLED;}
        }
        if(!digits||points>1){console_print(id,"[smoke] Numeric value required.");return PLUGIN_HANDLED;}
        set_pcvar_string(ptr,value);
    }
    get_pcvar_string(ptr,value,charsmax(value));console_print(id,"[smoke] %s = %s",name,value);return PLUGIN_HANDLED;
}
public cmd_prof_reset(id,level,cid)
{
    if(!cmd_access(id,level,cid,1))return PLUGIN_HANDLED;
    g_profPackCalls=0;g_profPackCandidates=0;g_profTickPuffs=0;g_profShareChecks=0;g_profShareTraces=0;g_profSpawnCandidates=0;
    g_profViewBuilds=0;g_profViewCandidates=0;g_profViewOmitted=0;g_profUngrownOmitted=0;g_profViewPeak=0;
    console_print(id,"[smoke] profile counters reset; use amx_smoke_profile 1 for measurement");
    return PLUGIN_HANDLED;
}
public cmd_stats(id,level,cid) {
 if(!cmd_access(id,level,cid,1)) return PLUGIN_HANDLED;
 new n; for(new i=0;i<MAX_CLOUDS;i++) n+=g_puffCount[i];
 console_print(id,"[smoke] %d active puffs, %d accepted rays, %d changed cells, %d vanilla fallbacks",n,g_statsShots,g_statsCells,g_statsFallback);
 new logical=0,owners=0;new Float:checkNow=get_gametime();
 for(new c=0;c<MAX_CLOUDS;c++)if(g_cloudAlive[c]){if(g_sourceEnd[c]>checkNow)logical++;if(g_puffCount[c])owners++;}
 console_print(id,"[smoke] live sources %d, render owners %d, peak sources %d, peak puffs %d",logical,owners,g_statsPeakLogical,g_statsPeakPuffs);
 console_print(id,"[smoke] shared cells %d, pressure pruned %d, empty sources %d, logical limit suppressed %d, round smoke blocked %d",g_statsShared,g_statsPruned,g_statsBudgetEmpty,g_statsLogicalLimit,g_roundBlocked);
 console_print(id,"[smoke] profile pack calls %d, ray candidate checks %d, tick puffs %d, spawn candidates %d, share checks %d, share traces %d",g_profPackCalls,g_profPackCandidates,g_profTickPuffs,g_profSpawnCandidates,g_profShareChecks,g_profShareTraces);
 console_print(id,"[smoke] network LOD builds %d, candidates %d, omitted %d, ungrown %d, peak selected/view %d cap %d",g_profViewBuilds,g_profViewCandidates,g_profViewOmitted,g_profUngrownOmitted,g_profViewPeak,smoke_view_cap());
 console_print(id,"[smoke] %d masked sprite packets, %d replaced oldest, %d nearby overlaps; max %d openings/cloud",g_statsPackMask,g_statsReplace,g_statsOverlap,HISTORY_SLOTS);
 console_print(id,"[smoke] outer sprite assigned puffs %d",g_statsOuterSprite);
 console_print(id,"[smoke] floor tier lifted %d, smaller contact %d",g_statsFloorLift,g_statsFloorContact);
 console_print(id,"[smoke] wall strip redistributed puffs %d",g_statsWallStrip);
 console_print(id,"[smoke] interior redistributed puffs %d",g_statsCorePuffs);
 console_print(id,"[smoke] view mask scaled packets %d, edge tapered %d, outside scaled %d, early closed %d",g_insideMaskScaled,g_edgeMaskScaled,g_outsideMaskScaled,g_insideMaskClosed);
 console_print(id,"[smoke] exterior angular mask reduced %d, nearest uncut %d",g_closeMaskCapped,g_closeMaskUncut);
 console_print(id,"[smoke] inside small atlas packets %d, next small %d, intermediate %d, alignment fallback %d, depth fallback %d",g_insideAtlasPackets,g_insideNextSmall,g_insideMidPackets,g_insideAlignFallback,g_insideDepthFallback);
 console_print(id,"[smoke] mature exterior tint converged puffs %d",g_statsMatureBlend);
 console_print(id,"[smoke] slice clouds accepted %d rejected %d packets %d hidden puffs %d",g_sliceAccepted,g_sliceRejected,g_slicePackets,g_sliceHidden);
 console_print(id,"[smoke] first-ground stops %d",g_firstGroundStops);
 console_print(id,"[smoke] wall probes %d, trimmed %d, nudged %d, skipped %d",g_wallProbes,g_wallTrimmed,g_wallNudges,g_wallSkipped);
 new pending,reserved;pending_count(pending,reserved);
 console_print(id,"[smoke] settle queued %d, complete %d, deferred fallback %d, pending %d, reserved %d",g_settleQueued,g_settleDone,g_settleFallback,pending,reserved);
 return PLUGIN_HANDLED;
}

public traceline_post(Float:start[3], Float:stop[3], conditions, skip, trace)
{
	if (!get_pcvar_num(g_cvarEnabled)||!get_pcvar_num(g_cvarBullets))
		return FMRES_IGNORED;

 if (!g_shooter || skip!=g_shooter || g_shotTraces>=16 || !any_cloud_alive()) return FMRES_IGNORED;
 if (point_distance(start,g_eye)>28.0 || point_distance(start,stop)<128.0 || conditions!=DONT_IGNORE_MONSTERS) return FMRES_IGNORED;
 g_shotTraces++;
 g_statsShots++;

	new Float:hit[3];
	get_tr2(trace, TR_vecEndPos, hit);

	new Float:dx = hit[0] - start[0];
	new Float:dy = hit[1] - start[1];
	new Float:dz = hit[2] - start[2];
	if (dx * dx + dy * dy + dz * dz < 1.0)
		return FMRES_IGNORED;

	new weapon = 0;
	if (skip >= 1 && skip <= get_maxplayers() && is_user_connected(skip))
		{
#if AMXX_VERSION_NUM < 183
        weapon = get_user_weapon(skip);
#else
        weapon = cs_get_user_weapon(skip);
#endif
        }

	new Float:core = get_pcvar_float(g_cvarHoleRadius);
	core = clampf(core, 4.0, 120.0);
	new Float:strength = get_pcvar_float(g_cvarHoleStrength);
	strength = clampf(strength, 0.0, 1.0);
	new Float:hold = get_pcvar_float(g_cvarHoleLifetime);
	hold = clampf(hold, 0.0, 10.0);
	new Float:recover = get_pcvar_float(g_cvarHoleRecovery);
	recover = clampf(recover, 0.05, 5.0);

    // Game-only visual categories: pistol finest, rifle moderately wider.
    // The mask sizes remain capped by the V6 single-hole visual limit.
    switch (weapon)
    {
        case CSW_XM1014, CSW_M3: core *= 1.34;
        case CSW_AWP, CSW_SCOUT, CSW_G3SG1, CSW_SG550: core *= 1.36;
        case CSW_DEAGLE: core *= 1.04;
        case CSW_MAC10, CSW_UMP45, CSW_MP5NAVY, CSW_TMP, CSW_P90: core *= 1.10;
        case CSW_AK47, CSW_M4A1, CSW_SG552, CSW_AUG, CSW_GALIL, CSW_FAMAS, CSW_M249: core *= 1.32;
    }

	new Float:outer = core + core * HOLE_RIM;
	if (!segment_hits_clouds(start, hit, outer))
		return FMRES_IGNORED;

	new hitCount;
 if(get_pcvar_num(g_cvarMask)) hitCount=mark_bullet_ray(start,hit,core*strength,hold,recover);
 else hitCount=damage_smoke_line(start,hit,core,strength,hold,recover);
	g_statsCells+=hitCount;
 if (hitCount > 0 && get_pcvar_num(g_cvarDebug))
	{
		log_amx("smoke bullet: weapon %d skip %d core %.0f strength %.2f cells %d ray %.0f %.0f %.0f -> %.0f %.0f %.0f",
			weapon, skip, core, strength, hitCount,
			start[0], start[1], start[2], hit[0], hit[1], hit[2]);
	}

	return FMRES_IGNORED;
}

// For stock clients, a masked sprite frame modifies only its local pixels.
// Choose a frame separately for each viewer because a billboard rotates.
stock bool:ray_live(r,serial,Float:now)
{
    return serial!=0&&g_rayID[r]==serial&&now<g_rayStart[r]+g_rayHold[r]+g_rayRecover[r];
}
stock clear_visual_ease(c,k)
{
    g_visualEaseAt[c][k]=0.0;for(new j=0;j<3;j++)g_visualEase[c][k][j]=0.0;
}
stock Float:visual_ease_weight(c,k,Float:now)
{
    new Float:t=clampf((now-g_visualEaseAt[c][k])/0.10,0.0,1.0);return 1.0-t*t*(3.0-2.0*t);
}
stock clear_history(c)
{
    g_histAny[c]=false;
    for(new k=0;k<HISTORY_SLOTS;k++){
        g_histID[c][k]=0;g_pendingID[c][k]=0;g_histBoost[c][k]=0.0;g_evictStart[c][k]=0.0;clear_visual_ease(c,k);
    }
}
stock commit_history(c,Float:now)
{
    g_histAny[c]=false;
    for(new k=0;k<HISTORY_SLOTS;k++)
    {
        if(g_pendingID[c][k]&&now>=g_evictStart[c][k]+REPLACE_FADE)
        {
            g_histRay[c][k]=g_pendingRay[c][k];g_histID[c][k]=g_pendingID[c][k];
            g_pendingID[c][k]=0;g_histBoost[c][k]=0.0;g_evictStart[c][k]=0.0;clear_visual_ease(c,k);
        }
        if(!g_pendingID[c][k]&&!ray_live(g_histRay[c][k],g_histID[c][k],now))g_histID[c][k]=0;
        if(ray_live(g_histRay[c][k],g_histID[c][k],now)||ray_live(g_pendingRay[c][k],g_pendingID[c][k],now))g_histAny[c]=true;
    }
}
stock ray_closest(r,const Float:p[3],Float:out[3])
{
    new Float:dir[3],Float:den=0.0,Float:num=0.0;
    for(new j=0;j<3;j++){dir[j]=g_rayB[r][j]-g_rayA[r][j];den+=dir[j]*dir[j];num+=(p[j]-g_rayA[r][j])*dir[j];}
    new Float:t=den>0.0001?clampf(num/den,0.0,1.0):0.0;
    for(new j=0;j<3;j++)out[j]=g_rayA[r][j]+t*dir[j];
}
stock bool:near_same_ray(c,r,other)
{
    new Float:a[3],Float:b[3];ray_closest(r,g_cloudCenter[c],a);ray_closest(other,g_cloudCenter[c],b);
    new Float:d=0.0,Float:dot=0.0,Float:aa=0.0,Float:bb=0.0;
    for(new j=0;j<3;j++){
        new Float:x=a[j]-b[j];d+=x*x;
        new Float:u=g_rayB[r][j]-g_rayA[r][j],Float:v=g_rayB[other][j]-g_rayA[other][j];
        dot+=u*v;aa+=u*u;bb+=v*v;
    }
    return d<=100.0&&aa>1.0&&bb>1.0&&dot*dot>=0.84*aa*bb;
}
stock accept_cloud_ray(c,r,serial,Float:now)
{
    commit_history(c,now);g_histAny[c]=true;
    new free=-1,oldest=0,pending=-1;new Float:oldAt=999999999.0;
    for(new k=0;k<HISTORY_SLOTS;k++)
    {
        if(g_pendingID[c][k]){pending=k;continue;}
        if(!g_histID[c][k]){if(free<0)free=k;continue;}
        new other=g_histRay[c][k];
        if(near_same_ray(c,r,other)){
            new Float:a[3],Float:b[3],Float:w=visual_ease_weight(c,k,now);
            ray_closest(other,g_cloudCenter[c],a);ray_closest(r,g_cloudCenter[c],b);
            for(new j=0;j<3;j++)g_visualEase[c][k][j]=clampf((a[j]+g_visualEase[c][k][j]*w-b[j])*0.60,-4.0,4.0);
            g_visualEaseAt[c][k]=now;
            g_histRay[c][k]=r;g_histID[c][k]=serial;
            if(g_visualAttackID[r]!=g_visualAttackID[other])g_histBoost[c][k]=floatmin(3.5,g_histBoost[c][k]+1.75);
            g_statsOverlap++;return;
        }
        if(g_rayStart[other]<oldAt){oldAt=g_rayStart[other];oldest=k;}
    }
    if(free>=0){g_histRay[c][free]=r;g_histID[c][free]=serial;g_histBoost[c][free]=0.0;clear_visual_ease(c,free);return;}
    // A tenth distinct opening briefly shrinks the oldest and then replaces
    // its slot. No tenth displayed history entry during the transition.
    new slot=pending>=0?pending:oldest;
    if(pending<0){g_evictStart[c][slot]=now;g_statsReplace++;}
    g_pendingRay[c][slot]=r;g_pendingID[c][slot]=serial;
}
stock mark_bullet_ray(const Float:a[3],const Float:b[3],Float:radius,Float:hold,Float:recover)
{
    if(radius<=0.0)return 0;
    new count=0,cloudMask=0;
    // Only allocate a ray when it really intersects existing smoke puffs.
    for(new c=0;c<MAX_CLOUDS;c++)
    {
        if(!g_cloudAlive[c])continue;
        new Float:lim=g_cloudRadius[c]+radius;
        if(dist2_point_segment(g_cloudCenter[c],a,b)>lim*lim)continue;
        new matched=0;
        for(new i=0;i<g_puffCount[c];i++)
        {
            lim=70.0*g_puffScale[c][i]+radius;
            if(dist2_point_segment(g_puffPos[c][i],a,b)<=lim*lim)matched++;
        }
        if(matched){cloudMask|=(1<<c);count+=matched;}
    }
    if(!cloudMask)return 0;
    new Float:now=get_gametime();
    // Keep currently referenced live ray IDs safe from ring overwrite.
    // At most 32*9 active + 32*9 pending references fit in the 640-slot pool.
    new bool:used[MAX_RAYS];
    for(new c=0;c<MAX_CLOUDS;c++)
    {
        if(!g_cloudAlive[c])continue;
        commit_history(c,now);
        for(new k=0;k<HISTORY_SLOTS;k++)
        {
            if(ray_live(g_histRay[c][k],g_histID[c][k],now))used[g_histRay[c][k]]=true;
            if(ray_live(g_pendingRay[c][k],g_pendingID[c][k],now))used[g_pendingRay[c][k]]=true;
        }
    }
    new r=-1;
    for(new j=0;j<MAX_RAYS;j++)
    {
        new ix=(g_rayCursor+j)%MAX_RAYS;
        if(!used[ix]){r=ix;g_rayCursor=(ix+1)%MAX_RAYS;break;}
    }
    if(r<0)return 0; // fail safely; never steal a currently visible opening.
    new serial=++g_raySerial;
    g_rayID[r]=serial;g_visualAttackID[r]=g_visualAttackSerial;g_rayStart[r]=now;g_rayHold[r]=hold;g_rayRecover[r]=recover;g_rayRadius[r]=radius;
    for(new j=0;j<3;j++){g_rayA[r][j]=a[j];g_rayB[r][j]=b[j];}
    for(new c=0;c<MAX_CLOUDS;c++)if(cloudMask&(1<<c))accept_cloud_ray(c,r,serial,now);
    return count;
}
/* Actual visual-volume membership for inside-only mask resizing.
   One cached query per viewer/cloud per smoke tick; no traces or entities.
   A single nearby strong puff or overlapping mature puffs qualifies.
   Spectator/dead views and points outside actual puff support are unchanged. */
stock Float:inside_mask_factor(host,c)
{
    if(!is_user_alive(host)||pev(host,pev_iuser1))return 1.0;
    if(g_insideMaskTick[host][c]==g_tickCount)return g_insideMaskVal[host][c];
    g_insideMaskTick[host][c]=g_tickCount;g_insideMaskVal[host][c]=0.90;
    new Float:p[3],Float:v[3];pev(host,pev_origin,p);pev(host,pev_view_ofs,v);
    for(new j=0;j<3;j++)p[j]+=v[j];
    new Float:bound=g_cloudRadius[c];
    if(dist2_point_segment(g_cloudCenter[c],p,p)>bound*bound)return 0.90;
    new covered=0;new Float:sum=0.0,Float:edgeSum=0.0;
    for(new i=0;i<g_puffCount[c];i++)
    {
        new Float:sc=g_puffLastScale[c][i],Float:amt=g_puffLastAmt[c][i];
        if(sc<=0.12||amt<190.0)continue;
        new Float:ds=dist2_point_segment(g_puffPos[c][i],p,p);
        new Float:rad=61.0*sc,Float:edge=67.0*sc;
        if(ds<edge*edge)edgeSum+=(1.0-ds/(edge*edge))*amt/255.0;
        if(ds>=rad*rad)continue;
        covered++;new Float:weight=(1.0-ds/(rad*rad))*amt/255.0;sum+=weight;
        // Same dense-core gate; slightly larger inside-view opening.
        if(weight>=0.65||(covered>=2&&sum>=0.72)){g_insideMaskVal[host][c]=0.60;return 0.60;}
    }
    // Weak actual overlapping fringe: taper the radius instead of hard
    // inside/outside switching. No coverage means exact exterior result.
    new Float:t=clampf((edgeSum-0.12)/0.50,0.0,1.0);
    t=t*t*(3.0-2.0*t);
    g_insideMaskVal[host][c]=0.90-0.30*t;
    return g_insideMaskVal[host][c];
}

/* Network LOD is separate from server-render budget: an old engine can
   overflow the datagram when too many visible model entities arrive at once.
   Do not modify their server render state, alpha or shot logic. */
stock smoke_view_cap()
{
    new cap=clamp(get_pcvar_num(g_cvarViewCap),32,80);
    new players=get_playersnum();
    if(players>16)cap=max(32,cap-(players-16)/2);
    return cap;
}
stock get_smoke_view_eye(host,Float:eye[3])
{
    new src=host;
    if(!is_user_alive(host))
    {
        new target=pev(host,pev_iuser2);
        if(target>=1&&target<=32&&is_user_alive(target))src=target;
    }
    new Float:ofs[3];pev(src,pev_origin,eye);pev(src,pev_view_ofs,ofs);
    for(new j=0;j<3;j++)eye[j]+=ofs[j];
}
stock bool:puff_network_ready(c,i,Float:now)
{
    if(now<g_puffStart[c][i])return false;
    if(g_puffLastAmt[c][i]==0.0)return false;
    if(g_puffLastAmt[c][i]<0.0&&!g_puffSeed[c][i])return false;
    return true;
}
stock build_smoke_view(host,pSet,const Float:eye[3],Float:now)
{
    new oldEpoch=g_viewEpoch[host],epoch=++g_viewEpoch[host];
    if(epoch<=0){arrayset(g_viewAllowed[host],0,sizeof g_viewAllowed[]);epoch=1;g_viewEpoch[host]=1;oldEpoch=0;}
    new head[VIEW_BUCKETS],tail[VIEW_BUCKETS],link[VIEW_LIST],ents[VIEW_LIST],count=0;
    arrayset(head,-1,sizeof head);arrayset(tail,-1,sizeof tail);
    new bool:profile=get_pcvar_num(g_cvarProfile)!=0;
    for(new c=0;c<MAX_CLOUDS;c++)
    {
        if(!g_cloudAlive[c])continue;
        for(new i=0;i<g_puffCount[c]&&count<VIEW_LIST;i++)
        {
            new ent=g_puffEnt[c][i];
            if(ent<=0||ent>=sizeof g_entSlot||!pev_valid(ent)||!puff_network_ready(c,i,now))continue;
            // Actual host PVS from engine; if absent (e.g. host type),
            // distance selection still bounds the number sent.
            if(pSet&&!engfunc(EngFunc_CheckVisibility,ent,pSet))continue;
            new bucket=clamp(floatround(point_distance(eye,g_puffPos[c][i])/96.0,floatround_floor),0,VIEW_BUCKETS-1);
            // One bucket preference for previously selected puffs to avoid
            // churn/flickering around the cutoff in a moving camera.
            if(oldEpoch>0&&g_viewAllowed[host][ent]==oldEpoch&&bucket>0)bucket--;
            ents[count]=ent;link[count]=-1;
            if(head[bucket]<0)head[bucket]=count;else link[tail[bucket]]=count;
            tail[bucket]=count;count++;
        }
    }
    new selected=0,cap=smoke_view_cap();
    for(new b=0;b<VIEW_BUCKETS&&selected<cap;b++)
        for(new i=head[b];i>=0&&selected<cap;i=link[i])
            {g_viewAllowed[host][ents[i]]=epoch;selected++;}
    g_viewVisible[host]=selected;
    g_viewNext[host]=now+0.20;
    for(new j=0;j<3;j++)g_viewEye[host][j]=eye[j];
    if(profile){g_profViewBuilds++;g_profViewCandidates+=count;g_profViewPeak=max(g_profViewPeak,selected);}
}
stock slice_donor(c,ent)
{
    for(new k=0;k<SLICE_COUNT;k++)if(g_sliceEnt[c][k]==ent)return k;
    return -1;
}
// Exterior substitution only when all three donors are in the allowed
// per-client packet budget and PVS. Evaluate coherently once per host/cloud/frame.
stock bool:slice_view_ready(host,c,pSet,Float:now)
{
    if(g_sliceCheck[host][c]==now)return g_sliceEnabled[host][c];
    g_sliceCheck[host][c]=now;g_sliceEnabled[host][c]=false;
    if(!get_pcvar_num(g_cvarSlices)||!g_sliceModel||!g_sliceEnt[c][0]||g_histAny[c]||now<g_sliceHurt[c]
       ||now<g_cloudMatureAt[c]+0.80||now>=g_cloudEnd[c]-FADE_TIME||!is_user_alive(host)||pev(host,pev_iuser1))return false;
    new Float:eye[3];get_smoke_view_eye(host,eye);
    new Float:dx=eye[0]-g_slicePos[c][1][0],Float:dy=eye[1]-g_slicePos[c][1][1];
    // Outside only: avoid large sheet close-ups or steep overhead projections.
    if(dx*dx+dy*dy<240.0*240.0||floatabs(eye[2]-g_slicePos[c][1][2])>140.0||inside_mask_factor(host,c)<0.899)return false;
    for(new k=0;k<SLICE_COUNT;k++)
    {
        new ent=g_sliceEnt[c][k];
        if(ent<=0||ent>=sizeof g_entSlot||!pev_valid(ent)||g_entSlot[ent]!=c+1||
           g_viewAllowed[host][ent]!=g_viewEpoch[host]||(pSet&&!engfunc(EngFunc_CheckVisibility,ent,pSet)))return false;
        new i=g_entPuff[ent];
        if(g_puffEnt[c][i]!=ent||!puff_network_ready(c,i,now))return false;
    }
    g_sliceEnabled[host][c]=true;return true;
}
public smoke_pack_visibility(es,e,ent,host,hostflags,player,pSet)
{
    if(player||ent<=0||ent>=sizeof g_entSlot||host<1||host>32||!g_entSlot[ent])return FMRES_IGNORED;
    new c=g_entSlot[ent]-1,i=g_entPuff[ent];
    if(!g_cloudAlive[c]||g_puffEnt[c][i]!=ent)return FMRES_IGNORED;
    new Float:now=get_gametime();
    if(!puff_network_ready(c,i,now))
    {
        if(get_pcvar_num(g_cvarProfile))g_profUngrownOmitted++;
        forward_return(FMV_CELL,0);return FMRES_SUPERCEDE;
    }
    if(g_viewCheckTime[host]!=now)
    {
        g_viewCheckTime[host]=now;
        new Float:eye[3];get_smoke_view_eye(host,eye);
        if(now>=g_viewNext[host]||point_distance(eye,g_viewEye[host])>96.0)
            build_smoke_view(host,pSet,eye,now);
    }
    if(g_viewEpoch[host]<=0||g_viewAllowed[host][ent]!=g_viewEpoch[host])
    {
        if(get_pcvar_num(g_cvarProfile))g_profViewOmitted++;
        forward_return(FMV_CELL,0);return FMRES_SUPERCEDE;
    }
    if(slice_view_ready(host,c,pSet,now)&&slice_donor(c,ent)<0)
    {
        g_sliceHidden++;forward_return(FMV_CELL,0);return FMRES_SUPERCEDE;
    }
    return FMRES_IGNORED;
}

public pack_mask(es,e,ent,host,hostflags,player,pSet) {
 if(player || ent<=0 || ent>=sizeof g_entSlot || host<1 || host>32 || !g_entSlot[ent]) return FMRES_IGNORED;
 new c=g_entSlot[ent]-1,i=g_entPuff[ent];
 if(g_viewEpoch[host]<=0||g_viewAllowed[host][ent]!=g_viewEpoch[host])return FMRES_IGNORED;
 if(!g_cloudAlive[c] || g_puffEnt[c][i]!=ent) return FMRES_IGNORED;
 new Float:now=get_gametime();
 // Send only the three broad composited bands for eligible exterior views.
 // Never modify world entity positions; inside and active shot views retain V15g.
 if(g_sliceCheck[host][c]==now&&g_sliceEnabled[host][c])
 {
     new layer=slice_donor(c,ent);
     if(layer>=0)
     {
         set_es(es,ES_ModelIndex,g_sliceModel);set_es(es,ES_Frame,float(layer));
         set_es(es,ES_FrameRate,0.0);set_es(es,ES_Origin,g_slicePos[c][layer]);
         set_es(es,ES_Scale,g_sliceScale[c][layer]);set_es(es,ES_RenderAmt,255);
         new tint[3]={174,174,177};set_es(es,ES_RenderColor,tint);
         g_slicePackets++;return FMRES_IGNORED;
     }
 }
 // Mature exterior top and wall-fitted fringe: reuse denser rim atlas.
 // Inside, edge and spectator views keep V15c's original outgoing model.
 // Same transparent support, geometry, frame numbering and cap; the world
 // entity is never changed. Membership is cached once per smoke tick.
 if(g_puffRimTier[c][i]&&!g_puffBlendOuter[c][i]&&get_pcvar_num(g_cvarUpperOuter)&&get_pcvar_num(g_cvarOuterSprite)&&now>=g_cloudMatureAt[c]+0.80&&is_user_alive(host)&&!pev(host,pev_iuser1)&&g_outerModelIndex>0&&get_es(es,ES_ModelIndex)==g_coreModelIndex&&inside_mask_factor(host,c)>=0.899)
     set_es(es,ES_ModelIndex,g_outerModelIndex);
 // Optional mature exterior artwork only, using the same atlas grid and
 // transparent shot mask bytes. Exact old packet model is left in place
 // inside/at covered edges, or when the A/B toggle is disabled.
 if(get_pcvar_num(g_cvarOrganicExterior)&&g_organicModelIndex>0&&now>=g_cloudMatureAt[c]+0.80&&is_user_alive(host)&&!pev(host,pev_iuser1)&&inside_mask_factor(host,c)>=0.899)
 {
     new exteriorModel=get_es(es,ES_ModelIndex);
     if(exteriorModel==g_coreModelIndex||exteriorModel==g_outerModelIndex)set_es(es,ES_ModelIndex,g_organicModelIndex);
 }
 if(!g_histAny[c]||!get_pcvar_num(g_cvarMask)||!get_pcvar_num(g_cvarBullets))return FMRES_IGNORED;
 new bool:profile=get_pcvar_num(g_cvarProfile)!=0;if(profile)g_profPackCalls++;
 new bool:axes=false;
 new Float:best=0.0,Float:bu=0.0,Float:bv=0.0,Float:bestStart=999999999.0;
 new bool:bestHeld=false; new pickedRay=-1;
 for(new k=0;k<HISTORY_SLOTS;k++) {
    if(profile)g_profPackCandidates++;
    new r=g_histRay[c][k],serial=g_histID[c][k];
    new Float:boost=g_histBoost[c][k];
    new Float:evict=1.0;new bool:ease=true;
    if(g_pendingID[c][k]) {
        new Float:t=clampf((now-g_evictStart[c][k])/REPLACE_FADE,0.0,1.0);
        if(t>=1.0){r=g_pendingRay[c][k];serial=g_pendingID[c][k];boost=0.0;ease=false;}
        else evict=1.0-t*t*(3.0-2.0*t);
    }
    if(!ray_live(r,serial,now))continue;
    new Float:elapsed=now-g_rayStart[r];
    new Float:radius=floatmin(16.0,g_rayRadius[r]+boost);
    if(elapsed>g_rayHold[r]&&g_rayRecover[r]>0.001){
        new Float:t=(elapsed-g_rayHold[r])/g_rayRecover[r];radius*=1.0-t*t*(3.0-2.0*t);
    }
    radius*=evict;
    if(radius<2.0)continue;
    new Float:lim=70.0*g_puffScale[c][i]+radius;
    new Float:shiftedA[3],Float:shiftedB[3];new Float:w=ease?visual_ease_weight(c,k,now):0.0;
    for(new j=0;j<3;j++){new Float:offset=g_visualEase[c][k][j]*w;shiftedA[j]=g_rayA[r][j]+offset;shiftedB[j]=g_rayB[r][j]+offset;}
    if(dist2_point_segment(g_puffPos[c][i],shiftedA,shiftedB)>lim*lim)continue;

   if(!axes) {
      if(g_hostViewTime[host]!=now) {
         new Float:angle[3];pev(host,pev_v_angle,angle);
         angle_vector(angle,ANGLEVECTOR_FORWARD,g_hostFwd[host]);
         angle_vector(angle,ANGLEVECTOR_RIGHT,g_hostRight[host]);
         angle_vector(angle,ANGLEVECTOR_UP,g_hostUp[host]);
         new Float:ofs[3];pev(host,pev_origin,g_hostEye[host]);pev(host,pev_view_ofs,ofs);
         for(new j=0;j<3;j++)g_hostEye[host][j]+=ofs[j];
         g_hostViewTime[host]=now;
      }
      axes=true;
   }
   new Float:dir[3],Float:to[3],Float:den=0.0,Float:num=0.0;
   for(new j=0;j<3;j++){
      dir[j]=shiftedB[j]-shiftedA[j];to[j]=g_puffPos[c][i][j]-shiftedA[j];
      den+=dir[j]*g_hostFwd[host][j];num+=to[j]*g_hostFwd[host][j];
   }
   if(floatabs(den)<0.001)continue;
   new Float:t=num/den;
   if(t<0.0 || t>1.0)continue;
   new Float:u=0.0,Float:v=0.0;
   for(new j=0;j<3;j++){new Float:delta=dir[j]*t-to[j];u+=delta*g_hostRight[host][j];v-=delta*g_hostUp[host][j];}
   new Float:scale=g_puffLastScale[c][i]; if(scale<=0.1)continue;
   u/=scale; v/=scale; radius/=scale;
   if(floatabs(u)>64.0+radius || floatabs(v)>64.0+radius)continue;
   // One mask per existing puff. Keep an already visible, older opening
   // during its initial hold rather than replacing it on the next shot.
   // Unrelated cells still select their own new opening immediately.
   new bool:held=elapsed<g_rayHold[r]&&floatabs(u)<=60.0&&floatabs(v)<=60.0&&evict>0.98;
   if((held&&!bestHeld)||(held&&bestHeld&&g_rayStart[r]<bestStart)||(!held&&!bestHeld&&radius>best))
   {
       best=radius;bu=u;bv=v;bestStart=g_rayStart[r];bestHeld=held;pickedRay=r;
   }

 }
 if(best<2.0)return FMRES_IGNORED;
    new Float:viewFactor=1.0;
    if(get_pcvar_num(g_cvarInsideMask))
    {
        new Float:factor=inside_mask_factor(host,c);viewFactor=factor;
        if(factor<1.0)
        {
            best*=factor;g_insideMaskScaled++;
            if(factor>=0.899)g_outsideMaskScaled++;
            else if(factor>0.601)g_edgeMaskScaled++;
            if(best<2.0){g_insideMaskClosed++;return FMRES_IGNORED;}
        }
    }
    new stage=(best>=15.5)?3:((best>=11.4)?2:((best>=6.0)?1:0));
    // Exact V14.2 inside behavior: no angular guard for confirmed
    // interior or strongly covered edge. Weak fringe blends to exterior.
    if(is_user_alive(host)&&!pev(host,pev_iuser1)&&viewFactor>0.72)
    {
        new Float:depth=0.0;
        for(new j=0;j<3;j++)depth+=(g_puffPos[c][i][j]-g_hostEye[host][j])*g_hostFwd[host][j];
        if(depth<128.0)
        {
            new originalStage=stage;
            new Float:t=clampf((depth-72.0)/56.0,0.0,1.0);
            t=t*t*(3.0-2.0*t);
            new Float:allowed=floatmax(depth,0.0)*(0.14+0.10*t);
            new Float:currentScale=g_puffLastScale[c][i];
            new Float:w=clampf((viewFactor-0.72)/0.18,0.0,1.0);
            w=w*w*(3.0-2.0*w);
            allowed=allowed*w+floatmax(allowed,g_atlasFeatherRadius[3]*currentScale)*(1.0-w);
            new Float:exScale=viewFactor>=0.899?1.375:1.0;
            while(stage>=0&&g_atlasFeatherRadius[stage]*currentScale*exScale>allowed)stage--;
            // A nearby edge sprite must not block a legitimate held opening
            // solely because the larger exterior artwork exceeds its angular
            // cap. Reuse a small/mid aligned mask within the same cap.
            if(bestHeld&&depth>=20.0)
            {
                new bool:needSmall=stage<0;
                if(stage>=0)
                {
                    new Float:oldU,Float:oldV;
                    new oldMask=mask_frame(stage,bu,bv,oldU,oldV);
                    new Float:dx=bu-oldU,Float:dy=bv-oldV,Float:oldCore=g_baseMaskCore[stage]*exScale-0.35;
                    if(oldMask<=0||dx*dx+dy*dy>oldCore*oldCore)needSmall=true;
                }
                if(needSmall)
                {
                    // Finer local-position atlas, only where its original
                    // angular cap permits the small opening. No movement
                    // of the underlying smoke sprite or its opacity body.
                    if(get_pcvar_num(g_fineEnabled)&&g_fineModel>0&&6.0*currentScale<=allowed)
                    {
                        new x=floatround(bu/6.0)+8,y=floatround(bv/6.0)+8;
                        if(x>=0&&x<=16&&y>=0&&y<=16)
                        {
                            new f=g_fineFrames[y*17+x];new Float:du=bu-float(x-8)*6.0,Float:dv=bv-float(y-8)*6.0;
                            if(f>0&&du*du+dv*dv<=4.15*4.15){set_es(es,ES_ModelIndex,g_fineModel);set_es(es,ES_Frame,float(f));g_statsPackMask++;return FMRES_IGNORED;}
                        }
                    }
                    for(new a=min(3,originalStage+1);a>=0;a--)
                    {
                        new Float:au,Float:av;
                        new candidate=mask_frame(a,bu,bv,au,av);if(candidate<=0)continue;
                        new Float:dx=bu-au,Float:dy=bv-av,Float:d2=dx*dx+dy*dy;
                        new Float:mr=g_midMaskCore[a]-0.35,Float:sr=g_smallMaskCore[a]-0.35;
                        new smallModel=0;
                        if(g_smallMaskOuter[a]*currentScale<=allowed&&d2<=sr*sr)smallModel=g_insideCoreIndex;
                        else if(g_atlasFeatherRadius[a]*0.63*currentScale<=allowed&&d2<=mr*mr)smallModel=g_midCoreIndex;
                        if(smallModel>0)
                        {
                            set_es(es,ES_ModelIndex,smallModel);set_es(es,ES_Frame,float(candidate));g_statsPackMask++;return FMRES_IGNORED;
                        }
                    }
                }
            }
            if(stage<0){g_closeMaskUncut++;return FMRES_IGNORED;}
            if(stage<originalStage)g_closeMaskCapped++;
        }
    }


    // Exterior-only fringe guard. Retain the existing third layer and
    // restrict its localized cutouts when the visual event grazes the cloud.
    if(viewFactor>=0.899&&is_user_alive(host)&&!pev(host,pev_iuser1)&&pickedRay>=0)
    {
        new Float:bound=floatmax(1.0,g_cloudRadius[c]);
        new Float:edge2=dist2_point_segment(g_cloudCenter[c],g_rayA[pickedRay],g_rayB[pickedRay])/(bound*bound);
        new Float:offset=floatsqroot(bu*bu+bv*bv);
        if(edge2>0.56)stage=min(stage,1);
        if((g_puffRimTier[c][i]||g_puffBlendOuter[c][i])&&offset>37.0)
            while(stage>0&&offset+g_atlasFeatherRadius[stage]*1.375>61.0)stage--;
    }
    new Float:chosenU,Float:chosenV;
    new mask=mask_frame(stage,bu,bv,chosenU,chosenV);
    if(mask<=0)return FMRES_IGNORED;
    // Only far exterior center views during the held opening. If the
    // chosen atlas position misses the projected visual event, prefer a
    // nearby existing finer stage whose opaque body remains unchanged.
    if(viewFactor>=0.899&&bestHeld&&pickedRay>=0&&is_user_alive(host)&&!pev(host,pev_iuser1))
    {
        new Float:bound=floatmax(1.0,g_cloudRadius[c]);
        new Float:edge2=dist2_point_segment(g_cloudCenter[c],g_rayA[pickedRay],g_rayB[pickedRay])/(bound*bound);
        new Float:depth=0.0;
        for(new j=0;j<3;j++)depth+=(g_puffPos[c][i][j]-g_hostEye[host][j])*g_hostFwd[host][j];
        if(edge2<=0.56&&depth>=128.0&&bu*bu+bv*bv<61.0*61.0)
        {
            new const Float:cores[4]={4.159375,7.184375,9.453125,11.721875};
            new Float:du=bu-chosenU,Float:dv=bv-chosenV,Float:core=cores[stage]-0.35;
            if(du*du+dv*dv>core*core && stage!=2)
            {
                new Float:au,Float:av;
                new alt=mask_frame(2,bu,bv,au,av);
                new Float:dx=bu-au,Float:dy=bv-av,Float:altCore=cores[2]-0.35;
                if(alt>0&&dx*dx+dy*dy<=altCore*altCore){mask=alt;stage=2;chosenU=au;chosenV=av;}
            }
        }
    }
    // A tiny near mask is useful only when the true projected ray lies in
    // its transparent core. Far overlapping sprites keep the original atlas
    // so a coarse-grid miss cannot close the entire through-channel.
    if(viewFactor<=0.601&&is_user_alive(host)&&!pev(host,pev_iuser1))
    {
        new Float:depth=0.0;
        for(new j=0;j<3;j++)depth+=(g_puffPos[c][i][j]-g_hostEye[host][j])*g_hostFwd[host][j];
        if(depth>0.1&&depth<=80.0)
        {
            new model=get_es(es,ES_ModelIndex),insideIndex=0;
            if(model==g_coreModelIndex)insideIndex=g_insideCoreIndex;
            else if(model==g_outerModelIndex)insideIndex=g_insideOuterIndex;
            if(insideIndex>0)
            {
                new smallMask=0;
                if(small_mask_aligned(stage,bu,bv,chosenU,chosenV))smallMask=mask;
                else if(stage<3&&g_smallMaskOuter[stage+1]<=g_atlasFeatherRadius[stage])
                {
                    // Finer neighboring stage is permitted only if its
                    // entire small feather is no larger than original.
                    new Float:nextU,Float:nextV;
                    new candidate=mask_frame(stage+1,bu,bv,nextU,nextV);
                    if(candidate>0&&small_mask_aligned(stage+1,bu,bv,nextU,nextV)){smallMask=candidate;g_insideNextSmall++;}
                }
                if(smallMask>0){mask=smallMask;set_es(es,ES_ModelIndex,insideIndex);g_insideAtlasPackets++;}
                else
                {
                    // Mild intermediate mask only if the true ray lies within
                    // its transparent core; never sacrifice channel reliability.
                    new Float:du=bu-chosenU,Float:dv=bv-chosenV,Float:mr=g_midMaskCore[stage]-0.35;
                    new midIndex=0;
                    if(model==g_coreModelIndex)midIndex=g_midCoreIndex;
                    else if(model==g_outerModelIndex)midIndex=g_midOuterIndex;
                    if(midIndex>0&&du*du+dv*dv<=mr*mr){set_es(es,ES_ModelIndex,midIndex);g_insideMidPackets++;}
                    else g_insideAlignFallback++;
                }
            }
        }
        else g_insideDepthFallback++;
        // A coarse frame centre can miss the ray even on the unshrunk
        // original atlas. Only then try a finer existing stage with a
        // comparable small transparent core; no new assets or entities.
        new model2=get_es(es,ES_ModelIndex);
        new Float:du2=bu-chosenU,Float:dv2=bv-chosenV;
        new Float:baseCore=g_baseMaskCore[stage]-0.35;
        if(depth>0.1&&(model2==g_coreModelIndex||model2==g_outerModelIndex)&&du2*du2+dv2*dv2>baseCore*baseCore&&stage!=2)
        {
            new Float:altU,Float:altV;
            new altMask=mask_frame(2,bu,bv,altU,altV);
            new Float:altCore=(stage==0?g_smallMaskCore[2]:g_midMaskCore[2])-0.35;
            new Float:au=bu-altU,Float:av=bv-altV;
            if(altMask>0&&au*au+av*av<=altCore*altCore)
            {
                new altIndex=0;
                if(stage==0)altIndex=(model2==g_coreModelIndex?g_insideCoreIndex:g_insideOuterIndex);
                else altIndex=(model2==g_coreModelIndex?g_midCoreIndex:g_midOuterIndex);
                if(altIndex>0){mask=altMask;set_es(es,ES_ModelIndex,altIndex);g_insideMidPackets++;}
            }
        }
    }
    // Interior center: keep the small near-camera aperture unchanged.
    // Correct only a more distant layer that misses the actual projected
    // held visual channel; the closer aperture still limits visibility.
    if(viewFactor<=0.601&&bestHeld&&is_user_alive(host)&&!pev(host,pev_iuser1))
    {
        new Float:deep=0.0;
        for(new j=0;j<3;j++)deep+=(g_puffPos[c][i][j]-g_hostEye[host][j])*g_hostFwd[host][j];
        if(deep>80.0&&bu*bu+bv*bv<61.0*61.0)
        {
            new Float:du=bu-chosenU,Float:dv=bv-chosenV,Float:core=g_baseMaskCore[stage]-0.35;
            if(du*du+dv*dv>core*core)
            {
                new Float:au,Float:av;
                new alt=mask_frame(2,bu,bv,au,av);
                new Float:dx=bu-au,Float:dy=bv-av,Float:d2=dx*dx+dy*dy;
                new Float:baseCore=g_baseMaskCore[2]-0.35;
                if(alt>0&&d2<=baseCore*baseCore){mask=alt;set_es(es,ES_ModelIndex,g_coreModelIndex);}
                else if(alt>0&&deep>=128.0&&d2<=9.10*9.10){mask=alt;set_es(es,ES_ModelIndex,g_exteriorMaskIndex);}
            }
        }
    }
    // Dedicated bigger exterior hole artwork, normal animated body unchanged.
    // Inside uses smaller near/mid masks only where alignment allows; retain
    // deeper original masks to avoid losing the opening through overlap.
    if(viewFactor>=0.899&&g_exteriorMaskIndex>0&&is_user_alive(host)&&!pev(host,pev_iuser1))
    {
        new closeModel=g_exteriorMaskIndex;
        // In the refill phase only, use existing smaller artwork where
        // it remains aligned. Full hold and inside visuals stay identical.
        if(pickedRay>=0&&g_rayRecover[pickedRay]>0.001)
        {
            new Float:progress=clampf((now-g_rayStart[pickedRay]-g_rayHold[pickedRay])/g_rayRecover[pickedRay],0.0,1.0);
            new Float:du=bu-chosenU,Float:dv=bv-chosenV,Float:d2=du*du+dv*dv;
            new Float:baseCore=g_baseMaskCore[stage]-0.35,Float:midCore=g_midMaskCore[stage]-0.35;
            if(progress>=0.50&&d2<=baseCore*baseCore)closeModel=g_coreModelIndex;
            if(progress>=0.78&&g_midCoreIndex>0&&d2<=midCore*midCore)closeModel=g_midCoreIndex;
        }
        // Purely cosmetic, a short dense rim pulse travels through the
        // existing visible game-smoke cutout without delaying its opening.
        if(closeModel==g_exteriorMaskIndex&&bestHeld&&pickedRay>=0&&g_pulseMaskIndex>0&&get_pcvar_num(g_pulseEnabled))
        {
            new Float:age=now-g_rayStart[pickedRay];
            if(age<0.20)
            {
                new Float:dir[3],Float:len2=0.0,Float:along=0.0;
                for(new j=0;j<3;j++){dir[j]=g_rayB[pickedRay][j]-g_rayA[pickedRay][j];len2+=dir[j]*dir[j];along+=(g_puffPos[c][i][j]-g_cloudCenter[c][j])*dir[j];}
                new Float:bound=floatmax(1.0,g_cloudRadius[c]);
                new Float:offset=len2>1.0?clampf(0.5+along/(2.0*bound*floatsqroot(len2)),0.0,1.0):0.0;
                new Float:phase=0.065*offset;
                if(age>=phase&&age<phase+0.12)closeModel=g_pulseMaskIndex;
            }
        }
        set_es(es,ES_ModelIndex,closeModel);
    }
    set_es(es,ES_Frame,float(mask));
    g_statsPackMask++;

 return FMRES_IGNORED;
}
// Snap projected hole center to a compact atlas's nearest valid position.
stock bool:small_mask_aligned(stage,Float:u,Float:v,Float:chosenU,Float:chosenV)
{
    new Float:du=u-chosenU,Float:dv=v-chosenV,Float:r=g_smallMaskCore[stage]-0.35;
    return du*du+dv*dv<=r*r;
}
stock mask_frame(stage,Float:u,Float:v,&Float:chosenU,&Float:chosenV)
{
    new n=g_maskGrid[stage];
    new Float:step=g_maskStep[stage], Float:mid=float(n-1)*0.5;
    new ix=clamp(floatround(u/step+mid),0,n-1);
    new iy=clamp(floatround(v/step+mid),0,n-1);
    new frame=g_maskFrame[stage][iy*n+ix];
    chosenU=(float(ix)-mid)*step;chosenV=(float(iy)-mid)*step;
    if(frame)return frame;
    new Float:closest=999999.0;
    for(new j=max(0,iy-1);j<=min(n-1,iy+1);j++)
    {
        for(new i=max(0,ix-1);i<=min(n-1,ix+1);i++)
        {
            new f=g_maskFrame[stage][j*n+i];
            if(!f)continue;
            new Float:dx=(float(i)-mid)*step-u,Float:dy=(float(j)-mid)*step-v;
            new Float:d=dx*dx+dy*dy;
            if(d<closest){closest=d;frame=f;chosenU=(float(i)-mid)*step;chosenV=(float(j)-mid)*step;}
        }
    }
    return frame;
}

public event_round_start()
{
 arrayset(g_roundAcquired,false,sizeof g_roundAcquired);arrayset(g_roundUsed,false,sizeof g_roundUsed);
 arrayset(g_viewNext,0,sizeof g_viewNext);
 remove_task(TASK_CARRIED);set_task(0.30,"round_mark_carried",TASK_CARRIED);
	kill_all_clouds();
 arrayset(g_managedUntil,0,sizeof g_managedUntil);
 arrayset(g_settleActive,false,sizeof g_settleActive);
 arrayset(g_settleReserve,0,sizeof g_settleReserve);
 if(g_settleTask){remove_task(TASK_SETTLE);g_settleTask=false;}
}

public cmd_smoke(id, level, cid)
{
	if (!cmd_access(id, level, cid, 4))
		return PLUGIN_HANDLED;

	new arg[32];
	new Float:origin[3];
	for (new i = 0; i < 3; i++)
	{
		read_argv(i + 1, arg, charsmax(arg));
		origin[i] = str_to_float(arg);
		if (origin[i] < -100000.0 || origin[i] > 100000.0)
		{
			console_print(id, "[smoke] Invalid coordinates.");
			return PLUGIN_HANDLED;
		}
	}

	new Float:radius = 0.0;
	if (read_argc() >= 5)
	{
		read_argv(4, arg, charsmax(arg));
		radius = str_to_float(arg);
	}

	new slot = spawn_smoke(origin, radius);
	if (slot <= 0)
	{
		console_print(id, "[smoke] Failed to spawn smoke.");
		return PLUGIN_HANDLED;
	}

	console_print(id, "[smoke] Spawned voxel smoke at %.0f %.0f %.0f (slot %d).",
		origin[0], origin[1], origin[2], slot);
	return PLUGIN_HANDLED;
}

public cmd_smoke_here(id, level, cid)
{
	if (!cmd_access(id, level, cid, 1))
		return PLUGIN_HANDLED;

	new arg[32];
	new Float:dist = 240.0;
	if (read_argc() >= 2)
	{
		read_argv(1, arg, charsmax(arg));
		dist = str_to_float(arg);
	}

	for (new p = 1; p <= get_maxplayers(); p++)
	{
		if (is_user_bot(p))
			continue;
		new src = p;
		if (!is_user_alive(p))
		{
			src = pev(p, pev_iuser2);
			if (src <= 0 || src > get_maxplayers() || !is_user_alive(src))
				continue;
		}
		new Float:origin[3], Float:angles[3], Float:fwd[3];
		pev(src, pev_origin, origin);
		pev(src, pev_v_angle, angles);
		engfunc(EngFunc_MakeVectors, angles);
		global_get(glb_v_forward, fwd);
		origin[0] += fwd[0] * dist;
		origin[1] += fwd[1] * dist;
		origin[2] += fwd[2] * dist;
		spawn_smoke(origin, 0.0);
		if (get_pcvar_num(g_cvarDebug))
			log_amx("smoke here: player %d src %d at %.0f %.0f %.0f", p, src, origin[0], origin[1], origin[2]);
	}
	return PLUGIN_HANDLED;
}

public cmd_smoke_cut(id, level, cid)
{
	if (!cmd_access(id, level, cid, 7))
		return PLUGIN_HANDLED;

	new arg[32];
	new Float:start[3], Float:stop[3];
	for (new i = 0; i < 3; i++)
	{
		read_argv(i + 1, arg, charsmax(arg));
		start[i] = str_to_float(arg);
	}
	for (new i = 0; i < 3; i++)
	{
		read_argv(i + 4, arg, charsmax(arg));
		stop[i] = str_to_float(arg);
	}

	new Float:core = clampf(get_pcvar_float(g_cvarHoleRadius), 4.0, 100.0);
	new Float:strength = clampf(get_pcvar_float(g_cvarHoleStrength), 0.0, 1.0);
	new Float:hold = clampf(get_pcvar_float(g_cvarHoleLifetime), 0.0, 10.0);
	new Float:recover = clampf(get_pcvar_float(g_cvarHoleRecovery), 0.05, 5.0);
	new n = damage_smoke_line(start, stop, core, strength, hold, recover);
	console_print(id, "[smoke] Test cut hit %d cells.", n);
	if (get_pcvar_num(g_cvarDebug))
		log_amx("smoke cut: cells %d core %.0f ray %.0f %.0f %.0f -> %.0f %.0f %.0f",
			n, core, start[0], start[1], start[2], stop[0], stop[1], stop[2]);
	return PLUGIN_HANDLED;
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

stock Float:clampf(Float:value, Float:low, Float:high)
{
	if (value < low)
		return low;
	if (value > high)
		return high;
	return value;
}

stock bool:any_cloud_alive()
{
	for (new i = 0; i < MAX_CLOUDS; i++)
		if (g_cloudAlive[i])
			return true;
	return false;
}

// Fast reject: does the segment a-b pass near any cloud?
stock bool:segment_hits_clouds(const Float:start[3], const Float:stop[3], Float:margin)
{
	for (new i = 0; i < MAX_CLOUDS; i++)
	{
		if (!g_cloudAlive[i])
			continue;
		new Float:d2 = dist2_point_segment(g_cloudCenter[i], start, stop);
		new Float:limit = g_cloudRadius[i] + margin;
		if (d2 <= limit * limit)
			return true;
	}
	return false;
}

// Find the nearest `budget` free cells around base with a flood fill.
// Returns how many cells were put in g_pick[] (sorted nearest first).
stock collect_cells(const Float:base[3], Float:rmax, Float:cell, budget, Float:floorZ, Float:height)
{
    arrayset(g_vis,false,sizeof g_vis);
    arrayset(g_qselected,false,sizeof g_qselected);
    new startVis=((GRID_K*GRID_D)+GRID_K)*GRID_D+GRID_K;
    g_vis[startVis]=true;
    g_qx[0]=0;g_qy[0]=0;g_qz[0]=0;
    g_qd[0]=0.0;g_qparent[0]=-1;g_qpath[0]=0;
    new head=0,tail=1;
    new Float:horizontal=floatmin(rmax,height*1.30);
    new Float:rmax2=horizontal*horizontal,Float:cell2=cell*cell;
    new Float:cur[3],Float:nxt[3],Float:frac;
    while(head<tail)
    {
        new parent=head++;
        new cx=g_qx[parent],cy=g_qy[parent],cz=g_qz[parent];
        for(new dir=0;dir<6;dir++)
        {
            new nx=cx,ny=cy,nz=cz;
            switch(dir) {
                case 0:nx++;case 1:nx--;case 2:ny++;case 3:ny--;case 4:nz++;default:nz--;
            }
            if(nx<-GRID_K||nx>GRID_K||ny<-GRID_K||ny>GRID_K||nz<0||nz>GRID_K)continue;
            new vi=((nx+GRID_K)*GRID_D+(ny+GRID_K))*GRID_D+(nz+GRID_K);
            if(g_vis[vi]||tail>=MAX_VISITED||base[2]+float(nz)*cell>floorZ+height-24.0)continue;
            // A grounded plume with taller upward envelope, not a centered sphere.
            new Float:z=float(nz)-0.55;
            new Float:d2=(float(nx*nx+ny*ny)+0.64*z*z)*cell2;
            if(d2>rmax2)continue;
            cur[0]=base[0]+float(cx)*cell;cur[1]=base[1]+float(cy)*cell;cur[2]=base[2]+float(cz)*cell;
            nxt[0]=base[0]+float(nx)*cell;nxt[1]=base[1]+float(ny)*cell;nxt[2]=base[2]+float(nz)*cell;
            if(engfunc(EngFunc_PointContents,nxt)==CONTENTS_SOLID)continue;
            engfunc(EngFunc_TraceLine,cur,nxt,IGNORE_MONSTERS,-1,g_traceHandle);
            get_tr2(g_traceHandle,TR_flFraction,frac);
            if(frac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))continue;
            g_vis[vi]=true;g_qx[tail]=nx;g_qy[tail]=ny;g_qz[tail]=nz;
            g_qparent[tail]=parent;g_qpath[tail]=g_qpath[parent]+1;
            // Prefer dense central lower/upper layers, but penalize inaccessible detours.
            new Float:rise=float(nz)-0.85;
            g_qd[tail]=(float(nx*nx+ny*ny)+0.65*rise*rise+0.10*float(g_qpath[tail]))*cell2;
            if(nz<0)g_qd[tail]+=cell2*1.2;
            tail++;
        }
    }
    // Select only connected frontier cells. Never strand a selected puff behind
    // a wall simply because its Euclidean position is close to the grenade.
    new count=1;
    g_pick[0]=0;g_qselected[0]=true;
    while(count<budget&&count<tail)
    {
        new best=-1;new Float:score=999999999.0;
        for(new i=1;i<tail;i++)
        {
            if(g_qselected[i]||!g_qselected[g_qparent[i]])continue;
            if(g_qd[i]<score){score=g_qd[i];best=i;}
        }
        if(best<0)break;
        g_pick[count++]=best;g_qselected[best]=true;
    }
    return count;
}

// True if a cloud cell already lives at this grid centre (merge check).
stock bool:cell_taken(slot, const Float:center[3], Float:cell)
{
	new Float:lim2 = cell * cell * 0.55;
	for (new i = 0; i < g_puffCount[slot]; i++)
	{
		if (g_puffEnt[slot][i] <= 0)
			continue;
		new Float:dx = g_puffPos[slot][i][0] - center[0];
		new Float:dy = g_puffPos[slot][i][1] - center[1];
		new Float:dz = g_puffPos[slot][i][2] - center[2];
		if (dx * dx + dy * dy + dz * dz < lim2)
			return true;
	}
	return false;
}

stock Float:random_jitter(Float:cell)
{
	return random_float(-0.17 * cell, 0.17 * cell);
}

// Conservative local clearance. A sprite's radial support is at most 67*scale,
// but its billboard rotates with the viewer. Keep the support inside nearby
// solid side planes rather than only testing whether its center is free.
// 8 horizontal probes plus 1 up, at spawn only. No down probe: ground contact
// is intentional and the world clips opaque floor geometry.
stock Float:wall_clearance(const Float:pos[3],Float:want,Float:margin,Float:normal[3])
{
    new const Float:dirs[9][3]={
        {1.0,0.0,0.0},{0.7071068,0.7071068,0.0},{0.0,1.0,0.0},
        {-0.7071068,0.7071068,0.0},{-1.0,0.0,0.0},{-0.7071068,-0.7071068,0.0},
        {0.0,-1.0,0.0},{0.7071068,-0.7071068,0.0},{0.0,0.0,1.0}
    };
    new Float:range=(want+margin+3.0)*1.12;
    new Float:best=want+margin+1.0,Float:target[3],Float:frac,Float:n[3],Float:hit[3];
    normal[0]=0.0;normal[1]=0.0;normal[2]=0.0;
    for(new d=0;d<9;d++)
    {
        for(new j=0;j<3;j++)target[j]=pos[j]+dirs[d][j]*range;
        engfunc(EngFunc_TraceLine,pos,target,IGNORE_MONSTERS,-1,g_traceHandle);
        g_wallProbes++;
        get_tr2(g_traceHandle,TR_flFraction,frac);
        if(get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid)){
            normal[0]=0.0;normal[1]=0.0;normal[2]=0.0;return 0.0;
        }
        if(frac>=0.999)continue;
        get_tr2(g_traceHandle,TR_vecPlaneNormal,n);get_tr2(g_traceHandle,TR_vecEndPos,hit);
        // Ignore floor-like slopes only when they don't also form a side barrier.
        // Upward-facing planes reached by horizontal rays still count conservatively.
        new Float:nd2=0.0,Float:dot=0.0;
        for(new j=0;j<3;j++){nd2+=n[j]*n[j];dot+=(hit[j]-pos[j])*n[j];}
        new Float:clear=nd2>0.5?floatabs(dot)/floatsqroot(nd2):frac*range*0.88;
        if(clear<best)
        {
            best=clear;
            if(nd2>0.5){
                for(new j=0;j<3;j++)normal[j]=n[j]/floatsqroot(nd2);
            }else{
                for(new j=0;j<3;j++)normal[j]=-dirs[d][j];
            }
        }
    }
    return best;
}
stock Float:wall_fit(Float:pos[3],Float:scale,Float:margin,&reprobes,slot,count,bool:allowStrip,&stripAttempts,&bool:stripDone,Float:verticalClear)
{
    new Float:want=67.0*scale,Float:n[3],Float:clear=wall_clearance(pos,want,margin,n);
    if(clear>=want+margin)return scale;
    // Side-wall strip only: preserve the currently approved center and outer
    // frontier. A previously added large neighbor must cover the interior,
    // so the donor can be smaller and closer to the solid side plane.
    if(allowStrip&&stripAttempts<6&&clear>=24.0&&clear<=55.0&&floatabs(n[2])<0.25)
    {
        new bool:overlap=false;
        for(new j=0;j<count;j++)
        {
            if(g_puffScale[slot][j]>=0.55&&point_distance(g_puffPos[slot][j],pos)<=62.0){overlap=true;break;}
        }
        if(overlap)
        {
            stripAttempts++;
            new Float:horizontal=floatsqroot(n[0]*n[0]+n[1]*n[1]);
            if(horizontal>0.8)
            {
                new Float:candidate[3],Float:shift=clampf(clear-29.0,0.0,20.0);
                candidate[0]=pos[0]-n[0]/horizontal*shift;candidate[1]=pos[1]-n[1]/horizontal*shift;candidate[2]=pos[2];
                new Float:frac,Float:small=floatmin(scale,0.42),Float:smallWant=67.0*small;
                engfunc(EngFunc_TraceLine,pos,candidate,IGNORE_MONSTERS,-1,g_traceHandle);g_wallProbes++;
                get_tr2(g_traceHandle,TR_flFraction,frac);
                if(frac>=0.999&&!get_tr2(g_traceHandle,TR_StartSolid)&&!get_tr2(g_traceHandle,TR_AllSolid)&&engfunc(EngFunc_PointContents,candidate)!=CONTENTS_SOLID)
                {
                    new Float:nn[3],Float:fit=wall_clearance(candidate,smallWant,margin,nn);
                    new Float:out=floatmin(small,(fit-margin)/67.0);
                    // Same conservative margin as before. New footprint must
                    // fit entirely within original nominal sprite support.
                    if(out>=0.29&&shift+67.0*out<=want+0.01)
                    {
                        // Keep the measured V15d donor as safe fallback. Try
                        // a wider, less wallward donor only if its effective
                        // support contains the old one and remains inside the
                        // original nominal support, including the height cap.
                        if(get_pcvar_num(g_cvarWallJoin)&&shift>=4.0&&verticalClear>67.0*out+4.0)
                        {
                            new Float:shift2=clampf(clear-37.0,0.0,20.0);
                            new Float:delta=shift-shift2;
                            if(delta>=4.0)
                            {
                                new Float:join[3],Float:f2;
                                join[0]=pos[0]-n[0]/horizontal*shift2;
                                join[1]=pos[1]-n[1]/horizontal*shift2;
                                join[2]=pos[2];
                                engfunc(EngFunc_TraceLine,pos,join,IGNORE_MONSTERS,-1,g_traceHandle);g_wallProbes++;
                                get_tr2(g_traceHandle,TR_flFraction,f2);
                                if(f2>=0.999&&!get_tr2(g_traceHandle,TR_StartSolid)&&!get_tr2(g_traceHandle,TR_AllSolid)&&engfunc(EngFunc_PointContents,join)!=CONTENTS_SOLID)
                                {
                                    new Float:jn[3],Float:max2=floatmin(scale,0.54);
                                    new Float:fit2=wall_clearance(join,67.0*max2,margin,jn);
                                    new Float:out2=floatmin(max2,(fit2-margin)/67.0);
                                    new Float:r1=floatmin(67.0*out,verticalClear);
                                    new Float:r2=floatmin(67.0*out2,verticalClear);
                                    if(r2>=r1+delta-0.10&&r2>=r1+4.0&&shift2+67.0*out2<=want+0.01)
                                    {
                                        for(new j=0;j<3;j++)pos[j]=join[j];
                                        stripDone=true;return out2;
                                    }
                                }
                            }
                        }
                        for(new j=0;j<3;j++)pos[j]=candidate[j];
                        stripDone=true;return out;
                    }
                }
            }
        }
    }
    // Slight inward shift preserves as much puff density as possible; bounded
    // to one try per puff, and MAX_WALL_REPROBES per cloud.
    if(clear<want*0.8&&reprobes<MAX_WALL_REPROBES)
    {
        new Float:len2=n[0]*n[0]+n[1]*n[1]+n[2]*n[2];
        if(len2>0.5)
        {
            new Float:candidate[3],Float:shift=clampf(want*0.8-clear,5.0,20.0);
            for(new j=0;j<3;j++)candidate[j]=pos[j]+n[j]*shift;
            new Float:frac;
            engfunc(EngFunc_TraceLine,pos,candidate,IGNORE_MONSTERS,-1,g_traceHandle);
            g_wallProbes++;reprobes++;
            get_tr2(g_traceHandle,TR_flFraction,frac);
            if(frac>=0.999&&!get_tr2(g_traceHandle,TR_StartSolid)&&!get_tr2(g_traceHandle,TR_AllSolid)&&engfunc(EngFunc_PointContents,candidate)!=CONTENTS_SOLID)
            {
                new Float:nn[3],Float:better=wall_clearance(candidate,want,margin,nn);
                if(better>clear+2.0){
                    for(new j=0;j<3;j++)pos[j]=candidate[j];
                    clear=better;g_wallNudges++;
                }
            }
        }
    }
    new Float:safe=clear-margin;
    // Never expand a puff based on clearance. A practically unusable puff is
    // skipped, not forced to a min size which would knowingly leak.
    if(safe<5.0){g_wallSkipped++;return 0.0;}
    new Float:out=floatmin(scale,safe/67.0);
    if(out<scale-0.01)g_wallTrimmed++;
    return out;
}
/* Reduce deep floor intersections of large view-facing lower billboards.
   Preserve some smaller contact puffs in existing slots. The actual local
   upward supporting plane and original wall margin must both remain valid. */
stock bool:floor_tier_fit(Float:pos[3],&Float:scale,Float:scaleBase,Float:floorZ,Float:height,Float:margin,bool:wallclip,bool:contact)
{
    new Float:localFloor;
    if(!ground_support(pos,-1,72.0,localFloor))return false;
    if(floatabs(localFloor-floorZ)>36.0)return false;
    new Float:available=floorZ+height-localFloor;
    if(available<48.0)return false;
    new Float:nextScale=scale;
    if(contact)nextScale=floatmin(nextScale,scaleBase*0.60);
    nextScale=floatmin(nextScale,(available+8.0)/134.0);
    if(nextScale<0.29||(!contact&&nextScale<scale*0.80))return false;
    new Float:targetZ=localFloor+67.0*nextScale-8.0;
    if(targetZ<=pos[2]+2.0)return false;
    new Float:candidate[3],Float:frac;
    candidate[0]=pos[0];candidate[1]=pos[1];candidate[2]=targetZ;
    engfunc(EngFunc_TraceLine,pos,candidate,IGNORE_MONSTERS,-1,g_traceHandle);
    get_tr2(g_traceHandle,TR_flFraction,frac);
    if(frac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid)||engfunc(EngFunc_PointContents,candidate)==CONTENTS_SOLID)return false;
    if(wallclip)
    {
        new Float:n[3],Float:clear=wall_clearance(candidate,67.0*nextScale,margin,n);
        new Float:safe=floatmin(nextScale,(clear-margin)/67.0);
        if(safe<nextScale*0.90||safe<0.29)return false;
        nextScale=safe;
    }
    // No enlarged radius, floating floor gap or violation of global height.
    if(nextScale>scale||candidate[2]-67.0*nextScale-localFloor>6.0||candidate[2]+67.0*nextScale>floorZ+height+0.01)return false;
    pos[2]=candidate[2];scale=nextScale;return true;
}
/* Remove an owned render entity and compact records; logical source stays
   alive independently. No extra edict allocation when pressure rebalances. */
stock remove_puff(slot,index)
{
    new ent=g_puffEnt[slot][index],last=g_puffCount[slot]-1;
    if(ent>0&&ent<sizeof g_entSlot)g_entSlot[ent]=0;
    if(ent>0&&pev_valid(ent)&&pev(ent,pev_iuser1)==slot+1)
    {
        set_pev(ent,pev_iuser1,0);set_pev(ent,pev_effects,EF_NODRAW);
        engfunc(EngFunc_RemoveEntity,ent);
    }
    if(index!=last)
    {
        g_puffEnt[slot][index]=g_puffEnt[slot][last];
        g_puffStart[slot][index]=g_puffStart[slot][last];
        g_puffSeed[slot][index]=g_puffSeed[slot][last];
        g_puffGrow[slot][index]=g_puffGrow[slot][last];
        g_puffScale[slot][index]=g_puffScale[slot][last];
        g_puffBaseAlpha[slot][index]=g_puffBaseAlpha[slot][last];
        g_puffEnd[slot][index]=g_puffEnd[slot][last];
        g_puffLum[slot][index]=g_puffLum[slot][last];
        g_puffBlendOuter[slot][index]=g_puffBlendOuter[slot][last];
        g_puffRimTier[slot][index]=g_puffRimTier[slot][last];
        g_puffToneLevel[slot][index]=g_puffToneLevel[slot][last];
        g_puffPhase[slot][index]=g_puffPhase[slot][last];
        g_puffLastAmt[slot][index]=g_puffLastAmt[slot][last];
        g_puffLastScale[slot][index]=g_puffLastScale[slot][last];
        g_puffHitAt[slot][index]=g_puffHitAt[slot][last];
        g_puffHitDepth[slot][index]=g_puffHitDepth[slot][last];
        g_puffHitDelay[slot][index]=g_puffHitDelay[slot][last];
        g_puffHitHeal[slot][index]=g_puffHitHeal[slot][last];
        for(new j=0;j<3;j++)g_puffPos[slot][index][j]=g_puffPos[slot][last][j];
        new moved=g_puffEnt[slot][index];
        if(moved>0&&moved<sizeof g_entSlot)g_entPuff[moved]=index;
    }
    g_puffEnt[slot][last]=0;g_puffCount[slot]--;
}
stock bool:prune_pressure(exclude,&total)
{
    new chosen=-1,largest=1;
    for(new c=0;c<MAX_CLOUDS;c++)if(c!=exclude&&g_puffCount[c]>largest){largest=g_puffCount[c];chosen=c;}
    if(chosen<0)return false;
    // Rotate over selected frontier, retaining anchor and broad distribution.
    new i=1+(g_pruneCursor[chosen]++%(largest-1));
    remove_puff(chosen,i);total--;g_statsPruned++;return true;
}
stock bool:share_existing_puff(slot,const Float:pos[3],Float:cell,Float:newEnd)
{
    if(!get_pcvar_num(g_cvarShareOverlap))return false;
    new bestSlot=-1,bestIndex=-1;new Float:best=cell*cell*0.52;
    new Float:now=get_gametime();new bool:profile=get_pcvar_num(g_cvarProfile)!=0;
    for(new c=0;c<MAX_CLOUDS;c++)
    {
        if(c==slot||!g_cloudAlive[c]||!g_puffCount[c])continue;
        new Float:bound=g_cloudRadius[c]+cell;
        if(dist2_point_segment(g_cloudCenter[c],pos,pos)>bound*bound)continue;
        for(new i=0;i<g_puffCount[c];i++)
        {
            if(g_puffEnd[c][i]<=now)continue;
            if(profile)g_profShareChecks++;
            new Float:d=dist2_point_segment(pos,g_puffPos[c][i],g_puffPos[c][i]);
            if(d<best){best=d;bestSlot=c;bestIndex=i;}
        }
    }
    if(bestSlot<0)return false;
    new Float:frac;if(profile)g_profShareTraces++;engfunc(EngFunc_TraceLine,pos,g_puffPos[bestSlot][bestIndex],IGNORE_MONSTERS,-1,g_traceHandle);
    get_tr2(g_traceHandle,TR_flFraction,frac);
    if(frac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))return false;
    // Extend the shared cell only, not all older cells in the owner cloud.
    g_puffEnd[bestSlot][bestIndex]=floatmax(g_puffEnd[bestSlot][bestIndex],newEnd);
    g_cloudEnd[bestSlot]=floatmax(g_cloudEnd[bestSlot],newEnd);
    g_statsShared++;return true;
}
stock bool:slice_clear(const Float:at[3],Float:scale)
{
    // Texture nonzero support x +/-122, z +/-24. Padded radial envelope;
    // 3 levels and 12 rays with chord checks, bounded spawn-only work.
    new Float:rad=124.0*scale*1.036+3.0,Float:frac,Float:center[3],Float:ring[12][3];
    for(new z=-1;z<=1;z++)
    {
        center[0]=at[0];center[1]=at[1];center[2]=at[2]+float(z)*24.0*scale;
        if(engfunc(EngFunc_PointContents,center)==CONTENTS_SOLID)return false;
        engfunc(EngFunc_TraceLine,at,center,IGNORE_MONSTERS,-1,g_traceHandle);get_tr2(g_traceHandle,TR_flFraction,frac);
        if(frac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))return false;
        for(new j=0;j<12;j++)
        {
            new Float:a=float(j)*30.0;
            ring[j][0]=center[0]+floatcos(a,degrees)*rad;ring[j][1]=center[1]+floatsin(a,degrees)*rad;ring[j][2]=center[2];
            if(engfunc(EngFunc_PointContents,ring[j])==CONTENTS_SOLID)return false;
            engfunc(EngFunc_TraceLine,center,ring[j],IGNORE_MONSTERS,-1,g_traceHandle);get_tr2(g_traceHandle,TR_flFraction,frac);
            if(frac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))return false;
        }
        for(new j=0;j<12;j++)
        {
            engfunc(EngFunc_TraceLine,ring[j],ring[(j+1)%12],IGNORE_MONSTERS,-1,g_traceHandle);get_tr2(g_traceHandle,TR_flFraction,frac);
            if(frac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))return false;
        }
    }
    return true;
}
stock bool:choose_slices(c,const Float:base[3],Float:floorZ,Float:height,Float:radius)
{
    new donors[SLICE_COUNT],Float:scales[SLICE_COUNT],Float:pos[SLICE_COUNT][3];
    new Float:dx=g_cloudCenter[c][0]-base[0],Float:dy=g_cloudCenter[c][1]-base[1],Float:off=floatsqroot(dx*dx+dy*dy);
    new Float:sc=floatmin(1.32,floatmin((radius-off)/124.0,height/(4.5*24.0)));
    if(sc<1.0)return false;
    // Three layers, with broad horizontal coverage and overlapping vertical support.
    // A narrow cloud that cannot fit all three uses the original representation.
    for(new k=0;k<SLICE_COUNT;k++)
    {
        pos[k][0]=g_cloudCenter[c][0];pos[k][1]=g_cloudCenter[c][1];
        pos[k][2]=floorZ+height*(0.225+float(k)*0.275);
        new Float:cap=floatmin((pos[k][2]-floorZ-1.0)/24.0,(floorZ+height-pos[k][2]-1.0)/24.0);
        scales[k]=floatmin(sc,cap);
        if(scales[k]<1.0||!slice_clear(pos[k],scales[k]))return false;
        new best=-1;new Float:dist=99999999.0;
        for(new i=0;i<g_puffCount[c];i++)
        {
            new ent=g_puffEnt[c][i];if(ent<=0)continue;
            new bool:used=false;
            for(new z=0;z<k;z++)if(donors[z]==ent)used=true;
            if(used)continue;
            new Float:d=point_distance(pos[k],g_puffPos[c][i]);if(d<dist){dist=d;best=i;}
        }
        if(best<0||dist>80.0)return false;
        donors[k]=g_puffEnt[c][best];
    }
    for(new k=0;k<SLICE_COUNT;k++)
    {
        g_sliceEnt[c][k]=donors[k];g_sliceScale[c][k]=scales[k];
        for(new j=0;j<3;j++)g_slicePos[c][k][j]=pos[k][j];
    }
    return true;
}
stock spawn_smoke(const Float:origin[3], Float:radiusOverride, Float:floorOverride=999999.0)
{
	if (!get_pcvar_num(g_cvarEnabled))
		return 0;

	new Float:now = get_gametime();
	new Float:radius = get_pcvar_float(g_cvarRadius);
	if (radiusOverride > 0.0)
		radius = radiusOverride;
	radius = clampf(radius, 60.0, 200.0);

	new Float:cell = get_pcvar_float(g_cvarCell);
	cell = clampf(cell, 24.0, 64.0);

	new Float:quality = get_pcvar_float(g_cvarQuality);
	if (quality <= 0.0)
		quality = 1.0;
	new budget = floatround(get_pcvar_float(g_cvarPuffs) * quality);
	if (budget < 16)
		budget = 16;
	if (budget > MAX_PUFFS)
		budget = MAX_PUFFS;

	new Float:sizePct = clampf(get_pcvar_float(g_cvarSize), 50.0, 400.0);
	new Float:scaleBase = sizePct / 100.0;
	new Float:lifetime = clampf(get_pcvar_float(g_cvarLifetime), 3.0, 60.0);
	new Float:expand = clampf(get_pcvar_float(g_cvarExpandTime), 0.2, 5.0);
	new Float:drift = get_pcvar_num(g_cvarWallClip)?0.0:clampf(get_pcvar_float(g_cvarDrift), 0.0, 20.0);
	new Float:halfMax = 64.0 * scaleBase * 1.15;

	new maxClouds = get_pcvar_num(g_cvarMaxClouds);
	if (maxClouds < 1)
		maxClouds = 1;
	if (maxClouds > MAX_CLOUDS)
		maxClouds = MAX_CLOUDS;

	// Grid base: the cell centre at the grenade. Lift it if the grenade
	// rests inside the floor so the flood fill can start in free space.
	new Float:base[3];
	base[0] = origin[0];
	base[1] = origin[1];
    base[2]=origin[2];
    new Float:floorZ=floorOverride,Float:height=clampf(get_pcvar_float(g_cvarHeight),96.0,192.0);
    if(floorZ>999998.0&&!ground_support(origin,-1,72.0,floorZ))floorZ=origin[2]-16.0;
    base[2]=floorZ+16.0;
    for (new k = 0; k < 4; k++)
	{
		if (engfunc(EngFunc_PointContents, base) != CONTENTS_SOLID)
			break;
		base[2] += cell * 0.5;
	}

 new total=0,slot=-1,owners=0;
 for(new i=0;i<MAX_CLOUDS;i++) {
  total+=g_puffCount[i];if(g_puffCount[i])owners++;
  if(i<maxClouds && !g_cloudAlive[i] && slot<0) slot=i;
 }
 new limit=clamp(get_pcvar_num(g_cvarBudget),48,192);
 new pendingSlots,reserved;pending_count(pendingSlots,reserved);
 new available=0;for(new j=0;j<maxClouds;j++)if(!g_cloudAlive[j])available++;
 if(slot<0||available<=pendingSlots||base[2]>floorZ+height-24.0||engfunc(EngFunc_PointContents,base)==CONTENTS_SOLID)return 0;
 new oldCount=0,addLimit=budget;
 new bool:merged=false;
 new headroom=global_get(glb_maxEntities)-entity_count()-96;
 new remaining=min(limit-total,headroom);
 new quota=budget;
 if(remaining<budget) quota=clamp(limit/(owners+1),1,budget);
 new Float:newEnd=now+lifetime;
 // Preserve V15g sharing whenever any additional source appears.
 for(new k=0;k<MAX_CLOUDS;k++)g_sliceEnt[k][0]=0;
 g_sliceHurt[slot]=0.0;
 for(new h=1;h<=32;h++)g_sliceCheck[h][slot]=-1.0;
 g_cloudAlive[slot]=true;
 clear_history(slot);
 g_sourceEnd[slot]=newEnd;g_cloudEnd[slot]=newEnd;g_cloudMatureAt[slot]=now+expand*1.06;
 g_puffCount[slot]=0;g_pruneCursor[slot]=0;
 for(new j=0;j<3;j++)g_sourceBase[slot][j]=base[j];
 // Coincident smoke source: retain a single visual cloud. Separated sources
 // still use the existing per-cell sharing and expand only uncovered space.
 for(new c=0;c<MAX_CLOUDS;c++)
 {
    if(!get_pcvar_num(g_cvarShareOverlap)||c==slot||!g_cloudAlive[c]||!g_puffCount[c]||g_cloudEnd[c]<=now||point_distance(base,g_sourceBase[c])>12.0)continue;
    engfunc(EngFunc_TraceLine,base,g_sourceBase[c],IGNORE_MONSTERS,-1,g_traceHandle);
    new Float:frac;get_tr2(g_traceHandle,TR_flFraction,frac);
    if(frac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||get_tr2(g_traceHandle,TR_AllSolid))continue;
    new reused=0;
    for(new i=0;i<g_puffCount[c];i++)if(g_puffEnd[c][i]>now){g_puffEnd[c][i]=floatmax(g_puffEnd[c][i],newEnd);reused++;}
    if(!reused)continue;
    g_cloudEnd[c]=floatmax(g_cloudEnd[c],newEnd);g_statsShared+=reused;
    for(new j=0;j<3;j++)g_cloudCenter[slot][j]=base[j];g_cloudRadius[slot]=0.0;
    new active=0;for(new k=0;k<MAX_CLOUDS;k++)if(g_cloudAlive[k]&&g_sourceEnd[k]>now)active++;
    g_statsPeakLogical=max(g_statsPeakLogical,active);
    if(!g_taskActive){g_taskActive=true;set_task(TICK_INTERVAL,"smoke_tick",TASK_TICK,_,_,"b");}
    if(get_pcvar_num(g_cvarDebug))log_amx("smoke coincident source slot %d reused %d allocated 0 global %d/%d",slot+1,reused,total,limit);
    return slot+1;
 }

	// Flood fill from the grenade: walls and floors stop the smoke.
	new cells = collect_cells(base, radius, cell, addLimit, floorZ, height);
	if (cells <= 0)
	{
		if (oldCount == 0)
			g_cloudAlive[slot] = false;
		return 0;
	}

    new Float:maxD=1.0;
    for(new q=0;q<cells;q++) {
        new qi2=g_pick[q];new Float:rank=float(g_qpath[qi2])+0.60*float(max(0,g_qz[qi2]));
        if(rank>maxD)maxD=rank;
    }

	new Float:cellCenter[3];
	new added = 0,shared=0;
    new reprobes=0;
    new probeStart=g_wallProbes,trimStart=g_wallTrimmed,nudgeStart=g_wallNudges,skipStart=g_wallSkipped;
    new bool:wallclip=get_pcvar_num(g_cvarWallClip)!=0;
    new Float:margin=clampf(get_pcvar_float(g_cvarWallMargin),1.0,12.0);
	new idx;new coreAdded=0;new stripAdded=0,stripAttempts=0;new floorLift=0,floorContact=0;new outerAdded=0,outerWallAdded=0;
	for (new k = 0; k < cells; k++)
	{
        if(get_pcvar_num(g_cvarProfile))g_profSpawnCandidates++;
		if (oldCount + added >= MAX_PUFFS)
			break;

		new qi = g_pick[k];
        new bool:sampled=quota>=cells||k==0||((k*quota)/cells)!=(((k-1)*quota)/cells);
		cellCenter[0] = base[0] + float(g_qx[qi]) * cell;
		cellCenter[1] = base[1] + float(g_qy[qi]) * cell;
		cellCenter[2] = base[2] + float(g_qz[qi]) * cell;
        // Keep outer frontier and central anchor. Redistribute only the eight
        // already-selected cardinal neighbours from the two lower levels.
        new bool:core=false;
        if(get_pcvar_num(g_cvarCorePuffs)&&coreAdded<8&&abs(g_qx[qi])+abs(g_qy[qi])==1&&g_qz[qi]<=1)
        {
            new Float:inner[3],Float:frac;
            inner[0]=base[0]+float(g_qx[qi])*cell*0.43;
            inner[1]=base[1]+float(g_qy[qi])*cell*0.43;
            inner[2]=floorZ+(g_qz[qi]==0?44.0:82.0);
            if(inner[2]<floorZ+height-24.0&&engfunc(EngFunc_PointContents,inner)!=CONTENTS_SOLID)
            {
                engfunc(EngFunc_TraceLine,base,inner,IGNORE_MONSTERS,-1,g_traceHandle);
                get_tr2(g_traceHandle,TR_flFraction,frac);
                if(frac>=0.999&&!get_tr2(g_traceHandle,TR_StartSolid)&&!get_tr2(g_traceHandle,TR_AllSolid))
                {
                    for(new j=0;j<3;j++)cellCenter[j]=inner[j];
                    core=true;
                }
            }
        }

		if (oldCount > 0 && cell_taken(slot, cellCenter, cell))
			continue;


		new Float:pos[3];
        // Smaller non-core displacement keeps the connected grid's
        // overlap consistent without changing its selected cell footprint.
        new Float:jitterCell=core?cell*0.45:cell*0.50;
        pos[0] = cellCenter[0] + random_jitter(jitterCell);
        pos[1] = cellCenter[1] + random_jitter(jitterCell);
        pos[2] = cellCenter[2] + random_jitter(jitterCell);

		// At pressure, retain distributed selected samples, but refresh
        // existing shared cells even on omitted samples.
        if(!sampled&&owners>0)
        {
            if(share_existing_puff(slot,pos,cell,newEnd)){shared++;continue;}
            if(!(shared>0&&k>=cells/2&&added<quota))continue;
        }
        new Float:jitterFrac;
        engfunc(EngFunc_TraceLine,cellCenter,pos,IGNORE_MONSTERS,-1,g_traceHandle);
        get_tr2(g_traceHandle,TR_flFraction,jitterFrac);
        if(jitterFrac<0.999||get_tr2(g_traceHandle,TR_StartSolid)||engfunc(EngFunc_PointContents,pos)==CONTENTS_SOLID) {
            pos[0]=cellCenter[0];pos[1]=cellCenter[1];pos[2]=cellCenter[2];
        }
        // The ceiling otherwise chops upper small puffs into isolated
        // balls. Lower their centres at most 12 units, only through free
        // space, then run the unchanged wall fit and exact height cap.
        if(!core&&g_qz[qi]>=2&&pos[2]>floorZ+height-42.0)
        {
            new Float:lower[3],Float:lowerFrac;
            lower[0]=pos[0];lower[1]=pos[1];
            lower[2]=floatmax(pos[2]-12.0,floorZ+height-48.0);
            engfunc(EngFunc_TraceLine,pos,lower,IGNORE_MONSTERS,-1,g_traceHandle);
            get_tr2(g_traceHandle,TR_flFraction,lowerFrac);
            if(lowerFrac>=0.999&&!get_tr2(g_traceHandle,TR_StartSolid)&&!get_tr2(g_traceHandle,TR_AllSolid)&&engfunc(EngFunc_PointContents,lower)!=CONTENTS_SOLID)pos[2]=lower[2];
        }
 new Float:finalScale = scaleBase * random_float(0.90, 1.10)*(core?0.72:1.0);
        new bool:stripDone=false;
        new Float:preFitScale=finalScale;
        if(wallclip)finalScale=wall_fit(pos,finalScale,margin,reprobes,slot,oldCount+added,get_pcvar_num(g_cvarWallStrip)!=0&&!core&&g_qpath[qi]>=2&&stripAdded<4,stripAttempts,stripDone,floorZ+height-pos[2]);
        // Significant pre-height wall fitting tags the wall/ceiling fringe.
        // Do not reclassify lower seed or redistributed interior puffs.
        new bool:wallRim=wallclip&&!core&&g_qpath[qi]>=2&&finalScale<preFitScale*0.90;
        new bool:floorMoved=false,bool:floorSmall=false;
        if(get_pcvar_num(g_cvarFloorTier)&&!core&&!stripDone&&g_qz[qi]==0&&g_qpath[qi]>0&&finalScale>0.35)
        {
            new ring=abs(g_qx[qi])+abs(g_qy[qi]);
            floorSmall=floorContact<8&&ring>=2&&(ring%2)==0;
            floorMoved=floor_tier_fit(pos,finalScale,scaleBase,floorZ,height,margin,wallclip,floorSmall);
        }
        // Bound actual nonzero sprite support, not just centers. Recheck after
        // wall-fit nudge, including sloped wall normals.
        finalScale=floatmin(finalScale,(floorZ+height-pos[2])/67.0);
        if(finalScale<0.08)continue;
        if(owners>0&&share_existing_puff(slot,pos,cell,newEnd)){shared++;continue;}
        if(added>=quota)continue;
        if(total>=limit||global_get(glb_maxEntities)-entity_count()-96<=0)
        {
            if(!prune_pressure(slot,total))continue;
            if(total>=limit||global_get(glb_maxEntities)-entity_count()-96<=0)continue;
        }
        new ent=engfunc(EngFunc_CreateNamedEntity,engfunc(EngFunc_AllocString,"info_null"));
        if(ent<=0)break;
		new Float:baseAlpha = random_float(252.0, 255.0);
		// Simple lighting: higher cells are lighter, lower cells are darker.
		new Float:relZ = clampf((pos[2] - base[2]) / radius, -1.0, 1.0);
		new Float:lum = clampf(random_float(167.0, 180.0) + relZ * 7.0, 156.0, 190.0);
        // Render a single neutral cloud, not distinct gray disks. Preserve
        // wall-fit geometry, atlas animation and shot mask indexing.
        if(get_pcvar_num(g_cvarUniformTint)){lum=174.0;baseAlpha=255.0;}
		new Float:col[3];
		col[0] = lum * 0.98;
		col[1] = lum * 0.99;
		col[2] = lum * 1.03;

		set_pev(ent, pev_classname, g_classname);
		new bool:outerLayer=false;
        if(get_pcvar_num(g_cvarOuterSprite)&&!core)
        {
            new Float:radial2=float(g_qx[qi]*g_qx[qi]+g_qy[qi]*g_qy[qi])*cell*cell;
            if(stripDone&&outerWallAdded<4){outerLayer=true;outerWallAdded++;}
            else if(!stripDone&&g_qpath[qi]>=2&&radial2>=radius*radius*0.3844&&outerAdded<12){outerLayer=true;outerAdded++;}
        }
        if(outerLayer){engfunc(EngFunc_SetModel,ent,g_outerSprite);g_statsOuterSprite++;}
        else engfunc(EngFunc_SetModel,ent,g_sprite);
		engfunc(EngFunc_SetOrigin, ent, pos);
		set_pev(ent, pev_movetype, MOVETYPE_NOCLIP);
		set_pev(ent, pev_solid, SOLID_NOT);
		set_pev(ent, pev_gravity, 0.0);
		set_pev(ent, pev_effects, 0);
		set_pev(ent, pev_rendermode, kRenderTransTexture);
 set_pev(ent, pev_frame, 0.0);
 set_pev(ent, pev_framerate, 0.0);
		set_pev(ent, pev_rendercolor, col);
		new bool:seed=added==0 || (g_qpath[qi]<=1 && g_qz[qi]==0);
        set_pev(ent, pev_renderamt, seed ? baseAlpha*0.82 : 0.0);
        set_pev(ent, pev_scale, finalScale * (seed ? 0.64 : GROW_MIN));
		set_pev(ent, pev_iuser1, slot + 1);
		set_pev(ent, pev_iuser2, 0);

		idx = oldCount + added;
		g_puffEnt[slot][idx] = ent;
        if(ent<sizeof g_entSlot){g_entSlot[ent]=slot+1;g_entPuff[ent]=idx;}
        
		g_puffPos[slot][idx][0] = pos[0];
		g_puffPos[slot][idx][1] = pos[1];
		g_puffPos[slot][idx][2] = pos[2];
		// Cells near the grenade appear first, so the cloud grows as a flood.
		new Float:dist = (float(g_qpath[qi])+0.60*float(max(0,g_qz[qi])))/maxD;
		g_puffSeed[slot][idx] = seed;
        g_puffStart[slot][idx] = now + (seed ? 0.0 : dist * expand * 0.56);
		g_puffGrow[slot][idx] = expand * 0.50;
		g_puffScale[slot][idx] = finalScale;
		g_puffBaseAlpha[slot][idx] = baseAlpha;g_puffEnd[slot][idx]=newEnd;
        g_puffLum[slot][idx]=lum;g_puffBlendOuter[slot][idx]=outerLayer;g_puffToneLevel[slot][idx]=0;
        g_puffRimTier[slot][idx]=g_qz[qi]>=2||wallRim;
		g_puffPhase[slot][idx] = random_float(0.0, 6.283);
		g_puffLastAmt[slot][idx] = -1.0;
		g_puffLastScale[slot][idx] = -1.0;
		g_puffHitAt[slot][idx] = -100.0;
		g_puffHitDepth[slot][idx] = 0.0;
		g_puffHitDelay[slot][idx] = 0.0;
		g_puffHitHeal[slot][idx] = 0.0;
        if(core){coreAdded++;g_statsCorePuffs++;}
        if(stripDone){stripAdded++;g_statsWallStrip++;}
        if(floorMoved){if(floorSmall){floorContact++;g_statsFloorContact++;}else{floorLift++;g_statsFloorLift++;}}
		added++;total++;
	}

	if (added == 0)
    {
        if(!shared)g_statsBudgetEmpty++;
        for(new j=0;j<3;j++)g_cloudCenter[slot][j]=base[j];
        g_cloudRadius[slot]=0.0;
        if(!g_taskActive){g_taskActive=true;set_task(TICK_INTERVAL,"smoke_tick",TASK_TICK,_,_,"b");}
        new active=0;for(new c=0;c<MAX_CLOUDS;c++)if(g_cloudAlive[c]&&g_sourceEnd[c]>now)active++;
        g_statsPeakLogical=max(g_statsPeakLogical,active);
        if(get_pcvar_num(g_cvarDebug))log_amx("smoke logical source slot %d, shared %d, allocated 0, total %d",slot+1,shared,total);
        return slot+1;
    }

	g_puffCount[slot] = oldCount + added;
    merged=shared>0;
    new active=0;for(new c=0;c<MAX_CLOUDS;c++)if(g_cloudAlive[c]&&g_sourceEnd[c]>now)active++;
    g_statsPeakLogical=max(g_statsPeakLogical,active);g_statsPeakPuffs=max(g_statsPeakPuffs,total);

	// Cloud centre (average of cells) and bounding radius for fast tests.
	new Float:cx = 0.0, Float:cy = 0.0, Float:cz = 0.0;
	for (new i = 0; i < g_puffCount[slot]; i++)
	{
		cx += g_puffPos[slot][i][0];
		cy += g_puffPos[slot][i][1];
		cz += g_puffPos[slot][i][2];
	}
	cx /= float(g_puffCount[slot]);
	cy /= float(g_puffCount[slot]);
	cz /= float(g_puffCount[slot]);
	g_cloudCenter[slot][0] = cx;
	g_cloudCenter[slot][1] = cy;
	g_cloudCenter[slot][2] = cz;

	new Float:maxDist = 0.0;
	for (new i = 0; i < g_puffCount[slot]; i++)
	{
		new Float:dx = g_puffPos[slot][i][0] - cx;
		new Float:dy = g_puffPos[slot][i][1] - cy;
		new Float:dz = g_puffPos[slot][i][2] - cz;
		new Float:d2 = dx * dx + dy * dy + dz * dz;
		if (d2 > maxDist)
			maxDist = d2;
	}
	g_cloudRadius[slot] = floatsqroot(maxDist) + halfMax + drift;

    if(get_pcvar_num(g_cvarSlices))
    {
        new bool:fit=active==1&&!shared&&added>=32&&wallclip&&drift<=0.5&&choose_slices(slot,base,floorZ,height,radius);
        if(fit)g_sliceAccepted++;
        else g_sliceRejected++;
        if(get_pcvar_num(g_cvarDebug))log_amx("slice exterior slot %d fit %d (1 slices 0 fallback)",slot+1,fit);
    }
	if (!g_taskActive)
	{
		g_taskActive = true;
		set_task(TICK_INTERVAL, "smoke_tick", TASK_TICK, _, _, "b");
	}

	if (get_pcvar_num(g_cvarDebug))
	{
		log_amx("smoke %s at %.0f %.0f %.0f radius %.0f cell %.0f added %d total %d slot %d",
			merged ? "merged" : "spawned",
			base[0], base[1], base[2], radius, cell, added, g_puffCount[slot], slot + 1);
        log_amx("smoke logical/quota %d shared %d allocated %d global %d/%d",quota,shared,added,total,limit);
        log_amx("smoke wall fit: probes %d trimmed %d nudged %d skipped %d",g_wallProbes-probeStart,g_wallTrimmed-trimStart,g_wallNudges-nudgeStart,g_wallSkipped-skipStart);
        new Float:top=floorZ;
        for(new k=0;k<g_puffCount[slot];k++)top=floatmax(top,g_puffPos[slot][k][2]+67.0*g_puffScale[slot][k]);
        log_amx("smoke core redistribution: %d of %d puffs; wall strip %d attempts %d; floor lift %d small contact %d outer sprite %d (wall %d)",coreAdded,added,stripAdded,stripAttempts,floorLift,floorContact,outerAdded+outerWallAdded,outerWallAdded);
        log_amx("smoke grounded cap: support %.1f top %.1f rise %.1f limit %.1f",floorZ,top,top-floorZ,height);
	}

	return slot + 1;
}

stock kill_cloud(slot)
{
 g_sliceEnt[slot][0]=0;
 clear_history(slot);
	for (new i = 0; i < g_puffCount[slot]; i++)
	{
		new ent = g_puffEnt[slot][i];
        if(ent>0 && ent<sizeof g_entSlot) g_entSlot[ent]=0;
		if (ent > 0 && pev_valid(ent) && pev(ent, pev_iuser1) == slot + 1)
		{
			set_pev(ent, pev_iuser1, 0);
			set_pev(ent, pev_effects, EF_NODRAW);
			set_pev(ent, pev_renderamt, 0.0);
			set_pev(ent, pev_flags, pev(ent, pev_flags) | FL_KILLME);
		}
		g_puffEnt[slot][i] = 0;
		g_puffLastAmt[slot][i] = -1.0;
		g_puffLastScale[slot][i] = -1.0;
		g_puffStart[slot][i] = 0.0;
		g_puffHitAt[slot][i] = -100.0;
		g_puffHitDepth[slot][i] = 0.0;
	}
	g_puffCount[slot] = 0;
	g_cloudAlive[slot] = false;
    g_sourceEnd[slot]=0.0;
	g_cloudRadius[slot] = 0.0;
}

stock kill_all_clouds()
{
	for (new i = 0; i < MAX_CLOUDS; i++)
	{
		if (g_cloudAlive[i] || g_puffCount[i] > 0)
			kill_cloud(i);
	}
	if (g_taskActive)
	{
		remove_task(TASK_TICK);
		g_taskActive = false;
	}
}

// ---------------------------------------------------------------------------
// Voxel damage: bullets cut a line, HE clears a ball
// ---------------------------------------------------------------------------

// Delete the cells near the segment a-b. Cells on the core are erased fully;
// cells inside the rim are erased by a smooth amount. Erased cells refill
// after `hold` seconds over `recover` seconds.
stock damage_smoke_line(const Float:a[3], const Float:b[3], Float:core, Float:strength, Float:hold, Float:recover)
{
	if (strength <= 0.0)
		return 0;

	new Float:dir[3];
	dir[0] = b[0] - a[0];
	dir[1] = b[1] - a[1];
	dir[2] = b[2] - a[2];
	new Float:len = floatsqroot(dir[0] * dir[0] + dir[1] * dir[1] + dir[2] * dir[2]);
	if (len < 1.0)
		return 0;
	dir[0] /= len;
	dir[1] /= len;
	dir[2] /= len;

	new Float:now = get_gametime();
	new Float:rim = core * HOLE_RIM;
	new Float:outer = core + rim;
	new count = 0;

	for (new slot = 0; slot < MAX_CLOUDS; slot++)
	{
		if (!g_cloudAlive[slot])
			continue;

		new Float:cd2 = dist2_point_segment(g_cloudCenter[slot], a, b);
		new Float:lim = g_cloudRadius[slot] + outer;
		if (cd2 > lim * lim)
			continue;

		for (new i = 0; i < g_puffCount[slot]; i++)
		{
			if (g_puffEnt[slot][i] <= 0)
				continue;
			if (g_puffStart[slot][i] > now)
				continue;

			// Only cells in front of the shooter and before the hit point.
			// The tunnel is a tube along the ray, not a ball around the eye.
			new Float:px = g_puffPos[slot][i][0] - a[0];
			new Float:py = g_puffPos[slot][i][1] - a[1];
			new Float:pz = g_puffPos[slot][i][2] - a[2];
			new Float:along = px * dir[0] + py * dir[1] + pz * dir[2];
			if (along < 0.0 || along > len)
				continue;
			new Float:qx = px - dir[0] * along;
			new Float:qy = py - dir[1] * along;
			new Float:qz = pz - dir[2] * along;
			new Float:d = floatsqroot(qx * qx + qy * qy + qz * qz);
			if (d >= outer)
				continue;

			new Float:t = (d - core) / rim;
			if (t < 0.0)
				t = 0.0;
			else if (t > 1.0)
				t = 1.0;
			new Float:s = t * t * (3.0 - 2.0 * t);
			new Float:depth = strength * (1.0 - s);
			if (depth <= 0.03)
				continue;

            apply_damage(slot,i,now,depth,hold,recover);
			count++;
		}
	}

	return count;
}

// HE blast: erase a ball of cells around center.
stock apply_damage(slot,i,Float:now,Float:depth,Float:hold,Float:recover)
{
    g_sliceHurt[slot]=floatmax(g_sliceHurt[slot],now+hold+recover);
    new Float:elapsed=now-g_puffHitAt[slot][i];
    new Float:old=g_puffHitDepth[slot][i];
    new Float:delay=g_puffHitDelay[slot][i], Float:heal=g_puffHitHeal[slot][i];
    if(elapsed>=delay+heal) old=0.0;
    else if(elapsed>delay && heal>0.0001) {
        new Float:t=(elapsed-delay)/heal;
        old*=1.0-t*t*(3.0-2.0*t);
    }
    if(old>0.0) {
        hold=floatmax(hold,delay-elapsed);
        recover=floatmax(recover,delay+heal-elapsed-hold);
    }
    g_puffHitDepth[slot][i]=1.0-(1.0-old)*(1.0-depth);
    g_puffHitAt[slot][i]=now;
    g_puffHitDelay[slot][i]=hold;
    g_puffHitHeal[slot][i]=recover;
}

stock damage_smoke_sphere(const Float:center[3], Float:radius, Float:strength, Float:hold, Float:recover)
{
	if (strength <= 0.0)
		return 0;

	new Float:now = get_gametime();
	new count = 0;

	for (new slot = 0; slot < MAX_CLOUDS; slot++)
	{
		if (!g_cloudAlive[slot])
			continue;

		        // Game-only cloud visual effect: central events disperse more of
        // the existing opacity, whereas edge events retain local clearing.
        new Float:bound=floatmax(1.0,g_cloudRadius[slot]);
        new Float:centralDistance=floatmin(point_distance(center,g_cloudCenter[slot]),point_distance(center,g_sourceBase[slot]));
        // Very central game HE clears the cloud visually instead of leaving
        // detached wisps. Offset events retain partial permanent clearing.
        if(get_pcvar_num(g_cvarHeCentral)&&get_pcvar_num(g_cvarHePersistent)&&centralDistance<=bound*0.25&&strength>=0.95)
        {
            for(new i=0;i<g_puffCount[slot];i++)if(g_puffBaseAlpha[slot][i]>0.0){g_puffBaseAlpha[slot][i]=0.0;count++;}
            g_sliceHurt[slot]=floatmax(g_sliceHurt[slot],g_cloudEnd[slot]);continue;
        }
        new Float:c=clampf(1.0-centralDistance/(bound*0.80),0.0,1.0);c=c*c*(3.0-2.0*c);
        new Float:localRadius=clampf(radius+(floatmax(radius,bound*1.06)-radius)*c,10.0,400.0);
        new Float:inner=localRadius*0.75,Float:band=floatmax(0.01,localRadius-inner);
        new Float:cd2 = dist2_point_segment(g_cloudCenter[slot], center, center);
		new Float:lim = g_cloudRadius[slot] + localRadius;
		if (cd2 > lim * lim)
			continue;

		for (new i = 0; i < g_puffCount[slot]; i++)
		{
			if (g_puffEnt[slot][i] <= 0)
				continue;
			if (g_puffStart[slot][i] > now)
				continue;

			new Float:d = point_distance(g_puffPos[slot][i], center);
			if (d >= localRadius)
				continue;

			new Float:t = (d - inner) / band;
			if (t < 0.0)
				t = 0.0;
			else if (t > 1.0)
				t = 1.0;
			new Float:s = t * t * (3.0 - 2.0 * t);
			new Float:depth = strength * (1.0 - s);
			if (depth <= 0.03)
				continue;

            // Permanently reduce this smoke cell's visual density. The
            // existing cosmetic shot masks continue to recover normally.
            if(g_puffBaseAlpha[slot][i]<1.0)continue;
            if(!get_pcvar_num(g_cvarHePersistent)){apply_damage(slot,i,now,depth,hold,recover);count++;continue;}
            g_puffBaseAlpha[slot][i]*=1.0-depth;
            if(g_puffBaseAlpha[slot][i]<3.0)g_puffBaseAlpha[slot][i]=0.0;
            g_sliceHurt[slot]=floatmax(g_sliceHurt[slot],g_cloudEnd[slot]);
			count++;
		}
	}

	return count;
}

new Float:g_lastHeFxTime=-100.0;
new Float:g_lastHeFxOrigin[3];
// Stock game grenade-think fallback, restricted to the HE prop model.
public smoke_he_think(ent)
{
    if(ent<=0||ent>=sizeof g_heFxTriggered||g_heFxTriggered[ent]||!pev_valid(ent)||!get_pcvar_num(g_cvarEnabled))return HAM_IGNORED;
    new mdl[64];pev(ent,pev_model,mdl,charsmax(mdl));if(!equal(mdl,"models/w_hegrenade.mdl"))return HAM_IGNORED;
    new Float:due;pev(ent,pev_dmgtime,due);if(due<=0.0||due>get_gametime())return HAM_IGNORED;
    g_heFxTriggered[ent]=true;
    new Float:origin[3];pev(ent,pev_origin,origin);he_displace(origin);
    return HAM_IGNORED;
}
public smoke_he_sound(ent,channel,const sample[],Float:volume,Float:attenuation,flags,pitch)
{
    if(!get_pcvar_num(g_cvarEnabled)||!any_cloud_alive()||!pev_valid(ent))return FMRES_IGNORED;
    if(!equal(sample,"weapons/hegrenade-1.wav")&&!equal(sample,"weapons/hegrenade-2.wav"))return FMRES_IGNORED;
    new Float:origin[3];pev(ent,pev_origin,origin);he_displace(origin);
    return FMRES_IGNORED;
}
stock he_displace(const Float:origin[3])
{
    if(!get_pcvar_num(g_cvarHeEnabled))return;
	if (!any_cloud_alive())
		return;

	new Float:radius = clampf(get_pcvar_float(g_cvarHeRadius), 10.0, 400.0);
	new Float:strength = clampf(get_pcvar_float(g_cvarHeStrength), 0.0, 1.0);
	if (strength <= 0.0)
		return;
	if (!segment_hits_clouds(origin, origin, radius))
		return;

	    new Float:now=get_gametime();
    if(now-g_lastHeFxTime<0.20&&point_distance(origin,g_lastHeFxOrigin)<24.0)return;
    new n = damage_smoke_sphere(origin, radius, strength, HE_HOLD, HE_RECOVER);
    if(n>0){g_lastHeFxTime=now;for(new j=0;j<3;j++)g_lastHeFxOrigin[j]=origin[j];}
	if (get_pcvar_num(g_cvarDebug))
		log_amx("smoke HE: origin %.0f %.0f %.0f radius %.0f cells %d",
			origin[0], origin[1], origin[2], radius, n);
}

// ---------------------------------------------------------------------------
// Main simulation tick (10 Hz)
// ---------------------------------------------------------------------------

public smoke_tick()
{
	new Float:now = get_gametime();
	new bool:stillAlive = false;
    new bool:profile=get_pcvar_num(g_cvarProfile)!=0;

	g_tickCount++;
    new stride=get_playersnum()>16?3:2;
    new bool:animated=get_pcvar_num(g_cvarDynamicPuffs)!=0;

	new Float:drift = get_pcvar_num(g_cvarWallClip)?0.0:clampf(get_pcvar_float(g_cvarDrift), 0.0, 20.0);

	for (new slot = 0; slot < MAX_CLOUDS; slot++)
	{
		if (!g_cloudAlive[slot])
			continue;

		if (now >= g_cloudEnd[slot])
		{
			kill_cloud(slot);
			continue;
		}

		stillAlive = true;
        commit_history(slot,now);

		for (new i = 0; i < g_puffCount[slot]; i++)
		{
            if(now>=g_puffEnd[slot][i]){remove_puff(slot,i);i--;continue;}
            if(profile)g_profTickPuffs++;
            new Float:fade=1.0;
            new Float:fadeStart=g_puffEnd[slot][i]-FADE_TIME;
            if(now>fadeStart)fade=clampf((g_puffEnd[slot][i]-now)/FADE_TIME,0.0,1.0);
			new ent = g_puffEnt[slot][i];
			if (ent <= 0 || !pev_valid(ent))
				continue;
			if (pev(ent, pev_iuser1) != slot + 1)
				continue;

			// After full buildup, subtly converge exterior colors across
            // individual puffs/clouds. No alpha, texture or geometry changes.
            if(g_puffBlendOuter[slot][i]&&get_pcvar_num(g_cvarMatureBlend)&&now>=g_cloudMatureAt[slot])
            {
                new level=clamp(floatround((now-g_cloudMatureAt[slot])/0.80*4.0,floatround_floor),0,4);
                if(level>g_puffToneLevel[slot][i])
                {
                    new Float:t=float(level)/4.0;t=t*t*(3.0-2.0*t);
                    new Float:lum=g_puffLum[slot][i]+(174.0-g_puffLum[slot][i])*0.80*t;
                    new Float:col[3];col[0]=lum*0.98;col[1]=lum*0.99;col[2]=lum*1.03;
                    set_pev(ent,pev_rendercolor,col);
                    g_puffToneLevel[slot][i]=level;if(level==4)g_statsMatureBlend++;
                }
            }
            new Float:finalScale = g_puffScale[slot][i];
			new Float:baseAlpha = g_puffBaseAlpha[slot][i];
			new Float:growTime = g_puffGrow[slot][i];
			if (growTime < 0.05)
				growTime = 0.05;

			new Float:minScale=g_puffSeed[slot][i] ? 0.64 : GROW_MIN;
            new Float:minAlpha=g_puffSeed[slot][i] ? 0.82 : GROW_MIN_ALPHA;
            new Float:scale = finalScale * minScale;
			new Float:alpha = 0.0;

			if (now >= g_puffStart[slot][i])
			{
				new Float:t = (now - g_puffStart[slot][i]) / growTime;
				if (t > 1.0)
					t = 1.0;
				new Float:ease = 1.0 - (1.0 - t) * (1.0 - t);
				scale = finalScale * (minScale + (1.0 - minScale) * ease);
				alpha = baseAlpha * (minAlpha + (1.0 - minAlpha) * ease) * fade;

				// Voxel density: cells erased by a bullet or HE lose alpha,
				// then flow back in smoothly.
				if (g_puffHitAt[slot][i] > -50.0)
				{
					new Float:ht = now - g_puffHitAt[slot][i];
					new Float:delay = g_puffHitDelay[slot][i];
					new Float:heal = g_puffHitHeal[slot][i];
					new Float:density = 1.0;
					if (ht < delay)
					{
						density = 1.0 - g_puffHitDepth[slot][i];
					}
					else if (heal > 0.0001 && ht < delay + heal)
					{
						new Float:p = (ht - delay) / heal;
						p = p * p * (3.0 - 2.0 * p);
						density = 1.0 - g_puffHitDepth[slot][i] * (1.0 - p);
					}
					alpha *= density;
				}
			}

			// Gentle drift after the cell is visible.
			new Float:origin[3];
			if (drift > 0.5 && now >= g_puffStart[slot][i] && (g_tickCount % 5) == 0)
			{
				new Float:ph = g_puffPhase[slot][i];
				origin[0] = g_puffPos[slot][i][0] + floatsin(now * 1.4 + ph) * drift;
				origin[1] = g_puffPos[slot][i][1] + floatcos(now * 1.1 + ph * 1.3) * drift;
				origin[2] = g_puffPos[slot][i][2] + floatsin(now * 0.9 + ph * 0.7) * drift * 0.5;
				engfunc(EngFunc_SetOrigin, ent, origin);
			}

            // Animate only the uncut base frame. Actual shot packet masks
            // still select the exact pre-existing 6..249 frames. All dynamic
            // frames have the original opacity as a floor and original support.
            if(animated&&now>=g_cloudMatureAt[slot])
            {
                // Half-rate at high player count; no new entities or traces.
                if(g_tickCount%stride==0)
                {
                    new phase=(floatround(now*5.0+g_puffPhase[slot][i]*1.59155,floatround_floor)%10+10)%10;
                    new frame=(phase<6)?phase:250+phase-6;
                    set_pev(ent,pev_frame,float(frame));
                }
            }
            else if(g_tickCount%5==0)set_pev(ent,pev_frame,0.0);
			if (g_puffLastScale[slot][i] < 0.0 || floatabs(scale - g_puffLastScale[slot][i]) > 0.005)
			{
				set_pev(ent, pev_scale, scale);
				g_puffLastScale[slot][i] = scale;
			}

			if (g_puffLastAmt[slot][i] < 0.0 || floatabs(alpha - g_puffLastAmt[slot][i]) >= 3.0 || (alpha == 0.0 && g_puffLastAmt[slot][i] > 0.0))
			{
				set_pev(ent, pev_renderamt, alpha);
				g_puffLastAmt[slot][i] = alpha;
			}
		}
	}

	if (!stillAlive)
	{
		remove_task(TASK_TICK);
		g_taskActive = false;
	}
}

// ---------------------------------------------------------------------------
// Math helpers
// ---------------------------------------------------------------------------

stock Float:point_distance(const Float:a[3], const Float:b[3])
{
	new Float:dx = a[0] - b[0];
	new Float:dy = a[1] - b[1];
	new Float:dz = a[2] - b[2];
	return floatsqroot(dx * dx + dy * dy + dz * dz);
}

stock Float:dist2_point_segment(const Float:p[3], const Float:a[3], const Float:b[3])
{
	new Float:ab[3], Float:ap[3];
	ab[0] = b[0] - a[0];
	ab[1] = b[1] - a[1];
	ab[2] = b[2] - a[2];
	ap[0] = p[0] - a[0];
	ap[1] = p[1] - a[1];
	ap[2] = p[2] - a[2];

	new Float:len2 = ab[0] * ab[0] + ab[1] * ab[1] + ab[2] * ab[2];
	new Float:t = 0.0;
	if (len2 > 0.0001)
	{
		t = (ap[0] * ab[0] + ap[1] * ab[1] + ap[2] * ab[2]) / len2;
		t = clampf(t, 0.0, 1.0);
	}

	new Float:dx = a[0] + ab[0] * t - p[0];
	new Float:dy = a[1] + ab[1] * t - p[1];
	new Float:dz = a[2] + ab[2] * t - p[2];
	return dx * dx + dy * dy + dz * dz;
}

