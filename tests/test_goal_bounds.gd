extends SceneTree

const Game = preload("res://main.gd")

var failures := 0

func _initialize() -> void:
	var game = Game.new()
	_check(game.car_bounds(Vector3(100.0, 0.0, 0.0)).x, 84.5, "car can enter goal pocket")
	_check(game.car_bounds(Vector3(-100.0, 0.0, 0.0)).x, -84.5, "opposite goal pocket limit")
	_check(game.car_bounds(Vector3(100.0, 0.0, 11.3)).x, 78.0, "car stays inside end wall beside goal")
	_check(game.car_bounds(Vector3(100.0, 0.0, -11.3)).x, 78.0, "opposite side of goal opening stays bounded")
	_check(game.car_bounds(Vector3(100.0, 0.0, 11.19)).x, 84.5, "car remains inside the goal lane just within its edge")
	_check(game.car_bounds(Vector3(100.0, 0.0, 11.21)).x, 78.0, "car is bounded just outside the goal-lane edge")
	_check(game.car_bounds(Vector3(0.0, -5.0, 100.0)).y, 0.0, "car cannot fall below pitch")
	_check(game.car_bounds(Vector3(0.0, 50.0, 0.0)).y, 34.0, "car remains below arena ceiling")
	_check(game.car_bounds(Vector3(0.0, 0.0, 100.0)).z, 48.4, "side wall limit")
	game.free()
	print("Goal boundary tests: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check(actual: float, expected: float, label: String) -> void:
	if not is_equal_approx(actual, expected):
		failures += 1
		push_error("%s: expected %.3f, got %.3f" % [label, expected, actual])
