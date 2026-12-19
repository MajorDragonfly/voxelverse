extends "res://world/surface/campaign_population.gd"
## Real population storage/service ports without terrain or rendered actors.
class Observer extends CharacterBody3D:
	var address: Dictionary
	func location() -> Dictionary: return address.duplicate(true)

class AddressAdapter extends RefCounted:
	func to_local(_address: Dictionary) -> Vector3: return Vector3.ZERO

func _ready() -> void:
	if not body().has("surface_population"): body().surface_population = Model.create(descriptor.id)
	if not storage.open(self, descriptor): _storage_failed(); return
	player = Observer.new()
	player.address = body().surface_context.spawn.duplicate(true)
	add_child(player)
	adapter = AddressAdapter.new()
	add_to_group(&"campaign_surface_population")
	get_node("/root/SaveGameService").save_started.connect(capture)
	set_process(false)

## Run the production catalog lifecycle while keeping this storage-focused
## fixture free of terrain generation, meshes and physical actors.
func lifecycle_tick() -> void: _tick()
func _stream_regions(_wanted: Dictionary, _observer: Dictionary) -> void: pass
func _spawn_candidates(_animal_candidates: Array[Dictionary], _plant_candidates: Array[Dictionary]) -> void: pass
func _sync_nests(_wanted: Dictionary) -> void: pass

func _storage_failed() -> void:
	# The headless fixture has no SessionFlow loading screen. Keep the real
	# shared-writer protection and expose the error to assertions instead.
	storage_error = storage.store.last_error
	get_node("/root/SaveGameService")._write_blocked = true
