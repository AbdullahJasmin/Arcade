extends RefCounted
# Minimal QR code encoder: byte mode, error correction L, versions 1-4 (up to 78 characters).

const DATA_WORDS := [0, 19, 34, 55, 80]
const EC_WORDS := [0, 7, 10, 15, 20]

static func gmul(x: int, y: int) -> int:
	var z := 0
	for i in range(7, -1, -1):
		z = (z << 1) ^ ((z >> 7) * 0x11D)
		z ^= ((y >> i) & 1) * x
	return z

static func ec_bytes(data: Array, deg: int) -> Array:
	var div := []
	div.resize(deg)
	div.fill(0)
	div[deg - 1] = 1
	var root := 1
	for i in deg:
		for j in deg:
			div[j] = gmul(div[j], root)
			if j + 1 < deg:
				div[j] ^= div[j + 1]
		root = gmul(root, 2)
	var rem := []
	rem.resize(deg)
	rem.fill(0)
	for b in data:
		var factor: int = b ^ rem.pop_front()
		rem.append(0)
		for i in deg:
			rem[i] ^= gmul(div[i], factor)
	return rem

# Returns an Array of rows (Array of bool), or [] when the text is too long.
static func encode(text: String) -> Array:
	var bytes := text.to_utf8_buffer()
	var v := 1
	while v <= 4 and bytes.size() > DATA_WORDS[v] - 2:
		v += 1
	if v > 4:
		return []
	var bits := []
	var put := func(val: int, n: int):
		for i in range(n - 1, -1, -1):
			bits.append((val >> i) & 1)
	put.call(4, 4)
	put.call(bytes.size(), 8)
	for b in bytes:
		put.call(b, 8)
	var cap: int = DATA_WORDS[v] * 8
	put.call(0, mini(4, cap - bits.size()))
	while bits.size() % 8 != 0:
		bits.append(0)
	var pad := 0xEC
	while bits.size() < cap:
		put.call(pad, 8)
		pad = 0x11 if pad == 0xEC else 0xEC
	var words := []
	for i in range(0, bits.size(), 8):
		var w := 0
		for j in 8:
			w = (w << 1) | bits[i + j]
		words.append(w)
	words.append_array(ec_bytes(words, EC_WORDS[v]))

	var size := 17 + 4 * v
	var m := []
	var fn := []
	for y in size:
		m.append([])
		fn.append([])
		for x in size:
			m[y].append(false)
			fn[y].append(false)
	var set_fn := func(x: int, y: int, dark: bool):
		if x >= 0 and y >= 0 and x < size and y < size:
			m[y][x] = dark
			fn[y][x] = true
	for i in size:
		set_fn.call(6, i, i % 2 == 0)
		set_fn.call(i, 6, i % 2 == 0)
	for c in [[3, 3], [size - 4, 3], [3, size - 4]]:
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var d := maxi(absi(dx), absi(dy))
				set_fn.call(c[0] + dx, c[1] + dy, d != 2 and d != 4)
	if v >= 2:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				set_fn.call(size - 7 + dx, size - 7 + dy, maxi(absi(dx), absi(dy)) != 1)
	# Reserve format areas (written after masking)
	for i in 9:
		set_fn.call(8, i, false)
		set_fn.call(i, 8, false)
	for i in 8:
		set_fn.call(size - 1 - i, 8, false)
		set_fn.call(8, size - 1 - i, false)
	set_fn.call(8, size - 8, true)
	# Place data bits in the zigzag order
	var i := 0
	var right := size - 1
	while right >= 1:
		if right == 6:
			right = 5
		for vert in size:
			for j in 2:
				var x := right - j
				var y := size - 1 - vert if ((right + 1) & 2) == 0 else vert
				if not fn[y][x] and i < words.size() * 8:
					m[y][x] = ((words[i >> 3] >> (7 - (i & 7))) & 1) == 1
					i += 1
		right -= 2
	# Mask 0, then format bits
	for y in size:
		for x in size:
			if not fn[y][x] and (x + y) % 2 == 0:
				m[y][x] = not m[y][x]
	var fdata := (1 << 3) | 0   # error correction L, mask 0
	var rem := fdata
	for k in 10:
		rem = (rem << 1) ^ ((rem >> 9) * 0x537)
	var fbits := ((fdata << 10) | rem) ^ 0x5412
	var bit := func(k: int) -> bool: return ((fbits >> k) & 1) == 1
	for k in 6:
		m[k][8] = bit.call(k)
	m[7][8] = bit.call(6)
	m[8][8] = bit.call(7)
	m[8][7] = bit.call(8)
	for k in range(9, 15):
		m[8][14 - k] = bit.call(k)
	for k in 8:
		m[8][size - 1 - k] = bit.call(k)
	for k in range(8, 15):
		m[size - 15 + k][8] = bit.call(k)
	m[size - 8][8] = true
	return m

static func texture(text: String, scale := 8) -> ImageTexture:
	var m := encode(text)
	if m.is_empty():
		return null
	var n := m.size() + 8
	var img := Image.create(n * scale, n * scale, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for y in m.size():
		for x in m.size():
			if m[y][x]:
				img.fill_rect(Rect2i((x + 4) * scale, (y + 4) * scale, scale, scale), Color.BLACK)
	return ImageTexture.create_from_image(img)
