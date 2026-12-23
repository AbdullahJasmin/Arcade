extends SceneTree

const MainScene = preload("res://main.tscn")

var failures := 0

func _initialize() -> void:
	var game: Variant = MainScene.instantiate()
	root.add_child(game)
	await process_frame
	game.start_match()

	_check(game.net.http.is_listening(), "phone HTTP server is listening")
	_check(game.net.wss.is_listening(), "phone WebSocket server is listening")

	var http_client := StreamPeerTCP.new()
	var http_connect := http_client.connect_to_host("127.0.0.1", 8080)
	_check(http_connect == OK, "HTTP client can start a local connection")
	var http_connected := false
	for i in 60:
		http_client.poll()
		if http_client.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			http_connected = true
			break
		await process_frame
	_check(http_connected, "phone page HTTP endpoint accepts a connection")

	var page_response := ""
	if http_connected:
		http_client.put_data("GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n".to_utf8_buffer())
		for i in 60:
			http_client.poll()
			var available := http_client.get_available_bytes()
			if available > 0:
				var packet: Array = http_client.get_data(available)
				if packet[0] == OK:
					page_response += (packet[1] as PackedByteArray).get_string_from_utf8()
			if page_response.contains("Spike Ball pad"):
				break
			await process_frame
	_check(page_response.contains("Spike Ball pad"), "HTTP endpoint serves the phone controller page")
	http_client.disconnect_from_host()

	var peer := WebSocketPeer.new()
	var ws_connect := peer.connect_to_url("ws://127.0.0.1:8081")
	_check(ws_connect == OK, "WebSocket client can start a local connection")
	var ws_connected := false
	for i in 120:
		peer.poll()
		if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws_connected = true
			break
		await process_frame
	_check(ws_connected, "phone WebSocket handshake completes")

	if ws_connected:
		var join_result := peer.send_text(JSON.stringify({
			"join": 1,
			"id": "e2e-phone",
			"name": "E2E Phone",
			"team": 0
		}))
		_check(join_result == OK, "phone join packet is sent")

		for i in 60:
			peer.poll()
			if game.humans.has("e2e-phone"):
				break
			await process_frame
		_check(game.humans.has("e2e-phone"), "server receives the phone join")

		if game.humans.has("e2e-phone"):
			var uid: int = game.humans["e2e-phone"].ctrl
			var phone_car: Dictionary = game.find_uid(uid)
			_check(not phone_car.is_empty(), "network-joined phone receives a car")
			if not phone_car.is_empty():
				var start_position: Vector3 = phone_car.node.position
				var controls_result := peer.send_text(JSON.stringify({
					"x": 1.0,
					"y": 0.0,
					"boost": true,
					"jump": false,
					"release": false
				}))
				_check(controls_result == OK, "phone control packet is sent")
				for i in 45:
					peer.poll()
					await physics_frame
				var input: Dictionary = game.humans["e2e-phone"].input
				_check(is_equal_approx(input.x, 1.0), "network input reaches the horizontal control")
				_check(input.boost, "network input reaches the boost control")
				_check(phone_car.node.position.distance_to(start_position) > 0.05, "network input moves the assigned car")

	peer.close()
	for i in 3:
		peer.poll()
		await process_frame

	game.net.http.stop()
	game.net.wss.stop()
	game.free()
	await process_frame

	print("Phone connection tests: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		failures += 1
		push_error("FAIL: %s" % label)
