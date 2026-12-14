extends "res://tests/epoch_research_test.gd"
const Scheduler = preload("res://core/campaign/far_scheduler.gd")

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	state.set_process(false)
	for option: String in ["mining","power"]:
		_expect(saves.load_now("user://"+option+".json"),saves.last_error)
		if not failures.is_empty(): break
		_expect(state.industrial_focus()==option,"Focus not in slot")
		for kind: String in ["ore","smelt"]:
			var campaign: Dictionary = state.campaign.data.duplicate(true)
			var body: Dictionary = campaign.bodies[state.active_body_id]
			var id := Settlements.origin_id(body)
			var v := Settlements.village(body,id)
			var m: Dictionary = v.members[2]
			var cursor: float = campaign.elapsed_seconds
			v.economy.produced.ore += 12
			v.stock.ore += 12
			var metal: int = v.stock.metal
			var ore: int = v.stock.ore
			var t: float = Industry.Energy.progress(v).powered_seconds
			if kind=="ore":
				Tribe.Economy.tick(v,Tribe.Economy.INTERVALS.ore)
				m.position = v.deposits.ore.position.duplicate()
				m.order = "ore"
				m.work = 0.0
			else:
				_expect(Industry.start(v,m.id).is_empty(),"batch failed")
				m.position = Industry.target(v).duplicate()
			m.blocked = false
			body.settlements.entries[id].simulation = Simulation.create(body.id,cursor,{},[],campaign.player_object_id)
			var queue := Scheduler.new()
			queue.rebuild(campaign)
			var iterations: int = 0
			var total: float = 1.0 if kind == "ore" else 9.6 if option=="power" else 12.0
			campaign.elapsed_seconds = cursor + total
			while float(body.settlements.entries[id].simulation.cursor) + 0.000001 < campaign.elapsed_seconds and iterations < 400:
				iterations += 1
				queue.process(campaign,"other-body",1.0,Callable(),state.industrial_focus())
			var elapsed: float = Industry.Energy.progress(v).powered_seconds - t
			print("FAR ",option," ",kind," work ",m.work," seconds ",elapsed," ore ",v.stock.ore-ore," metal ",v.stock.metal-metal," iterations ",iterations)
			_expect(iterations<400,"Did not finish")
			if kind=="ore":
				_expect(is_equal_approx(m.work,1.5625 if option=="mining" else 1.25) and v.stock.ore==ore,"Mining rate or unearned output")
			else:
				_expect(is_equal_approx(elapsed,total) and v.stock.metal==metal+6 and v.stock.ore==ore-12,"Batch debit/credit or real wind seconds")
			var frozen := Atomic.stringify(v,"")
			for i: int in 10: queue.process(campaign,"other-body",1.0,Callable(),state.industrial_focus())
			_expect(Atomic.stringify(v,"")==frozen,"Production on a frozen clock")
	if failures.is_empty(): print("FAR_FOCUS_OK")
	await _end()
