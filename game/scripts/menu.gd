extends Node2D
## Title picture and menu. Positions are the original's, on its 320x200 screen, scaled to the window height and centred.
## (fury.exe segment 7b9d: title 12af, main menu 06e5, restart page 08c4, music 0ac1, sounds 0bf6)

enum Page { TITLE, MAIN, RESTART, SOUNDS, MUSIC }
const ART := "res://assets/menu/"
const OLD := "res://assets/original/menu/"
const YELLOW := Color(1, 0.86, 0.35)

static var skip_title := false       # set when coming back from a level
var page := Page.TITLE
var sel := 0
var clock := 0.0
var rested := DisplayServer.mouse_get_position()      # where the pointer was when this page opened
var page_t := 0.0
var opened := 0                      # frame the page opened on; the press that opened it must not also choose something
var glove := Vector2(104, 104)
var leaving := -1.0
var font: Font = load("res://assets/fonts/LuckiestGuy.ttf")
var chars: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/menu_font.json"))
var cache := {}
var s := 1.0
var ox := 0.0
var oy := 0.0
var view := Vector2.ZERO

func _ready() -> void:
	if OS.has_environment("FURY_LEVEL") and not skip_title:      # for testing: straight into a level
		get_tree().change_scene_to_file.call_deferred("res://main.tscn"); return
	RenderingServer.set_default_clear_color(Color.BLACK)
	Game.play("menu")
	if skip_title: _open(Page.MAIN)

func items() -> Array:                 # [text, y of the text]
	var g := []
	if page == Page.MAIN or page == Page.RESTART:
		var ys: Array = [40, 55, 70, 85] if page == Page.MAIN else [70, 85, 100, 115]
		for i in 4: g.append(["Game %s: %s" % ["ABCD"[i], Game.world_name(Game.levels[i])], ys[i]])
		if page == Page.MAIN: g.append_array([["New game", 109], ["Sounds setup", 126], ["Choice of music", 140], ["Vibration: %s" % ("on" if Game.vibration else "off"), 154], ["Quit", 170]])
		else: g.append(["Return to menu", 145])
	return g

func _open(p: Page) -> void:
	page = p; page_t = 0.0; opened = Engine.get_process_frames(); rested = DisplayServer.mouse_get_position()
	match p:
		Page.MAIN: sel = Game.slot if Game.used else 4
		Page.RESTART: sel = Game.slot
		Page.SOUNDS: glove.x = _glove_x()
		Page.MUSIC: glove.x = _glove_x()

func _glove_x() -> float:
	return (104.0 if Game.sounds else 296.0) if page == Page.SOUNDS else (296.0 if Game.fun_music else 104.0)

func _process(d: float) -> void:
	clock += d; page_t += d
	if leaving >= 0.0:
		leaving += d
		if leaving > 0.3: get_tree().change_scene_to_file("res://main.tscn"); set_process(false)
	elif page != Page.TITLE and Engine.get_process_frames() > opened + 1:
		var n := items().size()
		if n > 0:
			if Input.is_action_just_pressed("ui_down"): sel = (sel + 1) % n
			if Input.is_action_just_pressed("ui_up"): sel = (sel + n - 1) % n
		else:
			if Input.is_action_just_pressed("ui_left"): _choose(false)
			if Input.is_action_just_pressed("ui_right"): _choose(true)
		if Input.is_action_just_pressed("ui_accept"): _accept()
		elif Input.is_action_just_pressed("ui_cancel"): _back()
	glove.x = move_toward(glove.x, _glove_x(), d * 480.0)
	texture_filter = TEXTURE_FILTER_NEAREST if Game.retro else TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()

func _input(e: InputEvent) -> void:
	if leaving >= 0.0: return
	if page == Page.TITLE:
		if e is InputEventKey and e.pressed and not e.echo:
			if e.physical_keycode == KEY_ESCAPE: get_tree().quit()
			elif not e.physical_keycode in [KEY_F2, KEY_F11, KEY_M, KEY_ALT, KEY_CTRL, KEY_SHIFT, KEY_META]: _open(Page.MAIN)
		elif (e is InputEventMouseButton or e is InputEventJoypadButton) and e.pressed: _open(Page.MAIN)
		return
	if not e is InputEventMouse or s <= 0.0: return
	if e is InputEventMouseMotion and Vector2(DisplayServer.mouse_get_position() - rested).length() < 3.0: return      # Windows also reports a pointer that only lies there
	var p := Vector2((e.position.x - ox) / s, (e.position.y - oy) / s)
	var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	var list := items()
	for i in list.size():
		if absf(p.x - 160) < 110 and p.y >= list[i][1] - 2 and p.y < list[i][1] + 13:
			sel = i
			if click: _accept()
			return
	if click and list.is_empty():
		if p.y < 165: _choose(p.x > 160)
		else: _back()

func _choose(right: bool) -> void:
	if page == Page.SOUNDS: Game.sounds = not right
	else: Game.fun_music = right
	Game.save()

func _accept() -> void:
	match page:
		Page.MAIN:
			match sel:
				4: _open(Page.RESTART)
				5: _open(Page.SOUNDS)
				6: _open(Page.MUSIC)
				7: Game.vibration = not Game.vibration; Game.save(); Game.rumble(0.5, 0.3, 0.25)
				8: get_tree().quit()
				_: _start(sel)
		Page.RESTART:
			if sel == 4: _open(Page.MAIN)
			else: Game.levels[sel] = 1; _start(sel)
		_: _back()

func _back() -> void:
	_open(Page.TITLE if page == Page.MAIN else Page.MAIN)

func _start(which: int) -> void:
	Game.slot = which; Game.used = true; Game.save(); leaving = 0.0

# --- drawing

func _tex(n: String) -> Texture2D:
	var p := (OLD if Game.retro else ART) + n + ".png"
	if not cache.has(p): cache[p] = load(p)
	return cache[p]

func _pic(n: String, x: float, y: float, w: float, h: float, tint := Color.WHITE) -> void:
	draw_texture_rect(_tex(n), Rect2(ox + x * s, oy + y * s, w * s, h * s), false, tint)

func _text(t: String, y: float, color := Color.WHITE, x := 160.0, size := 13.0) -> void:
	if Game.retro:
		var f := _tex("font")
		for i in t.length():
			var c := int(chars.get(t[i], 58))
			draw_texture_rect_region(f, Rect2(ox + (x - t.length() * 5 + i * 10) * s, oy + y * s, 10 * s, 10 * s), Rect2(c % 32 * 10, c / 32 * 10, 10, 10))
		return
	var px := int(size * s); var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := Vector2(ox + x * s - w / 2, oy + (y + 5) * s + px * 0.36)
	draw_string_outline(font, at + Vector2(0, s * 0.8), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, int(s * 2.6), Color(0.06, 0.02, 0.1, 0.9))
	draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _draw() -> void:
	view = get_viewport_rect().size; s = minf(view.y / 200.0, view.x / 320.0); ox = view.x / 2 - 160 * s; oy = view.y / 2 - 100 * s
	if page == Page.TITLE: _draw_title(1.0)
	else:
		if not Game.retro: _draw_title(lerpf(1.0, 0.26, clampf(page_t * 4, 0, 1)) if page == Page.MAIN and not skip_title else (0.26 if not items().is_empty() else 0.16))
		_draw_page()
	if leaving >= 0.0: draw_rect(Rect2(Vector2.ZERO, view), Color(0, 0, 0, clampf(leaving / 0.25, 0, 1)))

func _draw_title(light: float) -> void:
	var grow := [0.16, 0.5, 0.8, 1.0]                 # the original shows four sizes of the logo; this passes smoothly through them
	var t := clampf((clock - 0.5) / 0.45, 0, 1) * 3.0; var i := mini(int(t), 2)
	var k: float = lerpf(grow[i], grow[i + 1], t - i)
	if t >= 3.0: k = 1.0 + 0.09 * exp(-(clock - 0.95) * 7.0) * sin((clock - 0.95) * 26.0)
	if Game.retro:
		_pic("title", 0, 0, 320, 200)
		if clock > 0.5: _pic("logo", 166 - 66 * k, 48 - 36 * k, 132 * k, 72 * k)
	else:
		var z := maxf(view.y / 1440.0, view.x / 3440.0); var tl := view / 2 - Vector2(1720, 720) * z
		draw_texture_rect(_tex("title"), Rect2(tl, Vector2(3440, 1440) * z), false, Color(light, light, light * 1.15))
		if clock > 0.5 and page == Page.TITLE:           # 8 picture pixels per original pixel; the picture loses 10 rows at the top
			var c := tl + Vector2(440 + 166 * 8, 48 * 8 - 60) * z; var h := Vector2(132, 72) * 4 * z * k
			draw_texture_rect(_tex("logo"), Rect2(c - h, h * 2), false)
	if page == Page.TITLE and clock > 1.8 and fmod(clock, 1.2) < 0.8: _text("Press any button" if Game.pad else "Press any key", 184, YELLOW, 160.0, 11.0)

func _draw_page() -> void:
	var list := items()
	if page == Page.MAIN: _text("Replay previous game" if Game.used else "Choose a game", 20, YELLOW, 160.0, 15.0)
	if page == Page.RESTART: _text("Restart game:", 50, YELLOW, 160.0, 15.0)
	for i in list.size():
		var on := i == sel
		_text(list[i][0], list[i][1], Color.WHITE if on else Color(0.8, 0.79, 0.95), 160.0, 14.5 if on and not Game.retro else 13.0)
	if not list.is_empty():
		var bob := 0.0 if Game.retro else sin(clock * 6) * 1.5
		_pic("cursor", bob, list[sel][1] - 15, 56, 48)
	else:
		var music := page == Page.MUSIC
		if Game.retro: _pic("music" if music else "sounds", 0, 0, 320, 140)
		else:
			var right := Game.fun_music if music else not Game.sounds
			var dim := Color(0.45, 0.45, 0.55)
			_pic("music_classic" if music else "sounds_on", 0, 0, 160, 140, dim if right else Color.WHITE)
			_pic("music_fun" if music else "sounds_off", 160, 0, 160, 140, Color.WHITE if right else dim)
		_text("Classic music" if music else "Sounds on", 144, Color.WHITE, 80.0, 12.0)
		_text("Fun music" if music else "Sounds off", 144, Color.WHITE, 240.0, 12.0)
		_pic("glove", glove.x, glove.y + (0.0 if Game.retro else sin(clock * 6) * 1.5), 16, 20)
		_text("Return to menu", 172, YELLOW, 160.0, 11.0)
	if Game.pad and not Game.retro:
		for b: Array in [["south", 118.0, "Select"], ["east", 172.0, "Back"]]:
			draw_texture_rect(Game.button(b[0]), Rect2(ox + b[1] * s, oy + 186 * s, 11 * s, 11 * s), false)
			var px := int(8 * s); var at := Vector2(ox + (b[1] + 14) * s, oy + 191.5 * s + px * 0.36)
			draw_string_outline(font, at, b[2], HORIZONTAL_ALIGNMENT_LEFT, -1, px, int(s * 1.6), Color(0.06, 0.02, 0.1, 0.9))
			draw_string(font, at, b[2], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.75, 0.74, 0.9))
