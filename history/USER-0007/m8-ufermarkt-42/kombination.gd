extends "res://tests/neighbor_barter_contract_test.gd"
## Combined M8 goal readout. Use the existing six deliveries, stage two station
## markers for the readout only and exercise the real energy meter and agreement.
const Civilization = preload("res://core/progression/civilization_contract.gd")
const Goals = preload("res://core/progression/tribal_progression.gd")
const Meter = preload("res://world/tribe/modern_energy.gd")

func _market_contract(campaign: Dictionary, original: Dictionary, home: Dictionary, _id: String) -> void:
	for power: bool in [false, true]:
		for pact: bool in [false, true]:
			var sample: Dictionary = campaign.duplicate(true)
			var body: Dictionary = sample.bodies["15838"]
			body.tribe = home.duplicate(true)
			body.tribal_neighbor = original.duplicate(true)
			var village: Dictionary = body.tribe
			if pact:
				_expect(Neighbor.sign_market_result(body.tribal_neighbor, village, sample, 2).ok, "Missing pact")
			village.economy.stations[Meter.SOURCE] = {"id":"fixture_generator"}
			village.economy.stations[Meter.WORKPLACE] = {"id":"fixture_smelter"}
			Meter.observe_powered_work(village, Meter.WORKPLACE, 30.0 if power else 29.75)
			var before := sample.duplicate(true)
			var economy := {"energy":Goals._energy_progress(village), "institutions":{"met":not pact}}
			var result: Dictionary = Civilization.describe(sample, "15838", 2, 3, economy)
			var observed := {}
			for goal: Dictionary in result.requirements:
				if goal.id in ["energy", "institutions"]:
					_expect(goal.supported, "Unsupported M8 goal " + goal.id)
					observed[goal.id] = goal.met
			_expect(observed == {"energy":power,"institutions":pact}, "Incorrect combined goals")
			_expect(not result.available and not result.implemented and before == sample, "Epoch unlocked or save modified")
			print("M8_GOALS power=", power, " pact=", pact, " observed=", observed, " phase3=", result.available)
	if failures.is_empty(): print("M8_COMBINED_READOUT_PASSED")
