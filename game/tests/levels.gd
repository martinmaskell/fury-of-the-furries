extends SceneTree
## godot --path game -s tests/levels.gd -- <shot folder> <level> [level...] : opens each level, visits several places
## with random keys held, and saves pictures. Run with FURY_NO_SCENES=1.
var lv: Node; var dir := ""; var list: Array[int] = []; var i := -1; var t := 0; var spots: Array[Vector2i] = []
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); dir = a[0]
	for k in range(1, a.size()): list.append(int(a[k]))
	lv = load("res://main.tscn").instantiate(); root.add_child(lv); physics_frame.connect(step); next.call_deferred()
func next() -> void:
	i += 1; t = 0
	if i >= list.size(): print("LEVELS OK ", list); quit(); return
	lv.bonus_from.clear(); lv.lives = 50; lv.number = list[i]; lv.spawn(); spots = [Vector2i(-1, -1)]
	for n in 400:
		var p := Vector2i(randi_range(12, lv.W - 12), randi_range(12, lv.H - 20)); var ok := true
		for q in 25: ok = ok and not lv.sim.is_solid(p.x + (q % 5 - 2) * 4, p.y + (q / 5 - 2) * 4)
		if ok and p.x > lv.W * (spots.size() - 1) / 3 and p.x < lv.W * spots.size() / 3: spots.append(p)
		if spots.size() == 4: break
func step() -> void:
	if i < 0 or i >= list.size(): return
	var k := t / 40; var m := t % 40
	if k >= spots.size(): next(); return
	if lv.mode != 1 or lv.sim.state != 0: lv.spawn()
	if m == 0 and k > 0: lv.sim.place(spots[k].x * 32, spots[k].y * 32); lv.sim.form = [1, 2, 3, 4][(k + i) % 4]; lv.sim.allowed[lv.sim.form] = 1
	if m % 9 == 1:
		for a: String in ["left", "right", "jump", "fire", "down"]:
			if randf() < 0.4: Input.action_press(a)
			else: Input.action_release(a)
	if m == 30: snap("%s/L%02d_%d.png" % [dir, list[i], k])
	t += 1
func snap(f: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(f.replace(".png", ".jpg"), 0.85)
