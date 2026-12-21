extends RefCounted
## Additive cues for the live wildlife rig. The needs system owns the bite
## and sip timers. Sampling a pose can never consume food or water.
var _guard := 0.0
var _sleep := 0.0
var _sip := 0.0
var _chew := 0.0
var _sniff := 0.0
var _graze := 0.0
var _wake := 0.0
var _last_phase := 0.0
var _bank := 0.0
var _height := 0.0

func reset() -> void:
	_guard = 0.0
	_sleep = 0.0
	_sip = 0.0
	_chew = 0.0
	_sniff = 0.0
	_graze = 0.0
	_wake = 0.0
	_last_phase = 0.0
	_bank = 0.0
	_height = 0.0

# Dwell before and after a glance, leaving the eyes time to lead the neck.
static func _sweep(t: float) -> float:
	var u := fposmod(t, 6.8)
	return smoothstep(0.35, 1.15, u) - smoothstep(2.0, 2.85, u) \
		- smoothstep(3.2, 4.1, u) + smoothstep(5.15, 6.2, u)

func apply(pose: Dictionary, context: Dictionary, dt: float, clock: float, phase: float, intake: float) -> void:
	var state: String = pose.state
	var alarm := state in ["hurt", "afraid", "angry"]
	var drink: bool = state == "feeding" and context.intent == "drink"
	var eat: bool = state == "feeding" and context.intent == "eat"
	var forage: bool = context.intent in ["forage", "seek_water"] and state == "curious"
	var mix := 1.0 - exp(-(15.0 if alarm else 6.0) * dt)
	var asleep := _sleep
	_sleep = lerpf(_sleep, 1.0 if state == "nap" else 0.0, 1.0 - exp(-(2.45 if state == "nap" else 16.0 if alarm else 5.4) * dt))
	_wake = _wake * exp(-4.2 * dt) + maxf(0.0, asleep - _sleep)
	_guard = lerpf(_guard, 1.0 if state == "guard" else 0.0, mix)
	_sip = lerpf(_sip, 1.0 if drink else 0.0, mix)
	_chew = lerpf(_chew, 1.0 if eat else 0.0, mix)
	_sniff = lerpf(_sniff, 1.0 if forage else 0.0, mix)
	_graze = lerpf(_graze, 1.0 if context.get("grazing", false) and not alarm else 0.0, mix)
	if eat or drink: _last_phase = clampf(intake, 0.0, 1.0)

	var shore := drink and context.has("water_height")
	_bank = lerpf(_bank, 1.0 if shore else 0.0, mix)
	if shore: _height = context.water_height

	var quick := 1.22 if context.get("young", false) else 1.0
	var t := clock * quick + phase
	var sweep := _sweep(t)
	var look := _sweep(t + 0.19)
	var breath := 0.5 - 0.5 * cos(t * 1.78)
	var twitch := pow(maxf(0.0, sin(t * 2.07)), 15.0)
	var sniff := _sniff * pow(maxf(0.0, sin(t * 4.2)), 2.0)
	# Timed to the actual instant of transfer. Two little chewing strokes
	# follow a pluck. The muzzle stays down longer for water, then lifts.
	var u := _last_phase
	var swallow := smoothstep(0.38, 0.70, u) * (1.0 - smoothstep(0.70, 1.0, u))
	swallow *= 0.68 + 0.32 * sin(clock * 2.5 + phase)
	var pull := smoothstep(0.24, 0.53, u) * (1.0 - smoothstep(0.63, 1.0, u))
	var bite := pow(sin(TAU * u), 2.0)
	var dip := _sip * (1.0 - 0.36 * swallow) + _chew * (0.65 - 0.28 * pull)
	dip += _graze * (0.67 + 0.12 * sin(t * 5.7))
	var still := maxf(_sip, maxf(_sleep, _guard))
	pose["drink_reach"] = _bank * (1.0 - 0.88 * swallow)
	pose["water_height"] = _height
	pose.head_pitch -= _sip * (0.42 - 0.25 * swallow) + _chew * (0.36 - 0.24 * pull)
	pose["lower"] = clampf(dip, 0.0, 1.0)
	pose["curl"] = _sleep
	pose["breathing"] = (breath - 0.5) * (0.016 + _sleep * 0.028)
	pose["neck_turn"] = _guard * sweep * 0.49 + _sleep * (0.30 if phase < PI else -0.30)
	pose["neck_nod"] = 0.15 * _guard - 0.065 * absf(sweep) * _guard - 0.13 * _sniff - 0.11 * sniff \
		+ 0.27 * _wake - 0.11 * _sleep + 0.055 * _chew * bite
	pose["ear"] = clampf(_guard * (0.24 + 0.58 * twitch) + 0.33 * sniff + 1.5 * _wake, 0.0, 1.0)
	pose.look_yaw = clampf(pose.look_yaw * (1.0 - still) + look * _guard * 0.29, -0.30, 0.30)
	pose.head_roll = pose.head_roll * (1.0 - _sleep) + 0.085 * _sleep + 0.045 * _chew * sin(TAU * u)
	pose.tail_yaw = pose.tail_yaw * (1.0 - 0.8 * still) + 0.21 * _guard * twitch - sweep * 0.10 * _guard
	pose.tail_pitch += _sleep * 0.41 - 0.24 * dip + 0.055 * sniff
	pose.eye_open *= 1.0 - 0.57 * _sip * swallow - 0.26 * _chew * pull
	if drink or eat:
		pose.mouth_open = _sip * (0.12 + 0.23 * (1.0 - swallow)) + _chew * (0.09 + 0.48 * bite)
