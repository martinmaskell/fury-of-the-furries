extends SceneTree
## godot --headless --path game -s tests/trace_game.gd -- <level> <inputs.txt> <out.txt>
## Plays recorded inputs through GameSim and writes the same lines as tools/verify/original_game.py.
func _init() -> void:
	var a := OS.get_cmdline_user_args(); var lv := LevelData.open(int(a[0]))
	var out := FileAccess.open(a[2], FileAccess.WRITE)
	for line in FileAccess.get_file_as_string(a[1]).split("\n", false):
		var p := line.split(" "); var s := GameSim.new()
		var f := int(p[4])
		s.setup(lv, f); s.form = f
		for k in range(1, 5): s.allowed[k] = int(p[6][k - 1])
		s.place(int(p[0]) * 32, int(p[1]) * 32); s.vx = int(p[2]); s.vy = int(p[3]); s._ox = s.cx; s._oy = s.cy
		for c in p[5].strip_edges():
			var b := c.unicode_at(0) - 65
			s.left = b & 1; s.right = b & 2; s.up = b & 4; s.fire = b & 8; s.down = b & 16
			s.cam = Rect2i(clampi(s.cx - 160, 0, maxi(s.W - 320, 0)), clampi(s.cy - 100, 0, maxi(s.H - 200, 0)), 320, 200)
			s.tick()
			out.store_line(row(s))
			if s.state != GameSim.ALIVE and s.state != GameSim.TELEPORT and s.state != GameSim.SWITCHING: break
		out.store_line("#")
	quit()

func row(s: GameSim) -> String:
	var h: Array = [s.x & 0xffff, s.y & 0xffff, s.vx, s.vy, s.swim, s.rope, int(s.hook)]
	h.append_array([s.ax, s.ay, s.angle, s.length, s.spin, s.bends] if s.rope or s.hook else [0, 0, 0, 0, 0, 0])
	var o: Array = [" ".join(h)]
	for k in s.sprites:
		o.append("%d,%d,%d,%d,%d,%d,%d" % [k.active, k.x, k.y, k.state, k.frame, k.vy, k.strength & 0xff] if k.active else "0")
	var w := []
	for i in 5: w.append("-" if s.water[i].is_empty() else str(s.water[i][1]))
	o.append(",".join(w)); o.append("%d%d%d%d" % [s.allowed[1], s.allowed[2], s.allowed[3], s.allowed[4]])
	var bits := []
	if s.state == GameSim.SWITCHING: for v in s.ring: bits.append("%d,%d" % [v.x, v.y])
	o.append("%d %d %s" % [s.form, s.menu, " ".join(bits)])
	o.append(str({ 0: 0, 1: 1, 2: 3, 3: 4, 7: 5 }.get(s.state, 9)))
	return "|".join(o)
