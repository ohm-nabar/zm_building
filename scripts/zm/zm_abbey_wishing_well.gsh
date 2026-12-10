// zm_abbey_wishing_well.gsh
// Every number and string of the wishing well (zm_abbey_wishing_well.gsc). A change takes effect at the next link.
// A comment sits on its own line above its define.

//=============================================================================
// MOVING TO ZM_ABBEY: the only lines that differ from the test map
//=============================================================================
// WELL_GUMS_CR_GUM         "zm_bgb_challenge_rejected", and the two-line swap in gum_give (.gsc).
// WELL_GUN_EAT_TAKE_LAST   0, until zm_starting_pistol_choose.gsc skips players with abbey_well_on_fists.
// DEBUG (bottom of this file): all to 0 / "" for release.
// Dynamic, nothing to edit: the starting pistol (player.startingpistol), the grenades thrown out and the refill
// (the map's own lethal), the ransom hint (built from the price).

//=============================================================================
// ODDS
//=============================================================================
// Weights are relative, not percent. An outcome's chance is its weight divided by the total of the outcomes that
// can come up at that moment, so changing one number re-balances the rest on its own. 0 = never from that table.
//
// FIRST COIN (the game's first)        LATER COINS
//   zombie head    60   60%              zombie head    30   30%
//   bonus points   38   38%              hellhounds     30   30%
//   free perk       2    2%              bonus points   40   40%  (the high range)
#define WELL_ODDS_COIN_HEAD				60
#define WELL_ODDS_COIN_BONUS			38
#define WELL_ODDS_COIN_PERK				2
#define WELL_ODDS_LATE_HEAD				30
#define WELL_ODDS_LATE_HOUNDS			30
#define WELL_ODDS_LATE_BONUS			40

// MAIN POOL (a full meter). The side is picked first: WELL_ODDS_POOL_BAD percent bad, the rest good. Then by
// weight inside that side. Chance of one outcome = its side's percent x its weight / its side's total.
//
//   BAD  60%        weight  chance       GOOD  40%             weight  chance
//   gun eat          22.5   17.8%        bonus points            15    15.0%
//   zombie head      12      9.5%        hoard                   10    10.0%
//   minus points     11.5    9.1%        Challenge Rejected       6     6.0%
//   hellhounds       11      8.7%        turret                   5     5.0%
//   grenades out     10      7.9%        Boomstick                4     4.0%
//   starting pistol   9      7.1%
//   total            76     60.0%        total                   40    40.0%
//
// What moves these numbers during a game. An outcome that is out is skipped and the rest of its side share its
// weight; a side with nothing left gives way to the other side.
//   gun eat     once per window (back with the next coin); never for a player with no gun it may take
//   hoard       only while the well holds an unransomed gun
//   Boomstick   out for the game once somebody takes it
// With WELL_DEBUG 1 and devblocks on, the live tables are printed to the console log at the start (odds_print).
#define WELL_ODDS_POOL_BAD				60
#define WELL_ODDS_POOL_GUN_EAT			22.5
#define WELL_ODDS_POOL_HEAD				12
#define WELL_ODDS_POOL_NEG_POINTS		11.5
#define WELL_ODDS_POOL_HOUNDS			11
#define WELL_ODDS_POOL_GRENADES			10
#define WELL_ODDS_POOL_PISTOL			9
#define WELL_ODDS_POOL_BONUS			15
#define WELL_ODDS_POOL_HOARD			10
#define WELL_ODDS_POOL_CHALLENGE_REJECTED	6
#define WELL_ODDS_POOL_TURRET			5
#define WELL_ODDS_POOL_BOOMSTICK		4

//=============================================================================
// RADIANT: names in the prefab wishing_well.map. Changing one needs the same change in Radiant and a compile.
//=============================================================================
#define WELL_TRIG_TARGETNAME			"abbey_well_anim_trig"
#define WELL_BUCKET_TARGETNAME			"abbey_well_anim_bucket"
#define WELL_ROTATOR_TARGETNAME			"abbey_well_anim_rotator"
#define WELL_SYMBOLS_TARGETNAME			"demon_symbols_on"
#define WELL_EXPLODER_RED				"abbey_well_red_exploder"
#define WELL_EXPLODER_PORTAL			"abbey_well_portal_exploder"
#define WELL_EXPLODER_HEAT				"abbey_well_heat_exploder"
// Hellhound spawn points: script_structs on the navmesh, one hound each, in turn.
#define WELL_HOUNDS_STRUCTS				"well_dogs"
// Props: script_models placed in the bucket in Radiant (targetnames). Hidden at load, shown for their pull where
// they sit in Radiant (spot, angles, scale), hidden again after.
#define WELL_PROP_HEAD					"abbey_wishing_well_zombiehead"
#define WELL_PROP_BOWL					"abbey_well_candy_bowl"
#define WELL_PROP_BOOMSTICK				"abbey_well_boomstick"
#define WELL_PROP_BEAR					"abbey_well_teddybear"
#define WELL_PROPS						array( WELL_PROP_HEAD, WELL_PROP_BOWL, WELL_PROP_BOOMSTICK, WELL_PROP_BEAR )
// The upgrade quest's three (Ohm's): one name each for the prop, the outcome and the input of its pull.
#define WELL_UPGRADE_WURFMINE			"abbey_well_upgrade_wurfmine"
#define WELL_UPGRADE_HEALING			"abbey_well_upgrade_healing"
#define WELL_UPGRADE_MONKEY				"abbey_well_upgrade_monkey"
#define WELL_UPGRADES					array( WELL_UPGRADE_WURFMINE, WELL_UPGRADE_HEALING, WELL_UPGRADE_MONKEY )

//=============================================================================
// PROMPTS
//=============================================================================
#define WELL_HINT_COIN					"Hold ^3[{+activate}]^7 to toss a coin and make a wish"
// The player at the well can't pay (the coin, or a press).
#define WELL_HINT_HUNGRY				"I am hungry..."
// The well will not give yet.
#define WELL_HINT_SLEEPY				"Sleepy..."
// Awake: no prompt. One space, not "": whether a trigger with an empty hint still takes presses was never tested.
#define WELL_HINT_OPEN					" "
// A good reward is up (any player) / a bad one (only the player who made the input sees it).
#define WELL_HINT_BOON					"Hold ^3[{+activate}]^7 to claim your boon"
#define WELL_HINT_BANE					"Hold ^3[{+activate}]^7 to accept your bane"
// The eaten gun. The script adds the price and "]".
#define WELL_HINT_RANSOM				"Hold ^3[{+activate}]^7 to ransom the stolen weapon [Cost: "
// A hoard gun. It names no price.
#define WELL_HINT_HOARD					"Hold ^3[{+activate}]^7 to ransom weapon"

//=============================================================================
// THE COIN
//=============================================================================
// The game's first coin costs MIN to MAX in steps of STEP, and the player needs MAX in hand to toss.
#define WELL_COIN_COST_MIN				100
#define WELL_COIN_COST_MAX				200
#define WELL_COIN_COST_STEP				10
// Every coin after it.
#define WELL_COIN_COST_LATE_MIN			3500
#define WELL_COIN_COST_LATE_MAX			5500
#define WELL_COIN_COST_LATE_STEP		100

// The ceremony, in seconds:
// coin | COIN_WAIT | rumble (RUMBLE_TIME) | the bucket starts RISE_LEAD before the rumble ends
// red light, voices, symbols and heat when the rumble ends | RED_WAIT | portal.
// At the lock: portal off | CLOSE_WAIT | red light, symbols and heat off.
#define WELL_SEQ_COIN_WAIT				1.0
#define WELL_SEQ_RISE_LEAD				0.25
#define WELL_SEQ_RED_WAIT				1.0
#define WELL_SEQ_CLOSE_WAIT				0.5
// The rumble: strength, seconds, how far from the well it is felt.
#define WELL_RUMBLE_SCALE				0.26
#define WELL_RUMBLE_TIME				1.5
#define WELL_RUMBLE_RADIUS				800

//=============================================================================
// THE OPEN WINDOW AND THE MAIN POOL
//=============================================================================
// Open for this many rounds after the coin's round (a range).
#define WELL_OPEN_ROUNDS_MIN			5
#define WELL_OPEN_ROUNDS_MAX			5
// Pulls ("hits") per window: main pool and knife gum. The coin's own pull is not one. The well locks on the last.
#define WELL_REWARDS_PER_WINDOW			3
// 1 = one hit per round, and none in the coin's own round. 0 = no such limit.
#define WELL_ONE_PULL_PER_ROUND			1

// Presses and grenades fill one meter, in percent. The pull fires at FIRE_PERCENT (99, so 3 grenades at 33% do it).
#define WELL_POOL_FIRE_PERCENT			99
// Presses to fill the meter alone: a new random target each pull. Holding use is one press every GAP seconds.
#define WELL_POOL_PRESSES_MIN			5
#define WELL_POOL_PRESSES_MAX			10
#define WELL_POOL_PRESS_GAP				0.25
// The price of one press, MIN to MAX in steps of STEP. The player needs MAX in hand.
#define WELL_POOL_PRESS_COST_MIN		10
#define WELL_POOL_PRESS_COST_MAX		50
#define WELL_POOL_PRESS_COST_STEP		10
// Grenades (the thrower's own lethal) to fill the meter alone, and how near the rope line one must end up.
#define WELL_POOL_GRENADES				3
#define WELL_POOL_GRENADE_RADIUS		34

// Seconds a reward waits at the top (a range), and the last seconds it blinks.
#define WELL_REWARD_TIME_MIN			15
#define WELL_REWARD_TIME_MAX			15
#define WELL_REWARD_BLINK_TIME			5
// Safety net: seconds after which a pull is closed even if its outcome never returned.
#define WELL_PULL_MAX_TIME				120

//=============================================================================
// THE BUCKET RIG
//=============================================================================
// The rise and lower anims (abbey_well_anim.gdt), 4 s each. TRAVEL and the two height tables are read out of the
// anim files and have to match them: the bucket's height above its low position every KEY_STEP seconds.
#define WELL_ANIM_RISE					"abbey_well_anim_bucket_rise_anim"
#define WELL_ANIM_LOWER					"abbey_well_anim_bucket_lower_anim"
#define WELL_TRAVEL						72
#define WELL_KEY_STEP					0.1
#define WELL_HEIGHTS_RISE				"0.00 0.21 1.31 3.32 5.54 7.75 9.97 12.18 14.40 16.62 18.83 21.05 23.26 25.48 27.69 29.91 32.12 34.34 36.55 38.77 40.98 43.20 45.42 47.63 49.83 52.00 54.13 56.21 58.22 60.14 61.97 63.69 65.29 66.75 68.06 69.21 70.18 70.95 71.53 71.88 72.00"
#define WELL_HEIGHTS_LOWER				"72.00 72.11 72.19 72.24 72.08 71.26 69.79 67.72 65.09 61.96 58.36 54.34 49.97 45.27 40.29 35.10 29.72 24.21 18.62 13.00 7.39 1.83 0.34 0.64 0.71 0.54 0.17 0.00 0.00 0.00 0.00 0.00 0.00 0.00 0.00 0.00 0.00 0.00 0.00 0.00 0.00"
// The rotator: its drum's radius, and which way it turns while the bucket rises (1 or -1).
#define WELL_DRUM_RADIUS				5
#define WELL_ROT_DIR					1

// What rides in the bucket. Heights are units from the bucket's rope point to the model's origin: rim -24, inside
// floor about -37.5. Props keep the height they have in Radiant.
// Fake power-ups (bonus points, minus points, free perk): height, the stock powerup_fx glow (1 green, 2 solo,
// 3 red, 4 caution; also on the candy bowl and the turret), and the most they lean as they turn, in degrees.
#define WELL_REWARD_HEIGHT				-26
#define WELL_PERK_HEIGHT				-28
#define WELL_POWERUP_GLOW				1
#define WELL_POWERUP_TILT				15
// Spawned guns: height for a gun, the starting pistol, the grenade refill. They lean as the Boomstick placed in
// Radiant does; the eaten gun, and any gun when no Boomstick is placed, stands at WEAPON_PITCH (-90 = muzzle up).
#define WELL_GUN_HEIGHT					-28
#define WELL_PISTOL_HEIGHT				-30
#define WELL_REFILL_HEIGHT				-33
#define WELL_WEAPON_PITCH				-90

//=============================================================================
// THE OUTCOMES
//=============================================================================
// Bonus points, MIN to MAX in steps of STEP. A later coin pays the HIGH range.
#define WELL_BONUS_POINTS_MIN			750
#define WELL_BONUS_POINTS_MAX			1250
#define WELL_BONUS_POINTS_HIGH_MIN		1250
#define WELL_BONUS_POINTS_HIGH_MAX		2000
#define WELL_BONUS_POINTS_STEP			50
// The fake power-ups take the model of these stock power-ups when the map registers them, else the fallback.
#define WELL_POWERUP_BONUS				"bonus_points_player"
#define WELL_BONUS_MODEL				"p7_zm_power_up_double_points"
#define WELL_POWERUP_PERK				"free_perk"
#define WELL_PERK_MODEL					"zombie_pickup_perk_bottle"

// Minus points: what accepting costs, and what letting the timer run out costs. Each, or all the player has.
#define WELL_BANE_ACCEPT_COST			1000
#define WELL_BANE_REFUSE_COST			2000

// The Boomstick.
#define WELL_WEAPON_BOOMSTICK			"abbey_boomstick"
// The starting pistol, on a map without Ohm's zm_starting_pistol_choose (the test map: the MR6).
#define WELL_WEAPON_STARTING_PISTOL		"pistol_standard"

// Gun eat and hoard: the price to take a gun back, normal and Pack-a-Punched; guns the hoard keeps (one more
// pushes out the oldest).
#define WELL_RANSOM_PRICE				3000
#define WELL_RANSOM_PRICE_PAP			5000
#define WELL_HOARD_MAX					2
// 1 = the well may take a player's last gun: they get WELL_GUN_EAT_FISTS and player.abbey_well_on_fists until they
// hold a gun again. 0 = a player with one gun never rolls the gun eat.
#define WELL_GUN_EAT_TAKE_LAST			1
#define WELL_GUN_EAT_FISTS				"bare_hands_t7"
// The dummy weapon whose raise anim is the stolen-gun anim (2.37 s), and the longest the script waits for it.
#define WELL_GUN_EAT_ANIM_WEAPON		"abbey_wishing_well_gunstolen_wpn"
#define WELL_GUN_EAT_ANIM_MAX_TIME		6
// A grenade being cooked as the gun is taken: its fuse once dropped at their feet, and seconds it is watched for.
#define WELL_GUN_EAT_COOK_FUSE			1.5
#define WELL_GUN_EAT_COOK_WATCH			8

// The zombie head: seconds at the top, points for shooting it.
#define WELL_HEAD_TIME					5
#define WELL_HEAD_SHOT_POINTS			50
// Its idle loop (4 s; its scriptbundle in the zone puts it in the generic tree), its joints, and the bucket joint
// it rides with that joint's height above the bucket's rope point.
#define WELL_HEAD_ANIM					"abbey_wishing_well_zombiehead_idle_anim"
#define WELL_HEAD_EYE_LE				"j_eyeball_le"
#define WELL_HEAD_EYE_RI				"j_eyeball_ri"
#define WELL_HEAD_SHOT_TAG				"j_head"
#define WELL_HEAD_JOINT					"cage_jnt"
#define WELL_HEAD_JOINT_Z				-1.4

// The knife gums, in a random order for the game. Swings for one (a range), plus PER_EXTRA_PLAYER for each player
// past the first.
#define WELL_KNIFE_GUMS					array( "zm_bgb_sword_flay", "zm_bgb_pop_shocks" )
#define WELL_KNIFE_SWINGS_MIN			6
#define WELL_KNIFE_SWINGS_MAX			20
#define WELL_KNIFE_PER_EXTRA_PLAYER		5
// A swing counts within RANGE of the rope line (flat), within HEIGHT of the trigger's middle, and facing the well
// (1 = dead on, 0.5 = within about 60 degrees).
#define WELL_KNIFE_RANGE				110
#define WELL_KNIFE_HEIGHT				96
#define WELL_KNIFE_FACING				0.5
// Challenge Rejected. Test map stand-in: Aftertaste. zm_abbey: "zm_bgb_challenge_rejected".
#define WELL_GUMS_CR_GUM				"zm_bgb_aftertaste"

// Grenades thrown out: the map's own lethal. Seconds after the bucket arrives, how many, where they start (units
// above the rope point at the top), speed sideways and up, fuse (ranges).
#define WELL_GRENADES_OUT_DELAY			1
#define WELL_GRENADES_OUT_COUNT			4
#define WELL_GRENADES_OUT_HEIGHT		-26
#define WELL_GRENADES_OUT_SIDE_MIN		200
#define WELL_GRENADES_OUT_SIDE_MAX		300
#define WELL_GRENADES_OUT_UP_MIN		260
#define WELL_GRENADES_OUT_UP_MAX		330
#define WELL_GRENADES_OUT_FUSE_MIN		2.5
#define WELL_GRENADES_OUT_FUSE_MAX		3
// The shake at the throw: scale, seconds, radius.
#define WELL_GRENADES_OUT_QUAKE_SCALE	0.2
#define WELL_GRENADES_OUT_QUAKE_TIME	0.5
#define WELL_GRENADES_OUT_QUAKE_RADIUS	500
// What they do to their owner: each blast times SCALE, then at most MAX. Stock is up to 75 a blast.
#define WELL_GRENADES_OUT_SELF_SCALE	0.75
#define WELL_GRENADES_OUT_SELF_MAX		40
// The bucket goes down this long after the throw even if a grenade is somehow still there.
#define WELL_GRENADES_OUT_MAX_TIME		8

// The turret: the guns (one at random; the Pack-a-Punched name is the name + SUFFIX, PAP_CHANCE percent of the time).
#define WELL_TURRET_GUNS				array( "s4_einhorn", "s2_mas38", "s4_bar" )
#define WELL_TURRET_PAP_SUFFIX			"_up"
#define WELL_TURRET_PAP_CHANCE			50
// Height in the bucket; at the top it lifts LIFT units in LIFT_TIME (ease at each end), then fires for TIME seconds.
#define WELL_TURRET_HEIGHT				-30
#define WELL_TURRET_LIFT				24
#define WELL_TURRET_LIFT_TIME			1
#define WELL_TURRET_LIFT_EASE			0.25
#define WELL_TURRET_TIME				10
// Each shot: YAW_STEP degrees on from the last, a random pitch within PITCH_JITTER, from tag_flash (or
// MUZZLE_FALLBACK ahead of the model) to AIM_DIST ahead. One shot every weapon.fireTime, never under FIRE_GAP.
#define WELL_TURRET_YAW_STEP			10
#define WELL_TURRET_PITCH_JITTER		3
#define WELL_TURRET_AIM_DIST			40
#define WELL_TURRET_MUZZLE_FALLBACK		20
#define WELL_TURRET_FIRE_GAP			0.05

// Hellhounds: how many, seconds between two, seconds the bucket stays up.
#define WELL_HOUNDS_COUNT				3
#define WELL_HOUNDS_SPAWN_GAP			1.5
#define WELL_HOUNDS_BUCKET_TIME			2
// Health as the stock dog rounds, by round number: HP[ i ] up to round HP_ROUNDS[ i ], the last HP after that.
#define WELL_HOUNDS_HP					array( 400, 900, 1300, 1600 )
#define WELL_HOUNDS_HP_ROUNDS			array( 7, 13, 19 )

//=============================================================================
// SOUNDS AND FX
//=============================================================================
// abbey_well_* are rows in share\raw\sound\aliases\abbey_well.csv; the rest are stock.
// The coin: the cha-ching and the toss, then the splash DELAY seconds later. A press: the buzz and the toss.
#define WELL_SND_COIN					"zmb_cha_ching"
#define WELL_SND_COIN_TOSS				"abbey_well_coin"
#define WELL_SND_COIN_SPLASH			"abbey_well_coin_splash"
#define WELL_SND_COIN_SPLASH_DELAY		0.6
#define WELL_SND_TEMPT					"zmb_no_cha_ching"
// On with the coin's rumble, the voices loop while open, off at the lock, the growl when Sleepy ends.
#define WELL_SND_ON						"abbey_well_on"
#define WELL_SND_VOICES					"abbey_well_voices"
#define WELL_SND_VOICES_FADE			0.5
#define WELL_SND_OFF					"abbey_well_off"
#define WELL_SND_WAKE					"abbey_well_wake"
// The winch loops on the rotator while the bucket moves (seconds for the rise and the lower, fade out), the knock
// at the top, the splash SPLASH_WAIT seconds into the lower.
#define WELL_SND_WINCH					"abbey_well_winch"
#define WELL_SND_WINCH_RISE_TIME		4
#define WELL_SND_WINCH_LOWER_TIME		2.6
#define WELL_SND_WINCH_FADE				0.3
#define WELL_SND_BUCKET_TOP				"abbey_well_bucket_top"
#define WELL_SND_BUCKET_SPLASH			"abbey_well_bucket_splash"
#define WELL_SND_BUCKET_SPLASH_WAIT		2.1
// A reward is taken: the boon (good side) or the bane (bad side); the eaten gun's ransom. Nobody took it: displeased.
// A player may not take what is up: deny. The bane and the boon also play as the bucket comes up for the outcomes
// with nothing to take (head, grenades: bane; turret: boon).
#define WELL_SND_BOON					"abbey_well_boon"
#define WELL_SND_BANE					"abbey_well_bane"
#define WELL_SND_RANSOM					"zmb_cha_ching"
#define WELL_SND_DISPLEASED				"abbey_well_displeased"
#define WELL_SND_DENY					"evt_perk_deny"
#define WELL_SND_NEG_POINTS				"zmb_no_cha_ching"
#define WELL_SND_KNIFE_DONE				"abbey_well_knife_done"
#define WELL_SND_HOUNDS_LAUGH			"abbey_well_hounds_laugh"
#define WELL_SND_GRENADES_OUT			"abbey_well_grenadekill"
// The zombie head: as the bucket arrives, with each gape of its loop (GAPE_AT seconds into each pass), growls
// between them (seconds apart, a range), and the burst when it is shot.
#define WELL_HEAD_SND_UP				"zmb_vocals_zombie_ambient"
#define WELL_HEAD_SND_GAPE				"zmb_vocals_zombie_attack_melee"
#define WELL_HEAD_SND_GAPE_AT			1.9
#define WELL_HEAD_SND_GROWLS			array( "zmb_vocals_zombie_ambient", "zmb_vocals_zombie_sprint", "zmb_vocals_zombie_taunt" )
#define WELL_HEAD_GROWL_MIN				1.5
#define WELL_HEAD_GROWL_MAX				3.0
#define WELL_HEAD_SND_SHOT				"zmb_zombie_head_gib"
#define WELL_HEAD_SND_SHOT_2			"zmb_death_gibs"

// The red power-up glow and grab puff (minus points, grenades out), precached by the stock power-up script; the
// green puff is the stock one in level._effect (bonus points, turret).
#define WELL_FX_GLOW_RED				"zombie/fx_powerup_on_red_zmb"
#define WELL_FX_PUFF_RED				"zombie/fx_powerup_grab_red_zmb"
#define WELL_FX_PUFF_GREEN_KEY			"powerup_grabbed"
// The head's eye glow (stock also has _red, _blue, _green, _white) and its burst. Both are #precached by the script.
#define WELL_HEAD_FX_EYES				"zombie/fx_glow_eye_orange"
#define WELL_HEAD_FX_SHOT				"zombie/fx_blood_torso_explo_lg_zmb"

//=============================================================================
// DEBUG. Release: WELL_DEBUG and WELL_DEBUG_IGNORE_ROUNDS to 0.
//=============================================================================
// 1 = corner lines (coin, meter, knife count, outcome, lock) and a bold line when something is missing in the map.
#define WELL_DEBUG						1
// 1 = each pull gives that table's next outcome in turn, no odds. The order is the script's __init__.
#define WELL_DEBUG_CYCLE				0
// 1 = no one-pull-per-round limit, and the locked well sleeps COOLDOWN_TIME seconds instead of until its round.
#define WELL_DEBUG_IGNORE_ROUNDS		1
#define WELL_DEBUG_COOLDOWN_TIME		10
// "" = off. An outcome's name = every pull gives it: gun_eat, hoard, boomstick, starting_pistol, zombie_head,
// bonus_points, challenge_rejected, turret, neg_points, free_perk, grenadekill, hellhounds, knife_gum.
#define WELL_DEBUG_FORCE_OUTCOME		""
// The starting pistol: "" = the real check. "pistol" = always the pistol. "refill" = always the grenade refill.
#define WELL_DEBUG_PISTOL_CASE			""

// Not a setting: the knife gum's outcome name, which is also the input of its pull.
#define WELL_INPUT_KNIFE_GUM			"knife_gum"
