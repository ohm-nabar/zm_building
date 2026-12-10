// zm_abbey_wishing_well.gsc
// The wishing well, in the order a pull happens. Every number and string: zm_abbey_wishing_well.gsh.
//
// ASLEEP     The coin prompt. Hungry (the player can't pay) and Sleepy (just locked) are prompts of this state.
// COIN TOSS  A coin's pull: the ceremony, then the coin's own outcome (the game's first coin rolls the "coin"
//            table, every later coin "coin_late").
// AWAKE      Presses and grenades fill one meter; a full meter is a main pool pull (the "pool" table). Knifing the
//            well brings the knife gums. After WELL_REWARDS_PER_WINDOW pulls, or when its rounds run out, it
//            locks: ASLEEP.
//
// An outcome is function( s_pull ) on its own thread: it puts its reward in the bucket, waits for the bucket
// (wait_bucket_up), runs its reward window or its own thing, and returns; the bucket then goes down.
// s_pull: e_player (made the input), str_input, str_outcome, str_side, t_use, v_top, b_bucket_up, a_rewards.
// A new outcome is one function and one register_outcome line in __init__.
//
// The map needs one #using for this file and one scriptparsetree zone line. No .csc.

#using scripts\codescripts\struct;

#using scripts\shared\aat_shared;
#using scripts\shared\animation_shared;
#using scripts\shared\array_shared;
#using scripts\shared\callbacks_shared;
#using scripts\shared\clientfield_shared;
#using scripts\shared\exploder_shared;
#using scripts\shared\flag_shared;
#using scripts\shared\laststand_shared;
#using scripts\shared\system_shared;
#using scripts\shared\util_shared;

#using scripts\shared\ai\zombie_utility;

#using scripts\zm\_zm;
#using scripts\zm\_zm_ai_dogs;
#using scripts\zm\_zm_bgb;
#using scripts\zm\_zm_magicbox;
#using scripts\zm\_zm_perks;
#using scripts\zm\_zm_score;
#using scripts\zm\_zm_utility;
#using scripts\zm\_zm_weapons;

#insert scripts\shared\shared.gsh;
#insert scripts\shared\version.gsh;
#insert scripts\zm\_zm_utility.gsh;

#insert scripts\zm\zm_abbey_wishing_well.gsh;

#precache( "fx", WELL_HEAD_FX_EYES );
#precache( "fx", WELL_HEAD_FX_SHOT );

#namespace zm_abbey_wishing_well;

#using_animtree( "generic" );

REGISTER_SYSTEM_EX( "zm_abbey_wishing_well", &__init__, &__main__, undefined )

//*****************************************************************************
// START
//*****************************************************************************

function __init__()
{
	level.abbey_well_busy = false;
	level.abbey_well_open = false;
	level.b_abbey_well_coin_paid = false;
	level.n_abbey_well_rewards = 0;
	level.n_abbey_well_lock_round = 0;
	level.n_abbey_well_last_round = -1;
	level.n_abbey_well_lock_time = 0;
	level.n_abbey_well_charge = 0;
	level.n_abbey_well_press_target = WELL_POOL_PRESSES_MAX;

	level.a_abbey_well_hoard = [];
	level.a_abbey_well_cycle = [];
	level.a_abbey_well_knife_gums = array::randomize( WELL_KNIFE_GUMS );
	level.n_abbey_well_knife_given = 0;
	level.n_abbey_well_knife_hits = 0;
	level.n_abbey_well_knife_target = WELL_KNIFE_SWINGS_MAX;

	// Name, function, side, then its weight in the main pool, the first coin's table and the later coins' table.
	// The order here is the test cycle's order (WELL_DEBUG_CYCLE).
	level.abbey_well_outcomes = [];
	level.abbey_well_outcome_order = [];

	register_outcome( "gun_eat", &gun_eat_outcome, "bad", WELL_ODDS_POOL_GUN_EAT );
	register_outcome( "hoard", &hoard_outcome, "good", WELL_ODDS_POOL_HOARD );
	register_outcome( "boomstick", &boomstick_outcome, "good", WELL_ODDS_POOL_BOOMSTICK );
	register_outcome( "starting_pistol", &starting_pistol_outcome, "bad", WELL_ODDS_POOL_PISTOL );
	register_outcome( "zombie_head", &zombie_head_outcome, "bad", WELL_ODDS_POOL_HEAD, WELL_ODDS_COIN_HEAD, WELL_ODDS_LATE_HEAD );
	register_outcome( "bonus_points", &bonus_points_outcome, "good", WELL_ODDS_POOL_BONUS, WELL_ODDS_COIN_BONUS, WELL_ODDS_LATE_BONUS );
	register_outcome( "challenge_rejected", &challenge_rejected_outcome, "good", WELL_ODDS_POOL_CHALLENGE_REJECTED );
	register_outcome( "turret", &turret_outcome, "good", WELL_ODDS_POOL_TURRET );
	register_outcome( "neg_points", &neg_points_outcome, "bad", WELL_ODDS_POOL_NEG_POINTS );
	register_outcome( "free_perk", &free_perk_outcome, "good", 0, WELL_ODDS_COIN_PERK );
	register_outcome( "grenadekill", &grenadekill_outcome, "bad", WELL_ODDS_POOL_GRENADES );
	register_outcome( "hellhounds", &hellhounds_outcome, "bad", WELL_ODDS_POOL_HOUNDS, 0, WELL_ODDS_LATE_HOUNDS );
	// No weights: never rolled. The knife starts its pull by name.
	register_outcome( WELL_INPUT_KNIFE_GUM, &knife_gum_outcome, "good" );

	// UPGRADE QUEST (Ohm's, off): never rolled either. A tactical thrown into the awake well starts its pull by name.
	//foreach ( str_upgrade in WELL_UPGRADES )
	//{
	//	register_outcome( str_upgrade, &upgrade_outcome, "good" );
	//}

	// Left out of a roll for a player with no gun the well may take. The hoard starts empty, so off.
	level.abbey_well_outcomes[ "gun_eat" ].func_can_roll = &gun_eat_can_roll;
	level.abbey_well_outcomes[ "hoard" ].b_enabled = false;

	callback::on_connect( &on_player_connect );
	zm::register_player_damage_callback( &grenadekill_player_damage );
}

function __main__()
{
	// Hidden before the black screen lifts: the demonic symbols and the props placed in the bucket.
	level.a_abbey_well_symbols = GetEntArray( WELL_SYMBOLS_TARGETNAME, "targetname" );
	symbols_show( false );

	level.abbey_well_props = [];

	foreach ( str_prop in WELL_PROPS )
	{
		prop_setup( str_prop );
	}

	foreach ( str_prop in WELL_UPGRADES )
	{
		prop_setup( str_prop );
	}

	level thread well_setup();
}

function well_setup()
{
	wait 1;

	mdl_bucket = GetEnt( WELL_BUCKET_TARGETNAME, "targetname" );
	t_use = GetEnt( WELL_TRIG_TARGETNAME, "targetname" );

	if ( !isdefined( mdl_bucket ) || !isdefined( t_use ) )
	{
		level thread well_status( WELL_BUCKET_TARGETNAME + " or " + WELL_TRIG_TARGETNAME + " is NOT in the map: the well is off" );
		return;
	}

	// The bucket model's origin is where the rope meets it, at the low position.
	mdl_bucket.v_low = mdl_bucket.origin;
	mdl_bucket.v_high = mdl_bucket.origin + ( 0, 0, WELL_TRAVEL );
	mdl_bucket.v_ang = mdl_bucket.angles;
	mdl_bucket.b_raised = false;
	mdl_bucket.a_carry = [];
	mdl_bucket.a_rise = heights_parse( WELL_HEIGHTS_RISE );
	mdl_bucket.a_lower = heights_parse( WELL_HEIGHTS_LOWER );
	mdl_bucket.mdl_rotator = GetEnt( WELL_ROTATOR_TARGETNAME, "targetname" );

	// The model's rest pose has the rope fully out: hold the rise anim's first frame instead.
	mdl_bucket UseAnimTree( #animtree );
	mdl_bucket animation::first_frame( WELL_ANIM_RISE, mdl_bucket.v_low, mdl_bucket.v_ang );

	level.abbey_well_bucket = mdl_bucket;
	level.abbey_well_trig = t_use;
	level.abbey_well_snd_ent = util::spawn_model( "tag_origin", mdl_bucket.v_high );

	pool_counts_reset();
	knife_count_reset();

	t_use SetCursorHint( "HINT_NOICON" );
	t_use thread well_think();
	t_use thread well_watch();

	if ( WELL_DEBUG_FORCE_OUTCOME != "" )
	{
		level thread well_status( "every pull is FORCED to " + WELL_DEBUG_FORCE_OUTCOME );
	}

	odds_print();
}

function on_player_connect()
{
	self thread pool_grenade_watch();
	self thread knife_watch();
	self thread last_gun_watch();
}

// One bold line once the game is on screen: something is missing or forced. WELL_DEBUG only.
function well_status( str_msg )
{
	if ( !WELL_DEBUG )
	{
		return;
	}

	level flag::wait_till( "initial_blackscreen_passed" );
	wait 2;

	IPrintLnBold( "zm_abbey_wishing_well: " + str_msg );
}

// One corner line. WELL_DEBUG only.
function well_debug( str_msg )
{
	if ( WELL_DEBUG )
	{
		IPrintLn( "^3well^7: " + str_msg );
	}
}

// Developer log (+developer 2, devblocks on): each table's live chances in percent, to check a change to the .gsh.
function odds_print()
{
	/#
	if ( !WELL_DEBUG )
	{
		return;
	}

	foreach ( str_input in array( "coin", "coin_late", "pool" ) )
	{
		foreach ( str_side in array( "bad", "good" ) )
		{
			// The main pool splits by side first; a coin table is one table, printed once.
			n_share = 100;
			str_only = undefined;

			if ( str_input == "pool" )
			{
				str_only = str_side;
				n_share = WELL_ODDS_POOL_BAD;

				if ( str_side == "good" )
				{
					n_share = 100 - WELL_ODDS_POOL_BAD;
				}
			}
			else if ( str_side == "good" )
			{
				continue;
			}

			a_pick = roll_candidates( str_input, str_only, undefined );
			n_total = 0;

			foreach ( s_outcome in a_pick )
			{
				n_total += s_outcome.n_roll_weight;
			}

			foreach ( s_outcome in a_pick )
			{
				PrintLn( "well odds: " + str_input + " " + s_outcome.str_name + " " + ( n_share * s_outcome.n_roll_weight / n_total ) + "%" );
			}
		}
	}
	#/
}

//*****************************************************************************
// THE PROMPT AND THE TRIGGER
//*****************************************************************************

// self = the trigger. Asleep: a press tosses a coin. Awake: a press feeds the meter. During a pull the reward window owns the presses.
function well_think()
{
	while ( true )
	{
		self waittill( "trigger", e_player );

		if ( level.abbey_well_busy || !zm_utility::is_player_valid( e_player ) )
		{
			continue;
		}

		if ( level.abbey_well_open )
		{
			self pool_press( e_player );
		}
		else if ( lock_sleepy() || !self coin_toss( e_player ) )
		{
			wait WELL_POOL_PRESS_GAP;
		}
	}
}

// self = the trigger. While no pull runs: the lock when the window's rounds run out, the growl when Sleepy ends, the prompt.
function well_watch()
{
	b_was_sleepy = false;

	while ( true )
	{
		wait 0.25;

		if ( level.abbey_well_busy )
		{
			continue;
		}

		if ( level.abbey_well_open && well_round() >= level.n_abbey_well_lock_round )
		{
			level.abbey_well_busy = true;
			self SetHintString( "" );

			window_lock();

			level.abbey_well_busy = false;
		}

		b_sleepy = lock_sleepy();

		if ( b_was_sleepy && !b_sleepy && !level.abbey_well_open )
		{
			sound_at( WELL_SND_WAKE, bucket_bottom() );
		}

		b_was_sleepy = b_sleepy;

		self SetHintString( well_hint() );
	}
}

// One trigger has one hint for everybody, so Hungry speaks to the valid player nearest the well.
function well_hint()
{
	str_hint = WELL_HINT_COIN;
	n_need = coin_need();
	b_sleepy = lock_sleepy();

	if ( level.abbey_well_open )
	{
		str_hint = WELL_HINT_OPEN;
		n_need = WELL_POOL_PRESS_COST_MAX;
		b_sleepy = pool_sleepy();
	}

	if ( b_sleepy )
	{
		return WELL_HINT_SLEEPY;
	}

	a_valid = [];

	foreach ( e_player in GetPlayers() )
	{
		if ( zm_utility::is_player_valid( e_player ) )
		{
			a_valid[ a_valid.size ] = e_player;
		}
	}

	if ( a_valid.size > 0 )
	{
		e_near = ArrayGetClosest( bucket_top(), a_valid );

		if ( isdefined( e_near ) && !e_near zm_score::can_player_purchase( n_need ) )
		{
			return WELL_HINT_HUNGRY;
		}
	}

	return str_hint;
}

function well_round()
{
	return VAL( level.round_number, 1 );
}

//*****************************************************************************
// THE COIN
//*****************************************************************************

function coin_need()
{
	if ( level.b_abbey_well_coin_paid )
	{
		return WELL_COIN_COST_LATE_MAX;
	}

	return WELL_COIN_COST_MAX;
}

// self = the trigger. False when the player can't pay; else the window opens for everybody and the coin's pull starts.
function coin_toss( e_player )
{
	if ( !e_player zm_score::can_player_purchase( coin_need() ) )
	{
		return false;
	}

	str_input = "coin";
	n_cost = roll_stepped( WELL_COIN_COST_MIN, WELL_COIN_COST_MAX, WELL_COIN_COST_STEP );

	if ( level.b_abbey_well_coin_paid )
	{
		str_input = "coin_late";
		n_cost = roll_stepped( WELL_COIN_COST_LATE_MIN, WELL_COIN_COST_LATE_MAX, WELL_COIN_COST_LATE_STEP );
	}

	e_player zm_score::minus_to_player_score( n_cost );
	level.b_abbey_well_coin_paid = true;

	sound_at( WELL_SND_COIN, e_player.origin );
	sound_at( WELL_SND_COIN_TOSS, e_player.origin );
	level thread sound_at( WELL_SND_COIN_SPLASH, bucket_bottom(), WELL_SND_COIN_SPLASH_DELAY );

	well_debug( str_input + ": " + n_cost + " points from " + e_player.playername );

	// The coin's own pull is not one of the window's hits; the gun eat can come up again.
	n_round = well_round();

	level.abbey_well_open = true;
	level.n_abbey_well_rewards = 0;
	level.n_abbey_well_last_round = n_round;
	level.n_abbey_well_lock_round = n_round + RandomIntRange( WELL_OPEN_ROUNDS_MIN, WELL_OPEN_ROUNDS_MAX + 1 ) + 1;
	level.abbey_well_outcomes[ "gun_eat" ].b_enabled = true;

	pool_counts_reset();

	self well_start_pull( e_player, str_input );

	return true;
}

// A random amount from n_min to n_max in steps of n_step.
function roll_stepped( n_min, n_max, n_step )
{
	return RandomIntRange( Int( n_min / n_step ), Int( n_max / n_step ) + 1 ) * n_step;
}

//*****************************************************************************
// THE AWAKE WELL: presses and grenades fill one meter, shared by the team
//*****************************************************************************

function pool_counts_reset()
{
	level.n_abbey_well_charge = 0;
	level.n_abbey_well_press_target = RandomIntRange( WELL_POOL_PRESSES_MIN, WELL_POOL_PRESSES_MAX + 1 );
}

function pool_charge_add( n_percent )
{
	level.n_abbey_well_charge += n_percent;

	well_debug( "Hunger: " + Int( level.n_abbey_well_charge + 0.5 ) + "% / " + WELL_POOL_FIRE_PERCENT + "% (+" + Int( n_percent + 0.5 ) + "%)" );

	return ( level.n_abbey_well_charge >= WELL_POOL_FIRE_PERCENT );
}

// Awake, hits left, and not sleeping out the round.
function pool_ready()
{
	return ( level.abbey_well_open && level.n_abbey_well_rewards < WELL_REWARDS_PER_WINDOW && !pool_sleepy() );
}

// True while the awake well sleeps until the next round (one hit per round; the coin's round counts as one).
function pool_sleepy()
{
	return ( WELL_ONE_PULL_PER_ROUND && !WELL_DEBUG_IGNORE_ROUNDS && well_round() <= level.n_abbey_well_last_round );
}

// self = the trigger. One use press on the awake well.
function pool_press( e_player )
{
	if ( pool_ready() && e_player zm_score::can_player_purchase( WELL_POOL_PRESS_COST_MAX ) )
	{
		e_player zm_score::minus_to_player_score( roll_stepped( WELL_POOL_PRESS_COST_MIN, WELL_POOL_PRESS_COST_MAX, WELL_POOL_PRESS_COST_STEP ) );

		sound_at( WELL_SND_TEMPT, e_player.origin );
		sound_at( WELL_SND_COIN_TOSS, e_player.origin );

		// A press is worth 100 / this pull's press target, in percent.
		if ( pool_charge_add( 100.0 / level.n_abbey_well_press_target ) )
		{
			self well_start_pull( e_player, "pool" );
			return;
		}
	}

	wait WELL_POOL_PRESS_GAP;
}

function pool_grenade_watch()
{
	self endon( "disconnect" );

	while ( true )
	{
		self waittill( "grenade_fire", e_grenade, w_weapon );

		if ( isdefined( e_grenade ) )
		{
			level thread pool_grenade_track( self, e_grenade, w_weapon );
		}
	}
}

// In the well = it ended within WELL_POOL_GRENADE_RADIUS of the rope line, not above the bucket's top. It still goes off.
function pool_grenade_track( e_player, e_grenade, w_weapon )
{
	v_last = e_grenade.origin;

	while ( isdefined( e_grenade ) )
	{
		v_last = e_grenade.origin;
		wait 0.05;
	}

	if ( !isdefined( e_player ) || !isdefined( level.abbey_well_trig ) )
	{
		return;
	}

	v_top = bucket_top();

	if ( Distance2D( v_last, v_top ) > WELL_POOL_GRENADE_RADIUS || v_last[ 2 ] > v_top[ 2 ] )
	{
		return;
	}

	// UPGRADE QUEST (Ohm's, off): one of the three tacticals is never a main pool grenade.
	//if ( upgrade_grenade_in_well( e_player, w_weapon ) )
	//{
	//	return;
	//}

	// Only the thrower's own lethal feeds the meter.
	w_lethal = e_player zm_utility::get_player_lethal_grenade();

	if ( level.abbey_well_busy || !pool_ready() || !isdefined( w_lethal ) || w_weapon != w_lethal )
	{
		return;
	}

	// A grenade is worth 100 / WELL_POOL_GRENADES, in percent. The pull starts even if the thrower went down meanwhile.
	if ( pool_charge_add( 100.0 / WELL_POOL_GRENADES ) )
	{
		level.abbey_well_trig well_start_pull( e_player, "pool" );
	}
}

//*****************************************************************************
// ONE PULL
//*****************************************************************************

// self = the trigger. Starts a pull on its own thread unless one is running. True when it started.
// str_input: "coin", "coin_late", "pool", or an outcome's name (the knife gum, an upgrade).
function well_start_pull( e_player, str_input )
{
	if ( level.abbey_well_busy )
	{
		return false;
	}

	level.abbey_well_busy = true;

	self SetVisibleToAll();
	self SetHintString( "" );
	self thread pull_sequence( e_player, str_input );

	return true;
}

function input_is_coin( str_input )
{
	return ( str_input == "coin" || str_input == "coin_late" );
}

function pull_sequence( e_player, str_input )
{
	s_pull = SpawnStruct();
	s_pull.e_player = e_player;
	s_pull.str_input = str_input;
	s_pull.t_use = self;
	s_pull.v_top = bucket_top();
	s_pull.b_bucket_up = false;
	s_pull.b_outcome_done = true;
	s_pull.a_rewards = [];
	s_pull.str_outcome = "";
	s_pull.str_side = "";

	if ( str_input == WELL_INPUT_KNIFE_GUM )
	{
		sound_at( WELL_SND_KNIFE_DONE, s_pull.v_top );
	}

	// The coin's ceremony. Any other pull finds the well already lit.
	if ( input_is_coin( str_input ) )
	{
		wait WELL_SEQ_COIN_WAIT;

		level.abbey_well_snd_ent PlaySound( WELL_SND_ON );
		level thread ceremony_lights();

		// The bucket starts while the ground still shakes.
		Earthquake( WELL_RUMBLE_SCALE, WELL_RUMBLE_TIME, s_pull.v_top, WELL_RUMBLE_RADIUS );
		wait Max( 0.05, WELL_RUMBLE_TIME - WELL_SEQ_RISE_LEAD );
	}

	// The roll. The outcome starts now and puts its reward in the bucket.
	s_outcome = roll_outcome( str_input, e_player );

	if ( isdefined( s_outcome ) )
	{
		well_debug( "outcome: " + s_outcome.str_name + " (" + s_outcome.str_side + ")" );

		s_pull.str_outcome = s_outcome.str_name;
		s_pull.str_side = s_outcome.str_side;
		s_pull.b_outcome_done = false;

		level thread run_outcome( s_outcome, s_pull );
	}

	bucket_move( true );

	s_pull.b_bucket_up = true;
	s_pull notify( "bucket_up" );

	sound_at( WELL_SND_BUCKET_TOP, s_pull.v_top );

	// WELL_PULL_MAX_TIME is the safety net: an outcome that never returns must not hold the well for the rest of the game.
	n_end = GetTime() + ( WELL_PULL_MAX_TIME * 1000 );

	while ( !s_pull.b_outcome_done && GetTime() < n_end )
	{
		wait 0.05;
	}

	if ( !s_pull.b_outcome_done )
	{
		well_debug( s_pull.str_outcome + " did NOT return in " + WELL_PULL_MAX_TIME + " s: the pull is closed" );

		s_pull.b_closed = true;
	}

	bucket_move( false );

	foreach ( e_reward in s_pull.a_rewards )
	{
		reward_remove( e_reward );
	}

	window_after_pull( s_pull );

	level.abbey_well_busy = false;

	self SetHintString( well_hint() );
}

function run_outcome( s_outcome, s_pull )
{
	[[ s_outcome.func ]]( s_pull );

	s_pull.b_outcome_done = true;
}

// For an outcome: wait until the bucket is at the top.
function wait_bucket_up( s_pull )
{
	if ( !s_pull.b_bucket_up )
	{
		s_pull waittill( "bucket_up" );
	}
}

// For an outcome that can't run: one debug line, and the bucket comes up empty.
function outcome_empty( s_pull, str_why )
{
	well_debug( s_pull.str_outcome + ": " + str_why + ", the bucket comes up empty" );

	wait_bucket_up( s_pull );
}

//*****************************************************************************
// LIGHTS AND SOUNDS
//*****************************************************************************

// On its own thread. They stay on until the well locks (window_lock).
function ceremony_lights()
{
	wait WELL_RUMBLE_TIME;

	exploder::exploder( WELL_EXPLODER_RED );
	exploder::exploder( WELL_EXPLODER_HEAT );
	level.abbey_well_snd_ent PlayLoopSound( WELL_SND_VOICES, WELL_SND_VOICES_FADE );
	symbols_show( true );

	wait WELL_SEQ_RED_WAIT;

	exploder::exploder( WELL_EXPLODER_PORTAL );
}

function symbols_show( b_on )
{
	foreach ( e_symbol in level.a_abbey_well_symbols )
	{
		if ( b_on )
		{
			e_symbol Show();
		}
		else
		{
			e_symbol Hide();
		}
	}
}

// A one-shot at a position. "" = silent. With n_wait, thread it: it plays that many seconds later.
function sound_at( str_alias, v_origin, n_wait = 0 )
{
	if ( str_alias == "" )
	{
		return;
	}

	if ( n_wait > 0 )
	{
		wait n_wait;
	}

	PlaySoundAtPosition( str_alias, v_origin );
}

// The power-up grab puff: the red one (a bane), else the stock green one.
function fx_puff( v_origin, b_red )
{
	if ( IS_TRUE( b_red ) )
	{
		PlayFX( WELL_FX_PUFF_RED, v_origin );
	}
	else if ( isdefined( level._effect[ WELL_FX_PUFF_GREEN_KEY ] ) )
	{
		PlayFX( level._effect[ WELL_FX_PUFF_GREEN_KEY ], v_origin );
	}
}

//*****************************************************************************
// THE ROLL
//*****************************************************************************

// A weight left out is 0: never from that table. How the weights work: the top of the .gsh.
function register_outcome( str_name, func_outcome, str_side, n_pool = 0, n_coin = 0, n_coin_late = 0 )
{
	s_outcome = SpawnStruct();
	s_outcome.str_name = str_name;
	s_outcome.func = func_outcome;
	s_outcome.str_side = str_side;
	s_outcome.a_weight = [];
	s_outcome.a_weight[ "pool" ] = n_pool;
	s_outcome.a_weight[ "coin" ] = n_coin;
	s_outcome.a_weight[ "coin_late" ] = n_coin_late;

	// False takes it out of every table (the Boomstick once taken, the gun eat until the next coin).
	s_outcome.b_enabled = true;

	// Optional: function( e_player ), false leaves it out of a roll for that player.
	s_outcome.func_can_roll = undefined;

	level.abbey_well_outcomes[ str_name ] = s_outcome;
	level.abbey_well_outcome_order[ level.abbey_well_outcome_order.size ] = s_outcome;
}

// The outcomes one table can give this player now, in the order they registered, each with its n_roll_weight.
function roll_candidates( str_input, str_side, e_player )
{
	a_pick = [];

	foreach ( s_outcome in level.abbey_well_outcome_order )
	{
		if ( !s_outcome.b_enabled || ( isdefined( str_side ) && s_outcome.str_side != str_side ) )
		{
			continue;
		}

		if ( isdefined( s_outcome.func_can_roll ) && isdefined( e_player ) )
		{
			b_can_roll = [[ s_outcome.func_can_roll ]]( e_player );

			if ( !IS_TRUE( b_can_roll ) )
			{
				continue;
			}
		}

		s_outcome.n_roll_weight = VAL( s_outcome.a_weight[ str_input ], 0 );

		if ( s_outcome.n_roll_weight > 0 )
		{
			a_pick[ a_pick.size ] = s_outcome;
		}
	}

	return a_pick;
}

function roll_outcome( str_input, e_player )
{
	// Debug: one outcome every time, unless it has run out.
	if ( WELL_DEBUG_FORCE_OUTCOME != "" && isdefined( level.abbey_well_outcomes[ WELL_DEBUG_FORCE_OUTCOME ] ) && level.abbey_well_outcomes[ WELL_DEBUG_FORCE_OUTCOME ].b_enabled )
	{
		return level.abbey_well_outcomes[ WELL_DEBUG_FORCE_OUTCOME ];
	}

	// An input that is an outcome's name gives that outcome (the knife gum, an upgrade).
	s_named = level.abbey_well_outcomes[ str_input ];

	if ( isdefined( s_named ) )
	{
		if ( s_named.b_enabled )
		{
			return s_named;
		}

		return undefined;
	}

	// Debug: the table's outcomes in turn.
	if ( WELL_DEBUG_CYCLE )
	{
		a_pick = roll_candidates( str_input, undefined, e_player );

		if ( a_pick.size > 0 )
		{
			n_turn = VAL( level.a_abbey_well_cycle[ str_input ], 0 );
			level.a_abbey_well_cycle[ str_input ] = n_turn + 1;

			return a_pick[ n_turn % a_pick.size ];
		}
	}

	if ( str_input != "pool" )
	{
		return roll_weighted( str_input, undefined, e_player );
	}

	// The main pool picks its side first, then by weight inside it. A side with nothing left gives way to the other.
	str_side = "good";
	str_other = "bad";

	if ( RandomFloat( 100 ) < WELL_ODDS_POOL_BAD )
	{
		str_side = "bad";
		str_other = "good";
	}

	s_outcome = roll_weighted( str_input, str_side, e_player );

	if ( !isdefined( s_outcome ) )
	{
		s_outcome = roll_weighted( str_input, str_other, e_player );
	}

	return s_outcome;
}

function roll_weighted( str_input, str_side, e_player )
{
	a_pick = roll_candidates( str_input, str_side, e_player );
	n_total = 0;

	if ( a_pick.size <= 0 )
	{
		return undefined;
	}

	foreach ( s_outcome in a_pick )
	{
		n_total += s_outcome.n_roll_weight;
	}

	n_roll = RandomFloat( n_total );

	foreach ( s_outcome in a_pick )
	{
		n_roll -= s_outcome.n_roll_weight;

		if ( n_roll < 0 )
		{
			return s_outcome;
		}
	}

	return a_pick[ a_pick.size - 1 ];
}

//*****************************************************************************
// THE BUCKET RIG: up and down, the rotator, and what rides along
//*****************************************************************************

function bucket_top()
{
	return level.abbey_well_bucket.v_high;
}

function bucket_bottom()
{
	return level.abbey_well_bucket.v_low;
}

function heights_parse( str_heights )
{
	a_heights = [];

	foreach ( str_height in StrTok( str_heights, " " ) )
	{
		a_heights[ a_heights.size ] = Float( str_height );
	}

	return a_heights;
}

// Raises or lowers the bucket. Blocks for the length of the anim (4 s).
function bucket_move( b_up )
{
	mdl_bucket = level.abbey_well_bucket;

	if ( mdl_bucket.b_raised == b_up )
	{
		return;
	}

	// Blend in 0, blend out 0: with no blend out the model keeps the last frame.
	if ( b_up )
	{
		mdl_bucket thread animation::play( WELL_ANIM_RISE, mdl_bucket.v_low, mdl_bucket.v_ang, 1, 0, 0 );
		mdl_bucket thread winch_sound( WELL_SND_WINCH_RISE_TIME );
		mdl_bucket rig_follow_heights( mdl_bucket.a_rise );
	}
	else
	{
		mdl_bucket thread animation::play( WELL_ANIM_LOWER, mdl_bucket.v_high, mdl_bucket.v_ang, 1, 0, 0 );
		mdl_bucket thread winch_sound( WELL_SND_WINCH_LOWER_TIME );
		level thread sound_at( WELL_SND_BUCKET_SPLASH, mdl_bucket.v_low, WELL_SND_BUCKET_SPLASH_WAIT );
		mdl_bucket rig_follow_heights( mdl_bucket.a_lower );
	}

	mdl_bucket.b_raised = b_up;
}

// self = the bucket. In step with the anim: turns the rotator and moves what is carried.
function rig_follow_heights( a_heights )
{
	n_deg_per_unit = 360 / ( 2 * 3.14159 * WELL_DRUM_RADIUS ) * WELL_ROT_DIR;

	for ( i = 1; i < a_heights.size; i++ )
	{
		n_deg = ( a_heights[ i ] - a_heights[ i - 1 ] ) * n_deg_per_unit;

		// The rotator's axle runs along its Y axis, so it turns in pitch.
		if ( isdefined( self.mdl_rotator ) && Abs( n_deg ) > 0.01 )
		{
			self.mdl_rotator RotatePitch( n_deg, WELL_KEY_STEP );
		}

		foreach ( e_item in self.a_carry )
		{
			if ( isdefined( e_item ) )
			{
				e_item MoveTo( self.v_low + e_item.v_well_carry_xy + ( 0, 0, a_heights[ i ] + e_item.n_well_carry_height ), WELL_KEY_STEP );
			}
		}

		wait WELL_KEY_STEP;
	}
}

function winch_sound( n_time )
{
	e_snd = VAL( self.mdl_rotator, self );

	e_snd PlayLoopSound( WELL_SND_WINCH, 0.1 );

	wait n_time;

	e_snd StopLoopSound( WELL_SND_WINCH_FADE );
}

// e_item rides with the bucket from now on, n_height above its rope point (negative = below).
function bucket_carry( e_item, n_height )
{
	mdl_bucket = level.abbey_well_bucket;

	bucket_drop( e_item );

	if ( !isdefined( e_item.v_well_carry_xy ) )
	{
		e_item.v_well_carry_xy = ( 0, 0, 0 );
	}

	e_item.n_well_carry_height = n_height;
	mdl_bucket.a_carry[ mdl_bucket.a_carry.size ] = e_item;

	n_now = 0;

	if ( mdl_bucket.b_raised )
	{
		n_now = WELL_TRAVEL;
	}

	e_item.origin = mdl_bucket.v_low + e_item.v_well_carry_xy + ( 0, 0, n_now + n_height );
}

function bucket_drop( e_item )
{
	a_keep = [];

	foreach ( e_carried in level.abbey_well_bucket.a_carry )
	{
		if ( isdefined( e_carried ) && !IS_EQUAL( e_carried, e_item ) )
		{
			a_keep[ a_keep.size ] = e_carried;
		}
	}

	level.abbey_well_bucket.a_carry = a_keep;
}

//*****************************************************************************
// WHAT RIDES IN THE BUCKET: rewards, props, the fake power-up, weapon models
//*****************************************************************************

// Puts a reward in the bucket for this pull. What is still there when the bucket is back down is removed:
// deleted, or func_despawn (optional, function() on the reward) is run instead.
function reward_in_bucket( s_pull, e_reward, n_height, func_despawn )
{
	if ( !isdefined( e_reward ) )
	{
		return;
	}

	e_reward.func_well_despawn = func_despawn;
	s_pull.a_rewards[ s_pull.a_rewards.size ] = e_reward;

	bucket_carry( e_reward, n_height );
}

// Out of the bucket (taken, or the pull is over). Safe on a prop (hidden, not deleted) and on one already gone.
function reward_remove( e_reward )
{
	if ( !isdefined( e_reward ) )
	{
		return;
	}

	bucket_drop( e_reward );

	if ( isdefined( e_reward.func_well_despawn ) )
	{
		e_reward [[ e_reward.func_well_despawn ]]();
	}
	else
	{
		e_reward Delete();
	}
}

// A model placed in the bucket in Radiant: hidden until its pull.
function prop_setup( str_targetname )
{
	mdl_prop = GetEnt( str_targetname, "targetname" );

	if ( !isdefined( mdl_prop ) )
	{
		level thread well_status( str_targetname + " is NOT in the map" );
		return;
	}

	mdl_prop.v_well_origin = mdl_prop.origin;
	mdl_prop.v_well_angles = mdl_prop.angles;
	mdl_prop Hide();

	level.abbey_well_props[ str_targetname ] = mdl_prop;
}

// Shows a prop where it sits in Radiant and puts it in the bucket for this pull. Returns it, or undefined when the
// map has none.
function prop_show( s_pull, str_targetname )
{
	mdl_prop = level.abbey_well_props[ str_targetname ];

	if ( !isdefined( mdl_prop ) )
	{
		return undefined;
	}

	v_off = mdl_prop.v_well_origin - bucket_bottom();

	mdl_prop Unlink();
	mdl_prop.origin = mdl_prop.v_well_origin;
	mdl_prop.angles = mdl_prop.v_well_angles;
	mdl_prop.v_well_carry_xy = ( v_off[ 0 ], v_off[ 1 ], 0 );
	mdl_prop Show();

	reward_in_bucket( s_pull, mdl_prop, v_off[ 2 ], &prop_hide );

	return mdl_prop;
}

// self = a prop. Glow off (the candy bowl) and hidden until its next pull.
function prop_hide()
{
	self clientfield::set( "powerup_fx", 0 );
	self Hide();
}

// A fake power-up in the bucket: the stock look and sounds, none of the stock pick-up code. b_red: a bane.
function powerup_in_bucket( s_pull, str_powerup, str_fallback, n_height, b_red )
{
	str_model = str_fallback;

	if ( isdefined( level.zombie_powerups[ str_powerup ] ) && isdefined( level.zombie_powerups[ str_powerup ].model_name ) )
	{
		str_model = level.zombie_powerups[ str_powerup ].model_name;
	}

	mdl_powerup = util::spawn_model( str_model, bucket_bottom() + ( 0, 0, n_height ), ( 0, RandomInt( 360 ), 0 ) );
	mdl_powerup.b_well_red = b_red;

	PlaySoundAtPosition( "zmb_spawn_powerup", mdl_powerup.origin );
	mdl_powerup PlayLoopSound( "zmb_spawn_powerup_loop" );

	// The stock red glow is not set up in these maps, so the red FX is played from here.
	if ( b_red )
	{
		mdl_powerup thread fake_powerup_red_glow();
	}
	else
	{
		mdl_powerup clientfield::set( "powerup_fx", WELL_POWERUP_GLOW );
	}

	mdl_powerup thread fake_powerup_spin();

	reward_in_bucket( s_pull, mdl_powerup, n_height, &fake_powerup_gone );

	return mdl_powerup;
}

function fake_powerup_red_glow()
{
	self endon( "death" );

	wait 0.1;

	PlayFXOnTag( WELL_FX_GLOW_RED, self, "tag_origin" );
}

// The stock wobble, with the lean held to WELL_POWERUP_TILT so it stays inside the bucket.
function fake_powerup_spin()
{
	self endon( "death" );

	while ( true )
	{
		n_time = RandomFloatRange( 2.5, 5 );
		n_yaw = self.angles[ 1 ] + RandomIntRange( 60, 301 );

		self RotateTo( ( RandomIntRange( 0 - WELL_POWERUP_TILT, WELL_POWERUP_TILT + 1 ), n_yaw, RandomIntRange( 0 - WELL_POWERUP_TILT, WELL_POWERUP_TILT + 1 ) ), n_time, n_time * 0.5, n_time * 0.5 );

		wait RandomFloat( n_time - 0.1 );
	}
}

// self = the model. b_grabbed: the grab puff in its colour and the stock grab sound first.
function fake_powerup_gone( b_grabbed )
{
	if ( IS_TRUE( b_grabbed ) )
	{
		fx_puff( self.origin, self.b_well_red );
		PlaySoundAtPosition( "zmb_powerup_grabbed", self.origin );
	}

	bucket_drop( self );

	self StopLoopSound();
	self Delete();
}

// True when w_weapon is a weapon this map has. An unknown name gives back the "none" weapon.
function weapon_is_real( w_weapon )
{
	return ( isdefined( w_weapon ) && w_weapon != level.weaponNone );
}

// A world model in the bucket. b_tilt: it leans as the Boomstick placed in Radiant does; else muzzle up, turned at random.
function weapon_in_bucket( s_pull, w_weapon, n_height, b_tilt, options )
{
	v_angles = ( WELL_WEAPON_PITCH, RandomInt( 360 ), 0 );
	mdl_boomstick = level.abbey_well_props[ WELL_PROP_BOOMSTICK ];

	if ( IS_TRUE( b_tilt ) && isdefined( mdl_boomstick ) )
	{
		v_angles = mdl_boomstick.v_well_angles;
	}

	mdl_weapon = zm_utility::spawn_weapon_model( w_weapon, undefined, bucket_bottom() + ( 0, 0, n_height ), v_angles, options );

	reward_in_bucket( s_pull, mdl_weapon, n_height );

	return mdl_weapon;
}

function weapon_can_take( e_player, s_pull )
{
	return e_player zm_magicbox::can_buy_weapon();
}

//*****************************************************************************
// THE REWARD WINDOW: shared by every outcome that waits at the top
//*****************************************************************************

// Any valid player holds use on the well to take the reward. Returns the taker, or undefined when the time ran out.
// e_reward (optional) blinks for its last WELL_REWARD_BLINK_TIME seconds, unless b_no_blink.
// func_can_take (optional): function( e_player, s_pull ); false = not now (deny sound).
// e_only_player (optional): only that player sees the hint and can take it.
// Then the well answers: displeased, or s_pull.str_snd_take if the outcome set one, or the bane / boon by its side.
function reward_window( s_pull, e_reward, str_hint, func_can_take, e_only_player, b_no_blink )
{
	t_use = s_pull.t_use;
	n_time = RandomIntRange( WELL_REWARD_TIME_MIN, WELL_REWARD_TIME_MAX + 1 );
	b_only = isdefined( e_only_player );

	s_pull.e_taker = undefined;

	// One trigger has one hint for all players, so for one player it is hidden from everyone else.
	if ( b_only )
	{
		t_use SetInvisibleToAll();
		t_use SetVisibleToPlayer( e_only_player );
	}

	t_use SetHintString( str_hint );
	t_use thread reward_window_listen( s_pull, func_can_take, b_only, e_only_player );

	if ( isdefined( e_reward ) && !IS_TRUE( b_no_blink ) )
	{
		e_reward thread reward_blink( s_pull, n_time );
	}

	n_end = GetTime() + ( n_time * 1000 );

	while ( !isdefined( s_pull.e_taker ) && GetTime() < n_end && !IS_TRUE( s_pull.b_closed ) )
	{
		wait 0.05;
	}

	s_pull notify( "reward_window_end" );

	t_use SetHintString( "" );
	t_use SetVisibleToAll();

	if ( !zm_utility::is_player_valid( s_pull.e_taker ) )
	{
		s_pull.e_taker = undefined;
	}

	str_snd = WELL_SND_BOON;

	if ( !isdefined( s_pull.e_taker ) )
	{
		str_snd = WELL_SND_DISPLEASED;
	}
	else if ( isdefined( s_pull.str_snd_take ) )
	{
		str_snd = s_pull.str_snd_take;
	}
	else if ( s_pull.str_side == "bad" )
	{
		str_snd = WELL_SND_BANE;
	}

	sound_at( str_snd, s_pull.v_top );

	return s_pull.e_taker;
}

function reward_window_listen( s_pull, func_can_take, b_only, e_only_player )
{
	s_pull endon( "reward_window_end" );

	while ( true )
	{
		self waittill( "trigger", e_player );

		if ( !zm_utility::is_player_valid( e_player ) || ( b_only && !IS_EQUAL( e_player, e_only_player ) ) )
		{
			continue;
		}

		if ( isdefined( func_can_take ) )
		{
			b_can_take = [[ func_can_take ]]( e_player, s_pull );

			if ( !IS_TRUE( b_can_take ) )
			{
				sound_at( WELL_SND_DENY, e_player.origin );
				wait 0.5;
				continue;
			}
		}

		s_pull.e_taker = e_player;
		return;
	}
}

// The stock power-up blink, fitted into the last WELL_REWARD_BLINK_TIME seconds.
function reward_blink( s_pull, n_time )
{
	self endon( "death" );
	s_pull endon( "reward_window_end" );

	wait Max( 0.05, n_time - WELL_REWARD_BLINK_TIME );

	n_end = GetTime() + ( WELL_REWARD_BLINK_TIME * 1000 );
	b_show = false;

	while ( GetTime() < n_end )
	{
		if ( b_show )
		{
			self Show();
		}
		else
		{
			self Ghost();
		}

		b_show = !b_show;

		n_left = ( n_end - GetTime() ) / 1000;

		if ( n_left > WELL_REWARD_BLINK_TIME * 0.6 )
		{
			wait 0.5;
		}
		else if ( n_left > WELL_REWARD_BLINK_TIME * 0.3 )
		{
			wait 0.25;
		}
		else
		{
			wait 0.1;
		}
	}
}

//*****************************************************************************
// OUTCOMES: the zombie head (a bane, nothing to take)
//*****************************************************************************

// The Outbreak head sits WELL_HEAD_TIME at the top, alive, then rides back down. A player who shoots it bursts it
// for WELL_HEAD_SHOT_POINTS and the bucket goes down at once (shot on the way up: as soon as it is at the top).
function zombie_head_outcome( s_pull )
{
	s_pull.b_head_shot = false;

	mdl_head = prop_show( s_pull, WELL_PROP_HEAD );

	if ( isdefined( mdl_head ) )
	{
		mdl_head head_start( s_pull );
	}

	wait_bucket_up( s_pull );

	sound_at( WELL_SND_BANE, s_pull.v_top );

	if ( !s_pull.b_head_shot )
	{
		sound_at( WELL_HEAD_SND_UP, s_pull.v_top );
	}

	n_end = GetTime() + ( WELL_HEAD_TIME * 1000 );

	while ( GetTime() < n_end && !s_pull.b_head_shot )
	{
		wait 0.05;
	}
}

function head_start( s_pull )
{
	mdl_bucket = level.abbey_well_bucket;

	// The head rides the bucket's joint: animation::play links it to e_align, and e_align is linked to the joint at the
	// head's Radiant offset from the rope point (the joint is square with the bucket, WELL_HEAD_JOINT_Z above its origin).
	e_align = util::spawn_model( "tag_origin", self.origin, self.angles );
	s_pull.a_rewards[ s_pull.a_rewards.size ] = e_align;

	bucket_drop( self );
	self.func_well_despawn = &head_put_away;

	v_off = self.origin - mdl_bucket.v_low;
	v_local = ( VectorDot( v_off, AnglesToForward( mdl_bucket.v_ang ) ), 0 - VectorDot( v_off, AnglesToRight( mdl_bucket.v_ang ) ), VectorDot( v_off, AnglesToUp( mdl_bucket.v_ang ) ) - WELL_HEAD_JOINT_Z );
	v_local_ang = ( self.angles[ 0 ], self.angles[ 1 ] - mdl_bucket.v_ang[ 1 ], self.angles[ 2 ] );

	e_align LinkTo( mdl_bucket, WELL_HEAD_JOINT, v_local, v_local_ang );

	n_pass = GetAnimLength( WELL_HEAD_ANIM );

	if ( n_pass <= 0 )
	{
		n_pass = 4;
	}

	self UseAnimTree( #animtree );
	self thread head_loop( e_align );
	self thread head_eyes();
	self thread head_shootable( s_pull );

	// A snarl with every gape of the loop, and growls between them.
	self thread head_vox( s_pull, WELL_HEAD_SND_GAPE_AT, n_pass, n_pass, array( WELL_HEAD_SND_GAPE ) );
	self thread head_vox( s_pull, 0.3, WELL_HEAD_GROWL_MIN, WELL_HEAD_GROWL_MAX, WELL_HEAD_SND_GROWLS );
}

function head_put_away()
{
	self notify( "well_head_done" );

	self SetCanDamage( false );
	self StopAnimScripted();
	self Unlink();
	self Hide();
}

// The xanim loops (GDT "looping 1") and never sends "end", so the first play holds.
function head_loop( e_align )
{
	self endon( "death" );
	self endon( "well_head_done" );
	e_align endon( "death" );

	while ( true )
	{
		self animation::play( WELL_HEAD_ANIM, e_align, "tag_origin", 1, 0, 0, 0, 0, false, false );
		WAIT_SERVER_FRAME;
	}
}

// One of a_str_alias on the head, first after n_wait, then every n_gap_min to n_gap_max seconds. Only while it sits
// above the well and has not been shot.
function head_vox( s_pull, n_wait, n_gap_min, n_gap_max, a_str_alias )
{
	self endon( "death" );
	self endon( "well_head_done" );

	wait n_wait;

	while ( true )
	{
		if ( s_pull.b_bucket_up && !s_pull.b_outcome_done && !s_pull.b_head_shot )
		{
			self PlaySound( a_str_alias[ RandomInt( a_str_alias.size ) ] );
		}

		n_gap = n_gap_min;

		if ( n_gap_max > n_gap_min )
		{
			n_gap = RandomFloatRange( n_gap_min, n_gap_max );
		}

		wait n_gap;
	}
}

// A glow on each eye joint: a tag_origin linked to the joint carries the FX, so deleting it stops the glow.
function head_eyes()
{
	a_eyes = [];

	foreach ( str_tag in array( WELL_HEAD_EYE_LE, WELL_HEAD_EYE_RI ) )
	{
		v_tag = self GetTagOrigin( str_tag );

		if ( !isdefined( v_tag ) )
		{
			continue;
		}

		e_fx = util::spawn_model( "tag_origin", v_tag, self GetTagAngles( str_tag ) );
		e_fx LinkTo( self, str_tag, ( 0, 0, 0 ), ( 0, 0, 0 ) );
		PlayFXOnTag( WELL_HEAD_FX_EYES, e_fx, "tag_origin" );

		a_eyes[ a_eyes.size ] = e_fx;
	}

	self util::waittill_either( "death", "well_head_done" );

	foreach ( e_fx in a_eyes )
	{
		if ( isdefined( e_fx ) )
		{
			e_fx Delete();
		}
	}
}

// A valid player's damage bursts it (the model's bullet collision is set in its GDT).
function head_shootable( s_pull )
{
	self endon( "death" );
	self endon( "well_head_done" );

	self SetCanDamage( true );

	while ( true )
	{
		self.health = 99999;
		self waittill( "damage", n_damage, e_attacker );

		if ( zm_utility::is_player_valid( e_attacker ) )
		{
			break;
		}
	}

	s_pull.b_head_shot = true;

	self SetCanDamage( false );

	v_burst = self GetTagOrigin( WELL_HEAD_SHOT_TAG );

	if ( !isdefined( v_burst ) )
	{
		v_burst = self.origin;
	}

	PlayFX( WELL_HEAD_FX_SHOT, v_burst );
	sound_at( WELL_HEAD_SND_SHOT, v_burst );
	sound_at( WELL_HEAD_SND_SHOT_2, v_burst );

	e_attacker zm_score::add_to_player_score( WELL_HEAD_SHOT_POINTS );

	self StopAnimScripted();
	self Hide();

	// Last: it ends this thread, the loop, the growls and the eyes.
	self notify( "well_head_done" );
}

//*****************************************************************************
// OUTCOMES: bonus points, the free perk, minus points
//*****************************************************************************

// Bonus points, a boon. Any player takes it. A later coin pays the high range.
function bonus_points_outcome( s_pull )
{
	n_points = roll_stepped( WELL_BONUS_POINTS_MIN, WELL_BONUS_POINTS_MAX, WELL_BONUS_POINTS_STEP );

	if ( s_pull.str_input == "coin_late" )
	{
		n_points = roll_stepped( WELL_BONUS_POINTS_HIGH_MIN, WELL_BONUS_POINTS_HIGH_MAX, WELL_BONUS_POINTS_STEP );
	}

	mdl_powerup = powerup_in_bucket( s_pull, WELL_POWERUP_BONUS, WELL_BONUS_MODEL, WELL_REWARD_HEIGHT, false );

	wait_bucket_up( s_pull );

	e_taker = reward_window( s_pull, mdl_powerup, WELL_HINT_BOON );

	if ( isdefined( e_taker ) )
	{
		// The stock bonus points event: double points applies.
		e_taker zm_score::player_add_points( "bonus_points_powerup", n_points );
	}

	if ( isdefined( mdl_powerup ) )
	{
		mdl_powerup fake_powerup_gone( isdefined( e_taker ) );
	}
}

// The free perk, on the game's first coin only: the taker gets one random perk they do not have.
function free_perk_outcome( s_pull )
{
	mdl_bottle = powerup_in_bucket( s_pull, WELL_POWERUP_PERK, WELL_PERK_MODEL, WELL_PERK_HEIGHT, false );

	wait_bucket_up( s_pull );

	e_taker = reward_window( s_pull, mdl_bottle, WELL_HINT_BOON, &free_perk_can_take );

	if ( isdefined( e_taker ) )
	{
		str_perk = e_taker zm_perks::give_random_perk();

		if ( isdefined( str_perk ) && isdefined( level.perk_bought_func ) )
		{
			e_taker [[ level.perk_bought_func ]]( str_perk );
		}
	}

	if ( isdefined( mdl_bottle ) )
	{
		mdl_bottle fake_powerup_gone( isdefined( e_taker ) );
	}
}

// Not mid-drink, and only with a perk left to get (the stock give_random_perk test).
function free_perk_can_take( e_player, s_pull )
{
	if ( IS_DRINKING( e_player.is_drinking ) || !isdefined( level._custom_perks ) )
	{
		return false;
	}

	foreach ( str_perk in GetArrayKeys( level._custom_perks ) )
	{
		if ( !IS_EQUAL( e_player.perk_purchased, str_perk ) && !e_player HasPerk( str_perk ) && !e_player zm_perks::has_perk_paused( str_perk ) )
		{
			return true;
		}
	}

	return false;
}

// Minus points: only the input's player can accept. Accepted: WELL_BANE_ACCEPT_COST. The timer runs out:
// WELL_BANE_REFUSE_COST. Each, or all they have.
function neg_points_outcome( s_pull )
{
	e_owner = s_pull.e_player;
	n_cost = WELL_BANE_REFUSE_COST;

	mdl_powerup = powerup_in_bucket( s_pull, WELL_POWERUP_BONUS, WELL_BONUS_MODEL, WELL_REWARD_HEIGHT, true );

	wait_bucket_up( s_pull );

	if ( isdefined( e_owner ) )
	{
		e_taker = reward_window( s_pull, mdl_powerup, WELL_HINT_BANE, undefined, e_owner );

		if ( isdefined( e_taker ) )
		{
			n_cost = WELL_BANE_ACCEPT_COST;
		}
	}

	// The stock penalty: the score floors at 0.
	if ( isdefined( e_owner ) )
	{
		e_owner zm_score::player_reduce_points( "take_specified", n_cost );
	}

	if ( isdefined( mdl_powerup ) )
	{
		sound_at( WELL_SND_NEG_POINTS, mdl_powerup.origin );
		mdl_powerup fake_powerup_gone( true );
	}
}

//*****************************************************************************
// OUTCOMES: the Boomstick, the starting pistol
//*****************************************************************************

// The Boomstick: any player takes it, by the wall buy's rules. Taken: out for the rest of the game.
function boomstick_outcome( s_pull )
{
	w_gun = GetWeapon( WELL_WEAPON_BOOMSTICK );

	if ( !weapon_is_real( w_gun ) )
	{
		outcome_empty( s_pull, WELL_WEAPON_BOOMSTICK + " is NOT a weapon in this map" );
		return;
	}

	// The prop, dressed as the gun; without one in the map, a spawned model.
	mdl_gun = prop_show( s_pull, WELL_PROP_BOOMSTICK );

	if ( isdefined( mdl_gun ) )
	{
		mdl_gun UseWeaponModel( w_gun, w_gun.worldModel );
	}
	else
	{
		mdl_gun = weapon_in_bucket( s_pull, w_gun, WELL_GUN_HEIGHT );
	}

	wait_bucket_up( s_pull );

	e_taker = reward_window( s_pull, mdl_gun, WELL_HINT_BOON, &weapon_can_take );

	if ( isdefined( e_taker ) )
	{
		reward_remove( mdl_gun );

		e_taker zm_weapons::weapon_give( w_gun );

		level.abbey_well_outcomes[ "boomstick" ].b_enabled = false;
	}
}

// The starting pistol, a bane for the input's player only; leaving it costs nothing. A player who has it already,
// base or upgraded, or who has none to get back, finds a refill of their lethal grenades instead.
function starting_pistol_outcome( s_pull )
{
	e_owner = s_pull.e_player;

	if ( !isdefined( e_owner ) )
	{
		outcome_empty( s_pull, "the player who made the input is gone" );
		return;
	}

	w_item = starting_pistol_weapon( e_owner );
	n_height = WELL_PISTOL_HEIGHT;
	func_can_take = &weapon_can_take;
	b_refill = ( !weapon_is_real( w_item ) || e_owner zm_weapons::has_weapon_or_upgrade( w_item ) );

	if ( WELL_DEBUG_PISTOL_CASE == "refill" || ( WELL_DEBUG_PISTOL_CASE == "pistol" && weapon_is_real( w_item ) ) )
	{
		b_refill = ( WELL_DEBUG_PISTOL_CASE == "refill" );
	}

	if ( b_refill )
	{
		// Their lethal, or the map's own when they have none.
		w_item = e_owner zm_utility::get_player_lethal_grenade();
		n_height = WELL_REFILL_HEIGHT;
		func_can_take = undefined;

		if ( !weapon_is_real( w_item ) )
		{
			w_item = level.zombie_lethal_grenade_player_init;
		}
	}

	mdl_item = weapon_in_bucket( s_pull, w_item, n_height, true );

	wait_bucket_up( s_pull );

	e_taker = reward_window( s_pull, mdl_item, WELL_HINT_BANE, func_can_take, e_owner );

	if ( !isdefined( e_taker ) )
	{
		return;
	}

	reward_remove( mdl_item );

	if ( !b_refill )
	{
		e_taker zm_weapons::weapon_give( w_item );
		return;
	}

	if ( !e_taker HasWeapon( w_item ) )
	{
		e_taker GiveWeapon( w_item );
		e_taker zm_utility::set_player_lethal_grenade( w_item );
	}

	e_taker SetWeaponAmmoClip( w_item, w_item.clipSize );
	e_taker zm_utility::play_sound_on_ent( "purchase" );
}

// zm_abbey: the pistol the player chose (player.startingpistol, Ohm's zm_starting_pistol_choose.gsc); the bare hands
// until they choose, so none to get back. A map without that script: WELL_WEAPON_STARTING_PISTOL.
function starting_pistol_weapon( e_player )
{
	if ( !isdefined( e_player.startingpistol ) )
	{
		return GetWeapon( WELL_WEAPON_STARTING_PISTOL );
	}

	if ( IS_EQUAL( e_player.startingpistol, level.start_weapon ) )
	{
		return level.weaponNone;
	}

	return e_player.startingpistol;
}

//*****************************************************************************
// OUTCOMES: the gun eat (a bane) and the hoard (a boon)
//*****************************************************************************

// The well takes the gun the input's player holds, with the stolen-gun anim (a perk drink or the Pack-a-Punch
// finishes first; a downed player is waited for). It sits in the bucket with its ammo, AAT and camo for anyone to
// ransom. Nobody pays: it goes into the hoard. Once per window.
function gun_eat_outcome( s_pull )
{
	e_owner = s_pull.e_player;

	level.abbey_well_outcomes[ "gun_eat" ].b_enabled = false;

	wait_bucket_up( s_pull );

	// Still a gun to take? They may have bled out, left, or be down to their last gun since the roll.
	if ( !gun_eat_wait_ready( e_owner ) || !gun_eat_can_roll( e_owner ) )
	{
		well_debug( "gun eat: no player or no gun to take, the bucket stays empty" );
		return;
	}

	s_gun = e_owner gun_record( e_owner gun_to_eat() );

	// On the owner's own thread: a player who leaves mid-anim must not hold up the pull.
	e_owner thread gun_eat_take( s_gun );

	n_end = GetTime() + ( ( WELL_GUN_EAT_ANIM_MAX_TIME + 1 ) * 1000 );

	while ( !IS_TRUE( s_gun.b_taken ) && GetTime() < n_end )
	{
		wait 0.05;
	}

	sound_at( WELL_SND_BANE, s_pull.v_top );

	s_gun.mdl_gun = weapon_in_bucket( s_pull, s_gun.w_gun, WELL_GUN_HEIGHT, false, s_gun.options );
	s_pull.str_snd_take = WELL_SND_RANSOM;

	// No blink before it goes: it just goes.
	if ( !gun_offer( s_pull, s_gun, WELL_HINT_RANSOM + gun_price( s_gun ) + "]", true ) )
	{
		// It comes back out with full ammo. Past WELL_HOARD_MAX the oldest is gone for good.
		s_gun.a_data = zm_weapons::get_default_weapondata( s_gun.w_gun );
		level.a_abbey_well_hoard[ level.a_abbey_well_hoard.size ] = s_gun;

		while ( level.a_abbey_well_hoard.size > WELL_HOARD_MAX )
		{
			ArrayRemoveIndex( level.a_abbey_well_hoard, 0 );
		}

		level.abbey_well_outcomes[ "hoard" ].b_enabled = true;
	}
}

// A random hoard gun, full ammo, for anyone to buy, its old owner too. Not taken: back into the hoard.
function hoard_outcome( s_pull )
{
	if ( level.a_abbey_well_hoard.size <= 0 )
	{
		outcome_empty( s_pull, "the hoard is empty" );
		return;
	}

	// Out of the hoard while it is up; back at its old place, so it keeps its age.
	n_index = RandomInt( level.a_abbey_well_hoard.size );
	s_gun = level.a_abbey_well_hoard[ n_index ];
	ArrayRemoveIndex( level.a_abbey_well_hoard, n_index );

	s_gun.mdl_gun = weapon_in_bucket( s_pull, s_gun.w_gun, WELL_GUN_HEIGHT, false, s_gun.options );

	wait_bucket_up( s_pull );

	if ( !gun_offer( s_pull, s_gun, WELL_HINT_HOARD ) )
	{
		ArrayInsert( level.a_abbey_well_hoard, s_gun, n_index );
	}

	level.abbey_well_outcomes[ "hoard" ].b_enabled = ( level.a_abbey_well_hoard.size > 0 );
}

// For any player who can pay its price and may take a gun now. True when somebody took it.
function gun_offer( s_pull, s_gun, str_hint, b_no_blink )
{
	s_pull.s_gun = s_gun;

	e_taker = reward_window( s_pull, s_gun.mdl_gun, str_hint, &gun_can_take, undefined, b_no_blink );

	if ( !isdefined( e_taker ) )
	{
		return false;
	}

	reward_remove( s_gun.mdl_gun );

	e_taker zm_score::minus_to_player_score( gun_price( s_gun ) );
	e_taker zm_weapons::weapondata_give( s_gun.a_data );
	e_taker zm_utility::play_sound_on_ent( "purchase" );

	if ( isdefined( s_gun.str_aat ) )
	{
		e_taker aat::acquire( s_gun.w_gun, s_gun.str_aat );
	}

	return true;
}

function gun_price( s_gun )
{
	if ( s_gun.b_pap )
	{
		return WELL_RANSOM_PRICE_PAP;
	}

	return WELL_RANSOM_PRICE;
}

function gun_can_take( e_player, s_pull )
{
	return ( e_player zm_score::can_player_purchase( gun_price( s_pull.s_gun ) ) && e_player zm_magicbox::can_buy_weapon() );
}

// False when this player has no gun the well may take (with WELL_GUN_EAT_TAKE_LAST 0, their last gun is not one).
function gun_eat_can_roll( e_player )
{
	if ( !isdefined( e_player ) )
	{
		return false;
	}

	a_guns = e_player guns_eatable();

	if ( WELL_GUN_EAT_TAKE_LAST )
	{
		return ( a_guns.size > 0 );
	}

	return ( a_guns.size > 1 );
}

// Waits until the player can lose a gun: revived if downed, done drinking. False when they bled out or left.
function gun_eat_wait_ready( e_player )
{
	b_was_down = false;

	while ( isdefined( e_player ) )
	{
		if ( e_player laststand::player_is_in_laststand() )
		{
			b_was_down = true;
		}
		else if ( !zm_utility::is_player_valid( e_player ) )
		{
			return false;
		}
		else if ( !IS_DRINKING( e_player.is_drinking ) )
		{
			break;
		}

		wait 0.1;
	}

	// Revived: a moment for the game to hand back their gun.
	if ( b_was_down )
	{
		wait 1.5;
	}

	return zm_utility::is_player_valid( e_player );
}

// self = a player. The guns the well may take from them: primaries that are not fists, hero weapons or gadgets.
function guns_eatable()
{
	a_guns = [];
	w_fists = GetWeapon( WELL_GUN_EAT_FISTS );

	foreach ( w_primary in self GetWeaponsListPrimaries() )
	{
		w_gun = zm_weapons::get_nonalternate_weapon( w_primary );

		if ( weapon_is_real( w_gun ) && w_gun != level.weaponZMFists && w_gun != w_fists && !w_gun.isheroweapon && !w_gun.isgadget && !IsInArray( a_guns, w_gun ) )
		{
			a_guns[ a_guns.size ] = w_gun;
		}
	}

	return a_guns;
}

// self = a player. The gun in their hands, else the one they last held, else any; undefined when they have none.
function gun_to_eat()
{
	a_guns = self guns_eatable();
	w_current = zm_weapons::get_nonalternate_weapon( self GetCurrentWeapon() );

	if ( IsInArray( a_guns, w_current ) )
	{
		return w_current;
	}

	if ( isdefined( self.abbey_well_last_gun ) && IsInArray( a_guns, self.abbey_well_last_gun ) )
	{
		return self.abbey_well_last_gun;
	}

	return a_guns[ 0 ];
}

// self = a player. Remembers the gun they last held (not while downed: that is the last stand pistol).
function last_gun_watch()
{
	self endon( "disconnect" );

	while ( true )
	{
		self waittill( "weapon_change", w_new );

		if ( !isdefined( w_new ) || self laststand::player_is_in_laststand() )
		{
			continue;
		}

		w_new = zm_weapons::get_nonalternate_weapon( w_new );

		if ( IsInArray( self guns_eatable(), w_new ) )
		{
			self.abbey_well_last_gun = w_new;

			// Holding a gun again: the pistol failsafe exception ends (gun_eat_hands).
			self.abbey_well_on_fists = undefined;
		}
	}
}

function gun_record( w_gun )
{
	s_gun = SpawnStruct();
	s_gun.w_gun = w_gun;
	s_gun.b_pap = zm_weapons::is_weapon_upgraded( w_gun );

	// Clip, stock, dual wield, underbarrel.
	s_gun.a_data = zm_weapons::get_player_weapondata( self, w_gun );

	// The AAT's name, if it has one. "none" is the stock no-AAT marker.
	s_aat = self aat::getAATOnWeapon( w_gun );

	if ( isdefined( s_aat ) && isdefined( s_aat.name ) && s_aat.name != "none" )
	{
		s_gun.str_aat = s_aat.name;
	}

	// The bucket model of an upgraded gun wears its Pack-a-Punch camo.
	if ( s_gun.b_pap && isdefined( w_gun.pap_camo_to_use ) )
	{
		s_gun.options = self GetBuildKitWeaponOptions( w_gun, w_gun.pap_camo_to_use );
	}

	return s_gun;
}

// self = the owner, on their own thread; s_gun.b_taken when done. The stolen-gun anim is the raise anim of a dummy
// weapon, in the order of the stock knuckle crack (_zm_pack_a_punch.gsc). Without the dummy the gun just goes.
function gun_eat_take( s_gun )
{
	self endon( "disconnect" );

	w_anim = GetWeapon( WELL_GUN_EAT_ANIM_WEAPON );
	b_anim = weapon_is_real( w_anim );

	// The AAT goes with the gun, not with the player.
	self aat::remove( s_gun.w_gun );

	// A cooked grenade: whatever leaves the hand next drops live at their feet.
	if ( self IsThrowingGrenade() )
	{
		self thread cook_drop_watch();
	}

	// Counts as drinking, so nothing else can be bought meanwhile.
	if ( b_anim )
	{
		self zm_utility::increment_is_drinking();
		self zm_utility::disable_player_move_states( true );
	}

	self zm_weapons::weapondata_take( s_gun.a_data );

	if ( b_anim )
	{
		self GiveWeapon( w_anim );
		self SwitchToWeapon( w_anim );

		self util::waittill_any_timeout( WELL_GUN_EAT_ANIM_MAX_TIME, "fake_death", "death", "player_downed", "weapon_change_complete" );

		self zm_utility::enable_player_move_states();
		self TakeWeapon( w_anim );

		// Downed meanwhile: the last stand has their hands and their drinking count.
		if ( self laststand::player_is_in_laststand() || IS_TRUE( self.intermission ) )
		{
			s_gun.b_taken = true;
			return;
		}

		self zm_utility::decrement_is_drinking();
	}

	if ( !IS_DRINKING( self.is_drinking ) )
	{
		self gun_eat_hands();
	}

	s_gun.b_taken = true;
}

// self = the owner, the gun gone. Their last gun: the map's fists, and player.abbey_well_on_fists until they hold
// a gun again. zm_abbey: Ohm's pistol failsafe has to skip players with that flag, or the pistol comes straight back.
function gun_eat_hands()
{
	w_fists = GetWeapon( WELL_GUN_EAT_FISTS );
	a_guns = self guns_eatable();

	if ( a_guns.size > 0 || !weapon_is_real( w_fists ) )
	{
		self zm_weapons::switch_back_primary_weapon( undefined );
		return;
	}

	if ( !self HasWeapon( w_fists ) )
	{
		self GiveWeapon( w_fists );
	}

	self SwitchToWeapon( w_fists );
	self.abbey_well_on_fists = true;
}

// The lethal that leaves their hand in the next WELL_GUN_EAT_COOK_WATCH seconds is put at their feet, short fuse.
function cook_drop_watch()
{
	self endon( "disconnect" );
	self notify( "abbey_well_cook_drop" );
	self endon( "abbey_well_cook_drop" );

	self util::delay_notify( WELL_GUN_EAT_COOK_WATCH, "abbey_well_cook_drop", "abbey_well_cook_drop" );

	self waittill( "grenade_fire", e_grenade, w_grenade );

	if ( !isdefined( w_grenade ) || w_grenade != self zm_utility::get_player_lethal_grenade() )
	{
		return;
	}

	if ( isdefined( e_grenade ) )
	{
		e_grenade Delete();
	}

	self MagicGrenadeType( w_grenade, self.origin + ( 0, 0, 8 ), ( 0, 0, 0 ), WELL_GUN_EAT_COOK_FUSE );
}

//*****************************************************************************
// OUTCOMES: the knife gums and Challenge Rejected (boons, in the candy bowl)
//*****************************************************************************

// THE KNIFE  While the meter can be fed, every knife swing at the well counts, one count for the team. A full count
// brings up the next gum (random order, set once a game) and uses one of the window's hits. After a gum has come up,
// taken or not, the knife waits until the well has slept once. After the last gum is taken it does nothing.

function knife_count_reset()
{
	level.n_abbey_well_knife_hits = 0;
	level.n_abbey_well_knife_target = RandomIntRange( WELL_KNIFE_SWINGS_MIN, WELL_KNIFE_SWINGS_MAX + 1 );
}

// self = a player. Their melee swings, for the whole game. "death" is in the list so the stock wait does not end
// this thread when they die.
function knife_watch()
{
	self endon( "disconnect" );

	while ( true )
	{
		self util::waittill_any_return( "weapon_melee", "weapon_melee_power", "death" );

		if ( !zm_utility::is_player_valid( self ) || !self knife_at_well() || !knife_ready() )
		{
			continue;
		}

		level.n_abbey_well_knife_hits++;

		// The rolled target, plus the extra for each player past the first.
		n_needed = level.n_abbey_well_knife_target + ( ( GetPlayers().size - 1 ) * WELL_KNIFE_PER_EXTRA_PLAYER );

		well_debug( "Knife: " + level.n_abbey_well_knife_hits + " / " + n_needed );

		if ( level.n_abbey_well_knife_hits >= n_needed )
		{
			level.abbey_well_trig well_start_pull( self, WELL_INPUT_KNIFE_GUM );
		}
	}
}

function knife_ready()
{
	if ( level.abbey_well_busy || !pool_ready() || level.n_abbey_well_knife_given >= level.a_abbey_well_knife_gums.size )
	{
		return false;
	}

	// The well's lock time moves on at every lock, so it has slept since the last gum when it is past the mark.
	return ( !isdefined( level.n_abbey_well_knife_sleep_mark ) || level.n_abbey_well_lock_time > level.n_abbey_well_knife_sleep_mark );
}

function knife_at_well()
{
	if ( !isdefined( level.abbey_well_trig ) )
	{
		return false;
	}

	v_rope = bucket_top();
	n_dist = Distance2D( self.origin, v_rope );

	if ( n_dist > WELL_KNIFE_RANGE || Abs( self.origin[ 2 ] - level.abbey_well_trig.origin[ 2 ] ) > WELL_KNIFE_HEIGHT )
	{
		return false;
	}

	if ( n_dist < 1 )
	{
		return true;
	}

	// Facing, on the flat.
	v_angles = self GetPlayerAngles();
	v_fwd = AnglesToForward( ( 0, v_angles[ 1 ], 0 ) );
	v_to = VectorNormalize( ( v_rope[ 0 ] - self.origin[ 0 ], v_rope[ 1 ] - self.origin[ 1 ], 0 ) );

	return ( VectorDot( v_fwd, v_to ) >= WELL_KNIFE_FACING );
}

function knife_gum_outcome( s_pull )
{
	if ( gum_offer( s_pull, level.a_abbey_well_knife_gums[ level.n_abbey_well_knife_given ] ) )
	{
		level.n_abbey_well_knife_given++;

		if ( level.n_abbey_well_knife_given >= level.a_abbey_well_knife_gums.size )
		{
			level.abbey_well_outcomes[ WELL_INPUT_KNIFE_GUM ].b_enabled = false;
		}
	}

	// Taken or not: the knife waits until the well has slept once, then counts again from 0.
	level.n_abbey_well_knife_sleep_mark = level.n_abbey_well_lock_time;

	knife_count_reset();
}

function challenge_rejected_outcome( s_pull )
{
	gum_offer( s_pull, WELL_GUMS_CR_GUM );
}

// The candy bowl with a gum in it, for any player not mid-drink or mid-chew. True when somebody took it.
function gum_offer( s_pull, str_gum )
{
	mdl_bowl = prop_show( s_pull, WELL_PROP_BOWL );

	if ( isdefined( mdl_bowl ) )
	{
		mdl_bowl clientfield::set( "powerup_fx", WELL_POWERUP_GLOW );
	}

	wait_bucket_up( s_pull );

	e_taker = reward_window( s_pull, mdl_bowl, WELL_HINT_BOON, &gum_can_take );

	if ( !isdefined( e_taker ) )
	{
		return false;
	}

	PlaySoundAtPosition( "zmb_powerup_grabbed", s_pull.v_top );
	reward_remove( mdl_bowl );

	gum_give( e_taker, str_gum );

	return true;
}

// eating_gum is zm_abbey's gum machine flag (custom_gg_machine.gsc); undefined on other maps.
function gum_can_take( e_player, s_pull )
{
	return ( !IS_DRINKING( e_player.is_drinking ) && !IS_TRUE( e_player.eating_gum ) );
}

// The gum replaces the one the player holds. Here: the stock give, no chewing anim.
// ZM_ABBEY: add #using scripts\zm\zm_bgb_custom_util; at the top and swap the bgb::give line for Ohm's gum machine give:
//     e_player thread zm_bgb_custom_util::give_gobblegum( zm_bgb_custom_util::lookup_gobblegum( str_gum ) );
//     e_player.eating_gum = true;
function gum_give( e_player, str_gum )
{
	if ( !isdefined( level.bgb ) || !isdefined( level.bgb[ str_gum ] ) )
	{
		well_debug( "gum " + str_gum + " is NOT registered in this map: nothing given" );
		return;
	}

	e_player bgb::give( str_gum );
}

//*****************************************************************************
// OUTCOMES: grenades thrown out (a bane, nothing to take)
//*****************************************************************************

// WELL_GRENADES_OUT_COUNT of the map's own lethal fly out of the bucket, spread all round. They belong to the
// input's player: they hurt only him (scaled down, grenadekill_player_damage), kill zombies and pay him.
function grenadekill_outcome( s_pull )
{
	wait_bucket_up( s_pull );

	sound_at( WELL_SND_BANE, s_pull.v_top );

	wait WELL_GRENADES_OUT_DELAY;

	e_player = s_pull.e_player;
	w_grenade = level.zombie_lethal_grenade_player_init;

	if ( !isdefined( e_player ) || !weapon_is_real( w_grenade ) )
	{
		well_debug( "grenadekill: no player or no lethal grenade in this map, no grenades" );
		return;
	}

	v_origin = s_pull.v_top + ( 0, 0, WELL_GRENADES_OUT_HEIGHT );

	sound_at( WELL_SND_GRENADES_OUT, v_origin );
	fx_puff( v_origin, true );
	Earthquake( WELL_GRENADES_OUT_QUAKE_SCALE, WELL_GRENADES_OUT_QUAKE_TIME, v_origin, WELL_GRENADES_OUT_QUAKE_RADIUS );

	level.abbey_well_grenadekill_player = e_player;

	a_grenades = [];
	n_step = 360 / WELL_GRENADES_OUT_COUNT;
	n_start = RandomFloat( n_step );

	for ( i = 0; i < WELL_GRENADES_OUT_COUNT && isdefined( e_player ); i++ )
	{
		n_angle = n_start + ( n_step * i );
		n_side = RandomIntRange( WELL_GRENADES_OUT_SIDE_MIN, WELL_GRENADES_OUT_SIDE_MAX + 1 );
		n_up = RandomIntRange( WELL_GRENADES_OUT_UP_MIN, WELL_GRENADES_OUT_UP_MAX + 1 );

		e_grenade = e_player MagicGrenadeType( w_grenade, v_origin, ( Cos( n_angle ) * n_side, Sin( n_angle ) * n_side, n_up ), RandomFloatRange( WELL_GRENADES_OUT_FUSE_MIN, WELL_GRENADES_OUT_FUSE_MAX ) );

		if ( isdefined( e_grenade ) )
		{
			e_grenade.b_abbey_well_grenadekill = true;
			a_grenades[ a_grenades.size ] = e_grenade;
		}

		WAIT_SERVER_FRAME;
	}

	// Held until every grenade has gone off, so one that falls back into the well finds it busy and is not an input.
	n_end = GetTime() + ( WELL_GRENADES_OUT_MAX_TIME * 1000 );

	while ( GetTime() < n_end && any_defined( a_grenades ) )
	{
		WAIT_SERVER_FRAME;
	}

	level.abbey_well_grenadekill_player = undefined;
}

function any_defined( a_ents )
{
	foreach ( e_ent in a_ents )
	{
		if ( isdefined( e_ent ) )
		{
			return true;
		}
	}

	return false;
}

// A stock player damage callback (the first that does not return -1 decides the damage). Only the well's grenades:
// the inflictor carries the flag set at the throw; if it is already gone, the owner's own grenade splash from the
// same weapon while the well's grenades are out counts too.
function grenadekill_player_damage( eInflictor, eAttacker, iDamage, iDFlags, sMeansOfDeath, weapon, vPoint, vDir, sHitLoc, psOffsetTime )
{
	b_ours = ( isdefined( eInflictor ) && IS_TRUE( eInflictor.b_abbey_well_grenadekill ) );

	if ( !b_ours && IS_EQUAL( self, level.abbey_well_grenadekill_player ) && IS_EQUAL( eAttacker, self ) && IS_EQUAL( weapon, level.zombie_lethal_grenade_player_init ) )
	{
		b_ours = ( sMeansOfDeath == "MOD_GRENADE_SPLASH" || sMeansOfDeath == "MOD_GRENADE" );
	}

	if ( !b_ours )
	{
		return -1;
	}

	return Int( Max( 1, Min( iDamage * WELL_GRENADES_OUT_SELF_SCALE, WELL_GRENADES_OUT_SELF_MAX ) ) );
}

//*****************************************************************************
// OUTCOMES: the turret (a boon, nothing to take)
//*****************************************************************************

// A gun that fires on its own, after the Q.E.D.'s floating gun: it rides up, lifts out of the bucket, turns and
// fires all round for WELL_TURRET_TIME, and is gone. Nobody can take it and nobody gets the kills.
function turret_outcome( s_pull )
{
	w_gun = turret_pick_weapon();

	if ( !isdefined( w_gun ) )
	{
		outcome_empty( s_pull, "none of the turret's guns is a weapon in this map" );
		return;
	}

	// A Pack-a-Punched gun wears the puller's camo, as the machine's does.
	options = undefined;

	if ( zm_weapons::is_weapon_upgraded( w_gun ) && isdefined( s_pull.e_player ) )
	{
		options = s_pull.e_player zm_weapons::get_pack_a_punch_weapon_options( w_gun );
	}

	// Flat in the bucket at a random yaw, with the stock power-up glow on a tag_origin linked to it.
	mdl_gun = zm_utility::spawn_weapon_model( w_gun, undefined, bucket_bottom() + ( 0, 0, WELL_TURRET_HEIGHT ), ( 0, RandomInt( 360 ), 0 ), options );

	if ( !isdefined( mdl_gun ) )
	{
		outcome_empty( s_pull, w_gun.name + " has no world model" );
		return;
	}

	reward_in_bucket( s_pull, mdl_gun, WELL_TURRET_HEIGHT );

	e_glow = util::spawn_model( "tag_origin", mdl_gun.origin );
	e_glow LinkTo( mdl_gun );
	e_glow clientfield::set( "powerup_fx", WELL_POWERUP_GLOW );
	s_pull.a_rewards[ s_pull.a_rewards.size ] = e_glow;

	wait_bucket_up( s_pull );

	sound_at( WELL_SND_BOON, s_pull.v_top );
	fx_puff( mdl_gun.origin, false );

	bucket_drop( mdl_gun );
	mdl_gun MoveTo( mdl_gun.origin + ( 0, 0, WELL_TURRET_LIFT ), WELL_TURRET_LIFT_TIME, WELL_TURRET_LIFT_EASE, WELL_TURRET_LIFT_EASE );

	wait WELL_TURRET_LIFT_TIME;

	// One shot at the gun's own fire rate, then a smooth turn to the next. No attacker: nobody gets the kill or the points.
	n_gap = Max( WELL_TURRET_FIRE_GAP, VAL( w_gun.fireTime, 0 ) );
	n_yaw = mdl_gun.angles[ 1 ];
	n_end = GetTime() + ( WELL_TURRET_TIME * 1000 );

	while ( isdefined( mdl_gun ) && GetTime() < n_end )
	{
		v_angles = ( RandomFloatRange( 0 - WELL_TURRET_PITCH_JITTER, WELL_TURRET_PITCH_JITTER ), n_yaw, 0 );
		v_aim = AnglesToForward( v_angles );

		mdl_gun.angles = v_angles;

		v_muzzle = mdl_gun GetTagOrigin( "tag_flash" );

		if ( !isdefined( v_muzzle ) )
		{
			v_muzzle = mdl_gun.origin + ( v_aim * WELL_TURRET_MUZZLE_FALLBACK );
		}

		MagicBullet( w_gun, v_muzzle, v_muzzle + ( v_aim * WELL_TURRET_AIM_DIST ) );

		// Relative, so it never turns the long way round when the yaw wraps past 180.
		n_yaw = AngleClamp180( n_yaw + WELL_TURRET_YAW_STEP );
		mdl_gun RotateYaw( WELL_TURRET_YAW_STEP, n_gap );

		wait n_gap;
	}

	if ( isdefined( mdl_gun ) )
	{
		fx_puff( mdl_gun.origin, false );
	}

	reward_remove( e_glow );
	reward_remove( mdl_gun );
}

// One of WELL_TURRET_GUNS at random, sometimes Pack-a-Punched. A gun the map does not have is passed over.
function turret_pick_weapon()
{
	foreach ( str_name in array::randomize( WELL_TURRET_GUNS ) )
	{
		w_gun = GetWeapon( str_name );
		w_pap = GetWeapon( str_name + WELL_TURRET_PAP_SUFFIX );

		if ( !weapon_is_real( w_gun ) )
		{
			continue;
		}

		if ( weapon_is_real( w_pap ) && RandomInt( 100 ) < WELL_TURRET_PAP_CHANCE )
		{
			return w_pap;
		}

		return w_gun;
	}

	return undefined;
}

//*****************************************************************************
// OUTCOMES: hellhounds (a bane, nothing to take)
//*****************************************************************************

// Sam's teddy bear rides up, she laughs, and WELL_HOUNDS_COUNT hellhounds come in at the WELL_HOUNDS_STRUCTS structs
// for the input's player alone. The map needs a dog spawner (script_noteworthy zombie_dog_spawner).
function hellhounds_outcome( s_pull )
{
	prop_show( s_pull, WELL_PROP_BEAR );

	wait_bucket_up( s_pull );

	sound_at( WELL_SND_HOUNDS_LAUGH, s_pull.v_top );

	a_spots = struct::get_array( WELL_HOUNDS_STRUCTS, "targetname" );
	sp_dog = undefined;

	// As stock found them at load: the first spawner not switched off by a blocker.
	if ( isdefined( level.dog_spawners ) )
	{
		foreach ( sp_spawner in level.dog_spawners )
		{
			if ( isdefined( sp_spawner ) && IS_TRUE( sp_spawner.is_enabled ) )
			{
				sp_dog = sp_spawner;
				break;
			}
		}
	}

	if ( isdefined( s_pull.e_player ) && isdefined( sp_dog ) && a_spots.size > 0 )
	{
		level thread hounds_spawn( sp_dog, a_spots, s_pull.e_player );
	}
	else
	{
		well_debug( "hellhounds: no player, no dog spawner or no " + WELL_HOUNDS_STRUCTS + " structs in the map: no hounds" );
	}

	wait WELL_HOUNDS_BUCKET_TIME;
}

function hounds_spawn( sp_dog, a_spots, e_owner )
{
	level endon( "end_game" );

	for ( i = 0; i < WELL_HOUNDS_COUNT && isdefined( e_owner ); i++ )
	{
		ai_hound = zombie_utility::spawn_zombie( sp_dog );

		if ( isdefined( ai_hound ) )
		{
			// Before the spawn FX: stock turns the hound to face its favorite enemy.
			ai_hound.favoriteenemy = e_owner;

			// zm_abbey's cleanup manager (zm_giant_cleanup_mgr.gsc) leaves it alone.
			ai_hound.b_ignore_cleanup = true;

			ai_hound thread hound_run( a_spots[ i % a_spots.size ], e_owner );
		}

		wait WELL_HOUNDS_SPAWN_GAP;
	}
}

// self = a hound. The stock spawn at its spot, the well's health, then it hunts e_owner alone. Stock gives a dog
// another target when its own is not valid, so this puts it back; while he is down it stands still. Gone: it dies.
function hound_run( s_spot, e_owner )
{
	self endon( "death" );

	zm_ai_dogs::dog_spawn_fx( self, s_spot );

	// Stock drops it to level.dog_health once visible. One frame later, ours.
	WAIT_SERVER_FRAME;

	self.maxhealth = hounds_health();
	self.health = self.maxhealth;

	b_waiting = false;

	while ( isdefined( e_owner ) && e_owner.sessionstate != "spectator" )
	{
		b_down = e_owner laststand::player_is_in_laststand();

		if ( b_down != b_waiting )
		{
			b_waiting = b_down;

			// ignoreall: it drops its target and won't melee. The failsafe flag: standing still must not get it killed as stuck.
			self.ignoreall = b_down;
			self.ignore_round_spawn_failsafe = b_down;

			if ( b_down )
			{
				self SetGoal( self.origin );
			}
		}

		if ( !b_down )
		{
			self.favoriteenemy = e_owner;
		}

		WAIT_SERVER_FRAME;
	}

	self Kill();
}

// Health by round number, as the stock dog rounds 1 to 4.
function hounds_health()
{
	a_hp = WELL_HOUNDS_HP;
	a_rounds = WELL_HOUNDS_HP_ROUNDS;

	for ( i = 0; i < a_rounds.size; i++ )
	{
		if ( well_round() <= a_rounds[ i ] )
		{
			return a_hp[ i ];
		}
	}

	return a_hp[ a_hp.size - 1 ];
}

//*****************************************************************************
// AFTER THE PULL: the hit is counted, the well locks, then it sleeps
//*****************************************************************************

function window_after_pull( s_pull )
{
	// UPGRADE QUEST (Ohm's, off): an upgrade pull is outside the window's limits and leaves the meter alone.
	//if ( IsInArray( WELL_UPGRADES, s_pull.str_input ) )
	//{
	//	return;
	//}

	if ( !input_is_coin( s_pull.str_input ) )
	{
		level.n_abbey_well_rewards++;
		level.n_abbey_well_last_round = well_round();
	}

	pool_counts_reset();

	if ( level.n_abbey_well_rewards >= WELL_REWARDS_PER_WINDOW || well_round() >= level.n_abbey_well_lock_round )
	{
		window_lock();
		return;
	}

	well_debug( "open: " + level.n_abbey_well_rewards + " of " + WELL_REWARDS_PER_WINDOW + " hits used; locks when round " + level.n_abbey_well_lock_round + " starts" );
}

// The well locks: the voices stop, the lights go out in reverse, and it sleeps before it wants a coin again.
function window_lock()
{
	if ( !level.abbey_well_open )
	{
		return;
	}

	level.abbey_well_open = false;

	level.abbey_well_snd_ent StopLoopSound( WELL_SND_VOICES_FADE );
	level.abbey_well_snd_ent PlaySound( WELL_SND_OFF );

	exploder::stop_exploder( WELL_EXPLODER_PORTAL );

	wait WELL_SEQ_CLOSE_WAIT;

	exploder::stop_exploder( WELL_EXPLODER_RED );
	exploder::stop_exploder( WELL_EXPLODER_HEAT );
	symbols_show( false );

	// Sleepy starts here (lock_sleepy).
	level.n_abbey_well_lock_time = GetTime();

	well_debug( "LOCKED: sleepy, then toss a coin" );
}

// True while the locked well sleeps and takes no coin: until the round its window was due to end in any case.
// Debug (WELL_DEBUG_IGNORE_ROUNDS): WELL_DEBUG_COOLDOWN_TIME seconds after the lock.
function lock_sleepy()
{
	if ( level.abbey_well_open || level.n_abbey_well_lock_time <= 0 )
	{
		return false;
	}

	if ( WELL_DEBUG_IGNORE_ROUNDS )
	{
		return ( ( GetTime() - level.n_abbey_well_lock_time ) < ( WELL_DEBUG_COOLDOWN_TIME * 1000 ) );
	}

	return ( well_round() < level.n_abbey_well_lock_round );
}

//*****************************************************************************
// UPGRADE QUEST (Ohm's, off). The three hooks above are commented out: search for UPGRADE QUEST.
// A Panzerwurfmine, healing grenade or monkey bomb thrown into the awake well, the quest's conditions met for that
// player, brings up that tactical's upgrade in the bucket for him to take. The three props are already placed and
// hidden at load (WELL_UPGRADES). Write the two functions below, here or in a script of your own, and uncomment
// the hooks. Notes: claude/korolev/well/well_ohm_upgrade_README.md.
//*****************************************************************************

// From pool_grenade_track, for every grenade that ended in the well. Return false for anything that is not one of
// the three (the main pool carries on). For one of the three return true, and when the well is awake and this
// player's quest is ready, start the pull:
//     level.abbey_well_trig well_start_pull( e_player, WELL_UPGRADE_WURFMINE );
//function upgrade_grenade_in_well( e_player, w_weapon )
//{
//}

// The pull's outcome; s_pull.str_input is the upgrade's name. A sketch:
//function upgrade_outcome( s_pull )
//{
//	mdl_upgrade = prop_show( s_pull, s_pull.str_input );
//
//	wait_bucket_up( s_pull );
//
//	e_taker = reward_window( s_pull, mdl_upgrade, WELL_HINT_BOON, undefined, s_pull.e_player );
//
//	if ( isdefined( e_taker ) )
//	{
//		reward_remove( mdl_upgrade );
//		// Give the upgraded tactical and set the quest's flag.
//	}
//}
