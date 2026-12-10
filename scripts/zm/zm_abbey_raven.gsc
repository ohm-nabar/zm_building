// zm_abbey_raven.gsc
// The Der Eisendrache raven (2026-12-07): sits and pecks in a loop.
// Built from Treyarch's zm_castle.gsc (function_69573a4c / function_f7046db2 / function_a8aef7fe).
//
// Radiant: the prefab _prefabs/msm_prefabs/general/well/wishing_well_raven.map (linked in wishing_well.map; place more as you like).
//   Inside it: scriptbundle_scene, scriptbundlename "p7_fxanim_gp_raven_idle_eating_bundle", targetname "abbey_raven".
//   The prefab's origin is where the raven stands.
//
// Shoot it: feathers, and it is gone (as in Der Eisendrache). Set RAVEN_CAN_DIE to 0 to turn that off.
// Sounds (wishing_well_update08): abbey_raven.csv, wavs taken from Der Eisendrache's sound bank.
// Idle caw = DE's amb_castle_raven_caw set; death = flesh hit + squawk (DE's amb_castle_raven_death / _caw_death).

#using scripts\codescripts\struct;

#using scripts\shared\scene_shared;
#using scripts\shared\system_shared;
#using scripts\shared\util_shared;

#insert scripts\shared\shared.gsh;
#insert scripts\shared\version.gsh;

#define RAVEN_TARGETNAME	"abbey_raven"
#define RAVEN_BUNDLE		"p7_fxanim_gp_raven_idle_eating_bundle"
#define RAVEN_OBJECT		"raven_idle"			// object1_Name in the bundle

#define RAVEN_CAN_DIE		1

#define RAVEN_SND_CAW		"abbey_raven_caw"		// Der Eisendrache: "amb_castle_raven_caw"
#define RAVEN_SND_DEATH		"abbey_raven_death"	// Der Eisendrache: "amb_castle_raven_death"

#precache( "fx", "dlc1/castle/fx_raven_death" );
#precache( "fx", "dlc1/castle/fx_raven_death_feathers" );

#namespace zm_abbey_raven;

REGISTER_SYSTEM_EX( "zm_abbey_raven", &__init__, &__main__, undefined )

function __init__()
{
	level._effect[ "abbey_raven_death" ]		= "dlc1/castle/fx_raven_death";
	level._effect[ "abbey_raven_feathers" ]	= "dlc1/castle/fx_raven_death_feathers";

	scene::add_scene_func( RAVEN_BUNDLE, &raven_on_play, "play" );
}

function __main__()
{
	level thread raven_start();
}

function raven_start()
{
	a_s_ravens = struct::get_array( RAVEN_TARGETNAME, "targetname" );

	if ( !a_s_ravens.size )
	{
		/# IPrintLnBold( "zm_abbey_raven: no scriptbundle with targetname abbey_raven in the map" ); #/
		return;
	}

	// Plays every raven in the map. The anim loops on its own.
	level thread scene::play( RAVEN_TARGETNAME, "targetname" );
}

function raven_on_play( a_ents )
{
	e_raven = a_ents[ RAVEN_OBJECT ];

	if ( !isdefined( e_raven ) )
	{
		return;
	}

	e_raven thread raven_caw();

	if ( !RAVEN_CAN_DIE )
	{
		return;
	}

	e_raven SetCanDamage( true );
	e_raven.health = 100000;

	e_raven waittill( "damage" );

	if ( RAVEN_SND_DEATH != "" )
	{
		// At a position, not on the raven: the raven is deleted one frame later.
		PlaySoundAtPosition( RAVEN_SND_DEATH, e_raven.origin );
	}

	PlayFXOnTag( level._effect[ "abbey_raven_death" ], e_raven, "j_pelvis" );
	PlayFXOnTag( level._effect[ "abbey_raven_feathers" ], e_raven, "j_pelvis" );

	util::wait_network_frame();

	e_raven Delete();
}

function raven_caw()
{
	self endon( "damage" );
	self endon( "death" );

	if ( RAVEN_SND_CAW == "" )
	{
		return;
	}

	wait RandomIntRange( 3, 9 );

	while ( true )
	{
		self PlaySound( RAVEN_SND_CAW );
		wait RandomIntRange( 11, 21 );
	}
}
