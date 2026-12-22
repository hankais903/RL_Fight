extends SkillBase







const ENEMY_HP := {"grunt": 5.0, "runner": 4.0, "tank": 24.0}
# 可以調的數值：[名稱, 最小, 最大, 每格, 預設, 單位]
# 最後一欄是這個數值屬於哪個技能（按哪個技能的按鈕，下方就顯示哪一組滑桿）
const PARAMS := {
	"range": ["範圍", 1.0, 5.0, 0.1, 2.5, "公尺", "quake"],
	"dmg": ["傷害", 0.5, 6.0, 0.1, 1.5, "倍", "quake"],
	"knock": ["擊退", 0.0, 4.0, 0.1, 2.0, "公尺", "quake"],
	"p_len": ["穿透", 1.0, 8.0, 0.5, 4.0, "公尺", "pierce"],
	"p_dmg": ["後排", 0.1, 1.5, 0.1, 0.5, "倍", "pierce"],
	"p_wid": ["寬度", 0.4, 2.0, 0.1, 0.8, "公尺", "pierce"],
	"f_hits": ["連打", 4.0, 14.0, 1.0, 8.0, "下", "flurry"],
	"f_dmg": ["每下", 0.2, 1.5, 0.1, 0.6, "倍", "flurry"],
	"f_fin": ["收尾", 1.0, 5.0, 0.5, 2.0, "倍", "flurry"],
	"s_range": ["範圍", 1.5, 6.0, 0.1, 3.5, "公尺", "roar"],
	"s_time": ["冰凍", 0.5, 6.0, 0.5, 2.5, "秒", "roar"],
	"s_amp": ["增傷", 1.0, 4.0, 0.1, 2.0, "倍", "roar"],
	"c_jumps": ["跳數", 2.0, 12.0, 1.0, 6.0, "個", "chain"],
	"c_dist": ["跳距", 1.0, 5.0, 0.1, 2.5, "公尺", "chain"],
	"c_dmg": ["傷害", 0.5, 4.0, 0.1, 1.5, "倍", "chain"],
	"fl_ang": ["角度", 40.0, 180.0, 10.0, 90.0, "度", "flame"],
	"fl_len": ["長度", 2.0, 7.0, 0.5, 4.0, "公尺", "flame"],
	"fl_burn": ["燒傷", 1.0, 6.0, 0.5, 3.0, "秒", "flame"],
	"g_time": ["持續", 1.0, 8.0, 0.5, 3.0, "秒", "guard"],
	"g_ref": ["反震", 0.5, 4.0, 0.1, 1.0, "倍", "guard"],
	"g_knock": ["震退", 0.0, 3.0, 0.1, 1.0, "公尺", "guard"],
	"cl_n": ["數量", 1.0, 4.0, 1.0, 2.0, "個", "clone"],
	"cl_time": ["持續", 2.0, 10.0, 0.5, 4.0, "秒", "clone"],
	"cl_dmg": ["傷害", 0.2, 1.5, 0.1, 0.6, "倍", "clone"],
	"pm_r": ["範圍", 1.5, 4.5, 0.1, 2.6, "公尺", "palm"],
	"pm_dmg": ["傷害", 1.0, 8.0, 0.5, 3.0, "倍", "palm"],
	"pm_knock": ["擊飛", 0.0, 4.0, 0.1, 2.0, "公尺", "palm"],
	"u_r": ["範圍", 3.0, 7.0, 0.5, 5.0, "公尺", "ult"],
	"u_dmg": ["傷害", 1.0, 8.0, 0.5, 3.0, "倍", "ult"],
	"u_knock": ["擊飛", 0.0, 6.0, 0.5, 3.5, "公尺", "ult"],
}
var skill := "quake"           # 目前在看哪個技能的數值
var rows := {}                 # 參數名稱 → 那一列滑桿（切換技能時顯示或隱藏）
var layout := "ring"           # 敵人的隊形：ring 三圈、line 四個方向各排一直排
var info: Label
var walking := false
var value_labels := {}
var draw_acc: = 0.0

func _ready() -> void:
	Engine.time_scale = 1.0        # 上一場如果停在慢動作（例如倒下重來），先恢復正常
	RenderingServer.render_loop_enabled = true
	get_tree().paused = false
	TunePanel.load_saved()
	sfx = Sfx.new()
	add_child(sfx)
	street = Plaza.new()
	add_child(street)
	var we: = WorldEnvironment.new()
	we.environment = street.env
	add_child(we)
	street.set_tod("day")
	var h := HeroRig.build()
	hero = h.node
	anim = h.anim
	skel = h.skel
	add_child(hero)
	street.add_character(hero)
	_sk_init()
	anim.play("idle")
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	fx_root = Node3D.new()
	add_child(fx_root)
	Gore.load_saved()
	gore = Gore.new()
	add_child(gore)
	_build_ui()
	_reset()
	_update_camera()
	_test_args()

# ---------------- 敵人 ----------------
# 三圈敵人：內圈貼近主角，外圈在技能範圍之外，才看得出範圍的邊界在哪裡
func _reset() -> void:
	for e in enemies:
		(e.node as Node3D).queue_free()
		if e.ice != null and is_instance_valid(e.ice): (e.ice as Node).queue_free()
	enemies.clear()
	var i := 0
	if layout == "line":
		# 直排：四個方向各排一列六個，測穿透拳用（一拳能穿過幾個一目了然）
		for c in 4:
			var a := TAU * c / 4.0 + 0.5
			for k in 6:
				var kind: String = "tank" if (c == 1 and k == 2) else ("runner" if (i % 3 == 1) else "grunt")
				_spawn(kind, Vector3(cos(a), 0, sin(a)) * (1.6 + k * 1.0))
				i += 1
	else:
		for ring in [[1.7, 6], [3.0, 9], [4.4, 12]]:
			for k in int(ring[1]):
				var a := TAU * k / float(ring[1]) + float(ring[0])
				var kind: String = "tank" if i % 9 == 4 else ("runner" if i % 3 == 1 else "grunt")
				_spawn(kind, Vector3(cos(a), 0, sin(a)) * float(ring[0]))
				i += 1
	last_hits = 0
	last_kills = 0
	blocked = 0
	hurts = 0
	time_stop = false
	for it in ult_marks:
		if is_instance_valid(it[1]): (it[1] as Node).queue_free()
	ult_marks.clear()
	if dim != null: dim.color.a = 0.0

func _spawn(kind: String, pos: Vector3) -> void:
	var mul: float = {"runner": 0.97, "tank": 1.25}.get(kind, 1.0)
	var rig := EnemyRig.build(kind, mul)
	var node: Node3D = rig.node
	add_child(node)
	street.add_character(node, 0.5 * mul, false)
	node.position = pos
	node.rotation.y = atan2(-pos.x, -pos.z)
	var ea: AnimationPlayer = rig.anim
	ea.play(rig.move)
	ea.seek(randf() * ea.current_animation_length, true)
	ea.speed_scale = 0.0
	enemies.append({"kind": kind, "node": node, "anim": ea, "fix": rig.fix, "meshes": rig.meshes, "move": rig.move, "move_speed": rig.move_speed, "mul": mul,
		"pos": pos, "hp": ENEMY_HP[kind], "dead": false, "flash": 0.0, "stun": 0.0, "push": null, "life": 0.0, "frozen": 0.0, "ice": null, "burn": 0.0, "burn_tick": 0.0, "burn_fx": 0.0, "punch": -1.0, "punched": false, "atk": randf_range(0.5, 1.2)})

func _update_enemies(dt: float) -> void:
	for e in enemies:
		var node: Node3D = e.node
		var ea: AnimationPlayer = e.anim
		if e.dead:
			_sk_slide(e, dt)
			if e.ice != null: _thaw(e)        # 凍著的時候被打死：冰當場碎掉
			e.life -= dt
			node.position = e.pos
			if e.life < 0.6: node.position.y = -(0.6 - e.life) / 0.6 * 0.5
			continue
		e.flash = maxf(0.0, e.flash - dt)
		e.stun = maxf(0.0, e.stun - dt)
		var want: bool = e.flash > 0.0
		for m in e.meshes: (m as MeshInstance3D).material_overlay = EnemyRig.flash_mat if want else _sk_overlay(e)
		# 技能的狀態：震退滑行、燒傷、凍住（凍住或剛被燒死就不行動）
		if _sk_status(e, dt): continue
		var to: Vector3 = hero.position - (e.pos as Vector3)
		to.y = 0
		var d := to.length()
		if e.stun > 0.0: e.punch = -1.0                # 被打到：出到一半的拳被打斷
		if e.stun <= 0.0 and e.punch >= 0.0:
			# 出拳中（跟遊戲裡一樣：動作播到命中格才算打到）
			e.punch += dt
			if not e.punched and e.punch >= (EnemyRig.PUNCH_IMPACT - EnemyRig.PUNCH_ENTER) / 30.0 / EnemyRig.PUNCH_SPEED:
				e.punched = true
				_enemy_punch_lands(e)
			if e.punch >= (EnemyRig.PUNCH_END - EnemyRig.PUNCH_ENTER) / 30.0 / EnemyRig.PUNCH_SPEED:
				e.punch = -1.0
				e.atk = randf_range(0.7, 1.4)
		elif e.stun <= 0.0:
			if ea.current_animation != e.move: ea.play(e.move, 0.2)
			# 「走動」開著時，走到主角面前的敵人會出拳（測金鐘罩用）
			if walking and d <= maxf(1.3 + 0.25 * ((e.mul as float) - 1.0) + 0.1, _guard_reach(e) + 0.05):
				e.atk -= dt
				if e.atk <= 0.0:
					e.punch = 0.0
					e.punched = false
					ea.play("punch", 0.12, EnemyRig.PUNCH_SPEED)
					ea.seek(EnemyRig.PUNCH_ENTER / 30.0, true)
					if d > 0.01: node.rotation.y = atan2(to.x, to.z)
					node.position = e.pos
					continue
			if walking and d > maxf(1.3, _guard_reach(e)):
				e.pos += to / d * (e.move_speed as float) * (e.mul as float) * 0.75 * dt
				ea.speed_scale = 0.75
			else:
				ea.speed_scale = 0.0
			if d > 0.01: node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), minf(1.0, dt * 8.0))
		_guard_keep(e, dt)
		node.position = e.pos
	enemies = enemies.filter(func(e):
		if e.dead and e.life <= 0.0:
			(e.node as Node3D).queue_free()
			return false
		return true)

# ---------------- 每格更新 ----------------
func _process(delta: float) -> void:
	# 跟遊戲一樣鎖定每秒最多畫 30 格
	if OS.get_cmdline_user_args().is_empty():
		draw_acc += delta
		var drew := draw_acc >= (1.0 / 30.0) * 0.9
		if drew: draw_acc = 0.0
		RenderingServer.render_loop_enabled = drew
	# 慢動作用真實時間倒數（delta 已經被時間倍率縮小過，要除回來）
	var real := delta / maxf(0.05, Engine.time_scale)
	if slow_t > 0.0 and hitstop <= 0.0:
		slow_t -= real
		Engine.time_scale = 0.3
	elif Engine.time_scale != 1.0 and hitstop <= 0.0:
		Engine.time_scale = minf(1.0, Engine.time_scale + real * 5.0)
	var dt := minf(delta, 1.0 / 30.0)
	time += real
	shake = maxf(0.0, shake - real * 1.6)
	zoom = maxf(0.0, zoom - real * 14.0)
	_update_camera()
	if hitstop > 0.0:
		hitstop -= real
		anim.speed_scale = 0.02
		return
	_sk_tick(dt, real)
	if not time_stop: _update_enemies(dt)
	var alive := 0
	for e in enemies:
		if not e.dead: alive += 1
	var txt := ""
	if skill == "ult":
		txt = "技能測試場　瞬影千擊（大絕招）\n時間停住，主角瞬間打遍 %.1f 公尺內所有敵人，回到原位後一起爆開\n每個 %.1f（一拳的 %.1f 倍）　擊飛 %.1f 公尺" % [val.u_r, BASE_DMG * val.u_dmg, val.u_dmg, val.u_knock]
	elif skill == "palm":
		txt = "技能測試場　天降掌\n一隻巨掌從天上拍向敵人最密的地方　範圍 %.1f 公尺　傷害 %.1f（一拳的 %.1f 倍）　擊飛 %.1f 公尺" % [val.pm_r, BASE_DMG * val.pm_dmg, val.pm_dmg, val.pm_knock]
	elif skill == "clone":
		txt = "技能測試場　分身\n分出 %d 個殘影　持續 %.1f 秒　各自打最近的敵人、每拳 %.1f（一拳的 %.1f 倍）\n分身剩 %.1f 秒" % [int(val.cl_n), val.cl_time, BASE_DMG * val.cl_dmg, val.cl_dmg, maxf(0.0, clone_t)]
	elif skill == "guard":
		txt = "技能測試場　金鐘罩（先按「走動」讓敵人過來出拳）\n持續 %.1f 秒、期間不受傷　反震 %.1f（一拳的 %.1f 倍）　震退 %.1f 公尺\n罩子剩 %.1f 秒　擋下 %d 下　主角被打中 %d 下" % [val.g_time, BASE_DMG * val.g_ref, val.g_ref, val.g_knock, maxf(0.0, shield_t), blocked, hurts]
	elif skill == "flame":
		var ticks := int(val.fl_burn / FLAME_TICK)
		txt = "技能測試場　烈焰掌\n扇形 %d 度　長 %.1f 公尺　當下 %.1f　燒傷 %.1f 秒（每 %.1f 秒扣 %.1f，共 %.1f）" % [int(val.fl_ang), val.fl_len, BASE_DMG * FLAME_HIT, val.fl_burn, FLAME_TICK, BASE_DMG * FLAME_TICK_DMG, BASE_DMG * FLAME_TICK_DMG * ticks]
	elif skill == "chain":
		txt = "技能測試場　雷鏈\n最多跳 %d 個　每跳 %.1f 公尺內　第一個 %.1f（一拳的 %.1f 倍）之後每跳少 %d%%　麻痺 %.1f 秒" % [int(val.c_jumps), val.c_dist, BASE_DMG * val.c_dmg, val.c_dmg, int(CHAIN_DECAY * 100.0), CHAIN_STUN]
	elif skill == "roar":
		txt = "技能測試場　戰吼\n範圍 %.1f 公尺　冰凍 %.1f 秒　凍住時受到的傷害 %.1f 倍（本身不打傷害）" % [val.s_range, val.s_time, val.s_amp]
	elif skill == "flurry":
		txt = "技能測試場　連環拳\n連打 %d 下 × %.1f　收尾 %.1f　合計 %.1f（一拳是 %.0f）　轟飛 %.0f 公尺" % [int(val.f_hits), BASE_DMG * val.f_dmg, BASE_DMG * val.f_fin, BASE_DMG * (val.f_hits * val.f_dmg + val.f_fin), BASE_DMG, FLURRY_LAUNCH]
	elif skill == "pierce":
		txt = "技能測試場　穿透拳\n第一個目標 %.0f　後排各 %.1f（一拳的 %.1f 倍）　穿透 %.1f 公尺　寬 %.1f 公尺" % [BASE_DMG, BASE_DMG * val.p_dmg, val.p_dmg, val.p_len, val.p_wid]
	else:
		txt = "技能測試場　震地\n範圍 %.1f 公尺　傷害 %.1f（普通一拳的 %.1f 倍）　擊退 %.1f 公尺" % [val.range, BASE_DMG * val.dmg, val.dmg, val.knock]
	txt += "\n上一次：打到 %d 個、打倒 %d 個　場上還有 %d 個　隊形：%s" % [last_hits, last_kills, alive, "直排" if layout == "line" else "三圈"]
	if info.text != txt: info.text = txt

func _update_camera() -> void:
	var o := shake_dir * sin(time * 52.0) * shake
	cam.fov = 40.0 - zoom
	cam.position = Vector3(o.x, 23.5, 19.0 + o.y)
	cam.look_at(Vector3(0, 0, 0.6))

# ---------------- 介面 ----------------
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font = load("res://assets/fonts/NotoSansTC.ttf")
	theme.default_font_size = 28
	root.theme = theme
	layer.add_child(root)
	info = Label.new()
	info.position = Vector2(20, 16)
	info.add_theme_font_size_override("font_size", 24)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 8)
	root.add_child(info)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = 12
	box.offset_right = -12
	box.offset_bottom = -12
	root.add_child(box)
	# 滑桿：名稱、− ＋ 按鈕、目前的數值
	for key in PARAMS:
		var P: Array = PARAMS[key]
		var row := HBoxContainer.new()
		box.add_child(row)
		rows[key] = row
		row.visible = P[6] == skill
		var name_lb := Label.new()
		name_lb.text = P[0]
		name_lb.custom_minimum_size.x = 70
		row.add_child(name_lb)
		var minus := Button.new()
		minus.text = "−"
		minus.custom_minimum_size = Vector2(64, 60)
		minus.focus_mode = Control.FOCUS_NONE
		row.add_child(minus)
		var sl := HSlider.new()
		sl.min_value = P[1]
		sl.max_value = P[2]
		sl.step = P[3]
		sl.value = val[key]
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.custom_minimum_size.y = 44
		sl.focus_mode = Control.FOCUS_NONE
		row.add_child(sl)
		var plus := Button.new()
		plus.text = "＋"
		plus.custom_minimum_size = Vector2(64, 60)
		plus.focus_mode = Control.FOCUS_NONE
		row.add_child(plus)
		var v_lb := Label.new()
		v_lb.custom_minimum_size.x = 130
		v_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v_lb)
		value_labels[key] = v_lb
		sl.value_changed.connect(_on_param.bind(key))
		minus.pressed.connect(func(): sl.value -= sl.step)
		plus.pressed.connect(func(): sl.value += sl.step)
		_on_param(val[key], key)
	var row2 := HBoxContainer.new()
	box.add_child(row2)
	# 技能按鈕獨立一排、比較大；按了會施放，下方的滑桿也切到那個技能
	# 技能多了，分成兩排（每排四顆）
	var skills := [["震地", _cast_quake], ["穿透拳", _cast_pierce], ["連環拳", _cast_flurry], ["戰吼", _cast_roar], ["雷鏈", _cast_chain], ["烈焰掌", _cast_flame], ["金鐘罩", _cast_guard], ["分身", _cast_clone], ["天降掌", _cast_palm], ["瞬影千擊", _cast_ult]]
	var srow: HBoxContainer = null
	var nrow := 0
	for i in skills.size():
		if i % 4 == 0:
			srow = HBoxContainer.new()
			box.add_child(srow)
			box.move_child(srow, nrow)
			nrow += 1
		var sb := Button.new()
		sb.text = skills[i][0]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size.y = 76
		sb.add_theme_font_size_override("font_size", 32)
		sb.focus_mode = Control.FOCUS_NONE
		sb.pressed.connect(skills[i][1])
		srow.add_child(sb)
	for item in [["重置", _reset], ["換隊形", _toggle_layout], ["走動", _toggle_walk], ["回遊戲", _back], ["重整", HeroRig.reload_page.bind(get_tree())]]:
		var b := Button.new()
		b.text = item[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 70
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(item[1])
		row2.add_child(b)

func _on_param(v: float, key: String) -> void:
	val[key] = v
	(value_labels[key] as Label).text = "%.1f %s" % [v, PARAMS[key][5]]

func _show_skill(which: String) -> void:
	skill = which
	for key in rows: (rows[key] as Control).visible = PARAMS[key][6] == which

# 換隊形：三圈（測震地）和直排（測穿透拳）輪流
func _toggle_layout() -> void:
	layout = "line" if layout == "ring" else "ring"
	_reset()

func _toggle_walk() -> void:
	walking = not walking

func _back() -> void:
	Engine.time_scale = 1.0
	RenderingServer.render_loop_enabled = true
	get_tree().change_scene_to_file("res://main.tscn")

# ---------------- 測試用 ----------------
# 例：godot --path . res://skill_lab.tscn -- --cast=1.0 --shots=1.3,1.5,2.2 （--range= --dmg= --knock= 指定數值、--walk 讓敵人走動）
func _test_args() -> void:
	var shots: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cast="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_quake)
		elif a.begins_with("--pierce="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_pierce)
		elif a.begins_with("--ult="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_ult)
		elif a.begins_with("--palm="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_palm)
		elif a.begins_with("--clone="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_clone)
		elif a.begins_with("--guard="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_guard)
		elif a.begins_with("--flame="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_flame)
		elif a.begins_with("--chain="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_chain)
		elif a.begins_with("--roar="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_roar)
		elif a.begins_with("--flurry="): get_tree().create_timer(float(a.split("=")[1])).timeout.connect(_cast_flurry)
		elif a == "--line":
			layout = "line"
			_reset()
		elif a == "--walk": walking = true
		elif a.begins_with("--shots="):
			for s in a.split("=")[1].split(","): shots.append(float(s))
		else:
			for key in PARAMS:
				if a.begins_with("--%s=" % key): val[key] = float(a.split("=")[1])
	if shots.is_empty(): return
	var i := 0
	for s in shots:
		await get_tree().create_timer(s - (shots[i - 1] if i > 0 else 0.0)).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://lab_%d.png" % i)
		print("截圖 %.2f 秒：打到 %d 個、打倒 %d 個、場上 %d 個" % [s, last_hits, last_kills, enemies.size()])
		i += 1
	get_tree().quit()
