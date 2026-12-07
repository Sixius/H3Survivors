extends Node
## The one seeded generator. All gameplay randomness goes through it.

var current_seed: int = 0

var _generator := RandomNumberGenerator.new()


func _ready() -> void:
	start_run()


## Seeds a new run from the --seed launch argument, or with a fresh seed.
func start_run() -> void:
	var requested := _seed_argument(OS.get_cmdline_args() + OS.get_cmdline_user_args())
	if requested.is_valid_int():
		seed_run(requested.to_int())
		return
	if not requested.is_empty():
		push_error("Rng: --seed needs a whole number, got '%s'" % requested)
	var picker := RandomNumberGenerator.new()
	picker.randomize()
	seed_run(picker.randi())


## Seeds the generator, so the same seed draws the same numbers (and plays the same run).
func seed_run(run_seed: int) -> void:
	current_seed = run_seed
	_generator.seed = run_seed


## Where the generator stands: two runs that drew the same numbers have the same state.
func state() -> int:
	return _generator.state


## A number from 0 up to 1.
func randf() -> float:
	return _generator.randf()


## A whole number from a to b, both included.
func randi_range(a: int, b: int) -> int:
	return _generator.randi_range(a, b)


## Returns one of items, chosen in proportion to weights. Null if nothing can be chosen.
func pick_weighted(items: Array, weights: Array) -> Variant:
	if items.size() != weights.size():
		push_error("Rng.pick_weighted: %d items but %d weights" % [items.size(), weights.size()])
		return null
	var total := 0.0
	for weight: float in weights:
		total += maxf(weight, 0.0)
	if total <= 0.0:
		return null
	# Walk the items, taking each one's weight off the roll, until the roll
	# falls inside one. Items with no weight are skipped.
	var roll := _generator.randf() * total
	var last: Variant = null
	for i in items.size():
		var weight: float = maxf(weights[i], 0.0)
		if weight <= 0.0:
			continue
		last = items[i]
		if roll < weight:
			break
		roll -= weight
	return last


# The seed given on the command line, as "--seed=123" or "--seed 123"; "" if none.
func _seed_argument(args: PackedStringArray) -> String:
	for i in args.size():
		if args[i].begins_with("--seed="):
			return args[i].trim_prefix("--seed=")
		if args[i] == "--seed" and i + 1 < args.size():
			return args[i + 1]
	return ""
