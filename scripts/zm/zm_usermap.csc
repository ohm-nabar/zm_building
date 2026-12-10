#using scripts\codescripts\struct;
#using scripts\shared\audio_shared;
#using scripts\shared\callbacks_shared;
#using scripts\shared\clientfield_shared;
#using scripts\shared\exploder_shared;
#using scripts\shared\scene_shared;
#using scripts\shared\util_shared;

#insert scripts\shared\shared.gsh;
#insert scripts\shared\version.gsh;

#using scripts\zm\_load;
#using scripts\zm\_zm_weapons;

//Perks
#using scripts\zm\_zm_pack_a_punch;
#using scripts\zm\_zm_perk_additionalprimaryweapon;
#using scripts\zm\_zm_perk_juggernaut;
#using scripts\zm\_zm_perk_quick_revive;
#using scripts\zm\_zm_perk_staminup;

//Powerups
#using scripts\zm\_zm_powerup_double_points;
#using scripts\zm\_zm_powerup_carpenter;
#using scripts\zm\_zm_powerup_fire_sale;
#using scripts\zm\_zm_powerup_free_perk;
#using scripts\zm\_zm_powerup_full_ammo;
#using scripts\zm\_zm_powerup_insta_kill;
#using scripts\zm\_zm_powerup_nuke;
#using scripts\zm\_zm_powerup_weapon_minigun;

//Traps
#using scripts\zm\_zm_trap_electric;

// Weapons
#using scripts\zm\_zm_weap_bouncingbetty;
#using scripts\zm\_zm_weap_cymbal_monkey;
#using scripts\zm\_zm_weap_tesla;
#using scripts\zm\_zm_weap_rocketshield;
#using scripts\zm\_zm_weap_gravityspikes;
#using scripts\zm\_zm_weap_thundergun;
#using scripts\zm\_zm_weap_octobomb;
#using scripts\zm\_zm_weap_raygun_mark3;

// AI
#using scripts\zm\_zm_ai_dogs;

#namespace zm_usermap; 

#precache( "client_fx", "zombie/fx_glow_eye_orange" );
#precache( "client_fx", "zombie/fx_bul_flesh_head_fatal_zmb" );
#precache( "client_fx", "zombie/fx_bul_flesh_head_nochunks_zmb" );
#precache( "client_fx", "zombie/fx_bul_flesh_neck_spurt_zmb" );
#precache( "client_fx", "zombie/fx_blood_torso_explo_zmb" );
#precache( "client_fx", "trail/fx_trail_blood_streak" );
#precache( "client_fx", "dlc0/factory/fx_snow_player_os_factory" );

function autoexec opt_in()
{
	DEFAULT(level.aat_in_use,true);
	DEFAULT(level.bgb_in_use,true);
}

function main()
{
	// custom client side exert sounds for the special characters
	level.setupCustomCharacterExerts =&setup_personality_character_exerts;
	
	level._effect["eye_glow"]				= "zombie/fx_glow_eye_orange";
	level._effect["headshot"]				= "zombie/fx_bul_flesh_head_fatal_zmb";
	level._effect["headshot_nochunks"]		= "zombie/fx_bul_flesh_head_nochunks_zmb";
	level._effect["bloodspurt"]				= "zombie/fx_bul_flesh_neck_spurt_zmb";

	level._effect["animscript_gib_fx"]		= "zombie/fx_blood_torso_explo_zmb"; 
	level._effect["animscript_gibtrail_fx"]	= "trail/fx_trail_blood_streak"; 	

	//If enabled then the zombies will get a keyline round them so we can see them through walls
	level.debug_keyline_zombies = false;

	include_weapons();
	include_perks();

	load::main();
	
	_zm_weap_cymbal_monkey::init();
	_zm_weap_tesla::init();
	
}

function include_weapons()
{
	zm_weapons::load_weapon_spec_from_table("gamedata/weapons/zm/zm_levelcommon_weapons.csv", 1);
}

#define JUGGERNAUT_MACHINE_LIGHT_FX				"jugger_light"		
#define QUICK_REVIVE_MACHINE_LIGHT_FX			"revive_light"		
#define STAMINUP_MACHINE_LIGHT_FX				"marathon_light"	
#define WIDOWS_WINE_FX_MACHINE_LIGHT				"widow_light"
#define SLEIGHT_OF_HAND_MACHINE_LIGHT_FX				"sleight_light"		
#define DOUBLETAP2_MACHINE_LIGHT_FX				"doubletap2_light"		
#define DEADSHOT_MACHINE_LIGHT_FX				"deadshot_light"		
#define ADDITIONAL_PRIMARY_WEAPON_MACHINE_LIGHT_FX					"additionalprimaryweapon_light"

function include_perks()
{
	level._effect[JUGGERNAUT_MACHINE_LIGHT_FX] = "zombie/fx_perk_juggernaut_factory_zmb";
	level._effect[QUICK_REVIVE_MACHINE_LIGHT_FX] = "zombie/fx_perk_quick_revive_factory_zmb";
	level._effect[SLEIGHT_OF_HAND_MACHINE_LIGHT_FX] = "zombie/fx_perk_sleight_of_hand_factory_zmb";
	level._effect[DOUBLETAP2_MACHINE_LIGHT_FX] = "zombie/fx_perk_doubletap2_factory_zmb";
	level._effect[DEADSHOT_MACHINE_LIGHT_FX] = "zombie/fx_perk_daiquiri_factory_zmb";
	level._effect[STAMINUP_MACHINE_LIGHT_FX] = "zombie/fx_perk_stamin_up_factory_zmb";
	level._effect[ADDITIONAL_PRIMARY_WEAPON_MACHINE_LIGHT_FX] = "zombie/fx_perk_mule_kick_factory_zmb";	
}

function setup_personality_character_exerts()
{
	// Exert id = characterIndex + 1 (zm_usermap.gsc calls SetExertVoice( self.characterIndex + 1 )).
	// Each character only uses its own table, so every exert type must be filled for every character
	// or it is silent. Counts must match the vox_plr_N_exert_* aliases in zm_castle_vox.csv.
	//                       plr_0 plr_1 plr_2 plr_3
	pain_count		= array( 5,    5,    5,    4 );
	knife_count		= array( 5,    6,    5,    5 );
	inhale_count	= array( 1,    3,    1,    6 );
	exhale_count	= array( 1,    2,    1,    1 );

	for( i = 0; i < 4; i++ )
	{
		id = i + 1;
		prefix = "vox_plr_" + i + "_exert_";

		pain = exert_alias_list( prefix + "pain_", pain_count[i] );
		exhale = exert_alias_list( prefix + "exhale_", exhale_count[i] );

		level.exert_sounds[id]["falldamage"]				= pain;
		level.exert_sounds[id]["dtplandsoundplayer"]		= pain;
		level.exert_sounds[id]["meleeswipesoundplayer"]	= exert_alias_list( prefix + "knife_swipe_", knife_count[i] );
		level.exert_sounds[id]["playerbreathinsound"]		= exert_alias_list( prefix + "inhale_", inhale_count[i] );
		level.exert_sounds[id]["playerbreathoutsound"]	= exhale;
		level.exert_sounds[id]["playerbreathgaspsound"]	= exhale;
	}
}

function exert_alias_list( prefix, count )
{
	list = [];
	for( n = 0; n < count; n++ )
	{
		list[n] = prefix + n;
	}
	return list;
}

