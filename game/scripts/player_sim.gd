class_name PlayerSim
extends RefCounted
## The original 1993 movement and collision, ported routine by routine from fury.exe
## (code segment 01a3; offsets noted below). Positions and speeds are integers in 1/32 pixel.
## Runs at exactly 30 ticks per second. Do not "clean up" the odd steps: they are the game's feel.

const FP := 32
var w: int
var h: int
var solid: PackedByteArray
var x: int
var y: int
var vx := 0
var vy := 0
var on_ground := false
var landed_speed := 0    # for effects only: downward speed on the tick of a landing
var _px := 0             # last probe point
var _py := 0

func setup(mask: PackedByteArray, width: int, height: int, start: Vector2i) -> void:
	solid = mask; w = width; h = height
	x = (start.x + 7) * FP
	y = (start.y + 7) * FP

func center() -> Vector2:
	return Vector2(x, y) / FP

func is_solid(px: int, py: int) -> bool:   # f78e
	if px < 0 or py < 0 or px >= w: return true
	if py >= h: return false
	return solid[py * w + px] != 0

func tick(left: bool, right: bool, jump: bool, fire: bool) -> void:   # 550d
	var ox := x; var oy := y
	landed_speed = 0
	_probe_ground(8)
	_steer(left, right, jump, fire)
	_edge_roll()
	_move()
	_bounds()
	var g := on_ground
	_collide()
	on_ground = g
	if absi((x - ox)) >> 5 >= 15 or absi((y - oy)) >> 5 >= 15:   # 55a5: anti-tunnelling
		x = ox; y = oy

func _probe_ground(dy: int) -> void:   # 5712 / 5733
	on_ground = false
	_px = x >> 5; _py = (y >> 5) + dy
	if is_solid(_px, _py):
		on_ground = true; return
	for i in 14:
		_px += 1
		if is_solid(_px, _py):
			for j in 16:                # resting across a gap narrower than the body
				_px -= 1
				if is_solid(_px, _py):
					on_ground = true; return
			return

func _steer(left: bool, right: bool, jump: bool, fire: bool) -> void:   # 77fe
	if not on_ground: vy += 8
	if not fire:                        # the yellow Tiny stands still to charge a shot
		if right: vx += 9
		if left: vx -= 9
		if jump and on_ground:
			if vy >= 0: vy = -vy
			vy -= 90                    # added to the bounce, so holding jump goes higher
	var f := 95 if on_ground else 98
	vx = vx * f / 100
	vy = vy * f / 100
	if on_ground and vy < 32 and vy > -32: vy = 0
	vy = clampi(vy, -176, 208)
	vx = clampi(vx, -208, 208)

func _edge_roll() -> void:   # 77b1
	var cx := x >> 5; var cy := (y >> 5) + 8
	if not is_solid(cx, cy): return
	if not is_solid(cx + 1, cy): vx += 6
	elif not is_solid(cx - 1, cy): vx -= 6

func _move() -> void:   # 79c6
	var ox := x >> 5; var oy := (y >> 5) + 8
	x += vx; y += vy
	if vy != 0 or not is_solid(ox, oy): return
	var nx := x >> 5; var ny := (y >> 5) + 8
	if is_solid(nx, ny): return
	for i in range(1, 8):               # follow the ground down a slope
		if is_solid(nx, ny + i):
			y += i * FP; return
	oy -= 1
	var dir := -1 if vx > 0 else 1
	for i in range(1, 4):
		if is_solid(ox + dir * i, oy):
			vy = absi(vx); y += vy; return

func _bounds() -> void:   # 6dc3
	if x < 0x100: x = 0x100; vx = absi(vx)
	if y < 0x100: y = 0x100; vy = absi(vy)
	var r := w * FP - 0x100
	if x > r: x = r; vx = -absi(vx)

func _sweep(dx: int, dy: int, n: int) -> int:   # 81ff: penetration depth along a ray from the centre
	_px = x >> 5; _py = y >> 5
	while n >= 1:
		if _py < h and is_solid(_px, _py): return n
		_px += dx; _py += dy; n -= 1
	return 0

func _push_x(k: int) -> void: x = ((x >> 5) + k) * FP + 16
func _push_y(k: int) -> void: y = ((y >> 5) + k) * FP + 16

func _wall_right(n := 8) -> void:
	var k := _sweep(1, 0, n)
	if k: _push_x(-k); vx = -absi(vx) * 80 / 100

func _wall_left(n := 8) -> void:
	var k := _sweep(-1, 0, n)
	if k: _push_x(k); vx = absi(vx) * 80 / 100

func _floor_bounce() -> void: vy = -absi(vy) * 80 / 100

func _collide() -> void:   # 7b50
	if vy > 0: _collide_falling()
	elif vy == 0: _collide_level()
	else: _collide_rising()

func _collide_falling() -> void:   # 7b5a
	for guard in 64:
		_probe_ground(7)
		if on_ground:
			landed_speed = maxi(landed_speed, vy)
			_push_y(-1); _floor_bounce()
			_probe_ground(7)
			while on_ground: _push_y(-1); _probe_ground(7)
			break
		var k := _sweep(0, 1, 8)
		if k == 0: break
		_push_y(-k)
		var hx := _px; var hy := _py
		if not is_solid(hx + 1, hy):
			if not is_solid(hx + 2, hy + 1):      # steep slope down to the right
				vx = vy * 7 / 10 + vx * 7 / 10; vy = 0; continue
		elif not is_solid(hx - 1, hy):
			if not is_solid(hx - 2, hy + 1):      # steep slope down to the left
				vx = -(vy * 7 / 10 + -vx * 7 / 10); vy = 0; continue
		landed_speed = maxi(landed_speed, vy)
		_floor_bounce()
	var k := _sweep(-1, 1, 3)
	if k: _push_x(k); vx = absi(vx) * 80 / 100
	k = _sweep(1, 1, 3)
	if k: _push_x(-k); vx = -absi(vx) * 80 / 100
	_wall_right(); _wall_left()
	k = _sweep(0, -1, 6)
	if k: _push_y(k)

func _collide_level() -> void:   # 7e16
	var skip_left := false; var skip_right := false
	for guard in 64:
		_probe_ground(7)
		if on_ground:
			while on_ground: _push_y(-1); _probe_ground(7)
			_floor_bounce(); break
		var k := _sweep(0, 1, 8)
		if k == 0: break
		_push_y(-k)
		if is_solid(_px - 1, _py - 1): skip_left = true
		if is_solid(_px + 1, _py - 1): skip_right = true; break
	if not skip_right: _wall_right()
	if not skip_left: _wall_left()
	var k := _sweep(-1, -1, 5)
	if k: _push_x(k); _push_y(k); vx = -vx * 80 / 100
	k = _sweep(1, -1, 5)
	if k: _push_x(-k); _push_y(k); vx = -vx * 80 / 100

func _collide_rising() -> void:   # 8029
	for guard in 64:
		var c := _sweep(0, -1, 6)
		if c == 0: break
		_push_y(c); vy = absi(vy) * 80 / 100
	_wall_right(); _wall_left()
	var k := _sweep(-1, -1, 4)
	if k:
		_push_y(k); _push_x(k)
		var t := vx; vx = -vy * 80 / 100; vy = -t * 80 / 100
	k = _sweep(1, -1, 4)
	if k:
		_push_y(k); _push_x(-k)
		var t := vx; vx = vy * 80 / 100; vy = t * 80 / 100
