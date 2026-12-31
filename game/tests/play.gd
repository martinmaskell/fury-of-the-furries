extends SceneTree
## godot --path game -s tests/play.gd -- <shot folder> <finish|hurt|late|fall|over|switch|bonus> [pad]
## Plays from the first map screen through the real keys or controller buttons, with a time limit.
var lv: Node; var dir := ""; var what := ""; var pad := false; var n := 0; var stuck := 0; var last := 0.0; var log_: Array[String] = []; var shown := ""; var phase := 0; var done := false
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); dir = a[0]; what = a[1]; pad = a.size() > 2
	lv = load("res://main.tscn").instantiate(); root.add_child(lv); physics_frame.connect(step)
func snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [dir, what, tag], 0.88)
func tap(key: int, button: int, down: bool) -> void:
	var e: InputEvent
	if pad: e = InputEventJoypadButton.new(); e.button_index = button
	else: e = InputEventKey.new(); e.physical_keycode = key; e.keycode = key
	e.pressed = down; Input.parse_input_event(e)
var held := {}
func hold(name_: String, on: bool) -> void:
	if held.get(name_, false) == on: return
	held[name_] = on; var k: Array = { "left": [KEY_LEFT, JOY_BUTTON_DPAD_LEFT], "right": [KEY_RIGHT, JOY_BUTTON_DPAD_RIGHT], "jump": [KEY_UP, JOY_BUTTON_A], "down": [KEY_DOWN, JOY_BUTTON_DPAD_DOWN], "fire": [KEY_SPACE, JOY_BUTTON_X] }[name_]
	tap(k[0], k[1], on)
func finish(ok: bool, why: String) -> void:
	if done: return
	done = true; print("PLAY %s %s: %s | %s" % ["PASS" if ok else "FAIL", what + (" pad" if pad else ""), why, " > ".join(log_)]); quit()
func step() -> void:
	n += 1
	if done: return
	if what in ["over", "ending"] and current_scene and current_scene.name == "Menu": log_.append("menu"); finish(true, "back to the menu"); return
	if not is_instance_valid(lv) or not lv.is_inside_tree(): finish(what in ["over", "ending"], "back at the menu"); return
	if lv.scenes.visible:
		for k: String in held: hold(k, false)
		var s: String = lv.scenes.pic.texture.resource_path.get_file().get_basename() if not lv.scenes._frames else lv.scenes._frames.atlas.resource_path.get_file().get_basename()
		if lv.scenes._t < 0.05: shown = ""
		if s != shown and lv.scenes._t > 1.1: shown = s; log_.append(s); snap("%d_%s" % [log_.size(), s])
		if lv.scenes._t > 1.4 and n % 4 == 0: tap(KEY_SPACE, JOY_BUTTON_A, true); tap(KEY_SPACE, JOY_BUTTON_A, false)
		return
	if n > 1250: finish(false, "ran out of time at x %d" % (lv.sim.cx if lv.sim else -1)); return
	if lv.sim == null or lv.mode != 1: return
	var c: Vector2 = lv.sim.center()
	match what:
		"finish":
			if lv.number == 2: snap("level2"); finish(true, "reached level 2 with %d coins, %d lives" % [lv.coins, lv.lives]); return
			hold("right", true); stuck = stuck + 1 if absf(c.x - last) < 1.0 else 0; last = c.x
			hold("jump", c.x > 540 and c.x < 720 or stuck > 2 or (c.x > 60 + (5 - lv.lives) * 23 and c.x < 560 - (5 - lv.lives) * 11) or c.x > 1100)
			hold("fire", false)
		"hurt", "over":
			if what == "over" and lv.lives > 1: lv.lives = 1
			if lv.lives < 5 and what == "hurt": finish(lv.sim.playing() and lv.lives == 4, "lives left %d" % lv.lives); return
			var z: Array = lv.lv.danger[0]; lv.sim.place((z[0] + z[2]) * 16, z[1] * 32)
		"late":
			if lv.lives < 5: finish(true, "lives left %d, clock back to %d" % [lv.lives, lv.sim.time_left]); return
			lv.sim.time_left = mini(lv.sim.time_left, 10)
		"fall":
			if lv.lives < 5: finish(true, "lives left %d" % lv.lives); return
			lv.sim.place(100 * 32, (lv.H + 40) * 32)
		"switch":
			phase += 1
			if phase == 1: lv.number = 5; lv.spawn()
			if phase == 60: hold("down", true)
			if phase == 64: hold("down", false)
			if phase in [65, 68, 72]: snap("burst%d" % phase)
			if phase == 82: snap("choose"); hold("right", true)
			if phase == 84: hold("right", false)
			if phase == 90: snap("recoloured")
			if phase == 100: hold("jump", true)
			if phase == 104: hold("jump", false)
			if phase > 104 and phase < 160 and lv.sim.state == 0: finish(lv.sim.form == 2, "became Furry %d" % lv.sim.form)
			if phase == 160: finish(false, "never came back together")
		"world", "tower", "ending":      # from the last level of a world into the next; into the tower; out of it, through the story's end, to the menu
			var from: int = { "world": 10, "tower": 80, "ending": 92 }[what]; var to: int = { "world": 11, "tower": 81, "ending": 303 }[what]
			phase += 1
			if phase == 1: lv.number = from; lv.spawn()
			elif phase > 5 and lv.number == from and lv.sim.state == 0:
				for e: Array in lv.lv.exits: if e[2] + 1 == to: lv.sim.place(e[0] * 32, (e[1] - 2) * 32)
			elif lv.number == to and what != "ending":
				snap("arrived"); finish(root.get_node("Game").levels[0] >= to, "arrived in level %d, saved" % to)
			elif lv.number == 303 and phase % 40 == 39: snap("tower_falls"); log_.append("303"); var e: Array = lv.lv.exits[0]; lv.sim.place(e[0] * 32, (e[1] - 4) * 32)
			elif lv.number == 301 and lv.sim.time_left > 60: 
				if phase % 50 == 49: snap("the_end"); log_.append("301"); lv.sim.time_left = 20
		"bonus":
			phase += 1
			if phase == 5: lv.sim.place(16 * 32, 176 * 32)
			if phase == 20: snap("room"); log_.append("room %d" % lv.number); if lv.number != 100: finish(false, "no bonus room"); return
			if phase == 25: var e: Array = lv.lv.exits[0]; lv.sim.place((e[0] + 2) * 32, (e[1] + 2) * 32)
			if phase > 30 and lv.number == 1: finish(true, "came back to level 1 at x %d" % lv.sim.cx)
