extends RefCounted
## Standing turns about the radial up axis. Opposite pairs lift in turn.
## Keep yaw errors relative to the body, so a surface rebase is never a step.
const START := 0.080
const LIMIT := 0.43
var _yaw := INF
var _swing := -1
var _next := 0
var _phase := 0.0
var _takeoff := 0.0
var _duration := 0.20
var angles := Vector2.ZERO
var lift := Vector2.ZERO


func reset() -> void:
	_yaw = INF
	_phase = 0.0
	_swing = -1
	_next = 0
	angles = Vector2.ZERO
	lift = Vector2.ZERO


func advance(yaw: float, dt: float, can_turn: bool) -> void:
	if not is_finite(_yaw) or dt > 0.15:
		reset()
		_yaw = yaw
		return
	if dt <= 0.0: return
	var turn := angle_difference(_yaw,yaw)
	_yaw = yaw
	if not can_turn:
		# Let a hanging toe touch down while yielding control to the gait.
		angles = angles.move_toward(Vector2.ZERO,dt * 4.5)
		lift = lift.move_toward(Vector2.ZERO,dt * 13.0)
		_swing = -1
		return
	angles = (angles - Vector2.ONE * turn).clampf(-LIMIT,LIMIT)
	if _swing < 0:
		if absf(angles[_next]) < START and absf(angles[1 - _next]) >= START: _next = 1 - _next
		if absf(angles[_next]) < START:
			if absf(turn) < dt * 0.05: angles *= exp(-dt * 17.0)
			lift = lift.move_toward(Vector2.ZERO,dt * 13.0)
			return
		_swing = _next
		_takeoff = angles[_swing]
		_duration = lerpf(0.23,0.154,smoothstep(0.35,2.95,absf(turn) / dt))
		_phase = 0.0
	else:
		_takeoff = clampf(_takeoff - turn,-LIMIT,LIMIT)
	_phase = minf(1.0,_phase + dt / _duration)
	angles[_swing] = lerpf(_takeoff,0.0,smoothstep(0.0,1.0,_phase))
	lift[_swing] = pow(sin(_phase * PI),2.0)
	if _phase >= 1.0:
		lift[_swing] = 0.0
		_next = 1 - _swing
		_swing = -1
