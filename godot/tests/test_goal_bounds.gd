extends SceneTree

const Game = preload("res://main.gd")

var failures := 0

func _initialize() -> void:
	var game = Game.new()
	_check(game.car_bounds(Vector3(100.0, 0.0, 0.0)).x, 66.7, "car can enter goal pocket")
	_check(game.car_bounds(Vector3(-100.0, 0.0, 0.0)).x, -66.7, "opposite goal pocket limit")
	_check(game.car_bounds(Vector3(100.0, 0.0, 8.3)).x, 62.0, "car stays inside end wall beside goal")
	_check(game.car_bounds(Vector3(100.0, 0.0, -8.3)).x, 62.0, "opposite side of goal opening stays bounded")
	_check(game.car_bounds(Vector3(100.0, 0.0, 8.19)).x, 66.7, "car remains inside the goal lane just within its edge")
	_check(game.car_bounds(Vector3(100.0, 0.0, 8.21)).x, 62.0, "car is bounded just outside the goal-lane edge")
	_check(game.car_bounds(Vector3(0.0, -5.0, 100.0)).y, 0.0, "car cannot fall below pitch")
	_check(game.car_bounds(Vector3(0.0, 50.0, 0.0)).y, 34.0, "car remains below arena ceiling")
	_check(game.car_bounds(Vector3(0.0, 0.0, 100.0)).z, 38.4, "side wall limit")
	game.free()
	print("Goal boundary tests: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check(actual: float, expected: float, label: String) -> void:
	if not is_equal_approx(actual, expected):
		failures += 1
		push_error("%s: expected %.3f, got %.3f" % [label, expected, actual])
