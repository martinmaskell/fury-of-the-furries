class_name LevelData
extends RefCounted
## One original level, decoded from data/levels/levelNN.bin (25,518 bytes, unpacked by tools/convert.py).
## Offsets are positions in that block; in fury.exe the block sits at 1aaa:5595.

const COLS := 78                 # tiles are always stored 78 to a row, whatever the level's width
const STATE_BYTES := 158
const SPRITE_BYTES := 1688

class State:
	var x: int; var y: int       # where the sprite is when it reaches this state
	var dest: int                # state it moves towards
	var speed: int; var move: int
	var wet_next: int            # next state when water reaches wet_box
	var gravity: int
	var wind: int                # 0x40+n switches current n off, 0x80+n on
	var wakes: int               # sprite started on arrival, or -1
	var in_next: int; var in_box: Array[int]       # player inside -> state
	var out_next: int; var out_box: Array[int]     # player outside -> state
	var hit_next: int; var hit_box: Array[int]     # another sprite inside -> state
	var miss_next: int; var miss_box: Array[int]   # no other sprite inside -> state
	var ends: bool               # the sprite is removed on arrival
	var bounce: int
	var fill_zone: int; var fill: int; var drain_zone: int; var drain: int
	var fire_x: int; var fire_y: int
	var wet_box: Array[int]
	var frames: Array[Rect2i]    # up to 10; an empty Rect2i is an unused slot
	var anim_speed: int; var cycle: int; var count: int; var next: int

class Body:
	var layer: int; var kills: int; var mask: int; var redraw: int
	var strength: int; var blast: int; var starts_active: int
	var near_box: Array[int]; var away_box: Array[int]
	var hit_sprite: int; var hit_box: Array[int]
	var miss_sprite: int; var miss_box: Array[int]
	var fire_rate: int; var fire_kind: int
	var states: Array[State] = []

var number: int
var w: int; var h: int            # in tiles
var tiles := PackedByteArray()    # column, row in the tile sheet; COLS per row
var decor: int; var sheet: String
var start: Vector2i
var solid_index: int
var exits: Array = []; var teleports: Array = []
var no_rope: Array = []; var drown: Array = []; var danger: Array = []
var water: Array = []             # always 10 slots, [] = unused
var currents: Array = []          # [x1, y1, x2, y2, kind]; always 5 slots
var gates: Array = []             # always 20 slots: 5 each for red, green, yellow, blue
var allowed := [0, 0, 0, 0, 0]    # by form: 1 yellow, 2 red, 3 green, 4 blue
var time: int
var water_colour: int; var air_colour: int
var bodies: Array[Body] = []
var _b: PackedByteArray

static func open(n: int) -> LevelData:
	var d := LevelData.new()
	d.number = n
	d._b = FileAccess.get_file_as_bytes("res://data/levels/level%02d.bin" % n)
	d._parse()
	return d

static func exists(n: int) -> bool:
	return FileAccess.file_exists("res://data/levels/level%02d.bin" % n)

func place() -> String: return Game.PLACES[decor - 1]

func _s(p: int) -> int: return _b.decode_s16(p)
func _box(p: int) -> Array[int]: return [_s(p), _s(p + 2), _s(p + 4), _s(p + 6)]

func _list(p: int, n: int, words: int, keep := false) -> Array:
	var a := []
	for i in n:
		var r: Array[int] = []
		for k in words: r.append(_s(p + (i * words + k) * 2))
		if r[0] != -1: a.append(r)
		elif keep: a.append([])
	return a

func _parse() -> void:
	w = _s(0); h = _s(2)
	tiles = _b.slice(4, 4 + COLS * 51 * 2)
	decor = _s(7960) + 1; start = Vector2i(_s(7962), _s(7964)); solid_index = _s(7966)
	for i in 5:                   # x, y, next level - 1 (negative: a side room), where to stand after the side room, may it be entered again?
		var p := 7968 + i * 6; var q := 25486 + i * 4
		if _s(p) != -1: exits.append([_s(p), _s(p + 2), _s(p + 4), _s(q), _s(q + 2), _s(25506 + i * 2)])
	water = _list(7998, 5, 4, true); teleports = _list(8038, 5, 4)
	no_rope = _list(8078, 5, 4); drown = _list(8118, 5, 4); danger = _list(8158, 20, 4)
	allowed = [0, _s(25204), _s(25202), _s(25200), _s(25198)]
	gates = _list(25218, 20, 4, true)
	water.append_array(_list(25378, 5, 4, true))
	water_colour = _b[25428]; air_colour = _b[25429]
	time = _b.decode_u16(25430); currents = _list(25432, 5, 5, true)
	sheet = "ab"[int(_s(25484) == 1)]
	for i in 10: bodies.append(_body(8318 + i * SPRITE_BYTES))

func _body(p: int) -> Body:
	var o := Body.new()
	o.layer = _b[p]; o.kills = _b[p + 1]; o.mask = _s(p + 4); o.redraw = _s(p + 6)
	o.strength = _b[p + 8]; o.blast = _s(p + 10); o.starts_active = _s(p + 12)
	o.near_box = _box(p + 16); o.away_box = _box(p + 24)
	o.hit_sprite = _s(p + 32); o.hit_box = _box(p + 34)
	o.miss_sprite = _s(p + 42); o.miss_box = _box(p + 44)
	o.fire_rate = _b[p + 104]; o.fire_kind = _s(p + 106)
	for j in 10: o.states.append(_state(p + 108 + j * STATE_BYTES))
	return o

func _state(p: int) -> State:
	var s := State.new()
	s.x = _s(p); s.y = _s(p + 2); s.dest = _s(p + 4); s.speed = _s(p + 6)
	s.move = _b[p + 8]; s.wet_next = _b[p + 9]; s.gravity = _b[p + 10]; s.wind = _b[p + 11]
	s.wakes = _s(p + 12)
	s.in_next = _s(p + 14); s.in_box = _box(p + 16)
	s.out_next = _s(p + 24); s.out_box = _box(p + 26)
	s.hit_next = _s(p + 34); s.hit_box = _box(p + 36)
	s.miss_next = _s(p + 44); s.miss_box = _box(p + 46)
	s.ends = _b[p + 54] != 0; s.bounce = _b[p + 55]
	s.fill_zone = _b[p + 56]; s.fill = _b[p + 57]; s.drain_zone = _b[p + 58]; s.drain = _b[p + 59]
	s.fire_x = _s(p + 60); s.fire_y = _s(p + 62)
	s.wet_box = [_s(p + 64), _s(p + 66), _s(p + 68), _s(p + 156)]
	for i in 10:
		var q := p + 70 + i * 8
		if _s(q) == -1: s.frames.append(Rect2i())
		else: s.frames.append(Rect2i(_s(q), _s(q + 2), _s(q + 4) - _s(q) - 7, _s(q + 6) - _s(q + 2) + 1))
	s.anim_speed = _s(p + 150); s.cycle = _b[p + 152]; s.count = _b[p + 154]; s.next = _b.decode_s8(p + 155)
	return s
