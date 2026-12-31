class_name GameSim
extends RefCounted
## The rules of the 1993 game, ported routine by routine from fury.exe (code segment 01a3).
## The hex number beside a function is where it came from. tools/verify/original_game.py runs
## the original machine code on the same inputs so the two can be compared tick by tick.
##
## 30 ticks per second. Positions and speeds of the player are in 1/32 pixel.
## Do not "clean up" odd-looking steps: they are the game's feel.
##
## Anything that touches the player is judged against the picture itself: the original looked at the
## colours it had just drawn. "Stamps" below are the sprites that are part of that picture right now.

signal event(kind: String, at: Vector2, amount: int)   # for sounds and effects only

enum { YELLOW = 1, RED, GREEN, BLUE }
enum { ALIVE, HIT, TELEPORT, DROWNED, FELL, TIME_UP, WON, SWITCHING }

class Sprite:
	var d: LevelData.Body
	var i: int
	var active: int              # 0 off, 1 on, 2 finished, 4 travelling through a teleport, 10 just hit
	var x: int; var y: int
	var px: int; var py: int     # position on the previous tick
	var x4: int; var y4: int     # position x4, for curved movement
	var y32: int; var vy: int    # falling
	var state: int; var frame: int
	var next: int                # state asked for by a trigger, or -1
	var strength: int
	var move_t: int; var anim_t: int; var loops: int; var fire_t: int
	var shown: Rect2i            # the picture drawn this tick (size 0 = none)
	func st() -> LevelData.State: return d.states[state]
	func box() -> Vector2i:      # width-1, height-1
		return d.states[state].frames[0].size - Vector2i.ONE
	func has_box() -> bool: return d.states[state].frames[0].size.y != 0

class Stamp:
	var s: Sprite; var r: Rect2i; var from: Vector2i; var masked: bool; var flash: bool

class Knot:                      # a corner the rope is bent round
	var x := 0; var y := 0; var angle := 0; var turn := 0; var length := 0

var lv: LevelData
var W: int; var H: int
var bg: PackedByteArray          # the scenery as colour numbers
var tiles: PackedByteArray
var decor: PackedByteArray       # tile sheet, 320 wide
var sheet: PackedByteArray       # sprite sheet, 320 wide
var sheet_h: int

# input for this tick
var left := false; var right := false; var up := false; var down := false; var fire := false
var cam := Rect2i(0, 0, 320, 200)  # what the player can see; shots die outside it

# player
var state := ALIVE
var state_t := 0
var form := YELLOW
var allowed := [0, 0, 0, 0, 0]
var facing := 1
var x := 0; var y := 0; var vx := 0; var vy := 0
var on_ground := false
var swim := 0                    # 0 dry, 1 floating at the surface, 2 under, 3 deep
var climb := 0                   # -1 / 1 climbing out of water
var climb_t := 0
var cx := 0; var cy := 0         # whole-pixel centre as of the end of the last tick
var charge := 0; var latch := false
var riding := false; var in_current := false; var bounced := false
var landed_speed := 0
var _x0 := 0; var _y0 := 0
var _qx := 0; var _qy := 0       # last probed point

# rope
var rope := 0                    # 0 none, 1-2 attached, 3 letting go
var hook := false                # holding a crate instead of hanging
var ax := 0; var ay := 0         # where it is attached
var length := 0; var want_length := 0
var angle := 0; var want_angle := 0; var last_angle := 0
var spin := 0; var pull := 0     # angular speed and acceleration
var turned := 0; var knots: Array[Knot] = []; var bends := 0
var _hit_x := 0; var _hit_y := 0
var _rx := 0; var _ry := 0; var _stuck := false; var _first_carrier: Sprite = null
var _wrap_ok := 0; var _last_turn := 0; var _doubt := 0
var _ox := 0; var _oy := 0; var _squeezed := false

# world
var sprites: Array[Sprite] = []
var stamps: Array[Stamp] = []
var water: Array = []; var water_top: Array[int] = []; var budget: Array[int] = []
var current_on: Array[bool] = []
var shots: Array[Dictionary] = []      # fireballs: x, y, v, power
var darts: Array[Dictionary] = []      # things thrown by enemies
var bubbles: Array[Dictionary] = []    # the blue Tiny's shots
var time_left := 0
var _picked: Array[Vector2i] = []    # tiles where something was just collected
var switch_ready := false
var can_switch := true            # off only while being compared with the original
var _tri := 0
var _gate := -1; var _gate_x := 0; var _gate_y := 0
var _tp_t := 0; var _tp_s: Sprite = null; var _tp_to := Vector2i.ZERO; var tp_from := Vector2i.ZERO
var _to := Vector2i.ZERO
var _bub_t := 0; var _bub_i := 0

static var _sin: PackedInt32Array
static var _cos: PackedInt32Array

const DIRS := [4,0,4,-1,3,-2,3,-3,2,-3,1,-4,0,-4,-1,-4,-2,-3,-3,-3,-3,-2,-4,-1,-4,0,-4,1,-3,2,-3,3,-2,3,-1,4,0,4,1,4,2,3,3,3,3,2,4,1,
	8,0,4,-2,6,-4,6,-6,4,-6,2,-8,0,-8,-2,-8,-4,-6,-6,-6,-6,-4,-8,-2,-8,0,-8,2,-6,4,-6,6,-4,6,-2,8,0,8,2,8,4,6,6,6,6,4,8,2,
	12,0,12,-3,9,-6,9,-9,6,-9,3,-12,0,-12,-3,-12,-6,-9,-9,-9,-9,-6,-12,-3,-12,0,-12,3,-9,6,-9,9,-6,9,-3,12,0,12,3,12,6,9,9,9,9,6,12,3]
const JITTER := [-4,2,4,3,3,-5,0,-1,-4,5,2,0,5,-2,5,5,0,1,2,2,3,2,-1,-2,-4,3,0,-1,-5,3,0,1,3,2,-3,0,-4,0,-5,-2]

static func s16(v: int) -> int:
	v &= 0xffff
	return v - 0x10000 if v > 0x7fff else v

func setup(level: LevelData, start_form: int) -> void:
	lv = level; W = lv.w * 16; H = lv.h * 16
	if _sin.is_empty():
		var t := FileAccess.get_file_as_bytes("res://data/trig.bin")
		for i in 720: _sin.append(t.decode_s16(i * 2)); _cos.append(t.decode_s16(1440 + i * 2))
	decor = FileAccess.get_file_as_bytes("res://data/decor%02d.bin" % lv.decor)
	sheet = FileAccess.get_file_as_bytes("res://data/spr%02d%s.bin" % [lv.decor, lv.sheet])
	sheet_h = sheet.size() / 320
	tiles = lv.tiles.duplicate(); bg.resize(W * H)
	for ty in lv.h:
		for tx in lv.w: _draw_tile(tx, ty)
	allowed = lv.allowed.duplicate(); form = start_form
	if not allowed[form]:                                     # ee36
		for f in [YELLOW, RED, GREEN, BLUE]:
			if allowed[f]: form = f; break
	place((lv.start.x + 15) * 32, (lv.start.y + 15) * 32)
	time_left = lv.time; water = lv.water.duplicate(true)
	for i in 10: budget.append(0); water_top.append(0)
	for c: Array in lv.currents: current_on.append(not c.is_empty() and not (int(c[4]) & 0x8000))
	for i in 10:
		var s := Sprite.new(); s.d = lv.bodies[i]; s.i = i; _reset_sprite(s)
		s.active = s.d.starts_active; sprites.append(s)
	for i in 52: knots.append(Knot.new())
	_find_water()

func place(nx: int, ny: int) -> void:
	x = nx; y = ny; _x0 = x; _y0 = y; vx = 0; vy = 0; on_ground = false; _mark()

func center() -> Vector2: return Vector2(x, y) / 32.0
func dead() -> bool: return state == HIT or state == DROWNED or state == FELL or state == TIME_UP
func playing() -> bool: return state == ALIVE

func _say(kind: String, at: Vector2, amount := 0) -> void: event.emit(kind, at, amount)

# ---------------------------------------------------------------- the picture

func _tile(tx: int, ty: int) -> int: return (ty * LevelData.COLS + tx) * 2

func _draw_tile(tx: int, ty: int) -> void:
	var t := _tile(tx, ty); var sx := tiles[t] * 16; var sy := tiles[t + 1] * 16
	for r in 16:
		var o := (ty * 16 + r) * W + tx * 16; var q := (sy + r) * 320 + sx
		for c in 16: bg[o + c] = decor[q + c] if q + c < decor.size() else 0

func _set_tile(tx: int, ty: int, col: int, row: int) -> void:
	var t := _tile(tx, ty); tiles[t] = col; tiles[t + 1] = row; _draw_tile(tx, ty)

func _colour(px: int, py: int) -> int:
	var c := bg[py * W + px]
	for s in stamps:
		if s.r.has_point(Vector2i(px, py)):
			var q := (s.from.y + py - s.r.position.y) * 320 + s.from.x + px - s.r.position.x
			if not s.masked: c = sheet[q]
			else:
				var m := sheet[q + s.r.size.y * 320]
				c = (c & ~m) | (m if s.flash else sheet[q])
	return c

func is_solid(px: int, py: int) -> bool:   # f78e
	if px < 0 or py < 0 or px >= W: return true
	if py >= H: return false
	var t := ((py >> 4) * LevelData.COLS + (px >> 4)) * 2
	var col := tiles[t]; var row := tiles[t + 1]
	if _never_solid(col, row): return false
	var c := _colour(px, py)
	return c == 0 or c >= lv.solid_index

static func _never_solid(col: int, row: int) -> bool:
	if row == 3: return col <= 4
	if col == 0: return row != 0 and row <= 6
	return col == 1 and row >= 4 and row <= 6

func _stamp(s: Sprite) -> void:   # d6d7, d83f
	s.shown = s.st().frames[s.frame]
	var p := Stamp.new(); p.s = s; p.from = s.shown.position; p.masked = s.d.mask != 0
	p.flash = p.masked and s.active == 10
	p.r = Rect2i(s.x, s.y, s.shown.size.x, s.shown.size.y)
	stamps.append(p)
	if s.active == 10 and p.masked: s.active = 1

func _draw_sprites(front: bool) -> void:   # d546; d5a9 when front
	for pass_i in (2 if front else 1):
		for s in sprites:
			if s.active != 1 and s.active != 10: continue
			if s.st().frames[s.frame].size.y == 0: continue
			if front:
				if (s.d.kills != 0) != (pass_i == 1): continue
				if s.st().gravity != 2 and s.d.layer != 1: continue
			elif s.d.layer != 0 or s.st().gravity == 2: continue
			_drop_old_stamp(s); _stamp(s)

func _drop_old_stamp(s: Sprite) -> void:
	if s.d.redraw != 0: return
	for i in stamps.size():
		if stamps[i].s == s: stamps.remove_at(i); return

func water_at(px: int, py: int) -> int:   # 490f: index of the water area, or -1
	for i in 10:
		var z: Array = water[i]
		if not z.is_empty() and px <= z[2] and px >= z[0] and py <= z[3] and py >= z[1]: return i
	return -1

# ---------------------------------------------------------------- one tick, in the original's order (060d)

func tick() -> void:
	landed_speed = 0; state_t += 1
	if rope == 1: rope = 2                                    # d2a2
	elif rope == 3: rope = 0; hook = false; bends = 0
	_clear_picked()
	_end_of_last_frame()
	_move_sprites()
	_move_teleported()
	_move_darts()
	_move_water()
	if state == ALIVE or state == SWITCHING or state == TELEPORT:
		time_left -= 1
		if time_left <= 0 and state == ALIVE: _die(TIME_UP)
	_draw_sprites(false)
	if state == ALIVE: _tick_player()
	_switch_form()
	_ring()
	_teleporting()
	_squash()
	_draw_sprites(true)
	_move_shots()
	_move_bubbles()
	_touch()
	_after_rope()

func _end_of_last_frame() -> void:   # d93f
	var keep: Array[Stamp] = []
	for p in stamps:
		if p.s.d.redraw == 0 and p.s.active != 0: keep.append(p)
	stamps = keep
	for s in sprites:
		if s.active == 0 or s.d.redraw == 0: continue
		s.px = s.x; s.py = s.y
		if s.active == 2: s.active = 0; s.state = 0
		s.shown = Rect2i()

func _die(how: int) -> void:
	if state != ALIVE and state != SWITCHING: return
	state = how; state_t = 0; if rope or hook: rope = 3
	_say("death", center())

# ---------------------------------------------------------------- player

func _tick_player() -> void:   # 550d
	if climb == 0:
		if left != right: facing = -1 if left else 1
		_try_climb()
		_eat()
		_pick_up()
		_charge()
		_ride()
		_carry_rope()
		_probe_ground(8)
		_steer()
		_bounce_pad()
		_edge_roll()
		_swim()
		_pendulum()
		_move()
		_rope_position()
		_bounds()
		var g := on_ground
		_collide()
		on_ground = g
		_hook_limit()
		_rope_blocked()
		_check_carrier()
		if absi(x - _x0) >> 5 >= 15: x = _x0; y = _y0       # 55a5: never move more than a tile at once
		if absi(y - _y0) >> 5 >= 15: x = _x0; y = _y0
		_x0 = x; _y0 = y
		_mark()
	if climb != 0: _climb()

func _mark() -> void: cx = x >> 5; cy = y >> 5   # 82f9

func _probe_ground(dy: int) -> void:   # 5712 / 5733
	on_ground = false
	_qx = (x & 0xffff) >> 5; _qy = ((y & 0xffff) >> 5) + dy     # the original's numbers wrap: above the top edge nothing is solid
	if is_solid(_qx, _qy): on_ground = true; return
	for i in 15:
		_qx += 1
		if is_solid(_qx, _qy):
			for j in 16:                # resting across a gap narrower than the body
				_qx -= 1
				if is_solid(_qx, _qy): on_ground = true; return
			return

func _steer() -> void:   # 77fe
	if on_ground: bounced = false
	if swim: return
	if not on_ground: vy += 8
	if menu == 0 and (form != YELLOW or not fire):      # the yellow Tiny stands still to charge a shot
		if right: vx += 9
		if left: vx -= 9
		if rope == 0 and not hook and up and on_ground:
			if vy >= 0: vy = -vy
			vy -= 90                    # added to the bounce, so holding jump goes higher
	var f := 95 if on_ground else 98
	vx = vx * f / 100
	vy = vy * f / 100
	spin = spin * f / 100
	if on_ground and not in_current and vy < 32 and vy > -32: vy = 0
	if not bounced: vy = clampi(vy, -176, 208)
	vx = clampi(vx, -208, 208)
	if rope == 0: return
	want_length = length
	_reel()

func _reel() -> void:   # 797c
	if up and length > 10: want_length -= 1
	if swim == 0 and down and knots[0].length < 100: want_length += 1

func _bounce_pad() -> void:   # 71ec
	var px := x >> 5; var py := (y >> 5) + 9
	for s in sprites:
		if s.active < 1 or s.active > 3 or s.d.kills or s.d.layer or not _inside(s, px, py, s.x, s.y): continue
		if s.st().bounce == 0: continue
		vy = -300 - (90 if up else 0); bounced = true
		_say("bounce", center()); return

func _edge_roll() -> void:   # 77b1
	if swim: return
	var px := x >> 5; var py := (y >> 5) + 8
	if not is_solid(px, py): return
	if not is_solid(px + 1, py): vx += 6
	elif not is_solid(px - 1, py): vx -= 6

func _move() -> void:   # 79c6
	var ox := x >> 5; var oy := (y >> 5) + 8
	x += vx; y += vy
	spin = s16(spin + pull); want_angle = s16(angle + spin)
	if vy != 0 or not is_solid(ox, oy): return
	var nx := x >> 5; var ny := (y >> 5) + 8
	if is_solid(nx, ny): return
	for i in range(1, 8):               # follow the ground down a slope
		if is_solid(nx, ny + i): y += i * 32; return
	oy -= 1
	var dir := -1 if vx > 0 else 1
	for i in range(1, 4):
		if is_solid(ox + dir * i, oy): vy = absi(vx); y += vy; return

func _bounds() -> void:   # 6dc3
	if x < 0x100: x = 0x100; vx = absi(vx)
	if y < 0x100: y = 0x100; vy = absi(vy)
	var r := W * 32 - 0x100
	if x > r: x = r; vx = -absi(vx)

func _sweep(dx: int, dy: int, n: int) -> int:   # 81ff: penetration depth along a ray from the centre
	_qx = (x & 0xffff) >> 5; _qy = (y & 0xffff) >> 5
	while n >= 1:
		if _qy < H and is_solid(_qx, _qy) and not _behind_enemy(_qx, _qy): return n
		_qx += dx; _qy += dy; n -= 1
	return 0

func _behind_enemy(px: int, py: int) -> bool:   # 75eb
	for s in sprites:
		if s.active >= 1 and s.active < 4 and s.d.kills and s.d.layer == 1 and _inside(s, px, py, s.x, s.y): return true
	return false

func _push_x(k: int) -> void: x = ((x >> 5) + k) * 32 + 16
func _push_y(k: int) -> void: y = ((y >> 5) + k) * 32 + 16

func _wall_right() -> void:
	var k := _sweep(1, 0, 8)
	if k: _push_x(-k); vx = -absi(vx) * 80 / 100

func _wall_left() -> void:
	var k := _sweep(-1, 0, 8)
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
		var hx := _qx; var hy := _qy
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
	k = _sweep(0, -1, 8 if swim else 6)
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
		if is_solid(_qx - 1, _qy - 1): skip_left = true
		if is_solid(_qx + 1, _qy - 1): skip_right = true; break
	if not skip_right: _wall_right()
	if not skip_left: _wall_left()
	var k := _sweep(-1, -1, 5)
	if k: _push_x(k); _push_y(k); vx = -vx * 80 / 100
	k = _sweep(1, -1, 5)
	if k: _push_x(-k); _push_y(k); vx = -vx * 80 / 100

func _collide_rising() -> void:   # 8029
	for guard in 64:
		var c := _sweep(0, -1, 8 if swim else 6)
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

# ---------------------------------------------------------------- abilities

func _eat() -> void:   # 5a36: the red Tiny bites the block beside or below it
	if form != RED or not allowed[RED]: return
	if not fire: latch = false; return
	if latch: return
	latch = true
	var px := x >> 5; var py := y >> 5
	if left: px = maxi(px - 15, 0)
	elif right: px = mini(px + 15, W - 1)
	else: py = mini(py + 15, H - 1)
	var tx := px >> 4; var ty := py >> 4; var t := _tile(tx, ty)
	var bitten := tiles[t + 1] < 3 and tiles[t] != 0
	if bitten:
		if tiles[t + 1] == 2: _set_tile(tx, ty, 0, 0)
		else: _set_tile(tx, ty, tiles[t], tiles[t + 1] + 1)
	_say("eat", Vector2(tx * 16 + 8, ty * 16 + 8), 1 if bitten else 0)

func _pick_up() -> void:   # 5d78: tiles under the corners of a 15 px box
	var px := x >> 5; var py := y >> 5
	for c: Vector2i in [Vector2i(-7, -7), Vector2i(7, -7), Vector2i(7, 7), Vector2i(-7, 7)]:
		var tx := (px + c.x) >> 4; var ty := (py + c.y) >> 4
		if tx < 0 or ty < 0 or tx >= lv.w or ty >= lv.h: continue
		var t := _tile(tx, ty)
		if tiles[t] != 0 or tiles[t + 1] < 1 or tiles[t + 1] > 3: continue
		var kind := tiles[t + 1]
		_set_tile(tx, ty, 0, 4); _picked.append(Vector2i(tx, ty))
		if kind == 3: time_left += 900
		_say(["", "coin", "life", "time"][kind], Vector2(tx * 16 + 8, ty * 16 + 8), ty * LevelData.COLS + tx)

func _clear_picked() -> void:   # 0adc: the sparkle, during which nothing on that tile is solid
	if time_left & 3: return
	for i in range(_picked.size() - 1, -1, -1):
		var p := _picked[i]; var row := tiles[_tile(p.x, p.y) + 1] + 1
		_set_tile(p.x, p.y, 0, row if row < 7 else 0)
		if row >= 7: _picked.remove_at(i)

func _charge() -> void:   # 59b5: hold to charge, let go to shoot
	if form != YELLOW or not allowed[YELLOW]: return
	if fire:
		if not latch: latch = true; charge = 0; _say("charge", center())
		else: charge = mini(charge + 1, 12)
	elif latch:
		latch = false
		if shots.size() < 4:                              # 2428
			shots.append({ "x": (x >> 5) - (16 if facing < 0 else 0), "y": y >> 5, "v": 7 * facing, "power": charge, "gone": false })
			_say("shoot", center(), charge)

func _move_shots() -> void:   # 2481
	for i in range(shots.size() - 1, -1, -1):
		if shots[i].gone: shots.remove_at(i)
	for b in shots:
		b.x += b.v
		var hit: Sprite = null
		for s in sprites:
			if s.active != 1 or s.d.strength == 0: continue
			var z := s.box()
			if b.x >= s.x - 16 and b.y >= s.y - 7 and b.x <= s.x + z.x and b.y <= s.y + z.y: hit = s; break
		if hit:
			b.gone = true
			_hurt(hit, b.power)
			continue
		var lo := maxi(cam.position.x - 16, 0); var hi := mini(lo + cam.size.x + 16, W - 16)
		if b.x < lo or b.x > hi: b.gone = true
		elif is_solid(b.x + 4, b.y + 3): b.gone = true; _say("puff", Vector2(b.x + 4, b.y + 3))
		elif water_at(b.x + 4, b.y + 3) >= 0: b.gone = true
		elif is_solid(b.x + 8, b.y + 4) or is_solid(b.x + 12, b.y + 3): b.gone = true; _say("puff", Vector2(b.x + 8, b.y + 3))

func _hurt(s: Sprite, power: int) -> void:
	if s.d.mask: s.active = 10
	_say("hurt", Vector2(s.x, s.y) + Vector2(s.box()) / 2, s.i)
	s.strength -= power
	if s.strength <= 0:
		s.active = 2
		_say("blast", Vector2(s.x, s.y) + Vector2(s.box()) / 2, s.d.blast)

func _move_bubbles() -> void:   # 45c8: the blue Tiny's underwater shots
	if not fire: _bub_t = 0
	elif form == BLUE and allowed[BLUE] and swim >= 2 and state == ALIVE and bubbles.size() < 20:
		if _bub_t == 0:
			_say("bubbles", center())
			_bub_t = 5 + ((x + y + time_left) & 3)
		_bub_t -= 1
		var dx := (1 if right else 0) - (1 if left else 0); var dy := (1 if down else 0) - (1 if up else 0)
		var v := Vector2i(dx * (15 if dy else 25), dy * (15 if dx else 17))
		if _bub_i >= JITTER.size(): _bub_i = 0
		v += Vector2i(JITTER[_bub_i], JITTER[_bub_i + 1]); _bub_i += 2
		bubbles.append({ "x2": cx * 2 - 2, "y2": cy * 2 - 2, "vx": v.x, "vy": v.y, "x": cx, "y": cy, "gone": false })
	for b in bubbles:
		b.vy -= 1; b.vx -= signi(b.vx)
		b.x2 += b.vx; b.x = b.x2 >> 1
		b.y2 += b.vy; b.y = b.y2 >> 1
		var hit: Sprite = null
		for s in sprites:
			if s.d.strength == 0 or s.active < 1 or s.active > 3: continue
			var z := s.box()
			if b.x >= s.x - 3 and b.y >= s.y - 3 and b.x <= s.x + z.x and b.y <= s.y + z.y: hit = s; break
		if hit: _hurt(hit, 1); b.gone = true
		elif is_solid(b.x + 1, b.y + 1) or water_at(b.x + 1, b.y + 1) < 0: b.gone = true
	for i in range(bubbles.size() - 1, -1, -1):
		if bubbles[i].gone: bubbles.remove_at(i)

# Changing Furry: stand still and press down. The Furry flies apart into 177 pieces that circle on the spot;
# left and right pick another colour, any other key brings the pieces back together.
const BURST := [3, 0, 2, 1, 1, 2, 0, 3, 1, 2, 2, 1, 3, 0, 2, -1, 1, -2, 0, -3, -1, -2, -2, -1,
	-3, 0, -2, 1, -1, 2, 0, 3, -1, 2, -2, 1, -3, 0, -2, -1, -1, -2, 0, -3, 1, -2, 2, -1]     # d2a3
var menu := 0                    # 1875: 0 closed, 1 opening, 2 choosing, 3 closing, 4 and 5 left or right still held
var ring_phase := 0              # 1871: 0 flying out, 1 circling, 2 told to come back, 3 flying back
var ring_t := 0                  # 1873
var ring := PackedVector2Array() # how far each piece has moved; piece n uses entry n % 24

func _switch_form() -> void:   # 5f5a
	if menu == 0:
		if not can_switch or state != ALIVE or not down or fire or vx or vy or not on_ground or rope or hook or swim or climb: return
		var n := 0; for f in range(1, 5): n += allowed[f]
		if n == 0 or (n == 1 and allowed[form]): return
		if water_at(cx - 1, cy + 8) >= 0 and (lv.water_colour == 0 or lv.solid_index <= lv.water_colour): return
		menu = 1; state = SWITCHING; state_t = 0; ring_phase = 0; ring_t = 0
		ring = PackedVector2Array(); ring.resize(24); _say("switching", center())
	if menu == 1:
		if down: return
		menu = 2
	if menu == 2:
		if left or right:
			for n in 4:
				form = posmod(form - 1 + (-1 if left else 1), 4) + 1
				if allowed[form]: break
			menu = 4 if left else 5; _say("switch", center(), form)
		elif ring_phase == 1 and (down or up or fire): menu = 3; ring_phase = 2
		else: return
	if menu == 3 and not down: menu = 0
	elif menu == 4 and not left: menu = 2
	elif menu == 5 and not right: menu = 2

func _ring() -> void:   # 4a88: the pieces
	if state != SWITCHING: return
	if ring_phase == 3 and ring_t == 23: state = ALIVE; state_t = 0; return
	var i := ring_t; var twice := ring_phase == 0 or ring_phase == 3; ring_t += 1
	if ring_phase == 0 and ring_t == 12: ring_phase = 1; twice = false
	elif ring_t == 24: ring_t = 0
	if ring_phase == 2 and ring_t == 12: ring_phase = 3; twice = true; _say("switched", center(), form)
	for n in 24:
		var k := (n + i) % 24 * 2; ring[n] += Vector2(BURST[k], BURST[k + 1]) * (2 if twice else 1)

# ---------------------------------------------------------------- water

func _swim() -> void:   # b890
	var px := cx - 1; var py := cy - 2
	var i := water_at(px, py)
	if i < 0: swim = 0; return
	var was := swim
	if py == water[i][1] and water_at(px, py - 1) < 0: swim = 1
	else: swim = 3 if water_at(px, py - 2) >= 0 else 2
	if was == 0 and vy >= 64: _say("splash", Vector2(cx, water[i][1]), vy)
	if swim != 1: vy -= 3
	if form != YELLOW or not fire:
		if right: vx += 9
		if left: vx -= 9
		if swim != 1 and up: vy -= 8
		if form == BLUE and allowed[BLUE] and down: vy += 8       # only the blue Tiny can dive
	vx = vx * 80 / 100; vy = vy * 80 / 100
	_reel()

func _try_climb() -> void:   # 582f: out of the water over a low bank
	if swim != 1: return
	var dir := 0
	if vx < 0:
		if left: dir = -1
	elif right: dir = 1
	if dir == 0: return
	var px := x >> 5; var py := (y >> 5) - 2
	for k in range(8, 13):
		if not is_solid(px + dir * k, py) or is_solid(px + dir * k, py - 1): return
	climb = dir; climb_t = 0

func _climb() -> void:   # 83ee, 846a
	climb_t += 1
	if climb_t < 8: cx += climb; cy -= 1
	elif climb_t == 12:
		vx = 32 * climb; vy = 0; cy -= 3
		x = (cx - 1) * 32; y = (cy - 1) * 32
		swim = 0; on_ground = true; climb = 0

func climb_offset() -> Vector2:     # where to draw the player while climbing
	return Vector2(cx, cy) - center() if climb else Vector2.ZERO

func _find_water() -> void:   # 0dd9: the top of each pool is where its colour starts
	for i in 10:
		var z: Array = water[i]
		if z.is_empty(): continue
		water_top[i] = z[1]
		var px: int = z[0]; var py: int = z[1]
		while true:
			var ok := true
			for k in 11:
				if px + k >= W or py >= H or bg[py * W + px + k] != lv.water_colour: ok = false; break
			if ok: break
			px += 1
			if px > z[2]:
				px = z[0]; py += 1
				if py > z[3]: break
		z[1] = py

func _move_water() -> void:   # 0f28: water drains and fills by volume, row by row
	for i in 10:
		var z: Array = water[i]
		if z.is_empty() or budget[i] == 0: continue
		var drain := budget[i] > 0
		if drain and z[1] > z[3]: budget[i] = 0; continue
		if not drain and z[1] <= water_top[i]: budget[i] = 0; continue
		var row: int = z[1] if drain else z[1] - 1
		var from := lv.water_colour if drain else lv.air_colour
		var to := lv.air_colour if drain else lv.water_colour
		var n := 0
		for px in range(z[0], z[2]):
			if px < W and row < H and bg[row * W + px] == from: n += 1
		if n > absi(budget[i]): continue
		budget[i] -= n if drain else -n
		for px in range(z[0], mini(z[2] + 1, W)):
			if row < H and bg[row * W + px] == from: bg[row * W + px] = to
		z[1] += 1 if drain else -1

# ---------------------------------------------------------------- standing on, being hit by, and touching things

func _inside(s: Sprite, px: int, py: int, sx: int, sy: int) -> bool:
	if not s.has_box(): return false
	var z := s.box()
	return px >= sx and py >= sy and px <= sx + z.x and py <= sy + z.y

func _platform_at(px: int, py: int) -> Sprite:   # 757b: uses the previous tick's position
	for s in sprites:
		if s.active >= 1 and s.active < 4 and not s.d.kills and s.d.layer == 0 and _inside(s, px, py, s.px, s.py): return s
	return null

func _ride() -> void:   # 73cf
	riding = false
	var px := x >> 5; var py := y >> 5
	for k in range(8, 20):
		var s := _platform_at(px, py + k)
		if s == null: continue
		if s.st().speed == 0: return
		riding = true
		var dy := s.y - s.py
		if k == 8:
			x += (s.x - s.px) * 32; y += dy * 32
			if dy < 0: _let_go()
		elif k < 14: y += dy * 32
		else: y += dy * 16
		return

func _squash() -> void:   # 643f: a moving block that pushes the player into something
	if state != ALIVE: return
	var px := x >> 5; var py := y >> 5
	for q: Array in [[0, -7, 0, 1, 8], [0, 9, 0, -1, 6], [9, 0, -1, 0, 8], [-9, 0, 1, 0, 8]]:
		var s: Sprite = null
		for o in sprites:
			if o.active >= 1 and o.active < 4 and _inside(o, px + q[0], py + q[1], o.x, o.y): s = o; break
		if s == null or s.d.layer: continue
		if (s.x - s.px) * q[2] <= 0 and (s.y - s.py) * q[3] <= 0: continue
		if _sweep(q[2], q[3], q[4]): _die(HIT); return

func _touch() -> void:   # 65f8
	in_current = false
	if state == TELEPORT and state_t >= 65: _currents(cx - 8, cy - 8)
	if state != ALIVE and state != SWITCHING: return       # changing Furry doesn't protect
	if (y >> 5) - 7 >= H: _die(FELL); return
	var bx := cx - 8; var by := cy - 8
	for z: Array in lv.drown:
		if bx <= z[2] and bx + 15 >= z[0] and by <= z[3] and by + 15 >= z[1]: _die(DROWNED); return
	for z: Array in lv.danger:
		if bx <= z[2] and bx + 15 >= z[0] and by <= z[3] and by + 15 >= z[1]: _die(HIT); return
	for d in darts:
		if d.gone: continue
		var dx: int = (d.x >> 2) + 3; var dy: int = (d.y >> 2) + 3
		if dx >= bx and dx - 18 <= bx and dy >= by and dy - 18 <= by: d.gone = true; _die(HIT); break
	if state == ALIVE or state == SWITCHING:
		var bit: int = [0, 2, 8, 4, 1][form]
		for s in sprites:
			if s.active < 1 or s.active > 3 or not (s.d.kills & bit) or s.shown.size.y == 0 or not s.has_box(): continue
			var z := s.box()
			if bx + 15 < s.x or by + 15 < s.y or bx > s.x + z.x or by > s.y + z.y: continue
			if is_solid(bx, by + 8) or is_solid(bx + 15, by + 8) or is_solid(bx + 8, by + 15) or is_solid(bx + 8, by): _die(HIT); break
	if state != ALIVE: return
	for e: Array in lv.exits:
		if e[2] >= 0 and bx <= e[0] and bx + 15 >= e[0] and by <= e[1] and by + 15 >= e[1]:
			state = WON; state_t = 0; vx = 0; if rope or hook: rope = 3
			_say("exit", center(), e[2] + 1); return
	for t: Array in lv.teleports:
		if bx <= t[0] and bx + 15 >= t[0] and by <= t[1] and by + 15 >= t[1]:
			state = TELEPORT; state_t = 0; _to = Vector2i(t[2] - 8, t[3] - 8); tp_from = Vector2i(cx, cy)
			vx = 0; vy = 0; if rope or hook: rope = 3
			_say("teleport", center()); return
	_currents(bx, by)
	_gates(bx, by)

func _currents(bx: int, by: int) -> void:   # wind and water that push
	for i in 5:
		if not current_on[i]: continue
		var c: Array = lv.currents[i]
		if bx > c[2] or bx + 15 < c[0] or by > c[3] or by + 15 < c[1]: continue
		in_current = true
		var f := 12 if c[4] & 4 else 6
		match int(c[4]) & 3:
			0: vy += f
			1: vx += f
			2: vy -= f
			3: vx -= f

func _gates(bx: int, by: int) -> void:   # 6ace: walking through a gate gives or takes away a Tiny
	if _gate < 0:
		for i in 20:
			var z: Array = lv.gates[i]
			if not z.is_empty() and bx <= z[2] and bx + 15 >= z[0] and by <= z[3] and by + 15 >= z[1]: _gate = i; return
		_gate_x = bx; _gate_y = by; return
	var g: Array = lv.gates[_gate]; var through := false
	if bx > g[2]: through = _gate_x + 15 < g[0]
	elif bx + 15 < g[0]: through = _gate_x > g[2]
	elif by > g[3]: through = _gate_y + 15 < g[1]
	elif by + 15 < g[1]: through = _gate_y > g[3]
	else: return
	var f: int = [RED, GREEN, YELLOW, BLUE][_gate / 5]
	_gate = -1
	if not through: return
	allowed[f] = 1 - allowed[f]; _gate_x = bx; _gate_y = by
	_say("gate", center(), f)

func _teleporting() -> void:   # 4db9
	if state != TELEPORT: return
	if state_t == 65:
		place((_to.x + 7) * 32, (_to.y + 7) * 32); cx = _to.x; cy = _to.y
	elif state_t >= 66: state = ALIVE; state_t = 0

# ---------------------------------------------------------------- sprites: enemies, lifts, crates, scenery

func _reset_sprite(s: Sprite) -> void:   # 4196
	s.state = 0; s.frame = 0; s.next = -1; s.vy = 0; s.strength = s.d.strength
	s.move_t = 5; s.anim_t = 5; s.loops = 0; s.shown = Rect2i()
	_put(s, s.d.states[0].x, s.d.states[0].y); s.px = s.x; s.py = s.y

func _put(s: Sprite, nx: int, ny: int) -> void:
	s.x = nx; s.y = ny; s.x4 = nx * 4; s.y4 = ny * 4; s.y32 = ny * 32

func _wake(s: Sprite) -> void: _reset_sprite(s); s.active = 1

func _hits(s: Sprite, b: Array[int]) -> bool:
	if not s.has_box(): return false
	var z := s.box()
	return s.x <= b[2] and s.y <= b[3] and s.x + z.x >= b[0] and s.y + z.y >= b[1]

func _should_wake(s: Sprite) -> bool:   # 2fef
	var px := x >> 5; var py := y >> 5
	if state == ALIVE or state == WON:
		var b := s.d.near_box
		if b[0] != -1 and px - 7 >= b[0] and px + 7 <= b[2] and py - 7 >= b[1] and py + 7 <= b[3]: return true
		b = s.d.away_box
		if b[0] != -1 and not (px - 7 >= b[0] and px + 7 <= b[2] and py - 7 >= b[1] and py + 7 <= b[3]): return true
	if s.d.hit_box[0] != -1:
		var o := sprites[s.d.hit_sprite]
		if o.active and _hits(o, s.d.hit_box): return true
	if s.d.miss_box[0] != -1:
		var o := sprites[s.d.miss_sprite]; var b := s.d.miss_box
		if o.active:
			var z := o.box()
			if o.x > b[2] or o.y > b[3] or o.x + z.x < b[0] or o.y + z.y <= b[1]: return true
	return false

func _move_sprites() -> void:   # 2fc9
	_tri = (_tri + 1) % 3
	for s in sprites:
		if s.active != 1 and s.active < 4:
			if not _should_wake(s): continue
			_wake(s)
		var st := s.st()
		if st.fill: budget[st.fill_zone] += st.fill
		if st.drain: budget[st.drain_zone] -= st.drain
		if s.active > 3: continue
		if st.wind & 0xc0:
			var c := st.wind & 0x3f
			if c < 5: current_on[c] = (st.wind & 0xc0) != 0x40 and not lv.currents[c].is_empty()
		if st.anim_speed: _animate(s)
		if st.speed: _travel(s)
		if s.st().gravity:
			if s.vy == 0: _pushed(s); _pulled(s)
			_fall(s); _drop(s); _sprite_teleport(s)
		if s.d.fire_rate and s.st().fire_x != -1:
			var fires := s.fire_t == 0
			_throw(s)
			if fires and s.st().frames[0].size.y == 0: continue      # the original loses its place here when the thrower has no picture (1471)
		if _arrive(s): continue
		_triggers(s)
		if s.has_box() and s.y + s.box().y >= H: s.active = 2

func _animate(s: Sprite) -> void:   # 37e7
	var st := s.st()
	s.anim_t = (s.anim_t - 1) & 0xff
	if st.anim_speed - 1 != s.anim_t: return
	s.anim_t = 5
	if st.move < 2 or st.move > 4:
		for k in range(s.frame + 1, 10):
			if st.frames[k].size.y: s.frame = k; return
		if st.cycle: s.frame = 0
		return
	var tx := (x >> 5) - 16                                   # these always look at the player
	if s.x == tx: s.frame = 4 if s.frame < 4 else 5
	elif s.x > tx:
		for guard in 10:
			s.frame += 1
			if s.frame >= 4: s.frame = 0
			if st.frames[s.frame].size.y: return
	else:
		for guard in 10:
			s.frame -= 1
			if s.frame <= 5: s.frame = 9
			if st.frames[s.frame].size.y: return

func _target(s: Sprite) -> int: return s.next if s.next != -1 else s.st().dest

func _travel(s: Sprite) -> void:   # 3e6a
	var st := s.st(); var v := 1
	if st.speed < 3:
		s.move_t -= 1
		if s.move_t >= 2 + st.speed: return
		s.move_t = 5
	else: v = st.speed - 2
	var i := _target(s)
	if i < 0 or i > 9: return
	var t := s.d.states[i]
	match st.move:
		0:
			while true:
				if s.x <= t.x - v: s.x += v; return
				if s.x >= t.x + v: s.x -= v; return
				if s.y <= t.y - v: s.y += v; return
				if s.y >= t.y + v: s.y -= v; return
				if v == 1: return
				v -= 1
		1, 5:
			if st.move == 5: v *= 3
			var dx := t.x - s.x; var dy := t.y - s.y
			if dx == 0 and dy == 0: return
			var d := _direction(dx, dy)
			s.x4 += DIRS[d * 2] * v; s.y4 += DIRS[d * 2 + 1] * v
			s.x = (s.x4 & 0xffff) >> 2; s.y = (s.y4 & 0xffff) >> 2
		2, 3, 4:
			while true:
				if st.move != 2: s.x += signi((x >> 5) - 8 - s.x)
				if st.move != 3: s.y += signi((y >> 5) - 16 - s.y)
				_squeeze_out(s)
				if v == 1: return
				v -= 1

static func _direction(dx: int, dy: int) -> int:   # 15a8: one of 24 directions
	var b := absi(dy); var a := absi(dx); var k := 6
	if a > b * 4: k = 0
	elif a > b * 3: k = 1
	elif a > b * 2: k = 2
	elif a > b / 2: k = 3
	elif a > b / 3: k = 4
	elif a > b / 4: k = 5
	if dy <= 0: return k if dx >= 0 else 12 - k
	if dx <= 0: return 12 + k
	return 0 if k == 0 else 24 - k

func _squeeze_out(s: Sprite) -> void:   # 33bf: keep followers out of the scenery
	if not s.has_box(): return
	var z := s.box(); var g := 0
	while g < 4000 and (is_solid(s.x, s.y + z.y - 1) or is_solid(s.x, s.y + 1) or is_solid(s.x, s.y + 14)): s.x += 1; g += 1
	while g < 4000 and (is_solid(s.x + 1, s.y) or is_solid(s.x + z.x - 1, s.y) or is_solid(s.x + 14, s.y)): s.y += 1; g += 1
	while g < 4000 and (is_solid(s.x + z.x, s.y + z.y - 1) or is_solid(s.x + z.x, s.y + 1) or is_solid(s.x + z.x, s.y + 14)): s.x -= 1; g += 1
	while g < 4000 and (is_solid(s.x + 1, s.y + z.y) or is_solid(s.x + z.x - 1, s.y + z.y) or is_solid(s.x + 14, s.y + z.y)): s.y -= 1; g += 1

func _arrive(s: Sprite) -> bool:   # 4036: true if the sprite ended
	var i := _target(s)
	if i == s.state or i < 0 or i > 9: return false
	var st := s.st(); var t := s.d.states[i]
	var near := maxi(st.speed - 3, 0)
	if st.move == 5: near = (near + 1) * 3
	if absi(t.x - s.x) > near or absi(t.y - s.y) > near: return false
	if st.gravity and s.vy != 0: return false
	_put(s, t.x, t.y)
	s.state = i; s.frame = 0; s.move_t = 5; s.anim_t = 5; s.loops = 0; s.next = -1; s.fire_t = 0
	if t.ends: s.active = 2; return true
	if t.wakes != -1 and sprites[t.wakes].active == 0: _wake(sprites[t.wakes])
	return false

func _triggers(s: Sprite) -> void:   # 361e
	if s.next != -1: return
	var st := s.st()
	if state == ALIVE or state == WON:
		var px := x >> 5; var py := y >> 5
		var b := st.in_box
		if b[0] != -1 and px + 7 >= b[0] and px - 7 <= b[2] and py + 7 >= b[1] and py - 7 <= b[3]: s.next = st.in_next; return
		b = st.out_box
		if b[0] != -1 and not (px + 7 >= b[0] and px - 7 <= b[2] and py + 7 >= b[1] and py - 7 <= b[3]): s.next = st.out_next; return
	if st.hit_box[0] != -1:
		for o in sprites:
			if o != s and o.active and _hits(o, st.hit_box): s.next = st.hit_next; return
	if st.miss_box[0] != -1:
		var found := false
		for o in sprites:
			if o != s and o.active and _hits(o, st.miss_box): found = true; break
		if not found: s.next = st.miss_next; return
	if _tri == 0 and st.count:
		s.loops += 1
		if s.loops == st.count: s.next = st.next
	if st.wet_box[0] != -1:
		for z: Array in water:
			if z.is_empty(): continue
			if st.wet_box[0] <= z[2] and st.wet_box[2] >= z[0] and st.wet_box[1] <= z[3] and st.wet_box[3] >= z[1]: s.next = st.wet_next; return

func _blocked(s: Sprite, px: int, py: int) -> bool:   # 3afa
	if is_solid(px, py): return true
	var o := _platform_at(px, py)
	return o != null and o != s

func _pushed(s: Sprite) -> void:   # 3b16: crates move a pixel at a time when walked into
	if not playing() or not on_ground or hook or rope: return
	var dir := -1 if left else (1 if right else 0)
	if dir == 0 or not _inside(s, (x >> 5) + 8 * dir, y >> 5, s.x, s.y): return
	x += 32 * dir; vx = 0
	if _shove(s, dir): _say("push", Vector2(s.x, s.y))
	_arrive(s)

func _shove(s: Sprite, dir: int) -> bool:   # 3c06, 3cbb
	s.x += dir
	var z := s.box(); var ex := s.x + (z.x if dir > 0 else 0)
	for k in range(1, 4):
		if _blocked(s, ex, s.y + z.y * k / 4): s.x -= dir; return false
	return true

func _pulled(s: Sprite) -> void:   # 3d8b: or are dragged with the green Tiny's rope
	if not playing() or not hook: return
	var dir := -1 if left else (1 if right else 0)
	if dir == 0 or ((x >> 5) - ax) * dir < 16 or not _inside(s, ax, ay, s.x, s.y): return
	if _shove(s, dir): ax += dir; x += dir * 32
	_arrive(s)

func _fall(s: Sprite) -> void:   # 38af
	var z := s.box(); var py := s.y + z.y + 1
	if _blocked(s, s.x, py) or _blocked(s, s.x + z.x / 2, py) or _blocked(s, s.x + z.x, py):
		if s.vy < 32 and s.vy > -32: s.vy = 0
		return
	s.vy = mini(s.vy + 8, 208)

func _drop(s: Sprite) -> void:   # 399b
	if s.vy == 0: return
	var z := s.box(); var mid := z.x / 2
	s.y32 += s.vy; s.y = (s.y32 & 0xffff) >> 5
	var wet := water_at(s.x + mid, s.y + z.y) >= 0
	if wet and water_at(s.px + mid, s.py + z.y) < 0: _say("splash", Vector2(s.x + mid, s.y + z.y), s.vy)
	s.vy = s.vy * (80 if wet else 98) / 100
	var k := 1; var py := s.y + z.y
	while _blocked(s, s.x + z.x, py) or _blocked(s, s.x, py) or _blocked(s, s.x + mid, py) or _blocked(s, s.x + mid + 1, py):
		py -= 1; k += 1
		if k > 10: break
	if k == 1: return
	if k <= 10: k -= 1
	s.vy = -s.vy * 80 / 100
	if absi(s.vy) > 40: _say("thud", Vector2(s.x + mid, s.y + z.y), s.vy)
	s.y -= k; s.y32 -= k * 32

func _sprite_teleport(s: Sprite) -> void:   # 3555
	for o in sprites:
		if o.active > 3: return
	if not s.has_box(): return
	var z := s.box()
	for t: Array in lv.teleports:
		if s.x <= t[0] and s.x + z.x >= t[0] and s.y <= t[1] and s.y + z.y >= t[1]:
			_tp_to = Vector2i(t[2] + (-z.x >> 1), t[3] + (-z.y >> 1))
			_tp_s = s; _tp_t = 1; s.active = 4
			_say("blink", Vector2(s.x, s.y) + Vector2(z) / 2); return

func _move_teleported() -> void:   # 5361
	if _tp_t == 0: return
	_tp_t += 1
	if _tp_t < 32: return
	_put(_tp_s, _tp_to.x, _tp_to.y); _tp_s.vy = 0; _tp_s.active = 1; _tp_t = 0
	_say("blink", Vector2(_tp_s.x, _tp_s.y) + Vector2(_tp_s.box()) / 2)

func _throw(s: Sprite) -> void:   # 143c, 1499
	if s.fire_t: s.fire_t -= 1; return
	s.fire_t = ((((6 - s.d.fire_rate) & 0xff) << 4) - 12) & 0xff
	if darts.size() >= 8: return
	var f := s.st().frames[0].position
	var p := Vector2i(s.x, s.y)
	if s.has_box(): p += Vector2i(s.st().fire_x, s.st().fire_y) - f
	var k := s.d.fire_kind; var dir := 0
	if k == 3: dir = 12
	elif k != 2: dir = _direction(cx - 1 - p.x, cy - 1 - p.y)
	darts.append({ "x": p.x * 4, "y": p.y * 4, "kind": k, "dir": dir, "gone": false })
	_say("throw", Vector2(p), k)

func _move_darts() -> void:   # 1506
	for i in range(darts.size() - 1, -1, -1):
		if darts[i].gone: darts.remove_at(i)
	for d in darts:
		var i: int = (d.dir + (24 if d.kind == 4 else (48 if d.kind == 5 else 0))) * 2
		d.x += DIRS[i]; d.y += DIRS[i + 1]
		var p := Vector2i((d.x >> 2) + 1, (d.y >> 2) + 1)
		if is_solid(p.x, p.y): d.gone = true; _say("puff", Vector2(p))
		elif p.x < cam.position.x or p.x > cam.end.x - 2 or p.y < cam.position.y + 2 or p.y > cam.end.y - 2: d.gone = true

# ---------------------------------------------------------------- the green Tiny's rope

static func _wrap(a: int, t: PackedInt32Array) -> int: return t[posmod(a + 360, 720)]
static func _sine(a: int) -> int: return _wrap(a >> 6, _sin)       # d25e, 640 = 1.0
static func _cosine(a: int) -> int: return _wrap(a >> 6, _cos)     # d27f

func _let_go() -> void:   # 74c8: swing speed becomes flying speed
	if rope: _fling()
	if hook: rope = 3

func _fling() -> void:
	var v := s16(spin * length / 0xe8)
	vx = _cosine(angle) * v / 640
	vy = -_sine(angle) * v / 640
	rope = 3

func _carry_rope() -> void:   # 6e5a: the rope is tied to something that moves
	if hook:
		var s := _mover_at(ax, ay)
		if s == null or s.st().speed == 0: return
		var d := Vector2i(s.x - s.px, s.y - s.py)
		ax += d.x; ay += d.y; x += d.x * 32; y += d.y * 32
		return
	if rope == 0: return
	_first_carrier = null
	var carried := -1; var top := bends
	for i in range(bends, -1, -1):
		var k := knots[i]; var s := _mover_at(k.x, k.y)
		if s == null: continue
		if _first_carrier == null: _first_carrier = s
		elif _first_carrier != s: _fling()
		if s.st().speed == 0: continue
		carried += 1
		var c := _cosine(angle) * (0x1e00 / length) / 640
		var d := Vector2i(s.x - s.px, s.y - s.py)
		k.x += d.x; k.y += d.y
		if i == bends: ax += d.x; ay += d.y; angle = s16(angle - d.x * c)
		if _stuck and not _squeezed: _fling()
	if carried != -1 and carried != top: _fling()

func _mover_at(px: int, py: int) -> Sprite:   # 7731
	for s in sprites:
		if s.active >= 1 and s.active < 4 and (s.x != s.px or s.y != s.py) and _inside(s, px, py, s.px, s.py): return s
	return null

func _pendulum() -> void:   # 7092
	if rope == 0: return
	var bx := ax - cx; var by := ay - cy
	var t := s16(s16(-s16(vx * by)) + s16(vy * bx)) * 360
	pull = s16(t / maxi(bx * bx + by * by, 1))
	vx = 0; vy = 0

func _rope_position() -> void:   # 70f0
	if rope == 0: return
	x = _sine(want_angle) * want_length / 20 + ax * 32
	y = _cosine(want_angle) * want_length / 20 + ay * 32
	_rx = x; _ry = y

func _hook_limit() -> void:   # 6e14
	if not hook: return
	var d := (x >> 5) - ax
	if d > 16: x = (ax + 16) * 32; vx = 0
	elif d < -16: x = (ax - 16) * 32; vx = 0

func _rope_blocked() -> void:   # 7149: swung into a wall
	if rope == 0: return
	if x != _rx or y != _ry:
		spin = -(spin * 80 / 100)
		x = _sine(angle) * length / 20 + ax * 32
		y = _cosine(angle) * length / 20 + ay * 32
		_stuck = true; return
	_stuck = false; angle = want_angle
	for i in bends + 1: knots[i].length += want_length - length
	length = want_length

func _check_carrier() -> void:   # 7292: something else moving would drag him off
	_squeezed = false
	if hook: return
	var own := _platform_at(ax, ay)
	if own and own.x == own.px and own.y == own.py: own = null
	var px := x >> 5; var py := y >> 5
	for c: Vector2i in [Vector2i(-8, -8), Vector2i(8, -8), Vector2i(8, 8), Vector2i(-8, 8)]:
		var s := _platform_at(px + c.x, py + c.y)
		if s == null or (s.x == s.px and s.y == s.py): continue
		if s == own: _squeezed = true
		else: _let_go(); return

func _after_rope() -> void:   # 06a0 to 0704
	if rope:                                                  # b993: places the rope cannot hold
		for z: Array in lv.no_rope:
			if ax <= z[2] and ax >= z[0] and ay <= z[3] and ay >= z[1]: rope = 3; _say("snap", Vector2(ax, ay)); break
	turned = s16(_norm(angle) - _norm(last_angle))
	_wrap_rope()
	_unwrap_by_angle()
	_unwrap_by_shape()
	last_angle = angle; _ox = cx; _oy = cy
	_use_rope()

static func _norm(a: int) -> int:
	return a if a + 0x4380 >= 0 else a + 0xb400

func _tie(i: int, px: int, py: int) -> void: knots[i].x = px; knots[i].y = py
func _tie_player(i: int) -> void: _tie(i, cx, cy + (3 if hook else 0))

func _use_rope() -> void:   # ce6d
	if state != ALIVE and state != WON: return
	if rope == 0 and not hook:
		if form != GREEN or not allowed[GREEN] or state != ALIVE or swim >= 2 or menu != 0: return
		if not fire: latch = false; return
		if latch: return
		latch = true
		if not _grab_crate() and not _throw_rope(): return
		var bx := cx - ax; var by := cy - ay
		length = 10
		while length * length - 1 < bx * bx + by * by: length += 1
		want_length = length
		_pendulum()
		spin = pull; angle = 0
		if left: angle += 0x1680
		if right: angle -= 0x1680
		last_angle = angle; want_angle = angle
		_wrap_ok = 1; _last_turn = 0; turned = 0; bends = 0
		_tie(1, cx, cy); _tie(0, ax, ay); knots[0].length = length
	if fire:
		if hook:
			if absi((y >> 5) - ay) <= 4: return
		else:
			if angle < -0x5a00: angle += 0xb400
			if angle > 0x5a00: angle -= 0xb400
			if is_solid(ax, ay): return
	_let_go()

func _grab_crate() -> bool:
	if not on_ground: return false
	for dir in [1, -1]:
		for s in sprites:                                     # 765b
			if s.active < 1 or s.active > 3 or s.st().gravity != 1 or not _inside(s, cx + 9 * dir, cy, s.x, s.y): continue
			if s.st().speed != 0: break
			ax = cx + 9 * dir; ay = cy; hook = true; bends = 0
			_say("hook", Vector2(ax, ay)); return true
	return false

func _throw_rope() -> bool:   # cfd9: straight up, or diagonally with left or right held
	var l := left; var r := right
	ax = cx; ay = cy
	while not is_solid(ax, ay):
		ay -= 1
		if ay < 0: _say("miss", Vector2(ax, ay)); return false
		var d := cy - ay
		if l or r:
			ax += 1 if r else 0
			if r and d >= 70 or l and d >= 70:
				l = false; r = false; left = false; right = false
				if _grab_crate(): return true
				ax = cx; ay = cy; continue
			ax -= 1 if l else 0
		if d >= 100 or ax < 0 or ax >= W: _say("miss", Vector2(ax, ay)); return false
	rope = 1; _say("rope", Vector2(ax, ay))
	return true

func _wrap_rope() -> void:   # c68e: bend round a corner the rope has swept across
	if rope == 0 and not hook: return
	_tie_player(bends + 1); _tie(bends, ax, ay)
	if turned == 0: return
	if _last_turn != 0 and (_last_turn ^ turned) < 0: _wrap_ok ^= 1
	_last_turn = turned
	_scan_swept_area()
	if _hit_x == 0 and _hit_y == 0: _wrap_ok = 1; return
	if _doubt == 1 or _wrap_ok == 0: return
	if bends >= 49: rope = 3; return
	var bx := _hit_x - cx; var by := _hit_y - cy
	var d := bx * bx + by * by; var n := 0
	while (n + 1) * (n + 1) - 1 <= d: n += 1
	if n <= 6: return
	var old := length
	length = n; bends += 1
	_tie(bends + 1, cx, cy)
	var k := knots[bends]
	k.x = _hit_x; k.y = _hit_y; k.angle = last_angle; k.turn = turned; k.length = old
	spin = s16(spin * old / length)
	ax = _hit_x; ay = _hit_y

func _unwrap_by_angle() -> void:   # cca6
	while turned != 0 and bends != 0:
		var k := knots[bends]
		if k.turn < 0 and turned <= 0 or k.turn >= 0 and turned >= 0: return
		var a := angle; var d := k.angle - angle
		if d < 0:
			if -d >= 0x5a00: a -= 0xb400
		elif d >= 0x5a00: a += 0xb400
		if k.turn < 0:
			if a - k.angle <= 0 or a - turned - k.angle > 0: return
		elif a - k.angle >= 0 or a - turned - k.angle < 0: return
		_unwrap()

func _unwrap() -> void:   # cdb9
	var k := knots[bends]
	var d := s16(angle - k.angle)
	if d < 0: d = s16(-d)
	var a := angle
	if (d & 0xffff) >= 0x1680: a = a - 0xb400 if a >= 0 else a + 0xb400
	var over := s16(a - k.angle)
	_wrap_ok = 0; bends -= 1
	var old := length
	_tie_player(bends + 1)
	length = k.length
	ax = knots[bends].x; ay = knots[bends].y
	spin = s16(spin * old / length)
	angle = s16(k.angle + over * old / length)
	if angle >= 0x5a00: angle -= 0xb400
	if angle < -0x5a00: angle += 0xb400

const RING := [1, 0, 0, 1, -1, 0, -1, 0, 0, -1, 0, -1, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, -1, 0, -1, 0, -1, 0, -1, 0,
	0, -1, 0, -1, 0, -1, 0, -1, 1, 0, 1, 0, 1, 0, 1, 0]

func _unwrap_by_shape() -> void:   # c7c1: the corner it bends round has gone, or he has swung past it
	if bends == 0: return
	var px := ax; var py := ay; var n := 0; var sx := 0; var sy := 0
	for i in range(0, RING.size(), 2):
		px += RING[i]; py += RING[i + 1]
		if is_solid(px, py): n += 1; sx += px * 2 + 1; sy += py * 2 + 1
	if n == 0: return
	sx = (sx & 0xffff) / n; sy = (sy & 0xffff) / n
	var k := knots[bends - 1]
	var ux := (ax - k.x) * 2; var uy := (ay - k.y) * 2
	var a := s16(s16(ux * (sy - ay * 2 - 1)) - s16((sx - ax * 2 - 1) * uy))
	var b := s16(s16(ux * (cy - ay) * 2) - s16((cx - ax) * 2 * uy))
	if (a ^ b) < 0: _unwrap()

var _best := 0; var _by_row := false; var _want_more := false

func _scan_swept_area() -> void:   # b9d6: look through the triangle the rope swept for a solid pixel
	_hit_x = 0; _hit_y = 0; _doubt = 0
	var zone := 0
	for edge in [-0x4380, -0x1680, 0x1680, 0x4380]:
		if angle >= edge: zone += 1
	_by_row = zone % 2 == 1
	_want_more = _by_row == (turned <= 0)
	_best = 0 if _want_more else 1000
	var p: Array[Vector2i] = [Vector2i(_ox, _oy), Vector2i(cx, cy), Vector2i(ax, ay)]
	if p[0].y > p[1].y: _swap(p, 0, 1)
	if p[1].y > p[2].y: _swap(p, 1, 2)
	if p[0].y > p[1].y: _swap(p, 0, 1)
	if angle <= 0x4380 and angle >= -0x1680: _scan_down(p)
	else: _scan_up(p)

static func _swap(p: Array[Vector2i], a: int, b: int) -> void:
	var t := p[a]; p[a] = p[b]; p[b] = t

static func _sort_x(p: Array[Vector2i]) -> void:
	if p[1].x > p[0].x: _swap(p, 0, 1)
	if p[1].x > p[2].x: _swap(p, 1, 2)
	if p[1].x > p[0].x: _swap(p, 0, 1)

static func _slope(a: Vector2i, b: Vector2i) -> int:   # sideways step per row, x256
	return s16(s16((a.x - b.x) << 8) / (a.y - b.y)) if a.y != b.y else 0

func _scan_down(p: Array[Vector2i]) -> void:
	var t := p[0]; var m := p[1]; var b := p[2]
	if t.y == m.y:
		if b.y == t.y: _sort_x(p); t = p[0]; m = p[1]; b = p[2]
		var base := t.x & ~7
		var l := ((t.x & 7) << 8) + 0x80; var r := s16((m.x - base) << 8) + 0x80
		if r < l: var q := l; l = r; r = q
		var dl := _slope(b, t); var dr := _slope(b, m)
		if dr > dl: var q := dl; dl = dr; dr = q
		_scan_rows(t.y, 1, b.y - t.y + 1, base, l, r, dl, dr)
		return
	var base2 := t.x & ~7; var s := ((t.x & 7) << 8) + 0x80
	var a := _slope(m, t); var c := _slope(b, t)
	var swapped := c < a
	var e := _scan_rows(t.y, 1, m.y - t.y, base2, s, s, mini(a, c), maxi(a, c))
	if b.y == m.y: return
	var n := _slope(b, m)
	_scan_rows(e.z, 1, b.y - m.y, base2, e.x, e.y, a if false else (c if swapped else n), n if swapped else c)

func _scan_up(p: Array[Vector2i]) -> void:
	var t := p[0]; var m := p[1]; var b := p[2]
	if b.y == m.y:
		if b.y == t.y: _sort_x(p); t = p[0]; m = p[1]; b = p[2]
		var base := m.x & ~7
		var l := ((m.x & 8) << 7) + 0x80; var r := s16((b.x - base) << 8) + 0x80
		if r < l: var q := l; l = r; r = q
		var dl := _slope2(t, m, b.y - t.y); var dr := _slope2(t, b, b.y - t.y)
		if dr > dl: var q := dl; dl = dr; dr = q
		_scan_rows(b.y, -1, b.y - t.y + 1, base, l, r, dl, dr)
		return
	var base2 := b.x & ~7; var s := ((b.x & 7) << 8) + 0x80
	var a := _slope2(m, b, b.y - m.y); var c := _slope2(t, b, b.y - t.y)
	var swapped := c < a
	var e := _scan_rows(b.y, -1, b.y - m.y, base2, s, s, mini(a, c), maxi(a, c))
	if m.y == t.y: return
	var n := _slope2(t, m, m.y - t.y)
	_scan_rows(e.z, -1, m.y - t.y, base2, e.x, e.y, c if swapped else n, n if swapped else c)

static func _slope2(a: Vector2i, b: Vector2i, rows: int) -> int:
	return s16(s16((a.x - b.x) << 8) / rows) if rows else 0

func _scan_rows(row: int, step: int, rows: int, base: int, l: int, r: int, dl: int, dr: int) -> Vector3i:
	while true:
		var n := maxi((s16(r - l) >> 8) + 1, 1)
		var px := base + ((l if step > 0 else r) >> 8)
		while n > 0:
			if px >= 0 and row >= 0 and px < W and row < H:
				var c := _colour(px, row)
				if c == 0 or c >= lv.solid_index: _candidate(px, row, n, rows)
			px += step; n -= 1
		row += step; l = s16(l + dl); r = s16(r + dr); rows -= 1
		if rows <= 0: break
	return Vector3i(l, r, row)

func _candidate(px: int, py: int, n: int, rows: int) -> void:   # c56b
	var v := rows if _by_row else n
	if (v < _best) if _want_more else (v > _best): return
	if absi(ax - px) + absi(ay - py) <= 4: return
	var t := _tile(px >> 4, py >> 4)
	if _never_solid(tiles[t], tiles[t + 1]): return
	var side := s16(s16((cx - px) * (py - ay)) - s16((px - ax) * (cy - py)))
	if side == 0 or (side ^ turned) < 0: _doubt = 1; return
	_hit_x = px; _hit_y = py; _best = v; _doubt = 0
