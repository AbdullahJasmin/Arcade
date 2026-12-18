extends Node3D
# Spike Ball prototype: two keyboard cars. Phones connect in a later step.

const HX := 20.0   # half length of pitch
const HZ := 12.0   # half width
const GW := 4.0    # half width of goal
const GH := 3.5
const RED := Color("ff4d61")
const BLUE := Color("2fb4ff")

var cars := []
var ball: Node3D
var ball_vel := Vector3.ZERO
var carrier = null
var held := 0.0
var score := [0, 0]
var time_left := 180.0
var pause := 0.0
var score_label: Label
var banner: Label
var menu: PanelContainer
var env: Environment
var sun: DirectionalLight3D
var sky_pick: OptionButton
var mode_pick: OptionButton
var team_picks := []
var spike_rush := true
var cam: Camera3D
var cam_mode := 1   # 0 wide, 1 follows the ball
var zoom := 1.0
var look := Vector3.ZERO
var clock := 0.0
var cheer := 0.0
var crowd := []
var spots := []
var board: Label3D

func mat(col: Color, glow := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m

func part(parent: Node, mesh: Mesh, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	n.position = pos
	n.rotation_degrees = rot
	parent.add_child(n)
	return n

func box(parent: Node, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return part(parent, b, pos, material)

func cyl(r_top: float, r_bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	return c

func _ready():
	build_stadium()
	stadium_extras()
	cars = [make_car(RED, 0, [KEY_W, KEY_S, KEY_A, KEY_D, KEY_SPACE, KEY_SHIFT, KEY_E]),
		make_car(BLUE, 1, [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_PERIOD, KEY_SLASH])]
	make_ball()
	make_hud()
	make_menu()
	set_sky(0)
	kickoff()
	if "--shot" in OS.get_cmdline_user_args():
		screenshot()

func build_stadium():
	var world := WorldEnvironment.new()
	env = Environment.new()
	world.environment = env
	var e := env
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("10132b")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("8e96d8")
	e.ambient_light_energy = 0.55
	e.glow_enabled = true
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 25, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 48
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 24, 27), Vector3(0, -1, 1))
	for i in 10:
		box(self, Vector3(HX / 5, 0.4, HZ * 2), Vector3(-HX + HX / 10 + i * HX / 5, -0.2, 0), grass(Color("a9d99a") if i % 2 else Color("86c277")))
	var white := mat(Color("e9fff4"), 0.2)
	for z in [-HZ + 0.15, HZ - 0.15]:
		box(self, Vector3(HX * 2, 0.04, 0.15), Vector3(0, 0.02, z), white)
	for x in [-HX + 0.15, 0.0, HX - 0.15]:
		box(self, Vector3(0.15, 0.04, HZ * 2), Vector3(x, 0.02, 0), white)
	var ring := TorusMesh.new()
	ring.inner_radius = 3.4
	ring.outer_radius = 3.55
	part(self, ring, Vector3(0, 0.02, 0), white).scale.y = 0.1
	var glass := mat(Color(0.5, 0.7, 1, 0.18))
	box(self, Vector3(HX * 2, 1.6, 0.2), Vector3(0, 0.8, -HZ - 0.1), glass)
	box(self, Vector3(HX * 2, 0.5, 0.3), Vector3(0, 0.25, HZ + 0.15), mat(Color("454b8f")))
	for side in [-1, 1]:
		var col: Color = RED if side < 0 else BLUE
		for z in [-(HZ + GW) / 2, (HZ + GW) / 2]:
			box(self, Vector3(0.2, 1.6, HZ - GW), Vector3(side * (HX + 0.1), 0.8, z), glass)
		var neon := mat(col, 2.0)
		for z in [-GW, GW]:
			box(self, Vector3(0.3, GH, 0.3), Vector3(side * HX, GH / 2, z), neon)
		box(self, Vector3(0.3, 0.3, GW * 2), Vector3(side * HX, GH, 0), neon)
		box(self, Vector3(2.4, GH, GW * 2), Vector3(side * (HX + 1.3), GH / 2, 0), mat(Color(col, 0.22)))
	# Stands and crowd behind the far wall
	var colors := [RED, BLUE, Color("ffd84d"), Color("d7dbff")]
	for row in 7:
		var z := -HZ - 1.5 - row * 1.4
		box(self, Vector3(HX * 2 + 6, 0.8 + row * 0.9, 1.4), Vector3(0, 0.4 + row * 0.45 - 0.4, z), mat(Color("272c5c")))
		for i in 60:
			var fan := box(self, Vector3(0.35, 0.55, 0.35), Vector3(-HX - 1 + i * 0.71, row * 0.9 + 0.7, z), mat(colors[(i * 7 + row * 3) % 4], 0.15))
			crowd.append([fan, fan.position.y, i * 0.7 + row])
	for x in [-HX - 8, HX + 8]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(x, 22, -HZ - 6)
		spot.spot_range = 70
		spot.spot_angle = 16
		spot.light_energy = 14
		spot.light_color = Color("9cc8ff") if x < 0 else Color("ffb0d0")
		add_child(spot)
		spots.append(spot)
	for x in [-HX - 3, HX + 3]:
		box(self, Vector3(0.3, 9, 0.3), Vector3(x, 4.5, -HZ - 3), mat(Color("555b8a")))
		box(self, Vector3(2.6, 1.2, 0.3), Vector3(x, 9, -HZ - 3), mat(Color("fff6cf"), 3.0))

func label(parent: Node, text: String, pos: Vector3, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 12
	l.outline_modulate = Color("10132b")
	l.position = pos
	parent.add_child(l)
	return l

func end_stand(sgn: float):
	var colors := [RED, BLUE, Color("ffd84d"), Color("d7dbff")]
	for row in 6:
		var x := sgn * (HX + 7.0 + row * 1.4)
		var h := 0.6 + row * 0.95
		box(self, Vector3(1.4, h, HZ * 2 + 12), Vector3(x, h / 2 - 0.4, 0), mat(Color("272c5c")))
		for i in 44:
			var fan := box(self, Vector3(0.35, 0.55, 0.35), Vector3(x, h - 0.12, -HZ - 5.0 + i * 0.78), mat(colors[(i * 5 + row * 3) % 4], 0.15))
			crowd.append([fan, fan.position.y, i * 0.6 + row])

func stadium_extras():
	box(self, Vector3(400, 0.2, 400), Vector3(0, -0.6, 0), mat(Color("1b1e3a"), 0, 0.9))
	end_stand(-1.0)
	end_stand(1.0)
	# Advertising boards around the far touchline
	var ads := ["ARCADE", "SPIKE BALL", "TURBO", "GOOOAL", "PLAY"]
	for i in 8:
		var x := -HX + 2.6 + i * 5.2
		box(self, Vector3(5.0, 0.9, 0.15), Vector3(x, 0.45, -HZ - 0.7), mat(Color("1d2150"), 0.4))
		label(self, ads[i % 5], Vector3(x, 0.45, -HZ - 0.6), 64, Color("ffd84d") if i % 2 else Color("8fd8ff"))
	# Back wall, roof and big screen
	box(self, Vector3(HX * 2 + 16, 0.5, 11), Vector3(0, 12.5, -HZ - 7.0), mat(Color("2a2f63"), 0, 0.4))
	box(self, Vector3(HX * 2 + 16, 0.12, 0.4), Vector3(0, 12.2, -HZ - 1.8), mat(Color("ffffff"), 3.0))
	for x in [-HX - 8, HX + 8]:
		box(self, Vector3(0.5, 12.5, 0.5), Vector3(x, 6.2, -HZ - 2.0), mat(Color("555b8a")))
	for x in [-6.5, 6.5]:
		box(self, Vector3(0.2, 3.0, 0.2), Vector3(x, 11.0, -HZ - 7.5), mat(Color("555b8a")))
	box(self, Vector3(14, 4.0, 0.4), Vector3(0, 8.6, -HZ - 7.5), mat(Color("05060f"), 0, 0.2))
	board = label(self, "", Vector3(0, 8.6, -HZ - 7.28), 120, Color("ffffff"))
	# Corner floodlight towers
	for x in [-HX - 5, HX + 5]:
		for z in [-HZ - 4.0, HZ + 4.0]:
			box(self, Vector3(0.35, 11, 0.35), Vector3(x, 5.5, z), mat(Color("555b8a")))
			box(self, Vector3(3.0, 1.3, 0.3), Vector3(x, 11.4, z), mat(Color("fff6cf"), 3.5))

func grass(col: Color) -> StandardMaterial3D:
	var m := mat(col, 0, 0.95)
	m.albedo_texture = load("res://assets/grass.jpg")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.18
	return m

func set_sky(i: int):
	var night := i == 0
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = load("res://assets/night.hdr" if night else "res://assets/sunset.hdr")
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.2 if night else 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_intensity = 0.6 if night else 0.3
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.003
	env.volumetric_fog_sky_affect = 0.2
	sun.light_color = Color("b9c8ff") if night else Color("ffc08a")
	sun.light_energy = 2.0 if night else 1.8
	sun.rotation_degrees = Vector3(-55 if night else -28, 25 if night else 55, 0)

func option(parent: Node, title: String, items: Array, chosen := 0) -> OptionButton:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 220
	row.add_child(l)
	var o := OptionButton.new()
	for item in items:
		o.add_item(item)
	o.select(chosen)
	o.custom_minimum_size.x = 220
	row.add_child(o)
	parent.add_child(row)
	return o

func make_menu():
	var layer := CanvasLayer.new()
	add_child(layer)
	menu = PanelContainer.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	layer.add_child(menu)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 14)
	menu.add_child(list)
	mode_pick = option(list, "Game mode", ["Spike Rush", "Classic soccer"])
	sky_pick = option(list, "Stadium", ["Night", "Sunset"])
	sky_pick.item_selected.connect(set_sky)
	team_picks = [option(list, "Player 1 (WASD)", ["Red", "Blue"], 0), option(list, "Player 2 (Arrows)", ["Red", "Blue"], 1)]
	var start := Button.new()
	start.text = "Start match"
	start.pressed.connect(start_match)
	list.add_child(start)
	var tip := Label.new()
	tip.text = "Esc: menu    Z: camera (wide / follow / low)    +/- or wheel: zoom"
	list.add_child(tip)

func start_match():
	spike_rush = mode_pick.selected == 0
	for i in cars.size():
		var c: Dictionary = cars[i]
		c.team = team_picks[i].selected
		tint(c, RED if c.team == 0 else BLUE)
		c.cool = 0.0
	score = [0, 0]
	time_left = 180.0
	pause = 0.0
	banner.text = ""
	menu.hide()
	kickoff()

func make_car(col: Color, team: int, keys: Array) -> Dictionary:
	var n := Node3D.new()
	add_child(n)
	var model: Node3D = load("res://assets/car.glb").instantiate()
	model.rotation_degrees.y = 90
	model.scale = Vector3.ONE * 0.78
	model.position.y = 0.1
	n.add_child(model)
	# Spikes on the hood; they slide out when the car has the ball
	var spikes := Node3D.new()
	spikes.position = Vector3(1.5, 0.72, 0)
	n.add_child(spikes)
	for z in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		part(spikes, cyl(0.0, 0.075, 0.7), Vector3(0.35, 0, z), mat(Color("e8edff"), 0, 0.2), Vector3(0, 0, -90))
	var flame := CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.22
	dot.height = 0.44
	dot.material = mat(Color("ff9f1c"), 3.0)
	flame.mesh = dot
	flame.position = Vector3(-1.9, 0.5, 0)
	flame.direction = Vector3(-1, 0, 0)
	flame.spread = 8
	flame.gravity = Vector3.ZERO
	flame.initial_velocity_min = 6
	flame.initial_velocity_max = 9
	flame.lifetime = 0.25
	flame.amount = 24
	flame.emitting = false
	n.add_child(flame)
	var smoke := CPUParticles3D.new()
	var puff := SphereMesh.new()
	puff.radius = 0.35
	puff.height = 0.7
	puff.material = mat(Color(0.15, 0.15, 0.15, 0.7))
	smoke.mesh = puff
	smoke.position = Vector3(1.2, 1.0, 0)
	smoke.direction = Vector3.UP
	smoke.spread = 15
	smoke.gravity = Vector3.ZERO
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 2.5
	smoke.lifetime = 1.2
	smoke.amount = 14
	smoke.emitting = false
	n.add_child(smoke)
	var bar := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.8, 0.16)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bm.billboard_keep_scale = true
	quad.material = bm
	bar.mesh = quad
	add_child(bar)
	var c := {"node": n, "spikes": spikes, "team": team, "keys": keys, "vel": Vector3.ZERO, "vy": 0.0, "cool": 0.0, "no_catch": 0.0, "flame": flame, "hp": 100.0, "dead": false, "respawn": 0.0, "hit": 0.0, "smoke": smoke, "bar": bar}
	tint(c, col)
	return c

func tint(c: Dictionary, col: Color):
	for m in c.node.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mt = m.mesh.surface_get_material(i)
			if mt and mt.resource_name.begins_with("Paint"):
				var d: StandardMaterial3D = mt.duplicate()
				d.albedo_color = col if mt.resource_name.begins_with("Paint 1") else col.darkened(0.6)
				m.set_surface_override_material(i, d)

func make_ball():
	ball = Node3D.new()
	add_child(ball)
	var s := SphereMesh.new()
	s.radius = 0.6
	s.height = 1.2
	var m := mat(Color("ffcf3a"), 0.9, 0.15)
	m.metallic = 0.3
	part(ball, s, Vector3.ZERO, m)
	var glow := OmniLight3D.new()
	glow.light_color = Color("ffcf3a")
	glow.omni_range = 7
	glow.light_energy = 1.5
	ball.add_child(glow)

func make_hud():
	var layer := CanvasLayer.new()
	add_child(layer)
	for i in 2:
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 16 if i == 0 else 240
		l.add_theme_font_size_override("font_size", 48 if i == 0 else 110)
		l.add_theme_constant_override("outline_size", 14)
		l.add_theme_color_override("font_outline_color", Color("10132b"))
		layer.add_child(l)
		if i == 0: score_label = l
		else: banner = l

func spawn(c: Dictionary):
	var mates := cars.filter(func(o): return o.team == c.team)
	var slot: int = mates.find(c)
	var z: float = (slot - (mates.size() - 1) / 2.0) * 6.0
	c.node.position = Vector3(-10 if c.team == 0 else 10, 0, z)
	c.node.rotation.y = 0.0 if c.team == 0 else PI
	c.vel = Vector3.ZERO
	c.vy = 0.0
	c.hp = 100.0
	c.dead = false
	c.node.visible = true

func kickoff():
	carrier = null
	ball.position = Vector3(0, 0.6, 0)
	ball_vel = Vector3.ZERO
	for c in cars:
		spawn(c)

func hurt(c: Dictionary, amount: float):
	if amount <= 0.0:
		return
	c.hp -= amount
	if c.hp <= 0.0:
		c.dead = true
		c.respawn = 3.0
		c.node.visible = false
		fire(c.node.position + Vector3(0, 1, 0), Color("ff9f1c"))
		if carrier == c:
			carrier = null
			ball_vel = Vector3(0, 6, 0)

func collide():
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a: Dictionary = cars[i]
			var b: Dictionary = cars[j]
			var gap: Vector3 = b.node.position - a.node.position
			if a.dead or b.dead or gap.length() >= 2.8 or gap.length() < 0.01:
				continue
			var push := gap.normalized() * (2.8 - gap.length()) / 2.0
			a.node.position -= push
			b.node.position += push
			if a.team != b.team and a.hit <= 0.0 and b.hit <= 0.0:
				hurt(a, maxf(b.vel.length() - 7.0, 0.0) * 2.5)
				hurt(b, maxf(a.vel.length() - 7.0, 0.0) * 2.5)
				a.hit = 0.5
				b.hit = 0.5

func key(k: int) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func _physics_process(dt):
	if Input.is_key_pressed(KEY_ESCAPE):
		menu.show()
	if menu.visible:
		return
	var left := int(ceil(maxf(time_left, 0)))
	score_label.text = "RED %d    %d:%02d    %d BLUE" % [score[0], left / 60, left % 60, score[1]]
	if time_left <= 0:
		banner.text = "DRAW!" if score[0] == score[1] else ("RED WINS!" if score[0] > score[1] else "BLUE WINS!")
		return
	if pause > 0:
		pause -= dt
		if pause <= 0:
			banner.text = ""
			kickoff()
		return
	time_left -= dt
	for c in cars:
		if c.dead:
			c.respawn -= dt
			if c.respawn <= 0.0:
				spawn(c)
		else:
			drive(c, dt)
	collide()
	move_ball(dt)

func drive(c: Dictionary, dt: float):
	var n: Node3D = c.node
	var k: Array = c.keys
	var input := Vector3(key(k[3]) - key(k[2]), 0, key(k[1]) - key(k[0])).limit_length(1)
	c.cool -= dt
	c.hit -= dt
	c.no_catch -= dt
	c.vel = c.vel.lerp(input * 11.0, 1.0 - exp(-6.0 * dt))
	if key(k[5]) > 0 and c.cool <= 0:
		c.vel = n.basis.x * 24.0
		c.cool = 1.2
	if input.length() > 0.2:
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-input.z, input.x), 1.0 - exp(-10.0 * dt))
	if key(k[4]) > 0 and n.position.y <= 0:
		c.vy = 9.0
	c.vy -= 24.0 * dt
	n.position += (c.vel + Vector3(0, c.vy, 0)) * dt
	n.position = n.position.clamp(Vector3(-HX + 2, 0, -HZ + 1.6), Vector3(HX - 2, 8, HZ - 1.6))
	c.flame.emitting = c.cool > 0.8

func nose(c: Dictionary) -> Vector3:
	return c.node.position + c.node.basis.x * 1.9 + Vector3(0, 0.75, 0)

func fire(pos: Vector3, col: Color):
	var p := CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.12
	dot.height = 0.24
	dot.material = mat(col, 4.0)
	p.mesh = dot
	p.position = pos
	p.amount = 120
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180
	p.initial_velocity_min = 6
	p.initial_velocity_max = 14
	p.gravity = Vector3(0, -9, 0)
	p.lifetime = 1.6
	add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)

func move_ball(dt: float):
	if carrier != null:
		var c: Dictionary = carrier
		held += dt
		ball.position = c.node.position + c.node.basis.x * 2.55 + Vector3(0, 0.85, 0)
		# Ramming the car that holds the ball steals it
		for r in cars:
			if r.team != c.team and (r.vel - c.vel).length() > 9.0 and r.node.position.distance_to(c.node.position) < 3.2:
				c.vel = (c.node.position - r.node.position).normalized() * 10.0
				c.no_catch = 0.8
				r.vel *= 0.5
				carrier = r
				held = 0.0
				break
		if carrier == c and (held > 5.0 or key(c.keys[6]) > 0):
			ball_vel = c.vel + c.node.basis.x * 14.0 + Vector3(0, 4, 0)
			c.no_catch = 0.6
			carrier = null
	else:
		ball_vel.y -= 14.0 * dt
		ball_vel.x *= 1.0 - 0.5 * dt
		ball_vel.z *= 1.0 - 0.5 * dt
		ball.position += ball_vel * dt
		ball.rotate_z(-ball_vel.x * dt)
		ball.rotate_x(ball_vel.z * dt)
		if ball.position.y < 0.6:
			ball.position.y = 0.6
			ball_vel.y = -ball_vel.y * 0.65 if ball_vel.y < -2 else 0.0
		if absf(ball.position.z) > HZ - 0.6:
			ball.position.z = signf(ball.position.z) * (HZ - 0.6)
			ball_vel.z = -ball_vel.z
		for c in cars:
			if spike_rush:
				if c.no_catch <= 0 and ball.position.distance_to(nose(c)) < 1.4:
					carrier = c
					held = 0.0
					break
			else:
				var away: Vector3 = ball.position - (c.node.position + Vector3(0, 0.8, 0))
				if away.length() < 2.4 and away.length() > 0.01:
					var dir := away.normalized()
					ball_vel = dir * (6.0 + c.vel.length()) + Vector3(0, 3, 0)
					ball.position = c.node.position + Vector3(0, 0.8, 0) + dir * 2.4
	if absf(ball.position.x) > HX - 0.6:
		if absf(ball.position.z) < GW and ball.position.y < GH:
			var team := 0 if ball.position.x > 0 else 1
			score[team] += 1
			banner.text = "GOAL!"
			pause = 2.0
			cheer = 1.0
			fire(Vector3(signf(ball.position.x) * HX, 3, 0), RED if team == 0 else BLUE)
			carrier = null
		elif carrier == null:
			ball.position.x = signf(ball.position.x) * (HX - 0.6)
			ball_vel.x = -ball_vel.x

func _process(dt):
	clock += dt
	cheer = maxf(cheer - dt * 0.4, 0.0)
	for b in crowd:
		b[0].position.y = b[1] + absf(sin(clock * 5.0 + b[2])) * (0.04 + cheer * 0.5)
	for i in spots.size():
		spots[i].look_at(Vector3(sin(clock * 0.6 + i * 2.0) * 14.0, 0, cos(clock * 0.45 + i * 2.0) * 7.0))
	for c in cars:
		c.spikes.scale.x = lerpf(c.spikes.scale.x, 1.0 if carrier == c else 0.12, 1.0 - exp(-14.0 * dt))
	for c in cars:
		c.smoke.emitting = c.hp < 50.0 and not c.dead
		c.bar.visible = not c.dead
		c.bar.position = c.node.position + Vector3(0, 2.9, 0)
		c.bar.scale.x = maxf(c.hp, 1.0) / 100.0
		c.bar.mesh.material.albedo_color = Color("ff4d4d").lerp(Color("5dff8a"), c.hp / 100.0)
	if board:
		board.text = "RED %d - %d BLUE" % [score[0], score[1]]
	cam_update(dt)

func cam_update(dt: float):
	var want := Vector3(0, 24, 27)
	var aim := Vector3(0, -1, 1)
	if cam_mode >= 1:
		aim = Vector3(clampf(ball.position.x, -HX + 7, HX - 7), 0, clampf(ball.position.z, -HZ + 4, HZ - 4))
		want = aim + Vector3(0, 6.0, 16) * zoom
	if cam_mode == 2:
		want = aim + Vector3(0, 2.6, 13) * zoom
		aim += Vector3(0, 6.5, 0)
	var k := 1.0 - exp(-4.0 * dt)
	cam.position = cam.position.lerp(want, k)
	look = look.lerp(aim, k)
	cam.look_at(look)

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_Z: cam_mode = (cam_mode + 1) % 3
		if e.keycode == KEY_EQUAL: zoom = maxf(zoom - 0.15, 0.6)
		if e.keycode == KEY_MINUS: zoom = minf(zoom + 0.15, 1.8)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(zoom - 0.1, 0.6)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(zoom + 0.1, 1.8)

func screenshot():
	set_physics_process(false)
	menu.visible = "--menu" in OS.get_cmdline_user_args()
	cars[0].node.position = Vector3(-4, 0, 2)
	cars[0].node.rotation.y = 0.35
	cars[1].node.position = Vector3(6, 1.8, -2)
	cars[1].node.rotation.y = PI + 0.4
	ball.position = cars[0].node.position + cars[0].node.basis.x * 2.55 + Vector3(0, 0.85, 0)
	cam_update(10.0)
	cars[0].flame.emitting = true
	cars[1].hp = 40.0
	cam_mode = 2 if "--low" in OS.get_cmdline_user_args() else 1
	carrier = cars[0]
	score_label.text = "RED 0    3:00    0 BLUE"
	for i in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/shot.png")
	get_tree().quit()
