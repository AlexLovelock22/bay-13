class_name RCTuning
extends Resource
## How robots and their weapons behave: every number to tune. They're on the Drive node, under Tune.
## The same for everyone in a match.

const LASER := 234.0 # what laser_damage starts as. The pilot seat's health goes by it (RCTiers.SEAT)

@export_group("Wheels")
@export var wheel_accel := 12.0 ## m/s² at full throttle.
@export var wheel_max_speed := 22.0 ## m/s.
@export var max_steer_angle := 30.0 ## Degrees, for the frontmost wheels; rear ones counter-steer at half this.
@export var steer_speed := 3.0 ## Full locks per second.
@export var steer_return_speed := 5.0
@export var spot_turn_speed := 0.0 ## Degrees per second, steering while standing still. 0 = no turning on the spot; 45 is a slow tank turn.
@export var skid_steer := 0.5 ## Extra left/right throttle split, so robots with one axle can still turn.
@export var wheel_friction := 1.8 ## Traction limit, as a multiple of the wheel's load.
@export var coast_brake := 2.0 ## Slowing down with no throttle, per second.
@export var slow_brake := 30.0 ## The same at walking pace and below, so it comes to a proper stop.
@export var suspension_travel := 0.4 ## How far a wheel drops below its mount into dips.
@export var suspension_compression := 0.2 ## How far bumps push it up.
@export var suspension_rest_drop := 0.04
@export var suspension_sag := 0.35 ## Share of the travel used per robot-weight of extra load. Lower = stiffer.
@export_group("Drift")
@export var drift_start_speed := 11.0
@export var drift_grip := 0.55 ## Sideways grip left at top speed with full steering (1 = no drift).
@export var rear_drift_bias := 1.2
@export_group("Hover")
@export var start_hover_height := 1.2
@export var min_hover_height := 0.5
@export var max_hover_height := 4.0
@export var hover_climb_rate := 3.5
@export var hover_stiffness := 22.0
@export var hover_damping := 7.5
@export var hover_max_lift := 5.0
@export var hover_accel := 24.0
@export var hover_drag := 1.6
@export var hover_yaw_rate := 2.8 ## Turning speed, rad/s (RC26: 1.8). Damping takes about a sixth off.
@export var hover_upright := 10.0
@export var hover_upright_damping := 4.0
@export var hover_bank := 0.3
@export var hover_max_bank := 18.0 ## Degrees.
@export var hover_max_slope := 45.0 ## Degrees: the steepest ground it tilts to and rises with. Anything steeper is a wall to it.
@export_group("Legs")
@export var leg_walk_speed := 4.0 ## m/s: how fast it sets off.
@export var leg_run_speed := 8.0 ## m/s: what it works up to.
@export var leg_run_up := 1.5 ## Seconds that takes.
@export var leg_accel := 14.0 ## m/s².
@export var leg_grip := 18.0 ## How hard it resists being pushed sideways, m/s².
@export var leg_stride := 1.7 ## Metres each step covers at a slow walk. It grows with speed, to about 2.4 at a run.
@export var leg_step_height := 0.5 ## Metres a foot is lifted. A little more at a run.
@export var leg_turn_rate := 1.7 ## rad/s.
@export var leg_jump := 10.5 ## m/s upwards by the time its feet leave the ground: this jumps about 6 m.
@export var leg_jump_cooldown := 1.0 ## Seconds back on the ground before it can jump again.
@export var leg_push := 80.0 ## m/s²: how hard its legs push off to get there. Lower is a longer, slower push.
@export var leg_stiffness := 60.0 ## How firmly it's held at its height. Lower is softer.
@export var leg_damping := 0.6 ## 1 = no bounce.
@export var leg_upright := 35.0 ## How firmly it's kept level with the ground.
@export_group("Thrusters")
@export var thruster_force := 6300.0 ## Newtons, from the big one if it were tier 1. One lifts about 630 kg.
@export var thruster_max_speed := 32.0 ## m/s: they push less the nearer it gets to this.
@export var thruster_upright := 0.7 ## How firmly they keep it level in the air.
@export var thruster_turn_rate := 1.8 ## rad/s, in the air.
@export_group("Weapons") # what's more than a part has left always goes on to those joined to it: RCRobot._route()
@export var laser_damage := LASER ## Per shot, to the part it hits, from a tier 1 SMG. Every tier's is in RCTiers.HARDER.
@export var laser_shared := 0.5 ## And this much of that again, shared out between the parts joined to it.
@export var laser_reach := 1 ## How many parts out that goes, less in each. Further if there are only a few.
@export var laser_near := 60.0 ## Metres they do all of that within.
@export var laser_far := 400.0 ## Metres off by which it's down to its least. They still reach right across the map.
@export var laser_least := 0.57 ## How much of it that is: what takes 2 shots up close takes 3.5 from there.
@export var laser_refire := 0.77 ## Seconds between shots of one tier 5 SMG. Lower tiers are quicker, down to 0.6 (RCTiers.RATE). Up to six take turns, so more fire faster.
@export var laser_spread := 1.6 ## Degrees shots can go astray by, once the trigger's been held a while. The first ones go exactly where you aim.
@export var laser_steady := 0.3 ## Seconds of holding the trigger before they start to.
@export var laser_unsteady := 1.0 ## Seconds from then until it's at its worst.
@export var laser_settle := 0.5 ## Seconds after letting go, from its worst, until they're exact again.
@export var laser_swivel := 720.0 ## Swivel speed: how fast the gun can turn, degrees per second. This keeps up with the mouse.
@export var plasma_direct := 847.0 ## To the part a tier 1 shell strikes, wherever on it that is. A tier 1 cube has 149 health, and what that leaves goes on into what it's joined to.
@export var plasma_damage := 90.0 ## To everything else at the middle of the blast, fading to nothing at its edge.
@export var plasma_radius := 4.5 ## Metres its blast reaches.
@export var plasma_refire := 4.0 ## Seconds between volleys. The charging sound lasts 4.
@export var plasma_ragged := 0.1 ## Seconds after the click by which a whole volley's gone. Two shells go at once, and the rest whenever they like before then.
@export var plasma_speed := 120.0 ## m/s.
@export var plasma_swivel := 150.0 ## Degrees per second: just over a second to turn right round.
@export var rail_damage := 4258.0 ## Per shot, from a tier 2 rail gun. Spent on the part it hits, then the ones just behind it.
@export var rail_depth := 3.0 ## Metres: the furthest in it can do damage.
@export var rail_refire := 0.5 ## Seconds between one gun's shot and the next gun's.
@export var rail_reload := 12.0 ## Seconds, however many shots are missing: charging, and then each going in (RCWeapons.RAIL_LOAD).
@export var rail_swivel := 45.0 ## Degrees per second: two seconds for a quarter turn.
@export var rail_shake := 4.0 ## How hard firing shakes the screen. An SMG is 0.25, a plasma volley up to 1.
@export var rail_zoom := 6.0 ## Times closer while right click is held.
@export var gun_zoom := 2.5 ## The same for SMGs and plasma cannons. Nano healers can't zoom.
@export var nano_heal := 1226.0 ## Health a second from each tier 3 nano healer's beam.
@export var nano_damage := 1808.0 ## Health a second each beam takes off an enemy.
@export var nano_range := 45.0 ## Metres.
@export var nano_swivel := 360.0 ## Degrees per second.
@export var tesla_damage := 28910.0 ## Each time a tier 4 tesla blade bites, however fast it's going.
@export var tesla_held := 0.4 ## How much of that goes straight into the part it touches, then the ones just behind it. The rest surges out through the parts joined to them.
@export var tesla_spread := 5 ## How many parts out the surge gets, less in each.
@export var tesla_depth := 2.5 ## Metres: the furthest straight in it can do damage.
@export var tesla_gap := 0.5 ## Seconds before the same blade can bite again. Up to six work at once.
