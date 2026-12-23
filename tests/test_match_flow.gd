extends SceneTree

const MainScene = preload("res://main.tscn")

var failures := 0

func _initialize() -> void:
	var game: Variant = MainScene.instantiate()
	root.add_child(game)
	await process_frame

	_check(game.menu.visible, "main scene opens on the lobby menu")
	_check(game.ball != null, "ball is created on startup")
	_check(game.cars.size() == 6, "default roster creates six cars")
	_check(game.net.http.is_listening(), "phone HTTP server listens")
	_check(game.net.wss.is_listening(), "phone WebSocket server listens")

	game.start_match()
	_check(not game.menu.visible, "starting a match closes the lobby")
	_check(game.cars.size() == 6, "starting a match keeps the six-car roster")
	_check(is_equal_approx(game.time_left, game.match_len), "match timer resets to selected length")
	_check(game.cam_mode == 0, "default camera uses broadcast-wide mode")
	game.zoom = 1.0  # full-pitch view is the maximum zoom-out
	game.cam_update(10.0)
	var viewport_rect: Rect2 = game.get_viewport().get_visible_rect()
	for corner in [
		Vector3(-game.HX, 0.0, -game.HZ),
		Vector3(-game.HX, 0.0, game.HZ),
		Vector3(game.HX, 0.0, -game.HZ),
		Vector3(game.HX, 0.0, game.HZ)
	]:
		var screen_position: Vector2 = game.cam.unproject_position(corner)
		_check(
			not game.cam.is_position_behind(corner) and viewport_rect.has_point(screen_position),
			"broadcast camera keeps pitch corner %s in frame" % corner
		)
	game.zoom = 1.25
	game.cam_update(1.0)
	_check(game.cam.position.z > 120.0, "zoom controls adjust the broadcast camera distance")
	game.zoom = 1.0
	game.cam_update(1.0)

	game.on_join("phone-test", "Phone Test", 0)
	_check(game.humans.has("phone-test"), "phone join creates a player session")
	var assigned_uid: int = game.humans["phone-test"].ctrl
	var phone_car: Dictionary = game.find_uid(assigned_uid)
	_check(not phone_car.is_empty(), "joined phone is assigned a car")

	game.on_controls("phone-test", {
		"x": 0.6,
		"y": -0.8,
		"boost": true,
		"jump": true,
		"release": false
	})
	var phone_input: Dictionary = game.humans["phone-test"].input
	_check(is_equal_approx(phone_input.x, 0.6), "phone horizontal axis is mapped")
	_check(is_equal_approx(phone_input.z, -0.8), "phone vertical axis is mapped to game depth")
	_check(phone_input.boost and phone_input.jump, "phone boost and jump buttons are mapped")

	var start_position: Vector3 = phone_car.node.position
	for i in 30:
		await physics_frame
	_check(phone_car.node.position.distance_to(start_position) > 0.05, "phone input moves the assigned car")
	_check(game.time_left < game.match_len, "match simulation advances")

	game.set_physics_process(false)
	game.carrier = null
	game.ball.position = Vector3(game.HX + 0.2, game.BALL_R, 0.0)
	game.ball_vel = Vector3.ZERO
	game.move_ball(0.01)
	_check(game.score[0] == 0, "ball only partly over the line is not a goal")
	game.ball.position = Vector3(game.HX + game.BALL_R - 0.5, game.BALL_R, 0.0)
	game.ball_vel = Vector3(10.0, 0.0, 0.0)
	game.move_ball(0.1)
	_check(game.score[0] == 1, "ball crossing the goal mouth awards a goal")
	_check(game.goal_pending, "scoring starts the goal pause/restart state")

	game.goal_pending = false
	game.pause = 0.0
	game.ball.position = Vector3(game.HX - 0.5, 1.0, game.GW + 2.0)
	game.ball_vel = Vector3(10.0, 0.0, 0.0)
	game.move_ball(0.1)
	_check(game.score[0] == 1, "ball crossing outside the goal mouth does not score")

	game.net.http.stop()
	game.net.wss.stop()
	game.free()
	await process_frame

	print("Match flow tests: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		failures += 1
		push_error("FAIL: %s" % label)
