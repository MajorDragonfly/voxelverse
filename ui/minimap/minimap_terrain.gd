extends RefCounted
## Incremental 2D raster, no camera or second world render. Work is bounded by
## sample count AND a soft time budget, with a bounded position/zoom cache.
const GRID: int = 48
const CACHE_LIMIT: int = 6144
const MAX_SAMPLES: int = 32
const BUDGET_USEC: int = 1400
const UNKNOWN := Color("172a36")
var resolution: int = GRID
var sample_limit: int = MAX_SAMPLES
var cache_limit: int = CACHE_LIMIT
var image: Image
var texture: ImageTexture
var center := Vector2.ZERO
var radius: float = 64.0
var cell: float = 128.0 / GRID
var sampling: Callable
var _cache: Dictionary = {}
var _cache_order: Array[Vector3i] = []
var _eviction_cursor: int = 0
var _queue: Array[Vector2i] = []
var _cursor: int = 0
const PREVIEW_BLOCK := 6
var _pixel_order: Array[Vector2i] = []
var _preview_count := 0
var _coarse := false
var _key: Vector3i = Vector3i(2147483647, 0, 0)
var samples_total: int = 0
var last_samples: int = 0
var last_usec: int = 0
var completed: bool = false
var revision: int = 0

func _init(grid_size: int = GRID) -> void:
	resolution = clampi(grid_size, 32, 128)
	cache_limit = CACHE_LIMIT if resolution == GRID else maxi(CACHE_LIMIT, resolution * resolution * 3)
	image = Image.create(resolution, resolution, false, Image.FORMAT_RGBA8)
	image.fill(UNKNOWN)
	texture = ImageTexture.create_from_image(image)
	# Prepare traversal once. Re-sorting every missing pixel on the main
	# thread used to bypass the sampling budget on a pan or a zoom.
	var rings: Array[Array] = []
	for i in range(resolution + 1): rings.append([])
	for y in range(resolution):
		for x in range(resolution):
			var pixel := Vector2i(x, y)
			if resolution == GRID and x % PREVIEW_BLOCK == PREVIEW_BLOCK / 2 and y % PREVIEW_BLOCK == PREVIEW_BLOCK / 2:
				_pixel_order.append(pixel)
				continue
			var radius_px := roundi((Vector2(pixel) - Vector2.ONE * (resolution - 1) * 0.5).length())
			rings[radius_px].append(pixel)
	_preview_count = _pixel_order.size()
	for ring in rings: _pixel_order.append_array(ring)

func reset() -> void:
	_cache.clear()
	_cache_order.clear()
	_eviction_cursor = 0
	sampling = Callable()
	_queue.clear()
	_cursor = 0
	completed = false
	_key = Vector3i(2147483647, 0, 0)
	image.fill(UNKNOWN)
	texture.update(image)
	revision += 1

func request(position: Vector2, extent: float, sample: Callable) -> void:
	if not position.is_finite() or not is_finite(extent) or extent <= 0.0: return
	sampling = sample
	var step: float = extent * 2.0 / resolution
	var snapped := Vector2i((position / step).floor())
	var request_key := Vector3i(snapped.x, snapped.y, roundi(extent * 100.0))
	if _key == request_key: return
	# Shift the bitmap once. When the overlap is already exact, only the
	# exposed strips need cache lookups, even if old samples were evicted.
	var shift := Vector2i(_key.x - snapped.x, _key.y - snapped.y)
	var reuse := _key.z == request_key.z and radius == extent and (completed or resolution == GRID) \
			and absi(shift.x) < resolution and absi(shift.y) < resolution
	if reuse:
		var previous := image.duplicate()
		image.fill(UNKNOWN)
		image.blit_rect(previous, Rect2i(Vector2i.ZERO, image.get_size()), shift)
	else:
		image.fill(UNKNOWN)
	_key = request_key
	radius = extent
	cell = step
	center = Vector2(snapped) * cell
	_queue.clear()
	_cursor = 0
	if reuse and completed:
		# Two disjoint rectangles, including diagonal pans.
		var top := maxi(0, shift.y)
		var bottom := resolution + mini(0, shift.y)
		for y in range(0 if shift.y > 0 else bottom, top if shift.y > 0 else resolution):
			for x in range(resolution): _restore_or_queue(Vector2i(x, y))
		var start := 0 if shift.x > 0 else resolution + shift.x
		for y in range(top, bottom):
			for x in range(start, start + absi(shift.x)): _restore_or_queue(Vector2i(x, y))
	else:
		# Preview blocks are approximate. Restore exact samples first and
		# keep every unfinished pixel in the original center-out order.
		for pixel in _pixel_order: _restore_or_queue(pixel)
	# Only approximate a completely new viewport. A pan must never overwrite
	# detailed cached samples. Only real full-resolution samples enter cache.
	_coarse = _queue.size() == resolution * resolution
	completed = _queue.is_empty()
	texture.update(image)
	revision += 1

func _restore_or_queue(pixel: Vector2i) -> void:
	var key := _pixel_key(pixel)
	if _cache.has(key): image.set_pixelv(pixel, _cache[key])
	else: _queue.append(pixel)

func step_work() -> void:
	last_samples = 0
	last_usec = 0
	if completed or not sampling.is_valid(): return
	var started: int = Time.get_ticks_usec()
	while _cursor < _queue.size() and last_samples < sample_limit:
		var pixel: Vector2i = _queue[_cursor]
		_cursor += 1
		var offset: Vector2 = center + (Vector2(pixel) + Vector2.ONE * 0.5 - Vector2.ONE * resolution * 0.5) * cell
		var value: Variant = sampling.call(offset)
		var color: Color = value if value is Color else UNKNOWN
		if _cache.size() >= cache_limit:
			# Fixed-size FIFO ring avoids allocating thousands of keys per sample.
			_cache.erase(_cache_order[_eviction_cursor])
			_cache_order[_eviction_cursor] = _pixel_key(pixel)
			_eviction_cursor = (_eviction_cursor + 1) % cache_limit
		else:
			_cache_order.append(_pixel_key(pixel))
		_cache[_pixel_key(pixel)] = color
		if _coarse and _cursor <= _preview_count:
			var corner := pixel - Vector2i.ONE * (PREVIEW_BLOCK / 2)
			image.fill_rect(Rect2i(corner, Vector2i.ONE * PREVIEW_BLOCK), color)
		else:
			image.set_pixelv(pixel, color)
		last_samples += 1
		samples_total += 1
		if Time.get_ticks_usec() - started >= BUDGET_USEC: break
	last_usec = Time.get_ticks_usec() - started
	completed = _cursor >= _queue.size()
	if last_samples > 0:
		texture.update(image)
		revision += 1

func _pixel_key(pixel: Vector2i) -> Vector3i:
	return Vector3i(_key.x + pixel.x - resolution / 2, _key.y + pixel.y - resolution / 2, _key.z)

func coverage() -> float:
	return 1.0 - float(_queue.size() - _cursor) / float(resolution * resolution)
