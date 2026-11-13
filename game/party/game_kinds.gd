extends RefCounted
# The one registry of Party game kinds (b93). Everything the hub (competition.gd), the arena camera,
# touch controls, lobby copy and saved-config validation need to know about a kind comes from here;
# nothing else should branch on `kind == "..."`. Each game owns its descriptor in party/kinds/<kind>.gd
# (plain data, no preloads, so reading copy never loads gameplay code) and names its module there:
#
#   const MODULE:="res://party/<module>.gd"
#   static func descriptor() -> Dictionary
#
# Descriptor fields (all optional; DEFAULT below fills the rest):
#   title, family, description, goal   lobby copy (goal = the one-line card caption)
#   name                               results / itinerary name ("Unity Park Foam Tag")
#   stage_goal                         in-match goal line under the venue name
#   venue                              lobby / venue label
#   clock                              round seconds; <=0 = use the lobby duration (cup_clock overrides it in Party Games)
#   cup_clock                          round seconds inside a Party Games night (0 = same as clock)
#   team                               true = Blue/Gold event scored through team_score() (a Party Games event)
#   score_unit                         "goals" / "points" for the Blue-Gold score line
#   tiebreak                           what a hidden fractional team_score() tiebreak stands for ("winning duck"): the results
#                                      card notes "tiebreak: <this>" when the whole points it shows are level ("" = none)
#   hud                                [[action, label], ...] control hints (module.hud_entries(own) overrides when present)
#   hud_intro                          extra hints shown during the countdown only
#   help                               pause-menu rules paragraph under the control hints (ui/menus.gd); "" = stage_goal
#   hud_owner                          "dashboard" = the module draws its own HUD/results (Cup); "" = the hub's match card
#   dive                               who resolves the Dive button: "hub" (generic 1.6 s dive), "module" (module.action(id,"dive")),
#                                      "use" (module.action(id,"use"))
#   interact                           "module" (module.action(id,"interact")), "toybox" (grab/throw, then module), "none"
#   foot                               true = riders walk (no vehicles); false = the lobby ride choice applies
#   items                              true = the round always runs with items on
#   stream / stream_bots               keep city streaming around the riders during the event / around CPU riders too
#   course                             default course key for a Practice round ("unity", "falls", "downtown")
#   course_picker                      "" | "race" (the three Cup courses, racing lobby) | "bounce" (yard / rooftop)
#   swing_rpc                          true = the kind accepts the hub's batting_swing_up / batting_shaft_up endpoints
#   charge                             true = Use is hold-and-release (use_release / use_cancel reach the module; module.cancel_charges(id=""))
#   touch                              {"compact":bool,          narrow-phone right-hand cluster
#                                       "stick":bool,            keep the move stick while party_stats.stationary (the rider body is the vehicle)
#                                       "buttons":[...],         visible buttons (empty = default set, bell/mode by caption)
#                                       "stationary_buttons":[], visible while party_stats.stationary (turret seat, duck)
#                                       "bell":"Kick",           caption of the fire button ("" = hidden)
#                                       "mode":"Dive",           caption of the mode button when on foot ("" = hidden)
#                                       "use":"Return",          caption of the use button
#                                       "bell_at":"use"|"mode"|"", "use_at":"mode"|"", "mode_at":"bell"|""   slot swaps}
#                                      Captions use the same word as the `hud` hint of the action the button sends
#                                      (bell: party_fire, or bell when it says "Dive"; mode: bell; use: use);
#                                      tools/check_b93_touch_kinds.gd asserts it for every kind.
#   camera_pitch                       Shared-view base pitch in degrees
#   state                              the module-owned key in party.state (schema: docs/CHECKPOINT-b93-party.md)
#   rider_nodes                        helper nodes the module may add to a rider (released by module.release_rider)
#   awards                             [[roster key, title, unit], ...] results-card MVP callouts (round_awards.gd)
#
# Module contract (duck-typed RefCounted, `_init(party)`); required:
#   spawn(id,index) -> Vector3            prepare_rider(rider,row)  (every tick: idempotent)
#   build_world()                         action(id,which) -> bool
#   tick(dt,riders)                       finished() -> bool
#   ahead(a,b) -> bool                    status(id) -> String        team_score(team) -> float (team kinds)
# Optional lifecycle hooks the hub calls (so modules never reach into hub internals):
#   static launch_xz(kind,course,round) -> Vector2   where the session spawns riders before the first round (main.gd)
#   teardown()                            the stage is ending (any reason): give back cameras, leases, timers
#   release_rider(rider)                  remove this game's helper nodes / flags from one rider (stage end, on every peer)
#   reset_rider(rider,row)                once per rider per stage, on the owner, right after the spawn teleport
#   spawn_yaw(id,rider) -> float          facing at spawn (NAN = face guidance_target, or keep)
#   overtime() -> float                   the clock reached 0: return >0 seconds to keep playing (golden goal), else 0
#   rider_locked(id,row) -> bool          extra input lock while playing (Downtown hunter head start)
#   rider_ghost(id,row) -> bool           "finished but still playing": the rider keeps moving without colliding (Cup victory lap)
#   apply_effect(rider,kind,at,push,extra) -> bool   module-owned effect kinds; true = handled, the hub does nothing more
#   knock_response(kind,extra) -> Dictionary         {"pose":s,"knock":s,"damp":k} for "bonk"/"hit"/"stagger" in this game
#   action_aim(rider,action) -> Vector3   the seat's aim for an action (INF = the hub's camera/facing default)
#   remote_action(rider,id,action,aim) -> bool   a guest's action that needs its own up-RPC; true = sent
#   stage_goal() -> String                dynamic goal line (else descriptor.stage_goal)
#   rider_status(id) -> String            per-seat status line when it differs from status(id)
#   hud_entries(own) -> Array             dynamic control hints
#   hud_notice() -> String                shared line under the team score instead of the seat status ("" = none)
#   hud_gauge(id,own) -> Dictionary       data for the strip under the match card (launch_gauge.gd); {} = hidden
#   series_awards(order,roster) -> Dictionary / result_place(id) -> int   individual-points formats (Cup)
#   arena_transform(points,aspect) -> Transform3D    Shared-view framing (INF origin = use the default fit)
#   camera_points(), camera_target(id), guidance_target(id), bot_goal(id,rider), bot_controls(...), sync_visuals(), local_aim_solution(rider)
#
# ---- party.state schema (the one place it is written down) --------------------------------------
# The host owns `state`; the whole dictionary is snapshotted to guests every 0.2 s and on publish.
# Guests present events by diffing the monotonically increasing *_seq counters.
# Hub keys (competition.gd):
#   kind, course, config, phase ("countdown"|"playing"|"results"), countdown, remaining, elapsed,
#   round (session-unique id), stage_number (1-based within a series), roster, spectators,
#   starting_count, starting_teams [blue,gold], venue {name,theme,at[x,y,z]}, atmosphere,
#   cup {assignments,events[{id,metrics,winner,points,tie,finale?}],totals,complete}  (Party Games ledger, greenville_cup.gd)
#   race_series {events[{course,name,ranking,points}],totals,names}                   (Greenville Cup format only)
#   event_metrics [blue,gold]  (team kinds: module.team_score per team, refreshed every tick)
#   circuit_paused, bot_poses, toybox {props,events,...}, forfeit_winner?,
#   results only: ranking, cup_ranking?, cup_complete?, fun_awards [{id,title,value,stat}], replay,
#                 next_in (s until the automatic advance), next_kind, scheduled_course
# roster[id] hub fields: name, team, bot?, bot_card?, appearance, tuning {vehicle,build,...}, points,
#   eliminated, finish (elapsed s, -1 = not finished), shield/boost/slow (s, hub counts them down),
#   ready, dive_ready, hits, item, last; modules add their own counters beside these (awards read them).
# Module keys: one per kind, named by the descriptor's "state" field:
#   soccer          state.team_game {scores[2], ball[3], ball_velocity[2], last_touch, reset, notice, overtime,
#                     kick_seq, goal_seq, goal_team, bounce_seq, tackle_seq, save_seq, overtime_seq, rush_seq, ...}
#                   roster: kicks, goals, saves, tackles, assists, tackled, kick_at, kick_aim, kick_charging_at, rush_until
#   shootout        state.shootout {name, round, datum, low, event_seq, events[], power{kind,ready_at}, tally{}}
#                   roster: points, hits, down_until, shot_seq, streak, power, power_until
#   platform_climb  state.arcade {goal_pad, goal_step, goal_ready, goal_until, goal_closes, goal_claims{},
#                     landing_seq, bump_seq, ringout_seq, stomp_seq}
#                   roster: bounce_seq, bounce_pad, bounce_at, bounce_last_hit(_at), bounce_falling, bounce_notice,
#                     gold_landings, air_bumps, ringouts, stomps, stomp_hits
#   baseball        state.longball {totals[2], teams{"0","1"}, blocks{id->{team,scored,...}}, events[], event_seq,
#                     hit_seq, launch_seq, land_seq, fort_seq, tag_seq, turrets{"0","1"} (fort_turret.new_rows),
#                     by_source, rebuild_at[2], fort_down_seq, bonk_seq, smash_seq, boom_seq, clang_seq (fort_rules.new_state);
#                     fort_fight/heat/phase are fixed protocol constants}
#                   roster: batting_seat, swing_seq, swing_ready, down_until, bonks, turret_kos, fort_hits, rider_tags, launches, bat_hits
#   duck_derby      state.duck {round, phase ("toss"|"race"|"victory"), toss_left, race_t, victory_left, winner, lead,
#                     lead_s, lead_changes, first_finish, horn_seq, toss_seq, tosses[], bump_seq, bumps[], finish_seq, finishes[], rejects}
#                   roster: duck {round, lane, tossed, power, great, land[s,lat], s, lat, finish, place, spins, bumps, ...},
#                     duck_wins, duck_bumps, duck_great, duck_spins
#   manhunt         state.playground {pursuit_mode, headstart, done, seeker[2], solo, ping_seq, pings[], ... ;
#                     pursuit mode adds the run/heat/lantern/refuge rows of downtown_pursuit.gd}
#                   roster: searcher, dive_until, knock_until, pursuit_tags, tags_made, lanterns, pursuit_escapes
#                     proximity_points/time/rate; playground proximity_seq/at/award/player drive close-call feedback
#   greenville_race state.racing {schema, rules, course, name, laps, gates[], widths[], length, track, finished_at,
#                     event_seq, events[], shots[], drops[]}
#                   roster: race {round, cursor, progress, furthest, tracked, pending, lap, place, lap_times[], best_lap,
#                     power{speed,sprint,jump}, pickups, items_used, boosts, overtakes, recoveries, ...}, item
const KINDS:={
	"soccer":preload("res://party/kinds/soccer.gd"),
	"shootout":preload("res://party/kinds/shootout.gd"),
	"platform_climb":preload("res://party/kinds/platform_climb.gd"),
	"baseball":preload("res://party/kinds/baseball.gd"),
	"duck_derby":preload("res://party/kinds/duck_derby.gd"),
	"manhunt":preload("res://party/kinds/manhunt.gd"),
	"greenville_race":preload("res://party/kinds/greenville_race.gd"),
}
const DEFAULT:={
	"title":"","family":"Greenville","description":"Play together in Greenville.","goal":"Play together","name":"","stage_goal":"","venue":"Greenville",
	"clock":0.0,"cup_clock":0.0,"team":false,"score_unit":"points","tiebreak":"","hud":[],"hud_intro":[],"hud_owner":"","help":"",
	"dive":"hub","interact":"toybox","foot":true,"items":false,"stream":false,"stream_bots":true,
	"course":"unity","course_picker":"","swing_rpc":false,
	"charge":false,
	"touch":{"compact":false,"stick":false,"buttons":[],"stationary_buttons":["bell","pause"],"bell":"","mode":"","use":"Return","bell_at":"","use_at":"","mode_at":""},
	"camera_pitch":45.0,"state":"","rider_nodes":[],"awards":[],
}
static var _cache: Dictionary={}

static func kinds() -> Array: return KINDS.keys()
static func has(kind: String) -> bool: return KINDS.has(kind)
## Script path of the module that plays `kind` ("" for an unknown kind). Several kinds may share one module.
static func module_path(kind: String) -> String: return str(KINDS[kind].MODULE) if KINDS.has(kind) else ""

## The merged descriptor of one kind (DEFAULT + the game's own). Unknown kinds get DEFAULT with the kind as title.
static func of(kind: String) -> Dictionary:
	if _cache.has(kind):return _cache[kind]
	var merged: Dictionary=DEFAULT.duplicate(true)
	if KINDS.has(kind):
		var own: Dictionary=KINDS[kind].descriptor()
		for key in own:
			if key=="touch":merged.touch.merge(own.touch,true)
			else:merged[key]=own[key]
		_cache[kind]=merged
	if str(merged.title)=="":merged.title=kind.capitalize()
	if str(merged.name)=="":merged.name=merged.title
	if str(merged.stage_goal)=="":merged.stage_goal=merged.goal
	return merged

static func title(kind: String) -> String: return str(of(kind).title)
static func display_name(kind: String) -> String: return str(of(kind).name)
static func team(kind: String) -> bool: return bool(of(kind).team)
static func touch(kind: String) -> Dictionary: return of(kind).touch
## Where the session should place riders before the first round of `kind` (ZERO = no preference).
static func launch_xz(kind: String,course: String,round_index: int) -> Vector2:
	if not KINDS.has(kind):return Vector2.ZERO
	var script: Script=load(module_path(kind))
	return script.launch_xz(kind,course,round_index)

## Round clock for a kind: Party Games nights may use their own length; <=0 falls back to the lobby duration.
static func clock(kind: String,cup: bool,duration: float) -> float:
	var row:=of(kind)
	var seconds: float=float(row.cup_clock) if cup and float(row.cup_clock)>0 else float(row.clock)
	return seconds if seconds>0 else duration
