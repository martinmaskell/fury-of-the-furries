extends Node
## Shared by every screen (autoload "Game"): settings, saved games, music, and the keys that work everywhere.

const WORLDS := ["Desert", "Lagoon", "Forest", "Pyramid", "Mountain", "Factory", "Village", "Castle", "Machine"]   # in playing order, ten levels each; the Machine branches
const PLACES := ["desert", "pyramid", "lagoon", "forest", "ending", "factory", "village", "mountain", "castle", "machine"]   # in the order of the original's art files
const TOWER := 81                  # first level of the Machine
const ENDING := 301                # from here on it's the ending
const SONGS := { "desert": ["desert2", "desert"], "pyramid": ["pyramid2", "pyramide"], "lagoon": ["lagon2", "lagon"], "forest": ["foret2", "foret"], "ending": ["fin2", "fin"],
	"factory": ["souster2", "souster"], "village": ["village2", "village"], "mountain": ["montagn2", "montagne"], "castle": ["chateau2", "chateau"], "machine": ["machine2", "machine"],
	"menu": ["intro2", "intro2"] }   # [classic, fun], as in the original

var SAVE := OS.get_environment("FURY_SAVE") if OS.has_environment("FURY_SAVE") else "user://save.cfg"   # tests use their own file
var pad := false                   # was the last thing pressed on a controller? decides which hints to show
var pad_id := 0                    # which controller that was: only this one shakes
var pad_kind := "xbox"             # whose button pictures to show: xbox, playstation or nintendo
var vibration := true
var buzz := Vector3.ZERO           # the last shake asked for: light motor, heavy motor, seconds
var slot := 0                      # game A to D
var levels: Array = [1, 1, 1, 1]   # level reached in each
var used := false                  # has any game been started?
var sounds := true
var fun_music := true              # the original's default
var retro := false
var music := AudioStreamPlayer.new()
var _song := ""
var _loops: Dictionary
var _buttons := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var c := ConfigFile.new()
	if c.load(SAVE) == OK:
		slot = clampi(int(c.get_value("games", "slot", 0)), 0, 3); used = bool(c.get_value("games", "used", false))
		var l: Variant = c.get_value("games", "levels", levels)
		if l is Array and l.size() == 4: levels = l.map(func(v: Variant) -> int: return maxi(int(v), 1))
		sounds = bool(c.get_value("settings", "sounds", true)); vibration = bool(c.get_value("settings", "vibration", true)); fun_music = bool(c.get_value("settings", "fun_music", true))
	_loops = JSON.parse_string(FileAccess.get_file_as_string("res://data/music.json"))
	music.volume_db = -8.0; add_child(music)
	for b: Array in [["ui_accept", JOY_BUTTON_A], ["ui_accept", JOY_BUTTON_START], ["ui_cancel", JOY_BUTTON_B], ["ui_up", JOY_BUTTON_DPAD_UP], ["ui_down", JOY_BUTTON_DPAD_DOWN], ["ui_left", JOY_BUTTON_DPAD_LEFT], ["ui_right", JOY_BUTTON_DPAD_RIGHT]]:
		var e := InputEventJoypadButton.new(); e.button_index = b[1]; e.device = -1
		if not InputMap.action_has_event(b[0], e): InputMap.action_add_event(b[0], e)
	for m: Array in [["ui_left", JOY_AXIS_LEFT_X, -1.0], ["ui_right", JOY_AXIS_LEFT_X, 1.0], ["ui_up", JOY_AXIS_LEFT_Y, -1.0], ["ui_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var e := InputEventJoypadMotion.new(); e.axis = m[1]; e.axis_value = m[2]; e.device = -1
		if not InputMap.action_has_event(m[0], e): InputMap.action_add_event(m[0], e)
	Input.joy_connection_changed.connect(_plugged)
	for j in Input.get_connected_joypads(): use_pad(j); break

func save() -> void:
	var c := ConfigFile.new()
	c.set_value("games", "slot", slot); c.set_value("games", "levels", levels); c.set_value("games", "used", used)
	c.set_value("settings", "sounds", sounds); c.set_value("settings", "fun_music", fun_music); c.set_value("settings", "vibration", vibration)
	c.save(SAVE)

func world_name(level: int) -> String:
	return WORLDS[clampi((level - 1) / 10, 0, WORLDS.size() - 1)]

func reached(level: int) -> void:   # the tower's rooms aren't numbered in order: there, remember the last one
	var was: int = levels[slot]
	if level >= ENDING: level = TOWER
	levels[slot] = level if level >= TOWER else maxi(was, level)
	save()

func play(place: String) -> void:   # each file is the first play-through plus one exact repeat to loop on
	var song: String = SONGS[place][1 if fun_music else 0]
	if song == _song: return
	_song = song
	var o: AudioStreamOggVorbis = load("res://assets/music/%s.ogg" % song)
	o.loop = true; o.loop_offset = _loops[song]
	var off := music.stream_paused
	music.stream = o; music.play(); music.stream_paused = off

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5): use_pad(e.device)
	elif e is InputEventKey or e is InputEventMouseButton: pad = false

func use_pad(id: int) -> void:
	if pad and id == pad_id: return
	pad = true; pad_id = id
	pad_kind = OS.get_environment("FURY_PAD") if OS.has_environment("FURY_PAD") else kind_of(Input.get_joy_name(id), Input.get_joy_guid(id), Input.get_joy_info(id))

func _plugged(id: int, there: bool) -> void:
	if there:
		if pad and id == pad_id: pad = false      # another controller in the same place: look again
		if not pad: use_pad(id)
	elif id == pad_id: pad = false

## Who made it: the maker's number if the system gives one (Sony 054c, Nintendo 057e), otherwise the name. Anything else counts as Xbox, as most controllers do.
static func kind_of(title: String, guid: String, info: Dictionary) -> String:
	var maker := int(str(info.get("vendor_id", 0))); var id := guid.to_lower().substr(8, 4); var t := (title + " " + str(info.get("raw_name", ""))).to_lower()
	if maker == 0x054c or id == "4c05": return "playstation"
	if maker == 0x057e or id == "7e05": return "nintendo"
	for w: String in ["playstation", "dualshock", "dualsense", "sony", "ps3", "ps4", "ps5"]: if w in t: return "playstation"
	for w: String in ["nintendo", "switch pro", "joy-con", "joycon"]: if w in t: return "nintendo"
	return "xbox"

## The button by its place on the controller: south, west or east. The same place does the same thing on every make; only the picture differs.
func button(place: String) -> Texture2D:
	var n := "%s_%s" % [pad_kind, place]
	if not _buttons.has(n): _buttons[n] = load("res://assets/buttons/%s.png" % n)      # kept, or it would be gone before it is drawn
	return _buttons[n]

## For hint lines: a picture of the button, or the name of the key.
func press(place: String, key: String, size: int) -> String:
	return "[img=%d]res://assets/buttons/%s_%s.png[/img]" % [size, pad_kind, place] if pad else key

func rumble(light: float, heavy: float, time: float) -> void:
	if not pad or not vibration: return
	buzz = Vector3(light, heavy, time); Input.start_joy_vibration(pad_id, light, heavy, time)

## A line of text that can hold button pictures.
func hint_line(size: int, color: Color, edge: Color, outline: int) -> RichTextLabel:
	var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.scroll_active = false; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.add_theme_font_override("normal_font", load("res://assets/fonts/LuckiestGuy.ttf"))
	l.add_theme_font_size_override("normal_font_size", size); l.add_theme_color_override("default_color", color)
	l.add_theme_color_override("font_outline_color", edge); l.add_theme_constant_override("outline_size", outline)
	return l

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo: return
	match e.physical_keycode:
		KEY_F2: retro = not retro
		KEY_M: music.stream_paused = not music.stream_paused
		KEY_F11:
			var f := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if f else DisplayServer.WINDOW_MODE_FULLSCREEN)
