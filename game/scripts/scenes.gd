class_name Scenes
extends CanvasLayer
## The full-screen moments between levels: island map, world picture, wooden sign, and the little death scenes.
## Use:  await scenes.sign_text("...")    Any key or button moves on.

const DIR := "res://assets/scenes/"
var back := ColorRect.new()
var pic := TextureRect.new()
var soft := TextureRect.new()
var text := Label.new()
var hint: RichTextLabel = Game.hint_line(26, Color(1, 0.9, 0.6, 0.8), Color(0.1, 0.05, 0.1), 8)
var busy := false
var _skip := false
var _frames: AtlasTexture = null
var _t := 0.0
var _zoom_to := Vector2(-1, -1)
var words: Dictionary

func _ready() -> void:
	layer = 20; visible = false
	words = JSON.parse_string(FileAccess.get_file_as_string("res://data/messages.json"))
	back.color = Color(0.015, 0.012, 0.05)
	for c: Control in [back, soft, pic]:
		add_child(c)
		if c != pic: c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for r: TextureRect in [soft, pic]: r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.set_anchors_preset(Control.PRESET_TOP_LEFT); pic.stretch_mode = TextureRect.STRETCH_SCALE
	soft.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; soft.self_modulate = Color(0.32, 0.32, 0.4)
	var font: Font = load("res://assets/fonts/LuckiestGuy.ttf")
	text.add_theme_font_override("font", font); text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; add_child(text)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF; add_child(hint)
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; text.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 30)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH; hint.grow_vertical = Control.GROW_DIRECTION_BEGIN

func _style(size: int, ink: Color, edge: Color, outline: int) -> void:
	text.add_theme_font_size_override("font_size", size); text.add_theme_color_override("font_color", ink)
	text.add_theme_color_override("font_outline_color", edge); text.add_theme_constant_override("outline_size", outline)

## The island, moving in on the world that comes next.
const MAP := { "Desert": Vector2(0.17, 0.42), "Lagoon": Vector2(0.30, 0.82), "Forest": Vector2(0.45, 0.33), "Pyramid": Vector2(0.22, 0.32),
	"Mountain": Vector2(0.58, 0.18), "Factory": Vector2(0.48, 0.57), "Village": Vector2(0.67, 0.47), "Castle": Vector2(0.83, 0.25) }

func map(world: String) -> void:
	_style(84, Color(1, 0.86, 0.45), Color(0.13, 0.05, 0.12), 22); text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if not MAP.has(world): return      # the Machine stands out at sea, off the map
	_zoom_to = MAP[world]
	await _show("map.png", "The " + world, 5.0)
	_zoom_to = Vector2(-1, -1); pic.scale = Vector2.ONE
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func world_picture(world: String) -> void:
	await _show("world_%s.png" % world.to_lower(), "", 12.0)

func welcome(world: String, number: int) -> void:
	var last := "level %d!" % number if number else "The way out is up!"
	await sign_text("%s\n%s %s\n%s" % [words.hello.pick_random(), words.kind.pick_random(), world, last])

func too_late() -> void: await sign_text(str(words.late.pick_random()).replace("|", "\n"))
func game_over() -> void: await sign_text(str(words.over.pick_random()).replace("|", "\n"))

func sign_text(s: String) -> void:
	_style(100, Color(0.30, 0.13, 0.05), Color(1, 0.90, 0.68), 14)
	await _show("sign.png", s, 60.0)

## kind: hurt, drowned, late or extra_life. Sixteen frames each.
func little(kind: String) -> void:
	_frames = AtlasTexture.new(); _frames.atlas = load(DIR + kind + ".png")
	await _show("", "", 2.6)
	_frames = null

## A big moment: like the little scenes, with words above it, going round until a button is pressed.
func moment(kind: String, words_: String) -> void:
	_style(84, Color(1, 0.86, 0.45), Color(0.13, 0.05, 0.12), 22); text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var file := DIR + kind + ".png"; busy = true
	ResourceLoader.load_threaded_request(file)      # these are big: loading them here would freeze the picture
	while ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await get_tree().process_frame
	_frames = AtlasTexture.new(); _frames.atlas = ResourceLoader.load_threaded_get(file); _round = true
	_sides = load(DIR + kind + "_sides.png")
	await _show("", words_, 8.0)
	_frames = null; _round = false; _sides = null; text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

var _round := false
var _sides: Texture2D = null      # the scene carried on to the left and right, for wide screens

func _show(file: String, s: String, hold: float) -> void:
	busy = true; _skip = false; _t = 0.0; text.text = s
	var t: Texture2D = load(DIR + file) if file != "" else _frames
	pic.texture = t; _on_sign = file == "sign.png"
	soft.self_modulate = Color.WHITE if _sides else Color(0.32, 0.32, 0.4)
	soft.texture = _sides if file == "" else (load(DIR + "world_desert.png") if _on_sign else t)
	hint.text = "Press " + Game.press("south", "Space", 38); hint.visible = hold > 4.0
	visible = true; _lay_out()
	for c: Control in [pic, soft, text, hint]: c.modulate.a = 0.0
	while _t < 0.3: await get_tree().process_frame
	_skip = false
	while _t < hold and not _skip: await get_tree().process_frame
	var end := _t
	while _t < end + 0.25:
		for c: Control in [pic, soft, text, hint]: c.modulate.a = 1.0 - (_t - end) / 0.25
		await get_tree().process_frame
	visible = false; busy = false

var _on_sign := false

## Wide pictures (3440x1440) fill the screen; their middle 2304 always stays in view, whatever the monitor's shape.
func _lay_out() -> void:
	var v := get_viewport().get_visible_rect().size; var t := pic.texture.get_size(); var is_wide := t.x > t.y * 2.0
	var s := minf(maxf(v.x / t.x, v.y / t.y), v.x / (t.x * 0.67)) if is_wide else minf(v.x / t.x, v.y / t.y)
	pic.size = t * s; pic.position = (v - pic.size) / 2.0
	if _on_sign:                 # the clear wood between the two hands
		text.position = pic.position + Vector2(0.19, 0.33) * pic.size; text.size = Vector2(0.585, 0.31) * pic.size
		text.add_theme_font_size_override("font_size", int(pic.size.y * 0.088))
	else: text.position = Vector2(0, 40); text.size = v - Vector2(0, 40)

func _process(d: float) -> void:
	if not visible: return
	_t += d; _lay_out()
	if _t < 0.35: for c: Control in [pic, soft, text, hint]: c.modulate.a = clampf(_t / 0.3, 0, 1)
	if _frames:
		var cell := Vector2(_frames.atlas.get_size()) / 4.0; var i := int(_t * 8.0) % 16 if _round else mini(int(_t * 8.0), 15)
		_frames.region = Rect2(Vector2(i % 4, i / 4) * cell, cell)
	if _zoom_to.x >= 0:
		var k := 1.0 + 0.9 * smoothstep(1.0, 5.0, _t)
		pic.pivot_offset = pic.size * Vector2((_zoom_to.x - 0.5) * 0.67 + 0.5, _zoom_to.y); pic.scale = Vector2(k, k)

func _input(e: InputEvent) -> void:
	if not visible: return
	if e.is_echo(): return
	if e.is_pressed() and (e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton):
		if e is InputEventKey and e.physical_keycode in [KEY_F2, KEY_M, KEY_F11]: return
		_skip = true; get_viewport().set_input_as_handled()
