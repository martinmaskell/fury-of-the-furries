extends SceneTree
## Checks the level's music plays, loops back to the right place, and that M turns it off and on.
var n := 0; var lvl: Node; var m: AudioStreamPlayer; var peak := -200.0; var p0 := 0.0
func _initialize() -> void:
	lvl = load("res://main.tscn").instantiate(); root.add_child(lvl)
func key() -> void:
	for d in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = KEY_M; e.pressed = d; Input.parse_input_event(e)
func _process(_d: float) -> bool:
	n += 1
	if not m: m = root.get_node("Game").music
	peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(0, 0))
	if n == 120:
		print("playing ", m.playing, " at ", m.get_playback_position(), " peak dB ", peak)
		m.seek(m.stream.get_length() - 1.0)
	if n == 300: print("after the end: at ", m.get_playback_position(), " (loop point ", m.stream.loop_offset, ")"); key()
	if n == 320: p0 = m.get_playback_position(); print("M pressed, paused ", m.stream_paused)
	if n == 380: print("moved while off: ", m.get_playback_position() - p0); key()
	if n == 400: print("M again, paused ", m.stream_paused); return true
	return false
