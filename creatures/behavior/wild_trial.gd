extends RefCounted
## A short lived encounter. Distances are to the roost, then its three
## petals. No node references, rewards or wall-clock time live here.
const NOTES := "ACRI"
const CIRCUITS := "PTLHMEGKNF"
var kind := ""
var rank := 0
var pattern := []
var stage := "approach"
var cursor := 0
var timer := 0.0
var clock := 0.0
var missed := 0
var warning := 0.0
var sound := -1
var visited := 0
var last_pad := 0
var baby_lag := 0.0
var pulse := 0.0
var safe := true
var reveal := 0.0
var done := false
var second_voice := false
var reunion := 0.0
var seed_loss := false

func setup(code: String, key: int, chapter: int) -> void:
	kind = code
	rank = mini(3, floori(chapter / 3.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	if NOTES.contains(kind):
		for i in (3 + mini(1,rank) if kind == "I" else 3 + rank):
			pattern.append((pattern.back() + 1) % 2 if i == 1 else rng.randi_range(0, 1))
	elif CIRCUITS.contains(kind):
		var first := rng.randi_range(1,3)
		var direction := 1 if rng.randi() % 2 == 0 else -1
		for i in 3: pattern.append(1 + posmod(first - 1 + i * direction, 3))
		if kind in ["E","M","T","G"] and rank > 0: pattern.append(first)
		if kind in ["M","G","T"] and rank > 1: pattern.append(pattern[2])
		if kind == "F":
			pattern = [pattern[0],0,pattern[1],0,pattern[2],0]
		elif kind != "G": pattern.append(0)
	elif kind == "W":
		var first := rng.randi_range(0,1)
		for i in 4 + mini(rank,2): pattern.append((first + i + int(i==3 and rank>=2))%2)
	elif kind in ["B","V","J"]:
		pattern.resize(2 + (1 if rank >= 2 or kind == "V" else 0))
		pattern.fill(0)

func goal() -> int:
	if stage == "circuit" and cursor < pattern.size(): return pattern[cursor]
	return 0

func jump_wave() -> bool:
	return kind == "J" or (kind == "W" and cursor < pattern.size() and pattern[cursor]==1)

func answer(i: int) -> int:
	var tone: int = pattern[pattern.size()-i-1 if kind == "R" else i]
	return 1-tone if second_voice else tone

func call_chick(distance: float) -> bool:
	if kind != "K" or stage!="circuit" or goal()==0 or distance>3.7: return false
	cursor += 1
	sound = 1
	reunion = 2.1
	return true

# The Weitruf multiplier applies to the short-range pollen call too.
static func can_reach_bloom(offset: Vector3, forward: Vector3, reach_multiplier: float) -> bool:
	return offset.length() <= 6.0 * reach_multiplier and forward.dot(offset.normalized()) >= 0.88

func take_pollen(slot: int, called: bool) -> bool:
	if kind != "P" or stage != "circuit" or cursor >= 3 or slot < 1 or slot > 3: return false
	if visited & (1 << slot): return false
	visited |= 1 << slot
	var place := pattern.find(slot)
	pattern[place] = pattern[cursor]
	pattern[cursor] = slot
	cursor += 1
	sound = cursor % 2
	# A final long call can reach all the way from the centre. Leave time
	# for the last pollinator to actually join before the departure flight.
	if called and cursor == 3: reunion = 1.15
	return true

func note(high: bool) -> void:
	if stage != "answer" or done: return
	var expected := answer(cursor)
	if int(high) != expected:
		_listen(true)
		return
	sound = int(high)
	cursor += 1
	if cursor == pattern.size() and kind == "I" and not second_voice:
		second_voice = true
		_listen(false)
		timer = 1.4
	else:
		done = cursor == pattern.size()

func _listen(retry: bool) -> void:
	stage = "listen"
	cursor = 0
	timer = 1.15 if retry else 0.35
	if retry:
		missed += 1
		warning = 1.05

func _reset() -> void:
	stage = "approach"
	cursor = 0
	safe = true
	visited = 0
	last_pad = 0
	baby_lag = 0
	second_voice = false
	reunion = 0.0
	seed_loss = false
	timer = 0
	pulse = 0
	missed += 1
	warning = 1.65

func _start() -> void:
	cursor = 0
	if NOTES.contains(kind):
		_listen(false)
	elif kind in ["B","J","V","W"]:
		stage = "pulse"
		timer = 3.2
	elif kind == "H":
		stage = "warm"
		timer = 2.0
	elif kind == "D" or kind == "S":
		done = true
	else:
		stage = "circuit"
		if kind == "T": timer = 16.0 + 2.0 * rank + minf(14.0, missed * 3.0)
		if kind == "G": timer = 5.2
		if kind == "F": timer = 5.0

func tick(dt: float, distances: Array, speed: float, blocking: bool, airborne: bool, sprint: bool) -> void:
	if dt <= 0 or done or distances.is_empty(): return
	clock += dt
	warning = maxf(0, warning - dt)
	reveal = maxf(0, reveal - dt)
	var d: float = distances[0]
	if kind == "S" or (kind == "N" and stage == "circuit"):
		pulse = fmod(clock, 4.4)
		safe = pulse < 2.95
		if kind == "N" and not safe and d <= 32.0:
			if d > 2.65 and speed > 1.25 and pulse > 3.28 and warning<=0.0:
				cursor = maxi(0,cursor-1)
				missed += 1
				warning = 1.15
			return
		if stage == "startled":
			if d >= 10.0: stage = "approach"
			return
		if not safe and d <= 9.0 and speed > 0.95 and pulse > 3.18:
			stage = "startled"
			missed += 1
			return
	if stage == "approach":
		if d <= 2.65 and warning <= 0.0: _start()
		return
	if stage == "circuit":
		if d > 32.0:
			_reset()
			return
		if distances.size() == 4: _petal(dt, distances, speed, sprint)
		return
	if d > 5.0:
		_reset()
		return
	timer -= dt
	match stage:
		"warm":
			if speed > 0.6: timer = 2.0
			if timer <= 0:
				stage = "circuit"
				sound = 1
		"listen":
			if timer > 0.0: return
			if cursor == pattern.size():
				stage = "answer"
				cursor = 0
				return
			sound = pattern[cursor]
			cursor += 1
			timer = 0.72 + minf(0.35, missed * 0.09)
		"pulse":
			pulse = clampf(1.0 - timer / 3.2, 0.0, 1.0)
			if timer > 0.0: return
			var success := airborne if jump_wave() else blocking
			if success:
				cursor += 1
				done = cursor == pattern.size()
				sound = 1
			else:
				warning = 1.2
				missed += 1
				sound = 0
			timer = 3.4 if jump_wave() else 5.3

func _petal(dt: float, distances: Array, speed: float, sprint: bool) -> void:
	if kind == "K" or (kind == "P" and reunion > 0.0):
		reunion = maxf(0.0,reunion-dt)
		if goal() != 0 or reunion>0: return
	if kind == "F" and goal()!=0:
		if seed_loss:
			if distances[0] <= 2.65:
				timer = 5.0 + minf(6.0,missed*1.5)
				seed_loss = false
			return
		timer -= dt
		if timer <= 0.0:
			seed_loss = true
			missed += 1
			sound = 0
			return
	if kind == "L" and sprint:
		_reset()
		return
	if kind == "H":
		baby_lag = clampf(baby_lag + (speed - 4.5) * dt, 0.0, 12.0)
		if baby_lag > 3.5: return
	if kind == "T":
		timer -= dt
		if timer <= 0:
			_reset()
			return
	if kind == "G":
		timer -= dt
		if timer <= 0:
			# The firefly escapes to another flower, not back to the start.
			pattern[cursor] = 1 + posmod(goal(), 3)
			timer = 6.0
			return
		if timer > 4.3: return
	if kind in ["M","E"]:
		var near := -1
		for i in 4:
			if distances[i] <= 2.25: near = i
		if near < 0:
			last_pad = -1
			return
		if near == last_pad: return
		last_pad = near
		if near != goal():
			# The centre is safe to cross. Touching a wrong petal resets the melody.
			if near != 0:
				cursor = 0
				missed += 1
				warning = 1.2
				sound = 0
			return
	elif kind == "P" and cursor < 3:
		for i in range(1,4):
			if distances[i] <= 2.45 and take_pollen(i,false): break
		return
	elif distances[goal()] > 2.45: return
	cursor += 1
	sound = cursor % 2
	if kind == "G": timer = 5.5
	if kind == "F": timer = 5.0 + minf(6.0,missed*1.5)
	done = cursor == pattern.size()
