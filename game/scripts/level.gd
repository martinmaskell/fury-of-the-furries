extends Node2D
## Plays any level: GameSim holds the rules (30 ticks a second, one unit = one pixel of the 1993 game),
## this scene draws them, plays the sounds and moves from level to level.

const VIEW_H := 200.0            # the original showed 200 rows; width follows the monitor's shape
const SKY := "res://assets/level01/"
const OLD := "res://assets/original/"
const START_LIVES := 5
const FORMS := ["", "yellow", "red", "green", "blue"]
const TINT := [Color.WHITE, Color(1, .8, .2), Color(1, .25, .15), Color(.4, .95, .25), Color(.35, .5, 1)]
const CELL := 112.0              # one tile in atlas.png: 96 pixels and a border of 8
enum Mode { SCENE, PLAY, DYING, WON, SWITCH }
const SOUNDS := {                # what happened -> the original's sample
	"death": 2, "coin": 3, "life": 3, "time": 3, "switching": 4, "switch": 5, "switched": 6, "exit": 7, "teleport": 7, "blink": 7, "gate": 10, "splash": 11, "thud": 12,
	"eat": 15, "miss": 16, "rope": 17, "hook": 18, "shoot": 19, "charge": 20, "puff": 21, "hurt": 22, "blast": 22, "bubbles": 23, "extra": 10 }

var number := 1                  # level being played
var lv: LevelData
var sim: GameSim
var mode := Mode.SCENE
var mode_t := 0
var coins := 0
var lives := START_LIVES
var bonus_from: Array[Dictionary] = []   # where to go back to after a side room; they can lead into each other
var bonus_done: Array[int] = []
var life_won := false
var W := 0
var H := 0
var clock := 0.0
var tick_n := 0
var shot_pose := 0
var bite_pose := 0
var prev_c := Vector2.ZERO
var prev_box: Dictionary = {}

var world := Node2D.new()
var hd := Node2D.new()           # new artwork only
var room := Node2D.new()         # level 1's painted pieces
var tiles_n := Node2D.new()
var water_n := Node2D.new()
var over_n := Node2D.new()       # drawn in front of the player
var things := Node2D.new()
var cam := Camera2D.new()
var player := Sprite2D.new()
var glow := Sprite2D.new()
var sides: Array[ColorRect] = []
var parallax: Array[Dictionary] = []
var bodies: Array[Sprite2D] = []
var pieces: Dictionary = {}      # form -> squares for the changing animation (negative: the 1993 picture)
var ring_was := PackedVector2Array()
var frames: Dictionary = {}      # form -> pose -> pictures
var tex: Dictionary = {}
var sfx: Dictionary = {}
var white: ShaderMaterial
var scenes := Scenes.new()
var hud := CanvasLayer.new()
var hud_coins: Label; var hud_time: Label; var hud_lives: Label; var hint: RichTextLabel
var hud_forms := Control.new()
var dust: CPUParticles2D; var ember: CPUParticles2D; var drops: CPUParticles2D

func _ready() -> void:
	_bind_input()
	RenderingServer.set_default_clear_color(Color(0.012, 0.01, 0.09))
	_load_sounds(); add_child(world); _build_scene(); _build_hud(); add_child(scenes)
	world.visible = false; hud.visible = false
	number = int(Game.levels[Game.slot]); if not LevelData.exists(number): number = 1
	if OS.has_environment("FURY_LEVEL"): number = int(OS.get_environment("FURY_LEVEL"))
	if OS.has_environment("FURY_NO_SCENES"): spawn()
	else: enter()

# ---------------------------------------------------------------- moving between levels

func enter() -> void:            # the original's order: map, world picture, sign, play
	mode = Mode.SCENE
	var world_name := Game.world_name(number)
	if number <= Game.TOWER:      # no signs inside the tower: its rooms follow each other
		if number % 10 == 1:
			await scenes.map(world_name); await scenes.world_picture(world_name)
		await scenes.welcome(world_name, (number - 1) % 10 + 1 if number < Game.TOWER else 0)
	spawn()

func spawn() -> void:            # every try starts from a fresh level, as in the original
	lv = LevelData.open(number)
	var s := GameSim.new(); s.setup(lv, sim.form if sim else GameSim.YELLOW)
	_use(s)

func _use(s: GameSim) -> void:
	if sim and sim.event.is_connected(_on_event): sim.event.disconnect(_on_event)
	world.visible = true; hud.visible = number < Game.ENDING
	sim = s; lv = s.lv; W = s.W; H = s.H; sim.event.connect(_on_event)
	mode = Mode.PLAY; mode_t = 0; prev_c = sim.center(); shot_pose = 0; prev_box.clear()
	room.visible = number == 1
	_show_world(lv.place())
	tex.objects = _tex("res://assets/%s/objects_%s.png" % [place, lv.sheet]); tex.old_objects = _tex(OLD + "%s_objects_%s.png" % [place, lv.sheet])
	tex.wet = _tex("res://assets/%s/wet_%d.png" % [place, lv.water_colour]); tex.old_wet = _tex(OLD + "%s_wet_%d.png" % [place, lv.water_colour])
	_wet.clear(); for v: float in look.wet.get(str(lv.water_colour), []): _wet[int(v)] = true
	_pool_colour = Color(look.colours[lv.water_colour] as String)
	tiles_n.queue_redraw(); clock = 0.0; _find_doors(); _find_metal()

var _wet := {}                   # tiles with water in them
var _pool_colour := Color.BLUE

func _show_world(p: String) -> void:
	Game.play(p)
	if p == place: return
	place = p; look = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_%s.json" % p))
	var dir := "res://assets/%s/" % p
	tex.tiles = _tex(dir + "atlas.png"); tex.old_tiles = _tex(OLD + p + "_tiles.png")
	for q in parallax: q.node.queue_free()
	parallax.clear()
	if p == "desert":
		_add_parallax(SKY + "sky.png", 0.0, 0.0, VIEW_H, false)
		_add_parallax(SKY + "clouds_1.png", 0.10, 18, 0, true, 90, 900, 1.6)
		_add_parallax(SKY + "clouds_2.png", 0.14, 46, 0, true, 420, 900, 2.4)
		_add_parallax(SKY + "clouds_3.png", 0.12, 8, 0, true, 700, 900, 2.0)
		_add_parallax(SKY + "dunes_far.png", 0.25, 0, 0, false)
		_add_parallax(SKY + "dunes_near.png", 0.45, 0, 0, false)
	else:
		_add_parallax(dir + "sky.png", 0.0, 0.0, VIEW_H, false)
		_add_parallax(dir + "wall.png", 0.3, 0, 0, false)
		_add_parallax(dir + "far.png", 0.18, 0, 0, false)
		_add_parallax(dir + "near.png", 0.36, 0, 0, false)

var place := ""                  # the world being shown
var look: Dictionary             # its colours, from data/world_<name>.json
var _doors: Array[Vector2] = []

func _find_doors() -> void:      # a swirl stands on the floor between each exit's two trigger points
	_doors.clear(); var seen: Array[Array] = []
	if number >= Game.ENDING: return
	for e: Array in lv.exits:
		if e[2] < 0 or (number < Game.TOWER and e[2] > number): continue     # side rooms and shortcuts past a whole world stay secret
		var twin := seen.filter(func(o: Array) -> bool: return absi(o[1] - e[1]) <= 16 and absi(o[0] - e[0]) <= 24)
		if not twin.is_empty(): continue
		seen.append(e)
		var x: int = e[0]; for o: Array in lv.exits: if o[1] == e[1] and o[0] > x and o[0] - x <= 16: x = o[0]
		var at := Vector2(x, e[1] + 8)
		for y in 28: if sim.is_solid(x, e[1] + y): at = Vector2(x, e[1] + y - 16); break
		_doors.append(at)

func _finish(next: int) -> void:
	if life_won: life_won = false; await scenes.little("extra_life")
	if not bonus_from.is_empty(): _back_from_bonus(); return
	if not LevelData.exists(next): _to_menu(); return
	if number < Game.TOWER and (next - 1) / 10 > (number - 1) / 10: await scenes.moment("world_complete", "%s complete!" % Game.world_name(number))
	elif next >= Game.ENDING and number < Game.ENDING: await scenes.moment("victory", "You did it!")
	number = next; bonus_done.clear(); Game.reached(number); enter()

## A side room. Bonus rooms open once; houses (e[5] set) are simply rooms you walk in and out of.
func _into_bonus(e: Array) -> void:
	var level: int = (e[2] & 0x7fff) + 1
	var back := Vector2i(e[3], e[4])                          # 6923: a set place, or where the door was
	if back.x == -1: back = Vector2i(maxi(((sim.cx - 4) & 0xfff8) - 8, 0), maxi(((sim.cy - 4) & 0xfff8) - 8, 0))
	bonus_from.append({ "number": number, "sim": sim, "back": back })
	if not e[5]: bonus_done.append(level)
	number = level; spawn()
	if not e[5]: _banner("Bonus room!")

func _back_from_bonus() -> void:
	var b: Dictionary = bonus_from.pop_back(); var s: GameSim = b.sim
	number = b.number
	s.state = GameSim.ALIVE; s.state_t = 0; s.rope = 0; s.hook = false; s.bends = 0; s.swim = 0
	s.place((b.back.x + 15) * 32, (b.back.y + 15) * 32); _use(s)

func _lose_life() -> void:
	var how := sim.state
	mode = Mode.SCENE
	if number >= Game.ENDING:     # the story is over: the credits have run
		await scenes.sign_text("Thanks for playing\nFury of the Furries!"); _to_menu(); return
	lives -= 1
	match how:
		GameSim.HIT: await scenes.little("hurt")
		GameSim.DROWNED: await scenes.little("drowned")
		GameSim.TIME_UP: await scenes.little("late")
	if lives <= 0:
		await scenes.moment("game_over", "Game over"); await scenes.game_over(); _to_menu(); return
	if how == GameSim.TIME_UP: await scenes.too_late()
	if not bonus_from.is_empty(): _back_from_bonus()
	else: spawn()

func _to_menu() -> void:
	load("res://scripts/menu.gd").skip_title = true
	get_tree().change_scene_to_file("res://menu.tscn")

# ---------------------------------------------------------------- one tick

func _physics_process(_d: float) -> void:
	if sim == null or scenes.busy: return
	if mode == Mode.SCENE: return
	tick_n += 1; mode_t += 1; shot_pose = maxi(shot_pose - 1, 0); bite_pose = maxi(bite_pose - 1, 0)
	prev_c = sim.center() + sim.climb_offset()
	for s in sim.sprites: prev_box[s.i] = Vector2(s.x, s.y)
	sim.left = Input.is_action_pressed("left"); sim.right = Input.is_action_pressed("right")
	sim.down = Input.is_action_pressed("down"); sim.fire = Input.is_action_pressed("fire")
	var hanging := sim.rope != 0 or sim.hook or sim.swim != 0
	sim.up = Input.is_action_pressed("jump") or (hanging and Input.is_action_pressed("up"))
	if mode == Mode.PLAY or mode == Mode.WON:
		var v := get_viewport_rect().size; var view := v * VIEW_H / v.y
		sim.cam = Rect2i(Vector2i(cam.position - view / 2), Vector2i(view))
	ring_was = sim.ring.duplicate() if sim.state == GameSim.SWITCHING and sim.state_t > 0 else PackedVector2Array()
	sim.tick()
	if sim.landed_speed > 60: _puff(dust, sim.center() + Vector2(0, 8))
	if mode == Mode.PLAY:
		if sim.dead():
			mode = Mode.DYING; mode_t = 0; Game.rumble(0.7, 0.42, 0.3); sfx.charge.stop()
			if sim.state != GameSim.FELL: _puff(ember, sim.center())
		elif sim.state == GameSim.WON: mode = Mode.WON; mode_t = 0; sfx.charge.stop()
		else:
			if sim.form == GameSim.YELLOW and sim.latch and sim.fire and sim.charge > 1: Game.rumble(0.04 + 0.025 * sim.charge, 0.0, 0.1)      # the shot builds up
			_check_hidden_exits()
	elif mode == Mode.DYING and mode_t > 34: _lose_life()
	elif mode == Mode.WON and mode_t > 30: mode = Mode.SCENE; _finish(_goal)

var _goal := 0

func _on_event(kind: String, at: Vector2, amount: int) -> void:
	if kind == "exit":
		_goal = amount
	if kind in SOUNDS and not (kind == "charge" and amount): _sound(kind)
	match kind:
		"coin":
			coins += 1
			if coins >= 100: coins = 0; _extra_life()
		"life": _extra_life()
		"shoot": sfx.charge.stop(); shot_pose = 8; Game.rumble(0.2 + 0.03 * amount, 0.1 + 0.05 * amount, 0.08 + 0.01 * amount)
		"eat":
			bite_pose = 7
			if amount: _puff(dust, at); Game.rumble(0.45, 0.15, 0.1)
		"hook": Game.rumble(0.35, 0.0, 0.08)
		"switched": Game.rumble(0.25, 0.1, 0.18)
		"puff", "hurt": _puff(ember, at)
		"blast": _puff(ember, at); Game.rumble(0.4, 0.24, 0.15)
		"splash": _puff(drops, at)
		"thud": _puff(dust, at)
		"gate": _banner(("You can now be %s" if sim.allowed[amount] else "No more %s here") % FORMS[amount].capitalize())

func _extra_life() -> void:
	lives = mini(lives + 1, 99); life_won = true; _sound("extra"); Game.rumble(0.4, 0.2, 0.2)

func _check_hidden_exits() -> void:   # doors to the bonus rooms: each opens once
	if mode != Mode.PLAY or sim.state != GameSim.ALIVE: return
	for e: Array in lv.exits:
		if e[2] >= 0: continue
		var to: int = (e[2] & 0x7fff) + 1
		if to in bonus_done or not LevelData.exists(to): continue
		if e[0] >= sim.cx - 8 and e[0] <= sim.cx + 7 and e[1] >= sim.cy - 8 and e[1] <= sim.cy + 7: _sound("exit"); _into_bonus(e); return

func _sound(kind: String) -> void: sfx[kind].play()

func _puff(p: CPUParticles2D, at: Vector2) -> void: p.position = at; p.restart()

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("menu") and mode != Mode.SCENE: _to_menu()

# ---------------------------------------------------------------- building the scene

func _tex(path: String) -> Texture2D: return load(path) if ResourceLoader.exists(path) else null

## The little squares a Furry flies apart into: the filled cells of a 16 by 16 grid over its picture.
func _cut(t: Texture2D) -> Dictionary:
	var a := {}; var im := t.get_image()
	if im.is_compressed(): im.decompress()
	var cell := t.get_height() / 16.0
	for y in 16: for x in 16:
		var c := im.get_pixel(int((x + 0.5) * cell), int((y + 0.5) * cell))
		if c.a > 0.4: a[Vector2i(x, y)] = Color(c, 1.0)
	return a

func _draw_pieces(c: Vector2) -> void:
	var f := sim.form; var old := Game.retro
	var t: Texture2D = tex["old_" + FORMS[f]] if old else frames[f].idle[0]
	var cell := t.get_height() / 16.0; var size := 1.0 if old else 1.5; var n := 0
	var out := 0.0
	var set_: Dictionary = pieces[-f if old else f]
	for p: Vector2i in set_:
		var i := n % 24; n += 1
		var move := sim.ring[i] if ring_was.size() != 24 else ring_was[i].lerp(sim.ring[i], _k)
		out = clampf(move.length() / 10.0, 0, 1)
		var at := c + (Vector2(p) - Vector2(7.5, 7.5)) * size + move
		if not old: things.draw_texture_rect(tex.glow, Rect2(at - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), false, Color(TINT[f], 0.28 * out))
		if old or out < 0.25: things.draw_texture_rect_region(t, Rect2(at - Vector2(size, size) / 2, Vector2(size, size)), Rect2(Vector2(p) * cell, Vector2(cell, cell)))
		else:                    # out in the open: round tufts of fur
			var ink: Color = set_[p]; ink = ink.lerp(TINT[f], 0.35 if ink.s > 0.3 else 0.0)
			things.draw_circle(at, 1.15, ink.darkened(0.45), true, -1.0, true); things.draw_circle(at + Vector2(-0.12, -0.15), 0.9, ink, true, -1.0, true)
			things.draw_circle(at + Vector2(-0.35, -0.4), 0.3, ink.lightened(0.6), true, -1.0, true)

func _seq(pattern: String) -> Array[Texture2D]:
	var a: Array[Texture2D] = []
	for i in 32:
		var t := _tex(pattern % i)
		if t == null: break
		a.append(t)
	return a

func _node(n: Node2D, z: int, draw: Callable, parent: Node2D = world) -> void:
	n.z_index = z; n.draw.connect(draw); parent.add_child(n)

func _build_scene() -> void:
	world.add_child(hd)
	hd.add_child(room)
	var layers := { "back": -20, "terrain": 0, "front": 30 }
	var L: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SKY + "layout.json"))
	for it: Dictionary in L.items:
		var t := _tex(SKY + str(it.file))
		if t: room.add_child(_sprite(t, Vector2(it.x, it.y), Vector2(it.w, it.h), layers.get(it.layer, 0)))
	room.add_child(_sprite(_tex(SKY + "moon.png"), Vector2(528, 24), Vector2(32, 32), -25))
	for k: String in ["glow", "hand"]: tex[k] = _tex(SKY + k + ".png")
	for k: String in ["coin", "exit", "fireball"]: tex[k] = _seq(SKY + k + "_%d.png")
	_node(water_n, -5, _draw_water); _node(tiles_n, 0, _draw_tiles); _node(things, 9, _draw_things); _node(over_n, 22, _draw_over)
	var sh := Shader.new(); sh.code = "shader_type canvas_item; void fragment(){ COLOR = vec4(1.0, 1.0, 1.0, texture(TEXTURE, UV).a); }"
	white = ShaderMaterial.new(); white.shader = sh
	for i in 10:
		var s := Sprite2D.new(); s.centered = false; s.region_enabled = true; s.visible = false; world.add_child(s); bodies.append(s)
	for f in range(1, 5):
		frames[f] = {}
		var dir := "res://assets/player%s/" % ("" if f == 1 else "_" + FORMS[f])
		for k: String in ["idle", "run", "jump", "fall", "shoot", "die", "win", "swim", "climb", "hang", "bite"]: frames[f][k] = _seq(dir + k + "_%d.png")
		tex["old_" + FORMS[f]] = _tex(OLD + "furry_%s.png" % FORMS[f])
		pieces[f] = _cut(frames[f].idle[0])
		pieces[-f] = _cut(tex["old_" + FORMS[f]])
	tex.old_status = _tex(OLD + "status.png")
	glow.texture = tex.glow; glow.scale = Vector2.ONE * 46.0 / tex.glow.get_width(); glow.z_index = 8; world.add_child(glow)
	player.z_index = 10; world.add_child(player)
	dust = _particles(Color(0.93, 0.78, 0.5, 0.8), 10, 0.45, 28.0, 60.0)
	ember = _particles(Color(1.0, 0.55, 0.12, 0.95), 26, 0.55, 70.0, 90.0)
	drops = _particles(Color(0.6, 0.65, 1.0, 0.9), 22, 0.6, 75.0, 220.0)
	for i in 2:
		var r := ColorRect.new(); r.color = Color(0.016, 0.012, 0.05); r.z_index = 40; world.add_child(r); sides.append(r)
	world.add_child(cam); cam.make_current()

func _sprite(t: Texture2D, pos: Vector2, size: Vector2, z: int) -> Sprite2D:
	var s := Sprite2D.new(); s.texture = t; s.centered = false; s.position = pos; s.z_index = z; s.scale = size / t.get_size()
	return s

func _particles(c: Color, n: int, life: float, speed: float, grav: float) -> CPUParticles2D:
	var p := CPUParticles2D.new(); var g := _tex(SKY + "glow.png")
	p.emitting = false; p.one_shot = true; p.explosiveness = 0.95; p.amount = n; p.lifetime = life
	p.direction = Vector2.UP; p.spread = 80; p.gravity = Vector2(0, grav)
	p.initial_velocity_min = speed * 0.3; p.initial_velocity_max = speed
	p.color = c; p.z_index = 14; p.texture = g
	p.scale_amount_min = 3.0 / g.get_width(); p.scale_amount_max = 8.0 / g.get_width()
	var fade := Curve.new(); fade.add_point(Vector2(0, 1)); fade.add_point(Vector2(1, 0)); p.scale_amount_curve = fade
	world.add_child(p)
	return p

func _add_parallax(file: String, factor: float, y: float, h: float, cloud: bool, x0 := 0.0, span := 0.0, drift := 0.0) -> void:
	if not ResourceLoader.exists(file): return
	var s := Sprite2D.new(); s.texture = _tex(file); s.centered = false; s.z_index = -100 + parallax.size(); hd.add_child(s)
	parallax.append({ "node": s, "f": factor, "y": y, "sky": h > 0, "cloud": cloud, "wall": file.ends_with("wall.png"), "x0": x0, "span": span, "drift": drift })
	if not cloud and h == 0.0: s.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED; s.region_enabled = true

func _build_hud() -> void:
	var layer := hud; layer.layer = 5; add_child(layer)
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); layer.add_child(root)
	var font: Font = load("res://assets/fonts/LuckiestGuy.ttf")
	var mk := func(size: int, align: int, preset: int) -> Label:
		var l := Label.new()
		l.add_theme_font_override("font", font); l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", Color(1, 0.86, 0.45))
		l.add_theme_color_override("font_outline_color", Color(0.13, 0.05, 0.12)); l.add_theme_constant_override("outline_size", size / 4)
		l.horizontal_alignment = align; root.add_child(l)
		l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 36)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH if align == HORIZONTAL_ALIGNMENT_CENTER else (Control.GROW_DIRECTION_BEGIN if align == HORIZONTAL_ALIGNMENT_RIGHT else Control.GROW_DIRECTION_END)
		return l
	hud_coins = mk.call(48, HORIZONTAL_ALIGNMENT_LEFT, Control.PRESET_TOP_LEFT)
	hud_time = mk.call(48, HORIZONTAL_ALIGNMENT_CENTER, Control.PRESET_CENTER_TOP)
	hud_lives = mk.call(48, HORIZONTAL_ALIGNMENT_RIGHT, Control.PRESET_TOP_RIGHT)
	hint = Game.hint_line(28, Color(1, 0.86, 0.45), Color(0.13, 0.05, 0.12), 7); root.add_child(hint)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE); hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.offset_right = -36; hint.offset_top = -36; hint.offset_bottom = -36
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud_forms.draw.connect(_draw_forms); root.add_child(hud_forms)
	hud_forms.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)

func _load_sounds() -> void:   # effect n in fury.exe plays sample n+1
	for k: String in SOUNDS:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/sfx/sample%02d.wav" % SOUNDS[k]); p.volume_db = -6.0 if Game.sounds else -80.0
		add_child(p); sfx[k] = p

func _bind_input() -> void:
	if InputMap.has_action("fire"): return
	var map := {
		"left": [KEY_LEFT, KEY_A], "right": [KEY_RIGHT, KEY_D], "jump": [KEY_UP, KEY_W], "up": [KEY_UP, KEY_W], "down": [KEY_DOWN, KEY_S], "fire": [KEY_SPACE, KEY_CTRL], "menu": [KEY_ESCAPE, KEY_F10] }
	var pad := { "left": [JOY_BUTTON_DPAD_LEFT], "right": [JOY_BUTTON_DPAD_RIGHT], "up": [JOY_BUTTON_DPAD_UP], "down": [JOY_BUTTON_DPAD_DOWN], "jump": [JOY_BUTTON_A, JOY_BUTTON_DPAD_UP],
		"fire": [JOY_BUTTON_X, JOY_BUTTON_B, JOY_BUTTON_RIGHT_SHOULDER], "menu": [JOY_BUTTON_BACK] }
	for a: String in map:
		InputMap.add_action(a, 0.5)
		for k: int in map[a]:
			var e := InputEventKey.new(); e.physical_keycode = k; e.device = -1; InputMap.action_add_event(a, e)
		for k: int in pad[a]:
			var b := InputEventJoypadButton.new(); b.button_index = k; b.device = -1; InputMap.action_add_event(a, b)
	for s: Array in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["up", JOY_AXIS_LEFT_Y, -1.0], ["down", JOY_AXIS_LEFT_Y, 1.0], ["fire", JOY_AXIS_TRIGGER_RIGHT, 1.0]]:
		var m := InputEventJoypadMotion.new(); m.axis = s[1]; m.axis_value = s[2]; m.device = -1; InputMap.action_add_event(s[0], m)

# ---------------------------------------------------------------- drawing

var _k := 0.0
var _note := ""
var _note_t := 0.0
var _seen := PackedByteArray()

func _banner(s: String) -> void: _note = s; _note_t = 3.5

func _process(d: float) -> void:
	if sim == null: return
	clock += d; _note_t -= d
	_k = Engine.get_physics_interpolation_fraction()
	var c := prev_c.lerp(sim.center() + sim.climb_offset(), _k)
	if sim.state == GameSim.TELEPORT and sim.state_t < 65:
		c = Vector2(sim.tp_from).lerp(Vector2(sim._to) + Vector2(8, 8), smoothstep(6.0, 64.0, sim.state_t + _k))
	_draw_camera(c); _draw_player(c); _draw_bodies()
	hd.visible = not Game.retro; tiles_n.visible = Game.retro or number != 1
	if sim.tiles != _seen: _seen = sim.tiles.duplicate(); tiles_n.queue_redraw()
	if tiles_n.has_meta("retro") and tiles_n.get_meta("retro") != Game.retro: tiles_n.queue_redraw()
	tiles_n.set_meta("retro", Game.retro)
	water_n.queue_redraw(); things.queue_redraw(); over_n.queue_redraw(); hud_forms.queue_redraw()
	_draw_hud(c, d)

func _draw_hud(c: Vector2, d: float) -> void:
	hud_coins.text = "Coins  %d" % coins; hud_lives.text = "Lives  %d" % lives
	var sec := maxi(sim.time_left, 0) / 30; hud_time.text = "%d:%02d" % [sec / 60, sec % 60]
	hud_time.modulate = Color(1, 0.4, 0.3) if sec < 15 and int(clock * 3) % 2 else Color.WHITE
	var to := get_viewport().get_canvas_transform()
	for l: Label in [hud_coins, hud_time, hud_lives]:   # step aside when the player is behind the text
		l.modulate.a = move_toward(l.modulate.a, 0.18 if l.get_global_rect().grow(50).has_point(to * c) else 1.0, d * 5.0)
	var p := Game.pad; var t := ""
	var n := 0; for f in range(1, 5): n += sim.allowed[f]
	if sim.state == GameSim.SWITCHING: t = "Left and right choose    %s finishes" % Game.press("south", "Up", 40)
	elif _note_t > 0: t = _note
	elif clock < 9.0:
		var power: String = ["", "%s fires, hold for a bigger shot", "%s bites beside you, or below if you let go", "Hold %s for a rope; up and down climb it", "%s blows bubbles underwater; down dives"][sim.form]
		t = ("Stick moves    %s jumps, hold to bounce higher    " % Game.press("south", "", 40) if p else "Arrows move and jump, hold Up to bounce higher    ") + power % Game.press("west", "Space", 40)
		if n > 1: t += "\nStand still and press down to change Furry"
	hint.offset_left = lerpf(84.0, 128.0, _panel_big) * 4.72 + 36     # keep clear of the portraits
	if hint.text != t: hint.text = t
	hint.modulate.a = 1.0 if sim.state == GameSim.SWITCHING or _note_t > 0 else clampf(9.0 - clock, 0, 1)

## The four Furries, bottom left as in the original: framed = who you are, bright = you can change to it, dark = not in this level.
func _draw_forms() -> void:
	var choosing := sim.state == GameSim.SWITCHING
	_panel_big = move_toward(_panel_big, 1.0 if choosing else 0.0, 0.12)
	var s := lerpf(84.0, 128.0, _panel_big); var gap := s * 0.12
	var y := -s - gap * 3; var x := gap * 2
	if Game.retro:
		hud_forms.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		for f in range(1, 5):
			var row := 0 if f == sim.form else (1 if sim.allowed[f] else 2)
			hud_forms.draw_texture_rect_region(tex.old_status, Rect2(x + (f - 1) * s, y, s, s), Rect2(row * 64 + (f - 1) * 16, 0, 16, 16))
		return
	hud_forms.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	var tray := StyleBoxFlat.new(); tray.bg_color = Color(0.05, 0.03, 0.14, 0.72); tray.set_corner_radius_all(int(s * 0.24))
	tray.border_color = Color(0.45, 0.30, 0.65, 0.8); tray.set_border_width_all(3)
	hud_forms.draw_style_box(tray, Rect2(x - gap, y - gap, (s + gap) * 4 + gap, s + gap * 2))
	for f in range(1, 5):
		var on := f == sim.form; var can: bool = sim.allowed[f] or on; var r := Rect2(x + (f - 1) * (s + gap), y, s, s)
		var box := StyleBoxFlat.new(); box.set_corner_radius_all(int(s * 0.18))
		box.bg_color = Color(TINT[f], 0.30) if on else Color(0.12, 0.09, 0.26, 0.8 if can else 0.35)
		if on: box.border_color = Color(1, 0.86, 0.45); box.set_border_width_all(int(s * 0.06))
		hud_forms.draw_style_box(box, r)
		var hop := absf(sin(clock * 6.0)) * s * 0.06 if on and choosing else 0.0
		var g := r.grow(s * (0.04 if on else -0.06)); g.position.y -= hop
		hud_forms.draw_texture_rect(frames[f].idle[0], g, false, Color.WHITE if can else Color(0.05, 0.04, 0.12, 0.75))

var _panel_big := 0.0

func _draw_camera(c: Vector2) -> void:
	var v := get_viewport_rect().size; var z := v.y / VIEW_H; var view := v / z; var half := view / 2
	cam.zoom = Vector2(z, z)
	cam.position.x = W / 2.0 if view.x >= W else clampf(c.x, half.x, W - half.x)
	cam.position.y = clampf(c.y, half.y, maxf(half.y, H - half.y))
	var tl := cam.position - half
	sides[0].position = Vector2(-600, -50); sides[0].size = Vector2(600, H + 100); sides[1].position = Vector2(W, -50); sides[1].size = Vector2(600, H + 100)
	for p in parallax:
		var n: Sprite2D = p.node; var ts := n.texture.get_size(); var s := 1.0 / 6.0
		if p.sky: s = maxf(view.x / ts.x, view.y / ts.y); n.scale = Vector2(s, s); n.position = tl
		elif p.cloud:
			n.scale = Vector2(s, s); n.visible = tl.y < 260
			var span: float = maxf(p.span, view.x + ts.x / 3.0)
			n.position = tl + Vector2(fposmod(p.x0 - tl.x * p.f + clock * p.drift, span) - ts.x / 6.0, p.y - tl.y * 0.3)
		elif p.wall:
			s = 0.25; n.scale = Vector2(s, s); n.position = tl; n.region_rect = Rect2(tl * p.f / s, view / s)
		else:
			n.visible = lv.h < 24 or place != "desert"   # the desert's tall levels are mostly indoors
			n.scale = Vector2(s, s); n.region_rect = Rect2(tl.x * p.f / s, 0, view.x / s, ts.y)
			n.position = Vector2(tl.x, H - 14 - ts.y * s + (H - VIEW_H - tl.y) * p.f)

func _draw_tiles() -> void:
	var old := Game.retro; var t: Texture2D = tex.old_tiles if old else tex.tiles; var wet: Texture2D = tex.old_wet if old else tex.wet
	tiles_n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if old else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	if old: tiles_n.draw_rect(Rect2(0, 0, W, H), Color(look.air as String))
	for ty in lv.h:
		for tx in lv.w:
			var i := (ty * LevelData.COLS + tx) * 2; var a := sim.tiles[i]; var b := sim.tiles[i + 1]
			var r := Rect2(tx * 16, ty * 16, 16, 16)
			if a == 0 and b <= 6 and place != "ending":      # nothing, or something to pick up; in some worlds "nothing" is a plain wall
				if look.empty: continue
				b = 0
			var cut := Rect2()                      # the part of this tile that lies in a pool: there the game draws the water itself
			if wet and a + b * 20 in _wet:
				for z: Array in lv.water:
					if not z.is_empty(): cut = r.intersection(_pool(z))
					if cut.has_area(): break
			if not cut.has_area(): _part(t, r, r, a, b, old); continue
			_part(wet, r, cut, a, b, old)
			_part(t, r, Rect2(r.position.x, r.position.y, 16, cut.position.y - r.position.y), a, b, old)
			_part(t, r, Rect2(r.position.x, cut.end.y, 16, r.end.y - cut.end.y), a, b, old)
			_part(t, r, Rect2(r.position.x, cut.position.y, cut.position.x - r.position.x, cut.size.y), a, b, old)
			_part(t, r, Rect2(cut.end.x, cut.position.y, r.end.x - cut.end.x, cut.size.y), a, b, old)

func _part(t: Texture2D, tile: Rect2, r: Rect2, a: int, b: int, old: bool) -> void:   # all or part of one tile
	if not r.has_area(): return
	var k := 1.0 if old else 6.0
	var at := Vector2(a, b) * 16.0 if old else Vector2(a, b) * CELL + Vector2(8, 8)
	tiles_n.draw_texture_rect_region(t, r, Rect2(at + (r.position - tile.position) * k, r.size * k))

func _pool(z: Array) -> Rect2: return Rect2(z[0], z[1], z[2] - z[0] + 1, maxi(z[3] - z[1] + 1, 0))

func _pool_drawn(z: Array) -> Rect2:   # neighbouring pools share a row or column of pixels: paint it once
	var r := _pool(z)
	var shared := func(x: int, y: int) -> bool:
		for o: Array in sim.water:
			if not o.is_empty() and o != z and o[3] > o[1] and x >= o[0] and x <= o[2] and y >= o[1] and y <= o[3] and (o[1] == z[3] or o[0] == z[2]): return true
		return false
	if shared.call(z[0], z[3]) and shared.call(z[2], z[3]): r.size.y -= 1
	if shared.call(z[2], z[1]) and shared.call(z[2], z[3]): r.size.x -= 1
	return r

func _draw_water() -> void:
	for z: Array in sim.water:
		if not z.is_empty() and z[3] > z[1]: water_n.draw_rect(_pool_drawn(z), _pool_colour if Game.retro else (Color(0.10, 0.13, 0.50, 0.88) if place == "desert" else Color(_pool_colour, 0.9)))

## The factory's pits of molten metal are plain cream in the original: only their surface is dangerous, the rest is wall.
func _find_metal() -> void:
	_metal.clear()
	if place != "factory": return
	for z: Array in lv.danger:
		var tx: int = (z[0] + z[2]) >> 5; var ty: int = (z[3] + 6) >> 4; var top := ty
		while ty < lv.h and _is_cream(tx, ty): ty += 1
		if ty > top: _metal.append(Rect2(z[0], z[1], z[2] - z[0] + 1, ty * 16 - z[1]))
var _metal: Array[Rect2] = []

func _is_cream(tx: int, ty: int) -> bool:
	var i := (ty * LevelData.COLS + tx) * 2; var c: float = look.flat.get(str(lv.tiles[i] + 20 * lv.tiles[i + 1]), -1.0)
	return c >= 0 and Color(look.colours[int(c)] as String).r > 0.75

func _bubbles(x0: float, x1: float, y0: float, y1: float, c: Color) -> void:   # they rise and burst
	for n in int((x1 - x0) / 14.0) + 1:
		var h := fposmod(sin(n * 127.1) * 43758.5, 1.0); var t := fposmod(clock * (0.35 + 0.4 * h) + h * 9.0, 1.0)
		over_n.draw_circle(Vector2(minf(x0 + n * 14.0 + h * 9.0, x1), lerpf(minf(y1, y0 + 26.0), y0, t)), 0.8 + 1.5 * t, Color(c, 0.6 * sin(t * PI)), true, -1.0, true)

func _draw_over() -> void:       # water tint and ripples in front of whoever is swimming
	if Game.retro: return
	var tint := Color(0.16, 0.25, 0.85, 0.20); var foam := Color(0.62, 0.72, 1.0, 0.75)
	if place != "desert": tint = Color(_pool_colour.lightened(0.15), 0.30); foam = Color(_pool_colour.lerp(Color(0.85, 0.95, 1.0), 0.62), 0.8)
	for q in _metal:
		var beat := 0.5 + 0.5 * sin(clock * 2.2); var pale := Color(1, 0.80, 0.20, 0.55); var deep := Color(1, 0.28, 0.02, 0.85)
		over_n.draw_polygon([q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)], [pale, pale, deep, deep])
		for k in 4: over_n.draw_rect(Rect2(q.position.x, q.position.y - 3.0 * (k + 1), q.size.x, 3.0 * (k + 1)), Color(1, 0.5, 0.1, 0.05 + 0.03 * beat))
		over_n.draw_line(q.position, Vector2(q.end.x, q.position.y), Color(1, 0.97, 0.75, 0.9), 1.3, true)
		_bubbles(q.position.x, q.end.x, q.position.y, q.end.y, Color(1, 0.95, 0.6))
	for z: Array in lv.drown: _bubbles(z[0], z[2], z[1], z[3], Color(0.75, 1.0, 0.45))    # poison
	for z: Array in sim.water:
		if z.is_empty() or z[3] <= z[1]: continue
		var r := _pool_drawn(z); over_n.draw_rect(r, tint)
		if sim.water_at(z[0] + 1, z[1] - 1) >= 0: continue
		var line := PackedVector2Array()
		for px in range(0, int(r.size.x) + 1, 4): line.append(r.position + Vector2(minf(px, r.size.x), sin(clock * 2.6 + px * 0.21) * 0.7 + sin(clock * 1.7 - px * 0.09) * 0.6))
		if line.size() > 1: over_n.draw_polyline(line, foam, 1.1, true)

func _tile_pic(at: Vector2, row: int, size := 16.0) -> void:
	things.draw_texture_rect_region(tex.old_tiles if Game.retro else tex.tiles, Rect2(at - Vector2(size - 16, size - 16) / 2, Vector2(size, size)), Rect2(0, row * 16, 16, 16) if Game.retro else Rect2(8, row * CELL + 8, 96, 96))

func _draw_things() -> void:
	things.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if Game.retro else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	var v := get_viewport_rect().size / cam.zoom; var a := Vector2i((cam.position - v / 2) / 16) ; var b := Vector2i((cam.position + v / 2) / 16)
	for ty in range(maxi(a.y, 0), mini(b.y + 1, lv.h)):
		for tx in range(maxi(a.x, 0), mini(b.x + 1, lv.w)):
			var i := (ty * LevelData.COLS + tx) * 2; var row := sim.tiles[i + 1]
			if sim.tiles[i] != 0 or row < 1 or row > 6 or place == "ending": continue
			var at := Vector2(tx * 16, ty * 16)
			if row == 1 and not Game.retro and place not in ["lagoon", "forest"]:     # those two have pearls and nuts
				things.draw_texture_rect(tex.coin[(int(clock * 10) + tx + ty) % tex.coin.size()], Rect2(at, Vector2(16, 16)), false)
			else: _tile_pic(at + Vector2(0, 0.0 if row > 3 or Game.retro else sin(clock * 3 + tx) * 1.2), row, 16.0 if row > 3 or Game.retro else 18.0)
	if not Game.retro:
		for d in _doors: things.draw_texture_rect(tex.exit[int(clock * 12) % 8], Rect2(d - Vector2(17, 17), Vector2(34, 34)), false)
	for i in 20:                                  # gates that give or take a Furry
		var z: Array = lv.gates[i]
		if z.is_empty(): continue
		var form: int = [2, 3, 1, 4][i / 5]; var r := _pool(z)
		for n in 34:
			var h := fposmod(sin(n * 127.1 + i * 31.7) * 43758.5, 1.0); var g := fposmod(sin(n * 311.7 + i * 7.3) * 24634.6, 1.0)
			var p := r.position + Vector2(h * r.size.x + sin(clock * 2 + n) * 1.5, fposmod(g * r.size.y - clock * (8 + 14 * h), r.size.y))
			var s := 2.5 + 3.5 * absf(sin(clock * 3 + n * 1.7))
			things.draw_texture_rect(tex.glow, Rect2(p - Vector2(s, s), Vector2(s, s) * 2), false, TINT[form])
	for i in 5:                                   # wind and water currents
		if lv.currents[i].is_empty() or not sim.current_on[i] or not (int(lv.currents[i][4]) & 8): continue
		var z: Array = lv.currents[i]; var kind: int = int(z[4]) & 3; var dir: Vector2 = [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT][kind]
		var far := _reach(z, dir)
		for n in 22:
			var h := fposmod(sin(n * 91.3 + i) * 9631.7, 1.0); var t := fposmod(h * 7.0 + clock * (1.1 + h), 1.0)
			var base := Vector2(lerpf(z[0], z[2], fposmod(h * 13, 1.0)), lerpf(z[1], z[3], fposmod(h * 29, 1.0)))
			var p := base + dir * far * t
			things.draw_line(p, p + dir * 5, Color(0.75, 0.85, 1.0, 0.55 * sin(t * PI)), 1.0, true)
	for t: Array in lv.teleports:
		for n in 3:
			var s := 9.0 + n * 5 + 2 * sin(clock * 5 + n)
			things.draw_texture_rect(tex.glow, Rect2(Vector2(t[0], t[1]) - Vector2(s, s), Vector2(s, s) * 2), false, Color(0.7, 0.55, 1.0, 0.35))
	if sim.rope or sim.hook:
		var line := PackedVector2Array([Vector2(sim.ax, sim.ay)])
		for i in range(sim.bends - 1, -1, -1): line.append(Vector2(sim.knots[i].x, sim.knots[i].y))
		var body := prev_c.lerp(sim.center(), _k)
		if not Game.retro:   # it ends in the hands, not in the belly: above the head when hanging, at the side when pulling a crate
			body = body.move_toward(line[0], HANDS - 1.5) if sim.rope else body + Vector2(9.5 * signf(line[0].x - body.x), 3.8)
		line.insert(0, body)
		_draw_rope(line)
	if sim.state == GameSim.SWITCHING and sim.ring.size() == 24: _draw_pieces(prev_c.lerp(sim.center(), _k))
	for s in sim.shots:
		if s.gone: continue
		var t: Texture2D = tex.fireball[int(clock * 15) % tex.fireball.size()]; var size: float = 16.0 * (0.6 + s.power / 20.0)
		var p := Vector2(s.x + 8 - s.v * (1.0 - _k), s.y + 3); var wide := size * t.get_width() / t.get_height()
		things.draw_set_transform(p, 0, Vector2(signf(s.v), 1)); things.draw_texture_rect(t, Rect2(-wide / 2, -size / 2, wide, size), false); things.draw_set_transform(Vector2.ZERO)
	for s in sim.bubbles:
		var p := Vector2(s.x - s.vx * (1.0 - _k) / 2.0, s.y - s.vy * (1.0 - _k) / 2.0)
		things.draw_circle(p, 2.2, Color(0.6, 0.8, 1.0, 0.35)); things.draw_arc(p, 2.2, 0, TAU, 14, Color(0.85, 0.93, 1.0, 0.9), 0.6, true)
	for s in sim.darts:
		var o: int = (s.dir + (24 if s.kind == 4 else (48 if s.kind == 5 else 0))) * 2
		var p := Vector2(s.x - GameSim.DIRS[o] * (1.0 - _k), s.y - GameSim.DIRS[o + 1] * (1.0 - _k)) / 4.0 + Vector2(1.5, 1.5)
		things.draw_texture_rect(tex.glow, Rect2(p - Vector2(7, 7), Vector2(14, 14)), false, Color(1.0, 0.45, 0.2, 0.7)); things.draw_circle(p, 2.0, Color(1, 0.9, 0.6))

const HANDS := 8.7                 # from the middle of the hanging Furry up to its hands
func _draw_rope(line: PackedVector2Array) -> void:   # two strands twisted together, counted from the wall so that the twist stays still
	things.draw_polyline(line, Color(0.23, 0.11, 0.05), 1.5, true); things.draw_polyline(line, Color(0.93, 0.76, 0.45), 0.85, true)
	for i in range(line.size() - 1, 0, -1):
		var d := line[i].direction_to(line[i - 1]); var across := d.orthogonal() * 0.4; var far := line[i].distance_to(line[i - 1]); var at := 1.5
		while at < far - 1.0:
			var p := line[i] + d * at; things.draw_line(p - across - d * 0.35, p + across + d * 0.35, Color(0.55, 0.33, 0.13), 0.35, true); at += 1.6
	things.draw_circle(line[line.size() - 1], 1.1, Color(0.23, 0.11, 0.05)); things.draw_circle(line[line.size() - 1], 0.65, Color(0.93, 0.76, 0.45))

func _reach(z: Array, dir: Vector2) -> float:   # how far a current's streaks travel: across its own area, but never tiny
	return maxf(absf(dir.x) * (z[2] - z[0]) + absf(dir.y) * (z[3] - z[1]), 26.0)

func _draw_bodies() -> void:
	for s in sim.sprites:
		var n := bodies[s.i]; var f := s.st().frames[s.frame]
		n.visible = s.active != 0 and s.active != 4 and f.size.y > 0
		if number == 1 and not Game.retro and s.i in [0, 1, 2, 4, 5]: n.visible = false   # part of level 1's painted scenery
		if not n.visible: continue
		var from: Vector2 = prev_box.get(s.i, Vector2(s.x, s.y)); var to := Vector2(s.x, s.y)
		n.position = to if from.distance_to(to) > 24 else from.lerp(to, _k)
		n.z_index = 2 if s.d.layer == 0 and s.st().gravity != 2 else (20 if s.d.layer == 2 else 5)
		n.material = white if s.active == 10 else null
		if Game.retro:
			n.texture = tex.old_objects; n.region_rect = Rect2(f); n.scale = Vector2.ONE; n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		elif number == 1 and s.i == 3:
			n.texture = tex.hand; n.region_rect = Rect2(Vector2.ZERO, tex.hand.get_size()); n.scale = Vector2.ONE * 18.0 / tex.hand.get_height()
			n.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
		else:
			n.texture = tex.objects; n.region_rect = Rect2(f.position * 6, f.size * 6); n.scale = Vector2.ONE / 6.0
			n.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE

func _draw_player(c: Vector2) -> void:
	player.position = c; player.rotation = 0; player.modulate = Color.WHITE
	player.visible = sim.state != GameSim.SWITCHING and not (sim.state == GameSim.TELEPORT and sim.state_t > 4 and sim.state_t < 62)
	glow.position = c; glow.visible = mode != Mode.DYING and not Game.retro
	var tone: Color = TINT[sim.form]; tone.a = 0.2 + (sim.charge * 0.03 if sim.latch and sim.form == 1 else 0.0) + (0.0 if player.visible else 0.6); glow.modulate = tone
	player.flip_h = sim.facing < 0
	if Game.retro:
		player.visible = player.visible and mode != Mode.DYING
		if not _atlas: _atlas = AtlasTexture.new()
		_atlas.atlas = tex["old_" + FORMS[sim.form]]; _atlas.region = Rect2((int(absf(c.x) / 4) % 8 if absi(sim.vx) > 20 else 0) * 16, 0, 16, 16)
		_fit(player, _atlas, 16, true); return
	var a := "idle"; var i := 0
	if mode == Mode.DYING: a = "die"; i = mini(mode_t / 4, 5); player.visible = mode_t < 28
	elif sim.state == GameSim.WON: a = "win"; i = int(clock * 8)
	elif sim.rope: a = "hang"; i = 1 if fmod(clock, 3.2) > 2.6 else 0; player.rotation = Vector2.DOWN.angle_to(c - Vector2(sim.ax, sim.ay))   # in line with the rope; a wink now and then
	elif sim.climb: a = "climb"; i = sim.climb_t / 3
	elif sim.swim: a = "swim"; i = int(clock * (9 if absi(sim.vx) + absi(sim.vy) > 40 else 4))
	elif bite_pose > 0: a = "bite"; i = (7 - bite_pose) / 2
	elif (sim.form == 1 and sim.latch) or shot_pose > 0: a = "shoot"; i = 1 if shot_pose > 0 else 0
	elif not sim.on_ground and absi(sim.vy) > 40: a = "jump" if sim.vy < 0 else "fall"; i = int(clock * 8)
	elif absi(sim.vx) > 14: a = "run"; i = int(absf(c.x) / 4.5)
	else: i = 3 if fmod(clock, 3.2) > 3.05 else int(clock * 4) % 3
	var set_: Dictionary = frames[sim.form]
	if set_[a].is_empty(): a = { "swim": "run", "climb": "jump", "hang": "jump", "bite": "shoot" }[a]
	_fit(player, set_[a][i % set_[a].size()], 24.0, false)

var _atlas: AtlasTexture

func _fit(s: Sprite2D, t: Texture2D, size: float, nearest: bool) -> void:
	s.texture = t; s.scale = Vector2.ONE * size / t.get_height()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if nearest else CanvasItem.TEXTURE_FILTER_PARENT_NODE
