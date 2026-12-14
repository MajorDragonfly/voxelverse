extends RefCounted
class_name BehaviorCatalog

## Rules 2 preserves every rules-1 price, ID and prerequisite.
const RULES_VERSION: int = 2
const ORIGINAL_TRACKS: Array[String] = ["social", "aggression"]
const TRACKS: Array[String] = ["social", "aggression", "exploration"]
const SCAN_REWARDS := {"species_scan": 2, "nest_scan": 3}
const PHASE_COUNT: int = 6
const PHASE_POINT_CAP: int = 24
const NODES: Dictionary = {
	"creature.social.approach": {
		"name": "Offenheit", "phase": 0, "track": "social", "cost": 2,
		"requires": [], "effects": {"befriend_efficiency": 0.15}, "legacy": {},
		"description": "Tiere antworten beim Anfreunden 15 % schneller. Beobachte ihre Geste und antworte mit F oder Umschalt + F.",
	},
	"creature.social.support": {
		"name": "Zusammenhalt", "phase": 0, "track": "social", "cost": 3,
		"requires": ["creature.social.approach"],
		"effects": {"ally_support_efficiency": 0.15}, "legacy": {},
		"description": "Wenn du einen verletzten Freund mit H versorgst, heilst du 15 % mehr für dieselbe Menge Futter.",
	},
	"creature.social.legacy": {
		"name": "Gemeinsinn", "phase": 0, "track": "social", "cost": 4,
		"requires": ["creature.social.support"], "effects": {"sharing_saving": 0.25},
		"legacy": {"group_cooperation": 0.10},
		"description": "Freunden helfen kostet 9 statt 12 Sättigung. Später arbeitet dein Stamm 10 % besser zusammen.",
	},
	"creature.aggression.hunter": {
		"name": "Jagdinstinkt", "phase": 0, "track": "aggression", "cost": 2,
		"requires": [], "effects": {"attack_efficiency": 0.10}, "legacy": {},
		"description": "Deine Bisse verursachen 10 % mehr Schaden.",
	},
	"creature.aggression.endurance": {
		"name": "Ausdauer", "phase": 0, "track": "aggression", "cost": 3,
		"requires": ["creature.aggression.hunter"],
		"effects": {"stamina_recovery": 0.15}, "legacy": {},
		"description": "Ausdauer erholt sich um 15 % schneller.",
	},
	"creature.aggression.legacy": {
		"name": "Wehrhaftigkeit", "phase": 0, "track": "aggression", "cost": 4,
		"requires": ["creature.aggression.endurance"], "effects": {"bite_resistance": 0.10},
		"legacy": {"group_defense": 0.10},
		"description": "Tierbisse richten bei dir 10 % weniger Schaden an. Du vererbst deinem Stamm 10 % Gruppenverteidigung.",
	},
	"creature.social.duet": {
		"name": "Duett", "phase": 0, "track": "social", "cost": 3,
		"requires": ["creature.social.approach"], "effects": {"echo_duration": 1.0}, "legacy": {},
		"description": "Ein gelungenes Rufspiel gibt dir 50 statt 25 Sekunden Rückenwind. Mit F lädst du einen Freund zum Spielen ein.",
	},
	"creature.social.harmony": {
		"name": "Gleichklang", "phase": 0, "track": "social", "cost": 5,
		"requires": ["creature.social.duet"], "effects": {"echo_recovery": 0.5}, "legacy": {},
		"description": "Mit Rückenwind erholt sich deine Ausdauer 50 % schneller. Das wirkt zusätzlich zu Ausdauer.",
	},
	"creature.aggression.counter": {
		"name": "Konter", "phase": 0, "track": "aggression", "cost": 3,
		"requires": ["creature.aggression.hunter"], "effects": {"counter_damage": 0.35}, "legacy": {},
		"description": "Nach einem Treffer hast du 3 Sekunden Zeit. Dein nächster Biss gegen genau diesen Angreifer verursacht 35 % mehr Schaden.",
	},
	"creature.aggression.combo": {
		"name": "Bissfolge", "phase": 0, "track": "aggression", "cost": 5,
		"requires": ["creature.aggression.counter"], "effects": {"chain_saving": 0.5}, "legacy": {},
		"description": "Beiß dasselbe Tier innerhalb von 2 Sekunden erneut. Der zweite Biss kostet nur 6 statt 12 Ausdauer. Dann beginnt die Folge neu.",
	},
	"creature.exploration.scent": {
		"name": "Witterung", "phase": 0, "track": "exploration", "cost": 2,
		"requires": [], "effects": {"berry_scent": 1.0}, "legacy": {},
		"description": "Beim Untersuchen weist eine rote Duftspur zum nächsten reifen Beerenbusch im Umkreis von 32 Metern.",
	},
	"creature.exploration.nectar": {
		"name": "Saftbeeren", "phase": 0, "track": "exploration", "cost": 3,
		"requires": ["creature.exploration.scent"], "effects": {"berry_juice": 0.5}, "legacy": {},
		"description": "Wenn du Beeren frisst, stillt jeder zweite Punkt Sättigung auch einen Punkt Durst.",
	},
	"creature.exploration.forager": {
		"name": "Genügsamkeit", "phase": 0, "track": "exploration", "cost": 5,
		"requires": ["creature.exploration.nectar"], "effects": {"hunger_saving": 0.2}, "legacy": {},
		"description": "Deine Sättigung sinkt auf Streifzügen 20 % langsamer. Futter, das du teilst, kostet weiterhin gleich viel.",
	},
	"creature.exploration.trail": {
		"name": "Nestspur", "phase": 0, "track": "exploration", "cost": 3,
		"requires": ["creature.exploration.scent"], "effects": {"nest_scent": 1.0}, "legacy": {},
		"description": "Beim Untersuchen führt dich eine goldene Spur zum nächsten unerforschten Nest in bis zu 64 Metern Entfernung.",
	},
	"creature.exploration.focus": {
		"name": "Feldkunde", "phase": 0, "track": "exploration", "cost": 5,
		"requires": ["creature.exploration.trail"], "effects": {"scan_speed": 0.5}, "legacy": {},
		"description": "Beim Scannen von Tieren und Nestern füllt sich der Kreis 50 % schneller. Halte das Ziel weiter im Blick.",
	},
}
const EFFECTS: Array[String] = ["befriend_efficiency", "ally_support_efficiency",
	"attack_efficiency", "stamina_recovery", "group_cooperation", "group_defense",
	"echo_duration", "echo_recovery", "counter_damage", "chain_saving",
	"sharing_saving", "bite_resistance", "berry_scent", "berry_juice", "hunger_saving", "nest_scent", "scan_speed"]


static func node(node_id: String) -> Dictionary:
	return NODES.get(node_id, {}).duplicate(true)


static func is_integer(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float):
		return false
	var number: float = float(value)
	return is_finite(number) and number == floor(number) and number >= minimum and number <= maximum


static func is_newer_version(value: Variant, supported: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) > supported
