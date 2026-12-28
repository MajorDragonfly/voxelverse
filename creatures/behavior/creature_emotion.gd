extends RefCounted
## Transient presentation state. Relationships, needs and rewards stay with their
## existing owners. One local clock; no random draws, wall time or save writes.
# head pitch/roll, body drop/pitch, tail pitch/amplitude/rate, eye openness.
const PROFILES: Dictionary = {
	"nap": [-0.31, 0.17, 0.135, -0.13, 0.24, 0.025, 1.3, 0.0],
	"guard": [0.20, 0.04, 0.0, 0.09, -0.07, 0.11, 3.2, 1.0],
	"calm": [0.0, 0.0, 0.0, 0.0, 0.0, 0.10, 2.0, 1.0],
	"curious": [0.03, 0.15, 0.0, 0.0, -0.12, 0.15, 2.5, 1.08],
	"affectionate": [-0.06, 0.07, 0.015, 0.0, -0.25, 0.42, 7.0, 0.72],
	"playful": [0.04, 0.13, 0.025, 0.03, -0.32, 0.55, 9.0, 0.90],
	"afraid": [-0.13, 0.0, 0.075, -0.04, 0.72, 0.025, 11.0, 1.20],
	"angry": [0.10, 0.0, 0.02, 0.055, -0.38, 0.045, 3.0, 0.50],
	"hurt": [-0.15, -0.08, 0.065, -0.045, 0.45, 0.03, 10.0, 0.25],
	"content": [0.07, 0.03, 0.025, 0.0, -0.10, 0.18, 2.5, 0.65],
	"tired": [0.14, 0.0, 0.05, 0.025, 0.25, 0.04, 1.2, 0.42],
	"feeding": [0.15, 0.0, 0.035, 0.025, 0.10, 0.09, 2.5, 0.80],
}
var state: String = "calm"
var clock: float = 0.0
var expressiveness: float = 1.0
var phase: float = 0.0
var blink_period: float = 4.0
var _weights: Dictionary = {"calm": 1.0}
var _gesture := ""
var _reaction: String = ""
var _remaining: float = 0.0
var _look: float = 0.0
var _feeding_intent: String = ""
var _watch := 0.0
var _graze := 0.0
var _stalk := 0.0
var _brace := 0.0
var _exchange := ""
var _exchange_time := 0.0


func configure(seed_value: int) -> void:
	expressiveness = 0.82 + float(posmod(seed_value, 19)) / 50.0
	phase = float(posmod(seed_value, 101)) / 101.0 * TAU
	blink_period = 3.2 + float(posmod(seed_value, 13)) * 0.19
	reset()


func exchange(motion: String) -> void:
	_exchange = motion
	_exchange_time = 0.0

func end_exchange() -> void:
	_exchange = ""
	_exchange_time = 0.0

func reset() -> void:
	end_exchange()
	state = "calm"
	clock = 0.0
	_weights = {"calm": 1.0}
	_gesture = ""
	_reaction = ""
	_remaining = 0.0
	_look = 0.0
	_feeding_intent = ""
	_watch = 0.0
	_graze = 0.0
	_stalk = 0.0
	_brace = 0.0


func react(event: String) -> void:
	if event == "hurt":
		_reaction = "hurt"
		_remaining = 0.65
	elif _reaction != "hurt" or _remaining <= 0.0:
		match event:
			"friend", "help":
				_reaction = "affectionate"
				_remaining = 2.6
			"bow", "cheer", "greet":
				_gesture = event
				_reaction = "playful"
				_remaining = 2.2


func advance(delta: float, context: Dictionary) -> Dictionary:
	if not is_finite(delta) or delta <= 0.0 or not bool(context.get("active", true)):
		return pose()
	if bool(context.get("dead", false)):
		reset()
		return {}
	clock += delta
	_remaining = maxf(0.0, _remaining - delta)
	var intent: String = str(context.get("intent", "rest"))
	_feeding_intent = intent if intent in ["eat", "drink"] else ""
	var danger: bool = bool(context.get("threat", false)) or intent in ["flee", "alert", "chase"]
	# Danger cancels positive gestures; they must not resume after a threat.
	if danger or _reaction == "hurt" and _remaining > 0.0 or context.get("attention", false):
		end_exchange()
	elif not _exchange.is_empty():
		_exchange_time += delta
		if _exchange_time >= 0.85: end_exchange()
	if danger and _reaction != "hurt":
		_remaining = 0.0
	if _remaining > 0.0 and _reaction == "hurt": state = "hurt"
	elif intent == "flee": state = "afraid"
	elif intent in ["alert", "chase"]: state = "angry"
	elif danger: state = "afraid"
	elif _remaining > 0.0: state = _reaction
	elif intent in ["eat", "drink"]: state = "feeding"
	elif intent in ["play_play", "rest"] and context.get("vigil") in ["guard", "nap"]: state = context.vigil
	elif intent == "play_play": state = "playful"
	elif intent == "play_greet": state = "affectionate"
	elif intent == "play_rest": state = "content"
	elif intent == "play_approach": state = "curious"
	elif intent == "watch" and bool(context.get("approachable", false)): state = "content"
	elif bool(context.get("attention", false)) or intent in ["social", "search", "watch", "forage", "seek_water", "herd"]: state = "curious"
	elif float(context.get("health", 1.0)) < 0.35: state = "tired"
	elif bool(context.get("friendly_near", false)): state = "affectionate"
	elif bool(context.get("sated", false)) and intent == "rest": state = "content"
	else: state = "calm"
	var blend: float = 1.0 - exp(-(14.0 if danger or state == "hurt" else 5.0) * delta)
	# Separate posture from emotion. The 320 ms wind-up can end without a bite.
	_watch = lerpf(_watch, 1.0 if intent == "watch" and state == "curious" else 0.0, blend)
	_graze = lerpf(_graze,1.0 if context.get("grazing",false) and not danger else 0.0,blend)
	_stalk = lerpf(_stalk,1.0 if context.get("stalking",false) else 0.0,blend)
	var bracing := state == "angry" and bool(context.get("windup", false))
	_brace = lerpf(_brace, 1.0 if bracing else 0.0, 1.0 - exp(-15.0 * delta))
	for id: String in PROFILES:
		_weights[id] = lerpf(float(_weights.get(id, 0.0)), 1.0 if id == state else 0.0, blend)
	var target_look: float = float(context.get("look_yaw", 0.0))
	if not is_finite(target_look): target_look = 0.0
	_look = lerpf(_look, clampf(target_look, -0.30, 0.30), 1.0 - exp(-5.0 * delta))
	return pose()


func pose() -> Dictionary:
	var tail_yaw: float = 0.0
	var values: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for id: String in _weights:
		var profile: Array = PROFILES[id]
		tail_yaw += float(_weights[id]) * float(profile[5]) * sin(clock * float(profile[6]) + phase)
		for index in range(values.size()): values[index] += float(profile[index]) * float(_weights[id])
	var blink_time: float = fmod(clock + phase, blink_period)
	# Close quickly, remain shut for a short beat, then reopen more gently.
	# A hold makes full closure visible even at 30 Hz with different seed phases.
	var blink: float = 0.0
	if blink_time < 0.075: blink = smoothstep(0.0, 0.075, blink_time)
	elif blink_time < 0.115: blink = 1.0
	elif blink_time < 0.24: blink = 1.0 - smoothstep(0.115, 0.24, blink_time)
	var breath: float = sin(clock * (2.0 if state == "afraid" else 1.55) + phase) * 0.5 + 0.5
	var feeding: float = clampf(float(_weights.get("feeding", 0.0)), 0.0, 1.0)
	var drinking: bool = state == "feeding" and _feeding_intent == "drink"
	var mouth: float = feeding * (0.12 + 0.38 * pow(sin(clock * (2.0 if drinking else 5.4) + phase), 2.0))
	var arms: float = float(_weights.get("playful", 0.0)) * -0.22 \
		+ float(_weights.get("affectionate", 0.0)) * -0.12 \
		+ float(_weights.get("afraid", 0.0)) * 0.22 \
		+ feeding * (0.10 if drinking else 0.18)
	# A brief delayed response, independent of the ambient tail oscillator.
	var answer := 0.0
	var gesture_phase := 0.0
	if _remaining > 0.0 and state in ["affectionate", "playful"]:
		var elapsed := (2.6 if state == "affectionate" else 2.2) - _remaining
		var t := clampf((elapsed - 0.16) / 0.85, 0.0, 1.0)
		gesture_phase = t
		answer = pow(sin(PI * t), 2.0) * sin(2.0 * PI * t)
		if state == "playful" and _gesture == "bow":
			var dip := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.55, 1.0, t))
			values[2] += 0.10 * dip
			values[3] -= 0.27 * dip
			values[4] -= 0.28 * dip
		elif state == "playful" and _gesture == "cheer":
			answer = pow(sin(PI * t), 2.0) * sin(4.0 * PI * t)
			values[2] += 0.06 * answer
			arms -= 0.40 * absf(answer)
	var result := {"state": state, "head_pitch": (values[0] - 0.26 * answer + 0.12 * _watch - 0.15 * _brace) * expressiveness,
		"head_roll": values[1] * sin(clock * 1.7 + phase) * expressiveness,
		"body_drop": (values[2] + 0.055 * _brace) * expressiveness,
		"body_pitch": values[3] - 0.18 * answer + 0.065 * _watch - 0.10 * _brace,
		"tail_pitch": values[4] * expressiveness,
		"tail_yaw": 0.29 * answer + tail_yaw * expressiveness * (1.0 - 0.8 * _watch),
		"eye_open": clampf(values[7] * (1.0 - blink), 0.0, 1.0), "look_yaw": _look,
		"breath": breath * 0.012 * expressiveness, "arm_pitch": arms * expressiveness,
		"mouth_open": maxf(maxf(mouth, 0.52 * _brace), 0.48 * maxf(0.0, answer))}

	if state == "playful" and gesture_phase > 0.0 and gesture_phase < 1.0:
		result.gesture = _gesture
		result.gesture_phase = gesture_phase
	if _graze > 0.001:
		var nibble := (0.5 + 0.5*cos(clock*6.2 + phase))*_graze
		result.head_pitch -= 0.39*_graze + 0.14*nibble
		result.body_pitch -= 0.17*_graze
		result.body_drop += 0.055*_graze
		result.mouth_open = maxf(result.mouth_open,0.28*nibble)
	if _stalk > 0.001:
		result.body_drop += 0.11*_stalk
		result.head_pitch -= 0.21*_stalk
		result.tail_yaw *= 1.0-0.8*_stalk
	if not _exchange.is_empty(): _pose_exchange(result)
	return result

# Each partner performs its own beat. Animate the existing skeletal sockets
# on the local expression clock, never move the collider or planted feet.
func _pose_exchange(pose_data: Dictionary) -> void:
	var t := clampf(_exchange_time / 0.85, 0.0, 1.0)
	var pulse := sin(PI * t)
	var beat := pulse * sin(TAU * t)
	match _exchange:
		"tilt":
			pose_data.head_roll += 0.54 * pulse
			pose_data.head_pitch += 0.20 * pulse
			pose_data.body_pitch += 0.11 * pulse
			pose_data.arm_pitch -= 0.46 * pulse
		"sway":
			pose_data.head_roll -= 0.45 * beat
			pose_data.look_yaw += 0.29 * beat
			pose_data.body_drop += 0.11 * beat * beat
			pose_data.tail_yaw += 0.5 * beat
			pose_data.arm_pitch -= 0.62 * pulse
		"sing":
			pose_data.head_pitch += 0.30 * pulse
			pose_data.body_pitch += 0.17 * pulse
			pose_data.mouth_open = maxf(pose_data.mouth_open, pulse * (0.74 + 0.19 * cos(TAU * t * 2.0)))
			pose_data.arm_pitch -= 0.30 * pulse
		"bow", "invite":
			pose_data.body_drop += 0.11 * pulse
			pose_data.body_pitch -= 0.24 * pulse
			pose_data.head_pitch += 0.19 * beat
			pose_data.tail_pitch -= 0.32 * pulse
		"nod":
			pose_data.head_pitch -= 0.31 * beat
			pose_data.body_pitch -= 0.13 * beat
			pose_data.tail_yaw += 0.28 * pulse
		"brush":
			pose_data.head_roll -= 0.25 * beat
			pose_data.look_yaw += 0.20 * beat
			pose_data.body_pitch -= 0.16 * pulse
			pose_data.head_pitch -= 0.19 * pulse
		"relax":
			pose_data.eye_open *= 1.0 - 0.92 * pulse
			pose_data.body_drop += 0.09 * pulse
			pose_data.head_roll += 0.19 * pulse
