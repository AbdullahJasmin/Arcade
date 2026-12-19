extends Node
# Serves the phone controller page (HTTP, port 8080) and receives controls (WebSocket, port 8081).
signal joined(id: String, player_name: String, team: int)
signal left(id: String)
signal controls(id: String, data: Dictionary)
signal request(ip: String)

var http := TCPServer.new()
var wss := TCPServer.new()
var waiting := []
var socks := {}   # WebSocketPeer -> player id ("" until it joins)
var by_id := {}   # player id -> WebSocketPeer
var page := ""

func start(http_port := 8080, ws_port := 8081) -> bool:
	page = FileAccess.get_file_as_string("res://pad.html")
	return http.listen(http_port) == OK and wss.listen(ws_port) == OK

func send(id: String, data: Dictionary):
	if by_id.has(id) and by_id[id].get_ready_state() == WebSocketPeer.STATE_OPEN:
		by_id[id].send_text(JSON.stringify(data))

func _process(dt):
	while http.is_connection_available():
		waiting.append({"s": http.take_connection(), "buf": PackedByteArray(), "t": 0.0})
	for w in waiting.duplicate():
		var s: StreamPeerTCP = w.s
		s.poll()
		w.t += dt
		if w.has("done"):
			w.done -= dt
			if w.done <= 0.0:
				s.disconnect_from_host()
				waiting.erase(w)
			continue
		if s.get_status() == StreamPeerTCP.STATUS_CONNECTED and s.get_available_bytes() > 0:
			w.buf.append_array(s.get_data(s.get_available_bytes())[1])
		if w.buf.get_string_from_utf8().contains("\r\n\r\n"):
			var body := page.to_utf8_buffer()
			var head := "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()
			request.emit(s.get_connected_host())
			s.put_data(head.to_utf8_buffer() + body)
			w.done = 0.6   # give the phone time to receive everything before closing
		elif w.t > 5.0 or s.get_status() == StreamPeerTCP.STATUS_ERROR:
			waiting.erase(w)
	while wss.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.accept_stream(wss.take_connection())
		socks[ws] = ""
	for ws in socks.keys():
		ws.poll()
		var state: int = ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				_handle(ws, ws.get_packet().get_string_from_utf8())
		elif state == WebSocketPeer.STATE_CLOSED:
			var id: String = socks[ws]
			socks.erase(ws)
			if id != "" and by_id.get(id) == ws:
				by_id.erase(id)
				left.emit(id)

func _handle(ws: WebSocketPeer, text: String):
	var d = JSON.parse_string(text)
	if typeof(d) != TYPE_DICTIONARY:
		return
	if d.has("join"):
		var id := str(d.get("id", ""))
		if id == "":
			return
		socks[ws] = id
		by_id[id] = ws
		joined.emit(id, str(d.get("name", "Player")).substr(0, 10), int(d.get("team", 0)))
	elif socks[ws] != "":
		controls.emit(socks[ws], d)
