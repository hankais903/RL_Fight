extends SkillBase




const U := 0.0234
const ARENA := 7.0            # 擂台半徑
const HERO_R := 0.42          # 主角碰撞半徑
const FALL_FLY := 1.9          # 敵人被打倒時往後飛出去的距離（公尺，約一個人的身高）。倒下動作本身另外還會後退約 1.5 公尺
const FALL_FLY_TIME := 0.55   # 飛出去花的時間（秒）
const KNOCKBACK := 0.0        # 一般攻擊的擊退力道：零。被打中的敵人位置完全不動，只有原地的受擊反應；把敵人打退是之後的技能
const BODY_HALF := 0.35       # 主角半個身寬：軀幹要整個留在黃圈裡，所以身體中心最遠只能到「圓圈半徑 − 這個值」
const SPAWN_GAP := 0.3       # 一波敵人分批進場，每隔這麼久出一個：敵人是一直湧進來的，不是一次全到
const FX_SCALE := 1.7         # 特效整體放大的倍率（鏡頭拉遠之後，原本的尺寸在畫面上太小）
const DAY_LEN := 180.0        # 日夜循環一輪的秒數（三分鐘）
const JUMPS := [0.06, 0.48, 0.7]   # 按「時段」時依序跳到：白天、黃昏、夜晚


# 數值用自動模擬調過（版本 108，-- --sim，見專案說明）：小兵血量的重點是「主角一拳打不打得倒」——
# 原本 4.5 每波加 5%，第 4 波就超過一拳的 5 點，清兵速度突然剩一半，幾乎每局都死在第 5 波
const ENEMY_TYPES := {
	"grunt": {"name": "小嘍囉", "hp": 3.5, "speed": 58.0, "dmg": 1.5, "r": 15.0, "color": Color("d9534f"), "mass": 1.0},
	"runner": {"name": "快腿仔", "hp": 2.8, "speed": 140.0, "dmg": 1.5, "r": 13.0, "color": Color("f0883e"), "mass": 0.8},
	"tank": {"name": "肉盾", "hp": 18.0, "speed": 44.0, "dmg": 4.0, "r": 24.0, "color": Color("8e5bd1"), "mass": 3.0, "xp": 3},

	"elite": {"name": "精英", "hp": 45.0, "speed": 48.0, "dmg": 5.0, "r": 28.0, "color": Color("8e5bd1"), "mass": 4.0, "xp": 8, "model": "tank", "mul": 1.5},
	"boss": {"name": "頭目", "hp": 240.0, "speed": 40.0, "dmg": 9.0, "r": 36.0, "color": Color("8e5bd1"), "mass": 8.0, "xp": 30, "model": "tank", "mul": 1.9},
}
const MAX_WAVE := 10
const HP_GROW := 1.05

var fix: BodyFix
var hips_bone := 0
var hud_top: Label
var hud_info: Label
var hud_hp: ProgressBar
var hud_banner: Label
var tune: TunePanel
var gore_btn: Button


const ECO_RES := 1440          # 省電模式下 3D 畫面高度的上限（像素）
const POWER_PATH := "user://power.cfg"
static var eco := false
var eco_btn: Button

var bodies: Array = []
var hp := 100.0
var max_hp := 100.0
var base_dmg := 5.0
var attack_range := 3.5
var combo_i := 0
var atk = null               # 目前這一擊：{move, target, t, wind, total, hit, finisher}
var idle_wait := 0.0
var in_idle := true
var face_yaw := 0.0
var wave := 0
var kills := 0
var wave_delay := 1.0
var spawn_left := 0            # 這一波還沒進場的敵人數
var spawn_t := 0.0

var cine := 0                  # 0 沒有、1 拉近並蓄力、2 打中後的慢動作、3 拉回原本的鏡頭
var cine_mix := 0.0            # 鏡頭在「原本的遠鏡頭」(0) 和「肩膀後面」(1) 之間的位置
var cine_t := 0.0              # 這個階段已經過了幾秒（真實時間，不受慢動作影響）
var cine_dir := Vector3.FORWARD   # 主角指向那個敵人的方向
var cine_aim := Vector3.ZERO      # 鏡頭看著的點（敵人的胸口）
var real_dt := 0.0             # 這一格的真實時間（不受慢動作影響）
var real_time := 0.0
var fx_mul := 1.0              # 命中特效的額外倍率（終結鏡頭是近看，特效要縮小才不會蓋住人）
var cine_count := 0            # 測試用：觸發了幾次
const CINE_WIND_SCALE := 0.2   # 蓄力時的時間倍率（第一版 0.32，使用者要再慢一點）
const CINE_HIT_SCALE := 0.08   # 打中瞬間的時間倍率（第一版 0.16）
const CINE_HIT_HOLD := 0.9     # 打中後最慢的那一段持續幾秒（真實時間）
const CINE_FALL_SCALE := 0.4   # 之後敵人倒下這一段的時間倍率（全程用最慢的話倒下要十幾秒，太久）
const CINE_AFTER := 0.3        # 敵人躺平後再停多久才切回原本的鏡頭（遊戲時間）


static var cine_zoom := false
const CINE_FLAT_TIME := 2.0    # 不拉近的版本：從打中的瞬間起慢動作幾秒（真實時間）
const CINE_SHORT := 0.5
var cine_len := 2.0
const CINE_FLAT_HIT := 0.12    # 不拉近的版本：打中後的時間倍率
var cine_total := 0.0          # 從觸發開始過了幾秒（真實時間）
var cine_target = null         # 被終結的那個敵人
var cine_skel: Skeleton3D = null
var cine_side := 0.0           # 打中後鏡頭往旁邊移開的程度（0～1）
var cine_game_t := 0.0         # 打中後過了多少遊戲時間（用來判斷敵人躺平了沒）
var slowmo := 0.0             # 收尾後的短暫慢動作（剩餘秒數）
# 命中定格：普通、重擊、暴擊只停主角和被打的那一個，其他敵人照常走（以前全場一起停，人多時每一拳都像卡一下）；
# 收尾的飛踢和終結的一拳才全場一起停，重量感留給它
var hold = null                # 正在定格的敵人
var hold_all := false
var frozen_anims: Array = []   # 全場定格時暫停的動作，結束後恢復
var slow_now := 1.0            # 收尾慢動作的倍率（敵人的走路動作也要跟著慢，不然腳會滑）
var last_dir := Vector3.ZERO
var dbg_on := false            # 帶測試參數啟動才量
var dbg_far := 0.0            # 測試用：主角身體離擂台中心最遠到過哪裡
var dbg_punches := 0          # 測試用：敵人出了幾拳
var dbg_hurts := 0            # 測試用：主角被打中幾次
var dbg_far_punch := 0.0      # 測試用：敵人出拳時離主角最遠的距離（應該不超過攻擊距離）
var dbg_push := 0.0           # 測試用：敵人被打中後位置被推動的最大距離
var banner_t := 0.0
var god := false
var dead := false
var dead_t := 0.0
var day_t := 0.06              # 日夜循環目前的位置（0～1）
var day_run := true            # 時間是否自動前進（測試指定時段時會停住）
var close_cam := false
var zoom_kick := 0.0             # 暴擊、收尾時鏡頭瞬間微微拉近的量（度），很快彈回

var auto_quality := true
var fps_t := 0.0
var fps_n := 0
var fps_now := 60.0
var warmup := 2.5

func _ready() -> void:
	Engine.time_scale = 1.0        # 上一場如果停在慢動作（例如倒下重來），先恢復正常
	TunePanel.load_saved()
	Gore.load_saved()
	HeroRig.lock_fps()
	var pcf := ConfigFile.new()
	if pcf.load(POWER_PATH) == OK: eco = bool(pcf.get_value("power", "eco", false))
	EnemyRig.lod_bias = 0.5      # 效能：遊戲鏡頭很遠，敵人提早換成面數較少的版本（對照過截圖，看不出差別）；動作檢視器是近看，維持原本的
	sfx = Sfx.new()
	add_child(sfx)

	street = Plaza.new()
	add_child(street)
	var we := WorldEnvironment.new()
	we.environment = street.env
	add_child(we)
	# 主角
	var h := HeroRig.build()
	hero = h.node
	anim = h.anim
	fix = h.fix
	skel = h.skel
	hips_bone = skel.find_bone("Hips")
	anim.mixer_applied.connect(_on_pose)
	add_child(hero)
	street.add_character(hero)
	_sk_init()
	BASE_DMG = base_dmg
	anim.play("idle")
	# 鏡頭：斜上方俯視
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	# 攻擊範圍的黃色圈
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = attack_range - 0.04
	tm.outer_radius = attack_range
	tm.rings = 96
	tm.ring_segments = 4
	ring.mesh = tm
	ring_mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1.0, 0.85, 0.3)
	ring.material_override = rm
	ring.scale = Vector3(1, 0.05, 1)
	ring.position.y = 0.012
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	fx_root = Node3D.new()
	add_child(fx_root)
	gore = Gore.new()
	add_child(gore)
	_fill_pool()
	_build_hud()
	_test_args()
	if eco:
		street.res_cap = ECO_RES
		street.set_quality(street.quality)
	_coins_init()
	_sk_no_charge()        # 遊戲裡放技能不集氣（測試場維持原本的蓄力，方便看表演）
	_sk_warmup()
	_start_gate()

# ---------------- 介面 ----------------
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var theme := Theme.new()
	theme.default_font = load("res://assets/fonts/NotoSansTC.ttf")
	theme.default_font_size = 30
	var root := Control.new()
	root.theme = theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	hud_hp = ProgressBar.new()
	hud_hp.position = Vector2(24, 24)
	hud_hp.size = Vector2(280, 30)
	hud_hp.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("ff4d5e")
	fill.set_corner_radius_all(6)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(6)
	hud_hp.add_theme_stylebox_override("fill", fill)
	hud_hp.add_theme_stylebox_override("background", bg)
	root.add_child(hud_hp)

	hud_xp = ProgressBar.new()
	hud_xp.position = Vector2(24, 58)
	hud_xp.add_theme_font_size_override("font_size", 1)
	hud_xp.custom_minimum_size = Vector2(280, 10)
	hud_xp.size = Vector2(280, 10)
	hud_xp.show_percentage = false
	var xfill := StyleBoxFlat.new()
	xfill.bg_color = Color("ffd23c")
	xfill.set_corner_radius_all(4)
	hud_xp.add_theme_stylebox_override("fill", xfill)
	hud_xp.add_theme_stylebox_override("background", bg)
	root.add_child(hud_xp)

	hud_skills = Label.new()
	hud_skills.position = Vector2(24, 106)
	hud_skills.add_theme_font_size_override("font_size", 22)
	hud_skills.add_theme_color_override("font_color", Color("ffe9a0"))
	hud_skills.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_skills.add_theme_constant_override("outline_size", 6)
	root.add_child(hud_skills)
	hud_top = Label.new()
	hud_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hud_top.position.y = 20
	hud_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_top.offset_right = -24
	hud_top.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_top.add_theme_constant_override("outline_size", 8)
	root.add_child(hud_top)
	# 金幣數（右上角、波次下面）
	hud_gold = Label.new()
	hud_gold.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hud_gold.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hud_gold.position = Vector2(-24, 70)
	hud_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_gold.add_theme_font_size_override("font_size", 34)
	hud_gold.add_theme_color_override("font_color", Color(1.0, 0.84, 0.3))
	hud_gold.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_gold.add_theme_constant_override("outline_size", 8)
	hud_gold.text = "金幣 0"
	root.add_child(hud_gold)
	hud_info = Label.new()
	hud_info.position = Vector2(24, 76)
	hud_info.add_theme_font_size_override("font_size", 22)
	hud_info.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_info.add_theme_constant_override("outline_size", 6)
	root.add_child(hud_info)
	hud_banner = Label.new()
	hud_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud_banner.position.y = 260
	hud_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_banner.add_theme_font_size_override("font_size", 64)
	hud_banner.add_theme_color_override("font_color", Color("ffe14a"))
	hud_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_banner.add_theme_constant_override("outline_size", 14)
	root.add_child(hud_banner)
	# 下方按鈕：切換時段、畫質、開啟動作檢視器
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_left = 12
	row.offset_right = -12
	row.offset_bottom = -12
	root.add_child(row)
	# 技能列：拿到的技能和冷卻時間，在下方按鈕的上面
	skill_bar = HBoxContainer.new()
	skill_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	skill_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	skill_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	skill_bar.offset_bottom = -96
	skill_bar.add_theme_constant_override("separation", 10)
	skill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(skill_bar)
	# 動作速度調整面板（按「速度」開關）
	tune = TunePanel.new()
	tune.offset_bottom = -94
	root.add_child(tune)
	for item in [["時段", _cycle_tod], ["天氣", _cycle_weather], ["畫質", _cycle_quality], ["速度", tune.toggle], ["血腥", _toggle_gore], ["省電", _toggle_eco], ["檢視", _open_viewer], ["暫停", _pause_game]]:
		var b := Button.new()
		b.text = item[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 70
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(item[1])
		row.add_child(b)
		b.add_theme_font_size_override("font_size", 26)      # 按鈕變多了，字縮小一點才放得下
		if item[0] == "暫停": _bind_key(b, KEY_P)
		if item[0] == "省電":
			eco_btn = b
			b.text = "省電開" if eco else "省電關"
		if item[0] == "血腥":
			gore_btn = b
			b.text = "血腥開" if Gore.enabled else "血腥關"

func _banner(text: String, sec := 1.2) -> void:
	hud_banner.text = text
	banner_t = sec

func _cycle_tod() -> void:
	# 跳到下一個時段，之後時間照常往前走
	var x := fposmod(day_t, 1.0)
	var nxt: float = JUMPS[0]
	for j in JUMPS:
		if j > x + 0.02:
			nxt = j
			break
	day_t = nxt

# 天氣輪流切換：晴天 → 下雨 → 雨後（地濕）→ 下雪 → 積雪 → 晴天
func _cycle_weather() -> void:
	var order: Array = Street.WEATHER_ORDER
	street.set_weather(order[(order.find(street.weather) + 1) % order.size()])

# 省電模式開關（設定會記住）：開＝3D 解析度有上限，手機比較不燙；關＝原本的解析度
func _toggle_eco() -> void:
	eco = not eco
	var cf := ConfigFile.new()
	cf.set_value("power", "eco", eco)
	cf.save(POWER_PATH)
	eco_btn.text = "省電開" if eco else "省電關"
	street.res_cap = ECO_RES if eco else 0
	street.set_quality(street.quality)

# 血腥表現的開關（噴血、地上的血跡），設定會記住
func _toggle_gore() -> void:
	Gore.set_enabled(not Gore.enabled)
	gore_btn.text = "血腥開" if Gore.enabled else "血腥關"
	if not Gore.enabled: gore.clear()

func _cycle_quality() -> void:
	auto_quality = false
	street.set_quality((street.quality + 2) % 3)

func _open_viewer() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://viewer.tscn")

# 量每秒畫面數；太低就自動降一級畫質
func _watch_fps(dt: float) -> void:
	if warmup > 0.0:
		warmup -= dt
		return
	fps_t += dt
	fps_n += 1
	if fps_t < 1.5: return
	fps_now = fps_n / fps_t
	fps_t = 0.0
	fps_n = 0
	if auto_quality and fps_now < 25.0 and street.quality > 0:
		street.set_quality(street.quality - 1)
		warmup = 1.0

# ---------------- 敵人（臨時替身） ----------------
# 生一個敵人。外觀一律用敵人角色模型（EnemyRig），不同種類目前只有體型大小不同
func spawn_enemy(type: String, pos := Vector3.INF) -> void:
	var T: Dictionary = ENEMY_TYPES[type]
	var r: float = T.r * U
	var mul: float = T.get("mul", {"runner": 0.97, "tank": 1.25}.get(type, 1.0))
	# 效能：遠鏡頭下的小兵只把整個人抬到地面上（省運算版），不逐腳修正；近照測試和肉盾類才逐腳修正
	var rig := _get_rig(T.get("model", type), mul, not close_cam and T.mass < 3.0)
	var node: Node3D = rig.node
	street.add_character(node, r * 1.5, false)        # 吃角色的光、腳下有接地暗影
	if pos == Vector3.INF:
		var a := randf() * TAU
		var d := ARENA + 2.0 + randf() * 2.0
		pos = Vector3(cos(a) * d, 0, sin(a) * d)
	node.position = pos
	var anim: AnimationPlayer = rig.anim
	anim.play(rig.move)
	anim.seek(randf() * anim.current_animation_length, true)   # 每一隻的腳步錯開，不要整群同手同腳
	var hp_scale := pow(HP_GROW, wave - 1) if wave > 1 else 1.0
	enemies.append({"type": type, "T": T, "node": node, "anim": anim, "rig": rig, "meshes": rig.meshes, "base": node.scale, "mul": mul, "move": rig.move, "move_speed": rig.move_speed, "pos": pos, "vel": Vector3.ZERO, "r": r,
		"hp": T.hp * hp_scale, "speed": T.speed * U, "dmg": T.dmg, "mass": T.mass, "flash": 0.0, "stun": 0.0, "atk": 0.6 + randf() * 0.6, "dead": false, "squash": 0.0, "hit_anim": false, "punch": -1.0, "punched": false,
		"push": null, "frozen": 0.0, "ice": null, "burn": 0.0, "burn_tick": 0.0, "burn_fx": 0.0, "life": 0.0, "ov": null, "xp": T.get("xp", 1)})

# 倒下的敵人沉進地面後藏起來，下一隻同種類的直接拿來用。重新建立一隻要讀整個模型，手機上每生一隻就頓一下
var pool := {}                 # 種類（省運算版另外算）→ 藏起來的敵人
func _get_rig(kind: String, mul: float, simple: bool) -> Dictionary:
	var key := kind + ("_s" if simple else "")
	var list: Array = pool.get(key, [])
	var rig: Dictionary
	if list.is_empty():
		rig = EnemyRig.build(kind, mul, simple)
		rig["key"] = key
		add_child(rig.node)
	else:
		rig = list.pop_back()
		EnemyRig.unpark(rig, mul)
	return rig

func _park_rig(rig: Dictionary) -> void:
	EnemyRig.park(rig)
	if not pool.has(rig.key): pool[rig.key] = []
	(pool[rig.key] as Array).append(rig)

# 開局前先建好一批（開場畫面後面，看不到），第一波進場時就不用一隻一隻讀
func _fill_pool() -> void:
	for it in [["grunt", 1.0, true, 16], ["runner", 0.97, true, 6], ["tank", 1.25, false, 3]]:
		var made: Array = []
		for i in it[3]: made.append(_get_rig(it[0], it[1], it[2]))
		for r in made: _park_rig(r)

func _start_wave() -> void:
	wave += 1
	_banner("最後一波！頭目來了" if wave == MAX_WAVE else "第 %d 波" % wave, 1.8 if wave == MAX_WAVE else 1.2)
	sfx.play("wave", -6.0, 1.0)
	spawn_left = 14 + wave * 7
	spawn_t = 0.0

	var extra: Array = {5: ["elite"], 8: ["elite", "elite"], 10: ["boss", "elite", "elite"]}.get(wave, [])
	for k in extra: spawn_enemy(k)

func _update_enemies(dt: float) -> void:
	var hp3 := hero.position
	for e in enemies:
		if e.dead: continue
		if hold != null and is_same(e, hold): continue         # 正在定格的那一個（在 _process 裡原地震動）
		e.flash = maxf(0.0, e.flash - dt)
		e.stun = maxf(0.0, e.stun - dt)

		var ov: Material = EnemyRig.flash_mat if e.flash > 0.0 else _sk_overlay(e)
		if ov != e.ov:
			e.ov = ov
			for m in e.meshes: (m as MeshInstance3D).material_overlay = ov
		# 技能的狀態：震退滑行、燒傷、凍住（凍住或剛被燒死就不行動）
		if _sk_status(e, dt): continue
		var pos: Vector3 = e.pos
		pos += e.vel * dt
		e.vel *= maxf(0.0, 1.0 - dt * 6.0)
		var to := hp3 - pos
		to.y = 0
		var d := to.length()
		var reach: float = maxf(e.r + HERO_R + 0.1, _guard_reach(e))
		var ea: AnimationPlayer = e.anim
		if e.stun > 0.0:
			e.punch = -1.0             # 被打中：出到一半的拳被打斷
		elif e.punch >= 0.0:
			# 出拳中：站定不動，動作播到打中的那一格才扣主角的血
			e.punch += dt
			if not e.punched and e.punch >= (EnemyRig.PUNCH_IMPACT - EnemyRig.PUNCH_ENTER) / 30.0 / EnemyRig.PUNCH_SPEED:
				e.punched = true
				if d < reach + 0.5:                   # 主角已經離開的話就揮空
					if shield_t > 0.0: _enemy_punch_lands(e)      # 金鐘罩開著：打在罩子上被反震
					else: _hurt(e.dmg, e.type)
			if e.punch >= (EnemyRig.PUNCH_END - EnemyRig.PUNCH_ENTER) / 30.0 / EnemyRig.PUNCH_SPEED:
				e.punch = -1.0
				e.atk = 0.5 + randf() * 0.3            # 收拳後停一下再出下一拳
		elif d > reach:
			# 敵人不停往主角走，不會停下來等（這是這個遊戲的玩法）
			pos += to / d * e.speed * dt
			e.atk = minf(e.atk, 0.2)                   # 走到面前後很快就出第一拳
		else:
			# 已經走到主角面前：站定，時間到就揮拳（只有直拳一種）
			e.atk -= dt
			if e.atk <= 0.0:
				e.punch = 0.0
				e.punched = false
				dbg_punches += 1
				dbg_far_punch = maxf(dbg_far_punch, d - reach)
				ea.speed_scale = 1.0
				ea.play("punch", 0.12, EnemyRig.PUNCH_SPEED)
				ea.seek(EnemyRig.PUNCH_ENTER / 30.0, true)
				sfx.play("whoosh", -14.0, 0.85)
		e.pos = pos
		_guard_keep(e, dt)
		pos = e.pos
		var node: Node3D = e.node
		node.position = pos
		if d > 0.01: node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), minf(1.0, dt * 10.0))
		# 被打的瞬間稍微壓扁再彈回來（很輕微，主要的反應是被打的動作）
		e.squash = maxf(0.0, e.squash - dt * 3.2)
		var sq: float = e.squash * 0.45
		node.scale = (e.base as Vector3) * Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5)
		# 動作：被打時播受擊動作；其餘時間走路，播放速度跟實際移動速度同步，腳才不會滑
		var anim: AnimationPlayer = e.anim
		if e.stun > 0.0:
			pass      # 受擊動作在 _damage() 裡開始播
		else:
			if e.hit_anim or anim.current_animation == "hit":
				e.hit_anim = false
				anim.play(e.move, 0.2)
			if e.punch >= 0.0:
				pass      # 出拳動作在上面開始播
			elif d > reach:
				if anim.current_animation != e.move: anim.play(e.move, 0.2)
				anim.speed_scale = slow_now * (e.speed as float) / ((e.move_speed as float) * (e.mul as float))
			else:
				# 站在主角面前等下一拳：停在出拳動作收回來的備戰姿勢（剛走到的話先把腳步停住）
				if anim.current_animation == e.move: anim.speed_scale = 0.0
	# 敵人之間互相推開，不要疊在一起
	_separate()

# 敵人互相推開不重疊。先依左右位置排序，每一隻只跟左右碰得到的比，不必每一對都算
# （80 隻時每一對都算是三千多次；敵人排開後通常每隻只要比幾次）
func _separate() -> void:
	var n := enemies.size()
	if n < 2: return
	var order := PackedVector2Array()
	order.resize(n)
	var rmax := 0.0
	for i in n:
		order[i] = Vector2((enemies[i].pos as Vector3).x, i)
		rmax = maxf(rmax, enemies[i].r)
	order.sort()
	var px := PackedFloat32Array()
	var pz := PackedFloat32Array()
	var pr := PackedFloat32Array()
	var moved := PackedByteArray()
	px.resize(n)
	pz.resize(n)
	pr.resize(n)
	moved.resize(n)
	for i in n:
		var e: Dictionary = enemies[int(order[i].y)]
		var p: Vector3 = e.pos
		px[i] = p.x
		pz[i] = p.z
		pr[i] = e.r
	for i in n:
		var reach := pr[i] + rmax + 0.05
		for j in range(i + 1, n):
			var dx := px[j] - px[i]
			if dx > reach: break
			var mn := pr[i] + pr[j]
			var dz := pz[j] - pz[i]
			var d2 := dx * dx + dz * dz
			if d2 >= mn * mn or d2 < 0.000001: continue
			var dd := sqrt(d2)
			var k := (mn - dd) * 0.5 / dd
			px[i] -= dx * k
			pz[i] -= dz * k
			px[j] += dx * k
			pz[j] += dz * k
			moved[i] = 1
			moved[j] = 1
	for i in n:
		if moved[i] == 0: continue
		var e: Dictionary = enemies[int(order[i].y)]
		e.pos = Vector3(px[i], (e.pos as Vector3).y, pz[i])

func _hurt(amount: float, by := "") -> void:
	if god or dead: return
	hp -= amount
	if sim: hurt_by[by] = hurt_by.get(by, 0.0) + amount
	dbg_hurts += 1
	shake = maxf(shake, 0.1)
	sfx.play("hurt", -4.0)
	if hp <= 0.0:
		hp = 0.0
		dead = true
		dead_t = 3.2
		sfx.play("defeat", -4.0, 1.0)
		_banner("倒下了…", 99.0)

# 打擊感分四級，一級比一級明顯：0 普通命中、1 打到重型敵人、2 暴擊、3 收尾。
# [命中停頓秒數, 鏡頭晃動, 鏡頭拉近, 光條數量, 火花大小, 敵人壓扁程度]
const HIT_FEEL := [
	[0.06, 0.1, 0.4, 5, 0.5, 0.3],
	[0.085, 0.16, 0.7, 6, 0.6, 0.18],
	[0.12, 0.28, 1.8, 9, 0.85, 0.4],
	[0.17, 0.45, 3.0, 14, 1.15, 0.5],
]

func _damage(e: Dictionary, amount: float, dir: Vector3, kb: float, level: int, main := true) -> void:
	var f: Array = HIT_FEEL[level]
	amount = _amp(e, amount)          # 被戰吼凍住的敵人受到的傷害加倍
	e.hp -= amount
	e.flash = 0.11
	e.stun = 0.4 if level >= 2 else 0.24
	e.squash = f[5]
	# 受擊動作：從頭播，速度加快到跟僵直時間差不多長（凍住的不動）
	var ea: AnimationPlayer = e.anim
	if e.frozen <= 0.0:
		ea.speed_scale = 1.0
		ea.play("hit", 0.05, 2.4)
		ea.seek(0.12, true)
		e.hit_anim = true
	e.vel += dir * kb / e.mass
	var at: Vector3 = _strike_point(e, dir) if main else e.pos + Vector3(0, e.r * 2.6, 0) - dir * e.r
	_impact_fx(at, dir, level if main else 0)
	# 噴血（血腥表現開著才有）：越重的一擊噴越多、越遠；打倒的那一下再多一些
	gore.burst(at, dir, [10, 14, 22, 32][level] + (16 if e.hp <= 0.0 else 0), [1.0, 1.1, 1.3, 1.6][level])
	_number(e.pos + Vector3(0, e.r * 5.0, 0), amount, level >= 2 and main)
	if main:
		hitstop = maxf(hitstop, f[0] * HeroRig.HITSTOP_SCALE)
		shake = maxf(shake, f[1])
		zoom_kick = maxf(zoom_kick, f[2])
		shake_dir = Vector2(dir.x, dir.z)
		hold = e
		hold_all = level == 3
		if hold_all: _freeze_anims(e)
		last_dir = dir
		sfx.play(["hit", "heavy", "crit", "boom"][level], [-2.0, -1.0, 0.0, 1.0][level])
		if level == 3: slowmo = 0.22
	if e.hp <= 0.0 and not e.dead: _sk_kill(e, dir, FALL_FLY)


func _sk_kill(e: Dictionary, dir: Vector3, far: float) -> void:
	if e.dead: return
	e.dead = true
	e.burn = 0.0
	kills += 1
	last_kills += 1
	if e.ice != null: _thaw(e)
	sfx.play("fall", -10.0)
	for m in e.meshes: (m as MeshInstance3D).material_overlay = null
		# 倒下：原地播被打倒的動作（往後倒、躺平），不再整隻飛出去。腳貼地在躺下時要關掉
	var node: Node3D = e.node
	node.scale = e.base
	EnemyRig.set_lying(e.rig, true)
	node.set_meta("down", true)
	var d2 := Vector3(dir.x, 0, dir.z)
	d2 = d2.normalized() if d2.length() > 0.01 else Vector3.FORWARD
	node.rotation.y = atan2(-d2.x, -d2.z)
	var ea: AnimationPlayer = e.anim
	ea.speed_scale = 1.0
	ea.play("fall", 0.08, EnemyRig.FALL_SPEED)
	ea.seek(EnemyRig.FALL_ENTER / 30.0, true)
	bodies.append({"base": e.base, "node": node, "life": 2.6, "t": 0.0, "from": e.pos, "dir": d2, "dist": far, "e": e})
	hp = minf(max_hp, hp + heal_kill)
	_gain_xp(int(e.xp))
	_drop_coins(e.pos, 2 + int(e.xp))

# ---------------- 金幣：敵人倒下噴出來、落地彈一下，再被吸到主角身上 ----------------
const COIN_MAX := 240            # 同時存在的金幣上限（超過就把最舊的直接收進來）
const COIN_GRAV := 18.0
const COIN_R := 0.11
const COIN_WAIT := 0.55          # 落地後停多久才開始被吸（再加一點隨機）
var coins: Array = []            # {pos, vel, t, wait, fly, spin, ang}
var coin_mm: MultiMeshInstance3D
var streak_mm: MultiMeshInstance3D   # 被吸過去時的速度線
var coin_warm := 6               # 開局前幾格保留藏在地下的那一枚金幣和速度線，讓材質先編好
var gold := 0
var hud_gold: Label
var gold_pop := 0.0              # 右上角金幣數跳一下
var coin_snd_t := 0.0            # 收集音效的節流
var coin_combo := 0              # 連續收到幾枚（音高一枚比一枚高）
var coin_combo_t := 0.0

func _coins_init() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = COIN_R
	mesh.bottom_radius = COIN_R
	mesh.height = 0.04
	mesh.radial_segments = 16
	mesh.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.76, 0.22)
	mat.metallic = 0.8
	mat.roughness = 0.28
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.15)
	mat.emission_energy_multiplier = 0.55      # 遠鏡頭下也看得出是亮亮的金色
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = COIN_MAX
	mm.visible_instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(), Vector3(0, -1, 0)))   # 開局先藏一枚在地下，材質先編好
	coin_mm = MultiMeshInstance3D.new()
	coin_mm.multimesh = mm
	coin_mm.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 30, 80))
	coin_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(coin_mm)
	# 速度線：每枚飛行中的金幣後面拖一根，越快越長
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/coin_streak.gdshader")
	var sb := BoxMesh.new()
	sb.size = Vector3.ONE
	sb.material = sm
	var mm2 := MultiMesh.new()
	mm2.transform_format = MultiMesh.TRANSFORM_3D
	mm2.mesh = sb
	mm2.instance_count = COIN_MAX
	mm2.visible_instance_count = 1
	mm2.set_instance_transform(0, Transform3D(Basis().scaled(Vector3(0.05, 0.05, 0.5)), Vector3(0, -1, 0)))   # 開局先畫一根在地下，著色器先編好
	streak_mm = MultiMeshInstance3D.new()
	streak_mm.multimesh = mm2
	streak_mm.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 30, 80))
	streak_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(streak_mm)

func _drop_coins(at: Vector3, n: int) -> void:
	n = mini(n, 24)
	for i in n:
		if coins.size() >= COIN_MAX: _collect_coin(0, false)
		var a := randf() * TAU
		var sp := randf_range(1.2, 3.2)
		coins.append({"pos": at + Vector3(0, 1.1, 0), "vel": Vector3(cos(a) * sp, randf_range(4.5, 7.0), sin(a) * sp),
			"t": 0.0, "wait": COIN_WAIT + randf_range(0.0, 0.35) + i * 0.025, "fly": false,
			"spin": randf_range(10.0, 16.0) * (1.0 if randf() < 0.5 else -1.0), "ang": randf() * TAU, "ft": 0.0})

func _coin_target() -> Vector3:
	return hero.position + Vector3(0, 1.05, 0)

func _collect_coin(i: int, fx: bool) -> void:
	coins.remove_at(i)
	gold += 1
	gold_pop = 1.0
	if not fx: return
	coin_combo = mini(coin_combo + 1, 16)
	coin_combo_t = 0.6


func _update_coins(dt: float) -> void:
	coin_snd_t -= dt
	coin_combo_t -= dt
	if coin_combo_t <= 0.0: coin_combo = 0
	var target := _coin_target()
	var i := coins.size() - 1
	while i >= 0:
		var c: Dictionary = coins[i]
		c.t += dt
		c.ang += (c.spin as float) * dt
		var p: Vector3 = c.pos
		var v: Vector3 = c.vel
		if not c.fly:
			# 噴出來：拋物線，落地彈兩下就停
			v.y -= COIN_GRAV * dt
			p += v * dt
			if p.y < COIN_R:
				p.y = COIN_R
				if v.y < -1.5:
					v.y = -v.y * 0.38
					v.x *= 0.55
					v.z *= 0.55
				else:
					v = Vector3.ZERO
			if c.t >= c.wait:
				c.fly = true
				v = Vector3(v.x, maxf(v.y, 0.0) + 3.5, v.z)     # 被吸之前先往上跳一下
		else:
			# 被吸過去：速度越來越快、方向越來越準
			c.ft += dt
			var to := target - p
			var d := to.length()
			if d < 0.35 + (v.length() * dt):
				_collect_coin(i, true)
				i -= 1
				continue
			var want := to / d * minf(26.0, 5.0 + (c.ft as float) * 40.0)
			v = v.lerp(want, 1.0 - exp(-dt * (5.0 + (c.ft as float) * 20.0)))
			p += v * dt
		c.pos = p
		c.vel = v
		i -= 1
	if coin_warm > 0:
		coin_warm -= 1
		return
	# 畫出來：金幣立著轉（圓柱的軸放平、繞垂直軸轉），被吸的時候越靠近越小
	var mm := coin_mm.multimesh
	var n := mini(coins.size(), COIN_MAX)
	for k in n:
		var c: Dictionary = coins[k]
		var sc := 1.0
		if c.fly: sc = clampf((c.pos as Vector3).distance_to(target) / 1.2, 0.45, 1.0)
		var b := Basis(Vector3.UP, c.ang as float) * Basis(Vector3.RIGHT, PI * 0.5)
		mm.set_instance_transform(k, Transform3D(b.scaled(Vector3.ONE * sc), c.pos))
	mm.visible_instance_count = n
	# 速度線：跟著速度方向、頭貼著金幣往後拖，長度跟速度成正比
	var mm2 := streak_mm.multimesh
	var ns := 0
	for k in n:
		var c: Dictionary = coins[k]
		if not c.fly: continue
		var v: Vector3 = c.vel
		var sp := v.length()
		if sp < 4.0: continue
		var dirv := v / sp
		var ln := clampf((sp - 4.0) * 0.07, 0.0, 1.5)
		var up := Vector3.UP if absf(dirv.y) < 0.95 else Vector3.RIGHT
		var b := Basis.looking_at(-dirv, up)       # 方塊的 +Z 朝飛行方向
		b = Basis(b.x * 0.045, b.y * 0.045, b.z * ln)
		mm2.set_instance_transform(ns, Transform3D(b, (c.pos as Vector3) - dirv * ln * 0.5))
		ns += 1
	mm2.visible_instance_count = ns
	# 右上角數字
	gold_pop = maxf(0.0, gold_pop - dt * 5.0)
	var gt := "金幣 %d" % gold
	if hud_gold.text != gt: hud_gold.text = gt
	hud_gold.pivot_offset = hud_gold.size * Vector2(1.0, 0.5)
	hud_gold.scale = Vector2.ONE * (1.0 + gold_pop * 0.18)

func _sk_number(pos: Vector3, amount: float) -> void:
	_number(pos, amount, false)

func _update_bodies(dt: float) -> void:
	for b in bodies:
		if hold != null and is_same(b.e, hold): continue       # 剛被打倒、還在定格
		var n: Node3D = b.node
		b.life -= dt

		if b.t == 0.0 and b.e.push != null:
			var mv: Vector3 = (b.e.push.to as Vector3) - (b.from as Vector3)
			mv.y = 0
			if mv.length() > 0.05:
				b.dir = mv.normalized()
				b.dist = mv.length()
		# 被打倒的那一下往後飛出去約一個人的距離（使用者要求）：前半秒順著被打的方向滑出去、帶一點離地的弧度，
		# 同時照常播倒下的動作，落地後就躺在那裡
		b.t += dt
		var k: float = 1.0 - pow(1.0 - minf(1.0, b.t / FALL_FLY_TIME), 3.0)
		var hop: float = sin(PI * minf(1.0, b.t / (FALL_FLY_TIME * 0.8))) * 0.2
		var at: Vector3 = (b.from as Vector3) + (b.dir as Vector3) * (b.dist as float) * k
		n.position = Vector3(at.x, hop, at.z)
		# 躺一會兒之後沉進地面消失
		if b.life < 0.6: n.position.y = -(0.6 - b.life) / 0.6 * 0.5
		if b.life <= 0.0: _park_rig(b.e.rig)
	bodies = bodies.filter(func(b): return b.life > 0.0)

func _fx_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = c
	return m

# 命中特效：閃光 ＋ 順著出拳方向噴出去的光條；暴擊和收尾再加一圈地面震波
func _impact_fx(pos: Vector3, dir: Vector3, level: int) -> void:
	# 打擊特效：照使用者給的參考動圖重做（爆亮＋大量火花線＋重擊光暈＋暴擊火焰環＋收尾墨線），見 SkillBase._hit_burst()
	_hit_burst(pos, dir, level, SPARK_COL, fx_mul * FX_SCALE)

func _number(pos: Vector3, amount: float, big: bool) -> void:
	if num_font == null: num_font = load("res://assets/fonts/NotoSansTC.ttf")
	var lb := Label3D.new()
	lb.text = str(roundi(amount)) + ("!" if big else "")
	lb.font = num_font
	lb.font_size = 96 if big else 64
	lb.pixel_size = 0.0105
	lb.outline_size = 14
	lb.modulate = Color(1.0, 0.85, 0.25) if big else Color.WHITE
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.shaded = false
	lb.position = pos + Vector3(randf_range(-0.2, 0.2), 0, 0)
	fx_root.add_child(lb)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lb, "position", lb.position + Vector3(0, 1.5, 0), 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(lb, "modulate:a", 0.0, 0.25).set_delay(0.3)
	tw.tween_property(lb, "outline_modulate:a", 0.0, 0.25).set_delay(0.3)
	tw.chain().tween_callback(lb.queue_free)

# ---------------- 自動戰鬥 ----------------
# 攻擊範圍內的敵人（黃色圈以擂台中心為圓心；貼身的敵人就算在圈外也要反擊），依離主角的距離排序
func _zone_enemies() -> Array:
	var out: Array = []
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var dc := Vector2(e.pos.x, e.pos.z).length() - (e.r as float)
		var dh := (e.pos as Vector3).distance_to(hero.position) - (e.r as float)
		if dc <= attack_range or dh < HERO_R + 0.9: out.append(e)
	out.sort_custom(func(a, b): return (a.pos as Vector3).distance_squared_to(hero.position) < (b.pos as Vector3).distance_squared_to(hero.position))
	return out

# 出下一招。播法跟動作檢視器的「新播法」一樣：從蓄力（進場格）開始播，命中格對上判定，
# 打中後收到一半（可接招格）才接下一招。衝刺安排在蓄力期間。
# 動作完整保留但加快：蓄力段 HeroRig.WIND_SPEED 倍、收招段 HeroRig.RECOVER_SPEED 倍（在 _process 裡設定）。
func _launch(zone: Array) -> void:
	var move: String = HeroRig.COMBO[combo_i % HeroRig.COMBO.size()]
	combo_i += 1
	# 不管哪一招，一律打離主角最近的那一個
	var target: Dictionary = zone[0]
	# 終結鏡頭：這一波已經全部進場、場上只剩這一個、而且一拳打得倒（不算暴擊也夠）。
	# 這最後一拳固定用正直拳（使用者指定），從肩膀後面看最清楚
	var alive := 0
	for e in enemies:
		if not e.dead: alive += 1
	var last: bool = cine == 0 and wave > 0 and spawn_left == 0 and alive == 1 and not close_cam and target.hp <= base_dmg
	if last: move = "cross"
	var finisher := move == "fly"
	var tm := HeroRig.move_time(move)
	anim.play(move, 0.07)
	anim.seek(HeroRig.MOVES[move][4] / 30.0, true)
	# 揮拳和踢腿的風聲不同
	sfx.play("whoosh_kick" if move in ["round", "side", "fly"] else "whoosh", -7.0)
	atk = {"move": move, "target": target, "t": 0.0, "wind": tm[0] / atk_speed, "total": tm[1] / atk_speed, "hit": false, "finisher": finisher}
	if last:
		cine = 1
		cine_target = target
		cine_skel = (target.node as Node3D).find_children("*", "Skeleton3D", true, false)[0]
		cine_game_t = 0.0
		cine_side = 0.0
		cine_total = 0.0
		cine_t = 0.0
		cine_count += 1

		cine_len = CINE_FLAT_TIME if (wave >= MAX_WAVE or int(target.xp) >= 8) else CINE_SHORT
		atk["last"] = true
		if cine_zoom: Engine.time_scale = CINE_WIND_SCALE      # 不拉近的版本要到打中的瞬間才開始慢動作
		if not OS.get_cmdline_user_args().is_empty(): print("終結鏡頭觸發：遊戲時間 %.2f 秒，招式 %s" % [time, move])
	in_idle = false

func _update_combat(dt: float) -> void:
	if atk == null and not dead:
		var zone := _zone_enemies()
		if not zone.is_empty():
			_launch(zone)
		elif not in_idle:
			# 圈內沒有敵人了：等一小段，沒有下一招就回備戰姿勢
			idle_wait += dt
			if idle_wait > 0.12:
				in_idle = true
				anim.play("idle", 0.25)
	if atk != null:
		idle_wait = 0.0
		var tg: Dictionary = atk.target
		var tp: Vector3 = tg.pos
		var to := tp - hero.position
		to.y = 0
		var d := maxf(0.001, to.length())
		var moving := false
		if not atk.hit:
			face_yaw = atan2(to.x, to.z)
			# 衝刺：在蓄力期間移動到目標面前（不出圈）
			var stand: float = tg.r + HERO_R + 0.15
			var goal := tp - to / d * stand
			var gl := Vector2(goal.x, goal.z).length()
			# 站位點不超過圈內的活動範圍（再往內留一點，出招往前踏時才不會頂到邊界）
			var lim := attack_range - BODY_HALF - 0.15
			if gl > lim: goal *= lim / gl
			var left := maxf(dt, atk.wind - atk.t)
			var mv := goal - hero.position
			mv.y = 0
			if mv.length() > 0.01:
				hero.position += mv * minf(1.0, dt / left)
				moving = mv.length() / left > 0.6
		# 主角本身在移動時不能固定腳，不然腳會被拖著走；站定出拳時再固定
		fix.foot_lock = not moving
		atk.t += dt
		if not atk.hit and atk.t >= atk.wind:
			atk.hit = true
			var crit := randf() < crit_chance
			var dir := to / d
			var dmg := base_dmg * (3.0 if atk.finisher else 1.0) * (2.0 if crit else 1.0)
			var level := 3 if atk.finisher else (2 if crit else (1 if tg.mass >= 2.0 else 0))
			# 敵人要一個一個解決：一拳只打一個目標，旁邊的不受影響；被打的也不會被推走，只原地頓一下，
			# 血打完才倒下飛出去。把敵人彈開、震開一圈這類效果留給之後的技能（KNOCKBACK 預設幾乎是零）
			if atk.get("last", false):
				# 終結的一拳：用最重的打擊感（震動最大、噴最多），然後進入打中後的慢動作
				level = 3
				cine = 2
				cine_t = 0.0
				Engine.time_scale = CINE_HIT_SCALE if cine_zoom else CINE_FLAT_HIT
				cine_total = 0.0
				if cine_zoom:
					fx_mul = 0.32
					gore.size_mul = 0.4
			if not tg.dead: _damage(tg, dmg, dir, KNOCKBACK, level)
			fx_mul = 1.0
			gore.size_mul = 1.0
			if atk.get("last", false):
				if not OS.get_cmdline_user_args().is_empty(): print("終結一拳打中：遊戲時間 %.2f 秒" % time)
				hitstop = 0.05           # 慢動作下定格不用太久（換算成真實時間約 0.3 秒）
				slowmo = 0.0
				shake = 0.5
		if atk.t >= atk.total: atk = null
	else:
		fix.foot_lock = true
	# 平滑轉向
	hero_yaw = lerp_angle(hero_yaw, face_yaw, minf(1.0, dt * 18.0))
	hero.rotation.y = hero_yaw

# 主角不可以超出黃圈：看的是身體（髖部）實際的位置，不是站位點——出招時動作本身會往前踏，
# 飛踢甚至離站位點 60 公分。只要身體超出範圍，就把整個人往圈內推回來。
# 由動作播放器的 mixer_applied 訊號呼叫：這一格的動作套用完、骨架還沒畫出來的時候。
# 不可以放在 _process 裡檢查：那時讀到的還是上一格的姿勢，後面又會轉身，飛踢收腳轉身時量到過超出 38 公分
func _keep_in_ring() -> void:
	var hips: Vector3 = skel.global_transform * skel.get_bone_pose_position(hips_bone)
	var r := Vector2(hips.x, hips.z).length()
	var lim := attack_range - BODY_HALF
	if r > lim:
		var push := Vector3(hips.x, 0, hips.z) / r * (r - lim)
		hero.position -= push
		if r - lim > 0.005: fix.foot_lock = false      # 人被推著移動時不能固定腳，不然腳會被拖著

# 主角的姿勢剛更新。換招時會先跳到新動作的姿勢、接著才轉身，所以 _hero_tick 進行中先記著，等轉完身再檢查
# （不能只等播放器自己更新：上一個動作剛好播完停下的那一格，播放器要到下一格才會再更新）
var pose_busy := false
var pose_late := false
func _on_pose() -> void:
	if pose_busy: pose_late = true
	else: _keep_in_ring()

# 測試用：骨架全部算完、真正要畫的那個姿勢離擂台中心多遠
func _dbg_ring() -> void:
	if not skel.is_inside_tree(): return
	var hw: Vector3 = skel.global_transform * skel.get_bone_global_pose(hips_bone).origin
	dbg_far = maxf(dbg_far, Vector2(hw.x, hw.z).length())

func _process(delta: float) -> void:
	frame_us = Time.get_ticks_usec()
	real_dt = minf(0.1, delta / maxf(0.05, Engine.time_scale))     # 慢動作時換算回真實時間
	real_time += real_dt
	_watch_fps(real_dt)
	# 日夜循環：時間往前走，光線與天空平滑過渡
	if day_run: day_t += delta / DAY_LEN
	street.set_time(day_t)
	# 循環的背景聲：戰鬥音樂、夜市聲（倒下時小聲、下雨下雪時夜市聲讓開）、下雪的風聲
	sfx.loop_volume("bgm", -15.0 if not dead else -30.0)
	sfx.loop_volume("market", lerpf(-21.0, -30.0, maxf(street.rain_now, street.snow_now)))
	sfx.loop_volume("snow", lerpf(-60.0, -14.0, street.snow_now))
	var dt := minf(delta, 0.05)      # 太久沒更新時（切到別的分頁再回來）不要一次跳太多
	time += dt
	# 技能的鏡頭拉近彈回、慢動作（跟終結鏡頭的慢動作分開：終結鏡頭進行中不動它）
	zoom = maxf(0.0, zoom - real_dt * 14.0)
	if cine == 0:
		if slow_t > 0.0 and hitstop <= 0.0:
			slow_t -= real_dt
			Engine.time_scale = 0.3
		elif Engine.time_scale != 1.0 and hitstop <= 0.0:
			Engine.time_scale = minf(1.0, Engine.time_scale + real_dt * 5.0)
	# 收尾之後的慢動作（命中停頓結束後才開始算）
	slow_now = 1.0
	if slowmo > 0.0 and hitstop <= 0.0:
		slowmo -= delta
		slow_now = 0.35
		dt *= slow_now
	# 命中停頓：主角停在打中的姿勢，被打的敵人順著受力方向原地震動；其他人照常動（hold_all 才全場停）
	var stopped := hitstop > 0.0
	if stopped:
		hitstop -= dt
		anim.speed_scale = 0.02
		if hold != null and is_instance_valid(hold.node):
			(hold.node as Node3D).position = (hold.pos as Vector3) + last_dir * sin(time * 95.0) * 0.07
		if hold_all:
			_spark_update(dt)
			_update_camera(dt)
			return
		_sk_world(dt)
	else:
		hold = null
		if hold_all:
			hold_all = false
			_unfreeze_anims()
		_hero_tick(dt)
	if not time_stop: _update_enemies(dt)
	_update_bodies(dt)
	_update_coins(dt)
	enemies = enemies.filter(func(e): return not e.dead)
	# 火花、尖刺放在判定之後更新：打中的同一格就畫出來，跟閃光、衝擊波同時爆開
	_spark_update(dt)
	# 升級：沒有在放技能、沒有終結慢動作、命中停頓結束後才跳出選單
	if pending_lv > 0 and cast == null and cine == 0 and not dead and not stopped and hitstop <= 0.0: _level_up()
	_update_wave(dt)
	if spikes:
		var ms := (Time.get_ticks_usec() - frame_us) / 1000.0
		if ms > 12.0: print("　慢的一格 %.1f 毫秒（技能：%s）時間 %.1f 敵人 %d 等級 %d" % [ms, cast.skill if cast != null else "無", time, enemies.size(), level])
	if dbg_on:
		for e in enemies: dbg_push = maxf(dbg_push, (e.vel as Vector3).length())
	_update_camera(dt)
	_update_hud(dt)
	if dbg_on:
		script_us += Time.get_ticks_usec() - frame_us
		_sim_check()

# 主角：正在放技能就跑技能，不然就自動出拳、時機到了自動放技能
func _hero_tick(dt: float) -> void:
	pose_busy = true
	var was_cast: bool = cast != null
	var hs0 := hitstop
	var sl0 := slow_t
	_sk_tick(dt, real_dt)
	# 技能的定格、慢動作是在測試場單獨看時調的；遊戲裡技能一直放，不能每次都把整場停住。
	# 只有天降掌、瞬影千擊保留完整的，其他的定格縮到最多 0.03 秒、不進慢動作（使用者回報放技能會卡頓）
	var big: bool = cast != null and cast.skill in ["palm", "ult"]
	if not big:
		if hitstop > hs0: hitstop = maxf(hs0, minf(hitstop, 0.03))
		if slow_t > sl0: slow_t = sl0
	if cast == null:
		if was_cast:
			# 技能剛放完：接回自動出拳
			face_yaw = hero_yaw
			in_idle = false
			sk_gap = SKILL_GAP
		elif not dead and not won: _auto_cast(dt)
	if cast == null:
		_update_combat(dt)
		# 蓄力段、收招段各有自己的播放倍率
		anim.speed_scale = slow_now * (HeroRig.IDLE_SPEED if atk == null else (HeroRig.RECOVER_SPEED if atk.hit else HeroRig.WIND_SPEED) * atk_speed)
	else:
		fix.foot_lock = false
	pose_busy = false
	if pose_late:
		pose_late = false
		_keep_in_ring()

# 全場定格（收尾、終結的一拳）：敵人的動作也停住。被打的那一個不停，受擊動作要看得到
func _freeze_anims(except: Dictionary) -> void:
	_unfreeze_anims()
	for e in enemies:
		if is_same(e, except): continue
		(e.anim as AnimationPlayer).process_mode = Node.PROCESS_MODE_DISABLED
		frozen_anims.append(e.anim)
	for b in bodies:
		if is_same(b.e, except): continue
		(b.e.anim as AnimationPlayer).process_mode = Node.PROCESS_MODE_DISABLED
		frozen_anims.append(b.e.anim)

func _unfreeze_anims() -> void:
	for a in frozen_anims: (a as AnimationPlayer).process_mode = Node.PROCESS_MODE_INHERIT
	frozen_anims.clear()

# 波次：敵人分批進場、清光後下一波、倒下或過關後重來
func _update_wave(dt: float) -> void:
	if dead:
		dead_t -= dt
		if dead_t <= 0.0: get_tree().reload_current_scene()
	elif won:
		win_t -= real_dt
		if win_t <= 0.0: get_tree().reload_current_scene()
	elif time_stop:
		pass
	elif spawn_left > 0:
		# 一波的敵人連續進場，不是全部同時出現
		spawn_t -= dt
		if spawn_t <= 0.0:
			spawn_t = SPAWN_GAP
			spawn_left -= 1
			var roll := randf()
			spawn_enemy("tank" if roll < 0.1 and wave >= 2 else ("runner" if roll < 0.3 else "grunt"))
	elif enemies.is_empty():
		if wave >= MAX_WAVE:
			# 十波打完＝過關
			won = true
			win_t = 6.0
			_banner("過關！擊倒 %d" % kills, 99.0)
			sfx.play("wave", -4.0, 1.3)
		else:
			wave_delay -= dt
			if wave_delay <= 0.0:
				wave_delay = 2.0
				_start_wave()

# 介面：文字有變才重設（重設會重新排版）
func _update_hud(dt: float) -> void:
	hud_hp.max_value = max_hp
	hud_hp.value = hp
	hud_xp.max_value = _xp_need()
	hud_xp.value = xp
	_update_skill_bar(real_dt)
	var top := "第 %d／%d 波　擊倒 %d" % [wave, MAX_WAVE, kills]
	if hud_top.text != top: hud_top.text = top
	var info := "版本 %d　%s・%s　每秒 %d 格　畫質：%s%s" % [HeroRig.BUILD, street.phase_name(), street.weather_name(), roundi(fps_now), Street.QUALITY_NAMES[street.quality], "（自動）" if auto_quality else ""]
	if hud_info.text != info: hud_info.text = info
	if banner_t > 0.0:
		banner_t -= dt
		if banner_t <= 0.0: hud_banner.text = ""

func _update_camera(dt: float) -> void:
	# 鏡頭晃動：沿出拳方向來回，幅度小、衰減快
	shake = maxf(0.0, minf(0.5, shake) - dt * 2.2)
	zoom_kick = maxf(0.0, zoom_kick - dt * 9.0)
	# 沿出拳方向來回晃，再加一點垂直方向，不用隨機抖動（隨機抖動容易讓人不舒服）
	var st := time if cine == 0 else real_time      # 終結鏡頭的慢動作下，震動照真實時間的頻率，才是「震」不是「晃」
	var o := shake_dir * sin(st * 52.0) * shake + Vector2(-shake_dir.y, shake_dir.x) * sin(st * 37.0 + 1.3) * shake * 0.25
	_update_cine()
	if close_cam:
		cam.fov = 34.0
		cam.position = hero.position + Vector3(2.2, 1.7, 4.2)
		cam.look_at(hero.position + Vector3(0, 0.95, 0))
	else:
		# 鏡頭固定不跟隨，拉遠到整個攻擊圈和圈外等待的敵人都看得到；只有命中時的晃動和微微拉近
		var far_pos := Vector3(o.x, 23.5, 19.0 + o.y)
		var far_aim := Vector3(0, 0, 0.6)
		if cine_mix <= 0.0:
			cam.fov = 40.0 - zoom_kick - zoom
			cam.position = far_pos
			cam.look_at(far_aim)
		else:
			# 肩膀後面的位置：主角身後偏右、肩膀高度，看向敵人的胸口；震動幅度依近距離縮小
			var right := cine_dir.cross(Vector3.UP).normalized()
			var hw: Vector3 = skel.global_transform * skel.get_bone_pose_position(hips_bone)
			# 敵人倒下時鏡頭往右上方移開一些（cine_side），不然躺在地上的敵人會被主角的身體擋住
			var sd := cine_side * cine_side * (3.0 - 2.0 * cine_side)
			var near_pos := Vector3(hw.x, 0, hw.z) - cine_dir * 1.75 + right * lerpf(0.62, 1.45, sd) + Vector3(0, lerpf(1.62, 2.15, sd), 0)
			near_pos += (right * o.x + Vector3.UP * o.y) * 0.22
			var k := cine_mix * cine_mix * (3.0 - 2.0 * cine_mix)
			cam.fov = lerpf(40.0, 52.0, k) - zoom_kick * (1.0 - k)
			cam.position = far_pos.lerp(near_pos, k)
			cam.look_at(far_aim.lerp(cine_aim, k))

# 終結鏡頭的進行：用真實時間計時（慢動作不影響鏡頭移動的速度）
func _update_cine() -> void:
	var rdt := real_dt
	if cine == 0:
		cine_mix = 0.0
		return
	cine_t += rdt
	if cine == 2: cine_total += rdt
	if not cine_zoom:
		# 不拉近的版本：鏡頭留在原位，慢動作從出拳起算滿 CINE_FLAT_TIME 秒就恢復
		cine_mix = 0.0
		if cine != 3 and (cine_total >= cine_len or (cine == 1 and atk == null)):
			cine = 3
		if cine == 3:
			Engine.time_scale = move_toward(Engine.time_scale, 1.0, rdt * 4.0)
			if Engine.time_scale >= 1.0: cine = 0
		return
	if cine == 1 and cine_target != null:
		var to: Vector3 = (cine_target.pos as Vector3) - hero.position
		to.y = 0
		if to.length() > 0.05: cine_dir = to.normalized()
		cine_aim = (cine_target.pos as Vector3) + Vector3(0, 1.25, 0)
	elif cine == 2 and is_instance_valid(cine_skel):
		# 打中後鏡頭跟著敵人的身體（倒下時身體會往後退、往下躺），看著他倒到地上
		var hw: Vector3 = cine_skel.global_transform * cine_skel.get_bone_pose_position(cine_skel.find_bone("Hips"))
		cine_aim = cine_aim.lerp(hw + Vector3(0, 0.15, 0), minf(1.0, rdt * 5.0))
	if cine == 1:
		cine_mix = minf(1.0, cine_mix + rdt / 0.22)          # 很快拉近
		if atk == null or cine_t > 3.0: cine = 3              # 保險：出招被中斷就直接拉回
	elif cine == 2:
		cine_mix = minf(1.0, cine_mix + rdt / 0.22)
		# 先停在最慢的速度看打中的瞬間，再加快一些看敵人倒下；敵人躺平之後才切回原本的鏡頭
		if cine_t >= CINE_HIT_HOLD: Engine.time_scale = move_toward(Engine.time_scale, CINE_FALL_SCALE, rdt * 0.9)
		cine_game_t += rdt * Engine.time_scale
		if cine_t >= CINE_HIT_HOLD: cine_side = minf(1.0, cine_side + rdt / 1.2)
		var fall_len := (EnemyRig.FALL_DOWN - EnemyRig.FALL_ENTER) / 30.0 / EnemyRig.FALL_SPEED
		if cine_game_t >= fall_len + CINE_AFTER or cine_t > 12.0:
			cine = 3
			cine_t = 0.0
	if cine == 3:
		Engine.time_scale = move_toward(Engine.time_scale, 1.0, rdt * 4.0)
		cine_mix = maxf(0.0, cine_mix - rdt / 0.45)
		if cine_mix <= 0.0:
			cine = 0
			Engine.time_scale = 1.0




const SKILL_GAP := 0.7
const MAX_SKILLS := 5
const MAX_LV := 5

const SKILL_INFO := {
	"quake": ["震地", "震開身邊一圈敵人", 6.0],
	"pierce": ["穿透拳", "一拳貫穿整排敵人", 5.0],
	"flurry": ["連環拳", "連打面前的敵人再轟飛", 7.0],
	"roar": ["戰吼", "凍住周圍的敵人，受傷加倍", 11.0],
	"chain": ["雷鏈", "電流在敵人之間連跳", 5.5],
	"flame": ["烈焰掌", "噴出火牆，持續燒傷", 7.0],
	"guard": ["金鐘罩", "護體並反震出拳的敵人", 13.0],
	"clone": ["分身", "分出殘影一起打", 15.0],
	"palm": ["天降掌", "巨掌拍向敵人最密的地方", 10.0],
	"ult": ["瞬影千擊", "打遍全場後一起爆開", 35.0],
}

const SKILL_UP := {
	"quake": [["dmg", 1.3, 0.0], ["range", 1.0, 0.35]],
	"pierce": [["p_dmg", 1.0, 0.2], ["p_len", 1.0, 1.0]],
	"flurry": [["f_hits", 1.0, 2.0], ["f_fin", 1.0, 0.5]],
	"roar": [["s_time", 1.0, 0.5], ["s_range", 1.0, 0.4]],
	"chain": [["c_jumps", 1.0, 2.0], ["c_dmg", 1.2, 0.0]],
	"flame": [["fl_burn", 1.0, 1.0], ["fl_len", 1.0, 0.5]],
	"guard": [["g_time", 1.0, 1.0], ["g_ref", 1.0, 0.5]],
	"clone": [["cl_n", 1.0, 1.0], ["cl_time", 1.0, 1.0]],
	"palm": [["pm_dmg", 1.3, 0.0], ["pm_r", 1.0, 0.3]],
	"ult": [["u_dmg", 1.3, 0.0], ["u_r", 1.0, 0.5]],
}

const PASSIVE_INFO := {
	"iron": ["鐵拳", "出拳和技能的傷害提高兩成"],
	"quick": ["快手", "出拳速度提高"],
	"vital": ["要害", "暴擊機率提高"],
	"thick": ["厚皮", "血量上限提高，並回滿血"],
	"reach": ["長臂", "攻擊圈變大，打得到更遠"],
	"breath": ["調息", "每打倒一個敵人回一點血"],
}
var skills := {}
var passives := {}
var cds := {}
var sk_gap := 2.0
var level := 1
var xp := 0
var pending_lv := 0
var atk_speed := 1.0
var crit_chance := 0.14
var heal_kill := 0.0
var won := false
var win_t := 0.0
var auto_pick := false
var spikes := false
var frame_us := 0
var ring_mesh: TorusMesh = null
var hud_xp: ProgressBar
var hud_skills: Label

# 這一招目前的冷卻秒數（每升一級少一成）
func _cd_max(id: String) -> float:
	return (SKILL_INFO[id][2] as float) * pow(0.9, int(skills.get(id, 1)) - 1)

# ---------------- 技能列：畫面下方顯示每招的冷卻 ----------------
# 每招一格：招式名稱與等級；冷卻中從上往下蓋一層暗色（剩越多蓋越多）並顯示剩幾秒；好了就亮框；正在放的那招框變白
const SKILL_COL := {"quake": Color(1.0, 0.7, 0.25), "pierce": Color(1.0, 0.62, 0.15), "flurry": Color(1.0, 0.25, 0.18), "roar": Color(0.45, 0.8, 1.0), "chain": Color(0.3, 1.0, 0.45), "flame": Color(1.0, 0.5, 0.12), "guard": Color(1.0, 0.82, 0.3), "clone": Color(0.72, 0.5, 1.0), "palm": Color(1.0, 0.85, 0.35), "ult": Color(0.75, 0.92, 1.0)}
var skill_bar: HBoxContainer
var skill_ui := {}   # 技能 → {box, style, shade, cd, name}

var skill_bar_t := 0.0           # 技能列動畫用的時間
var want_t := 0.0                # 「等時機」的判斷每 0.25 秒更新一次就好
const SLOT_W := 128.0
const SLOT_H := 96.0
const SLOT_R := 12.0
var slot_path := PackedVector2Array()   # 格子外框（圓角矩形）的一圈點，繞圈亮光沿著它跑
var slot_len := PackedFloat32Array()    # 每個點的累計長度

func _skill_slot(id: String) -> void:
	if slot_path.is_empty(): _slot_path_build()
	var box := Panel.new()
	box.custom_minimum_size = Vector2(SLOT_W, SLOT_H)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.06, 0.09, 0.78)
	st.set_border_width_all(4)
	st.set_corner_radius_all(int(SLOT_R))
	box.add_theme_stylebox_override("panel", st)
	# 自己畫的一層：冷卻的繞圈暗色遮罩、施放中的繞圈亮光
	var fx := Control.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.draw.connect(_draw_slot.bind(id))
	box.add_child(fx)
	var nm := Label.new()
	nm.set_anchors_preset(Control.PRESET_FULL_RECT)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	nm.offset_top = 6
	nm.add_theme_font_size_override("font_size", 26)
	nm.add_theme_color_override("font_color", SKILL_COL[id])
	nm.add_theme_color_override("font_outline_color", Color.BLACK)
	nm.add_theme_constant_override("outline_size", 6)
	box.add_child(nm)
	var cd := Label.new()
	cd.set_anchors_preset(Control.PRESET_FULL_RECT)
	cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	cd.offset_bottom = -4
	cd.add_theme_font_size_override("font_size", 36)
	cd.add_theme_color_override("font_outline_color", Color.BLACK)
	cd.add_theme_constant_override("outline_size", 8)
	box.add_child(cd)
	skill_bar.add_child(box)
	skill_ui[id] = {"box": box, "style": st, "fx": fx, "cd": cd, "name": nm, "frac": 0.0, "casting": false, "want": true, "small": false, "tcol": Color.WHITE}

# 圓角矩形外框的一圈點（從上緣中間開始、順時針）
func _slot_path_build() -> void:
	var inset := 2.0
	var x0 := inset
	var y0 := inset
	var x1 := SLOT_W - inset
	var y1 := SLOT_H - inset
	var r := SLOT_R - inset
	var pts: Array = [Vector2(SLOT_W * 0.5, y0)]
	var corners := [[Vector2(x1 - r, y0 + r), -PI * 0.5], [Vector2(x1 - r, y1 - r), 0.0], [Vector2(x0 + r, y1 - r), PI * 0.5], [Vector2(x0 + r, y0 + r), PI]]
	for c in corners:
		for k in 9:
			var ang: float = (c[1] as float) + PI * 0.5 * k / 8.0
			pts.append((c[0] as Vector2) + Vector2(cos(ang), sin(ang)) * r)
	pts.append(Vector2(SLOT_W * 0.5, y0))
	var total := 0.0
	slot_path.clear()
	slot_len.clear()
	for i in pts.size():
		if i > 0: total += (pts[i] as Vector2).distance_to(pts[i - 1])
		slot_path.append(pts[i])
		slot_len.append(total)

# 外框上、從起點算起距離 d 的位置
func _slot_point(d: float) -> Vector2:
	var total: float = slot_len[slot_len.size() - 1]
	d = fposmod(d, total)
	for i in range(1, slot_len.size()):
		if slot_len[i] >= d:
			var k := (d - slot_len[i - 1]) / maxf(0.001, slot_len[i] - slot_len[i - 1])
			return slot_path[i - 1].lerp(slot_path[i], k)
	return slot_path[0]

# 從格子中心往某個角度射出去，碰到格子內緣的位置（冷卻扇形用）
func _slot_ray(c: Vector2, ang: float) -> Vector2:
	var d := Vector2(cos(ang), sin(ang))
	var hx := c.x - 4.0
	var hy := c.y - 4.0
	var t := minf(hx / maxf(0.0001, absf(d.x)), hy / maxf(0.0001, absf(d.y)))
	return c + d * t

func _draw_slot(id: String) -> void:
	var u: Dictionary = skill_ui[id]
	var fx: Control = u.fx
	var c := Vector2(SLOT_W, SLOT_H) * 0.5
	# 冷卻：像時鐘一樣的暗色扇形，從十二點鐘方向開始，剩多少蓋多少，順時針一路退掉
	var frac: float = u.frac
	if frac > 0.0:
		var pts := PackedVector2Array([c])
		var n := maxi(2, int(48 * frac))
		for k in n + 1:
			var ang := -PI * 0.5 + TAU * (1.0 - frac) + TAU * frac * k / n
			pts.append(_slot_ray(c, ang))
		fx.draw_colored_polygon(pts, Color(0, 0, 0, 0.62))
		# 扇形的邊（指針）畫一條細亮線
		var ang0 := -PI * 0.5 + TAU * (1.0 - frac)
		fx.draw_line(c, _slot_ray(c, ang0), Color(1, 1, 1, 0.35), 2.0, true)
	# 施放中：一段亮光沿著外框繞圈跑，後面拖一條漸淡的尾巴
	if u.casting:
		var total: float = slot_len[slot_len.size() - 1]
		var head := skill_bar_t * total * 1.6
		var col: Color = SKILL_COL[id]
		var seg := 16
		var tail := total * 0.32
		for k in seg:
			var d0 := head - tail * k / seg
			var d1 := head - tail * (k + 1) / seg
			var a := 1.0 - float(k) / seg
			var cc := Color(1, 1, 1).lerp(col, clampf(k / 4.0, 0.0, 1.0))
			cc.a = a
			fx.draw_line(_slot_point(d0), _slot_point(d1), cc, 6.0 * (0.5 + 0.5 * a), true)
			# 對面再跑一段，比較熱鬧
			fx.draw_line(_slot_point(d0 + total * 0.5), _slot_point(d1 + total * 0.5), cc, 6.0 * (0.5 + 0.5 * a), true)
		fx.draw_circle(_slot_point(head), 5.0, Color(1, 1, 1, 0.95))
		fx.draw_circle(_slot_point(head + total * 0.5), 5.0, Color(1, 1, 1, 0.95))

func _update_skill_bar(dt: float) -> void:
	skill_bar_t += dt
	want_t -= dt
	var check_want := want_t <= 0.0
	if check_want: want_t = 0.25
	# 現在要等多久才輪得到下一招：別招放完的剩餘時間＋兩招間隔
	var wait := sk_gap
	if cast != null: wait = maxf(0.0, float(cast.get("total", 0.0)) - float(cast.get("t", 0.0))) + SKILL_GAP
	for id in skill_ui:
		var u: Dictionary = skill_ui[id]
		var left: float = cds.get(id, 0.0)
		var casting: bool = cast != null and cast.get("skill", "") == id
		var frac := 0.0 if casting else clampf(left / maxf(0.01, _cd_max(id)), 0.0, 1.0)
		if casting or u.casting or frac != u.frac: (u.fx as Control).queue_redraw()      # 有變才重畫
		u.frac = frac
		u.casting = casting
		if check_want: u.want = _want(id)
		var nm := "%s %d" % [SKILL_INFO[id][0], int(skills[id])]
		if (u.name as Label).text != nm: (u.name as Label).text = nm
		# 下面的字：冷卻中＝剩幾秒；冷卻好了但在等＝等待倒數或「等時機」；持續型技能開著＝剩下的持續時間
		var txt := ""
		var small := false
		var tcol := Color.WHITE
		if casting:
			txt = "施放"
			small = true
		elif left > 0.0:
			txt = "%.1f" % left if left < 10.0 else str(ceili(left))
		elif id == "guard" and shield_t > 0.0:
			txt = "持續 %.1f" % shield_t
			small = true
			tcol = SKILL_COL[id]
		elif id == "clone" and clone_t > 0.0:
			txt = "持續 %.1f" % clone_t
			small = true
			tcol = SKILL_COL[id]
		elif wait > 0.05:
			txt = "等待 %.1f" % wait
			small = true
			tcol = Color(1.0, 0.9, 0.55)
		elif not u.want:
			txt = "等時機"
			small = true
			tcol = Color(0.75, 0.75, 0.8)
		var lb: Label = u.cd
		if lb.text != txt: lb.text = txt
		# 字級和顏色有變才設（每格重設會讓整個標籤重新排版，曾經是每格最花時間的一段）
		if u.small != small:
			u.small = small
			lb.add_theme_font_size_override("font_size", 24 if small else 36)
		if u.tcol != tcol:
			u.tcol = tcol
			lb.add_theme_color_override("font_color", tcol)
		var st: StyleBoxFlat = u.style
		var col: Color
		if casting: col = (SKILL_COL[id] as Color).darkened(0.4)
		elif left > 0.0: col = Color(0.35, 0.35, 0.4)
		else:
			# 冷卻好了：技能色的框，微微呼吸閃動
			col = (SKILL_COL[id] as Color).lerp(Color.WHITE, 0.25 + 0.25 * sin(skill_bar_t * 6.0))
		if st.border_color != col: st.border_color = col

func _xp_need() -> int:
	return 5 + level * 4

func _gain_xp(n: int) -> void:
	xp += n
	while xp >= _xp_need():
		xp -= _xp_need()
		level += 1
		pending_lv += 1


func _near(r: float) -> int:
	var n := 0
	for e in enemies:
		if not e.dead and (e.pos as Vector3).distance_to(hero.position) <= r: n += 1
	return n


func _want(id: String) -> bool:
	match id:
		"quake": return _near(val.range) >= 3
		"pierce": return _near(6.0) >= 3
		"flurry": return _near(2.6) >= 2
		"roar": return _near(val.s_range) >= 5
		"chain": return _near(5.0) >= 3
		"flame": return _near(val.fl_len) >= 3
		"guard": return shield_t <= 0.0 and _near(1.8) >= 2
		"clone": return clone_t <= 0.0 and _near(3.5) >= 4
		"palm": return _near(6.5) >= 5
		"ult": return _near(val.u_r) >= 10
	return false


func _auto_cast(dt: float) -> void:
	for id in cds: cds[id] = maxf(0.0, (cds[id] as float) - dt)
	sk_gap = maxf(0.0, sk_gap - dt)
	if sk_gap > 0.0 or atk != null or cine != 0 or time_stop: return
	var fn := {"quake": _cast_quake, "pierce": _cast_pierce, "flurry": _cast_flurry, "roar": _cast_roar, "chain": _cast_chain, "flame": _cast_flame, "guard": _cast_guard, "clone": _cast_clone, "palm": _cast_palm, "ult": _cast_ult}

	var order: Array = skills.keys()
	if order.has("ult"):
		order.erase("ult")
		order.push_front("ult")
	for id in order:
		if (cds.get(id, 0.0) as float) > 0.0 or not _want(id): continue
		(fn[id] as Callable).call()
		if cast != null:
			cds[id] = _cd_max(id)
			fix.foot_lock = false
			return


func _bind_key(button: Button, code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	button.shortcut = Shortcut.new()
	button.shortcut.events = [key]
	button.shortcut_feedback = false

# 暫停與升級共用遮罩。只有選單接收輸入，底下的戰鬥和按鈕一起停住。
func _menu(heading: String) -> VBoxContainer:
	var layer := CanvasLayer.new()
	layer.layer = 40
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	layer.add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 22)
	layer.add_child(box)
	var font: Font = load("res://assets/fonts/NotoSansTC.ttf")
	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color("ffe14a"))
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 12)
	box.add_child(title)
	get_tree().paused = true
	return box

func _menu_line(box: VBoxContainer, text: String) -> Label:
	var line := Label.new()
	line.text = text
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_override("font", load("res://assets/fonts/NotoSansTC.ttf"))
	line.add_theme_font_size_override("font_size", 30)
	box.add_child(line)
	return line

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not dbg_on:
		_pause_game()

func _pause_game() -> void:
	if get_tree().paused or dead or won: return
	var box := _menu("戰鬥暫停")
	var layer := box.get_parent()
	_menu_line(box, "第 %d／%d 波　　擊倒 %d" % [maxi(wave, 1), MAX_WAVE, kills])
	_menu_line(box, "等級 %d　　生命 %d／%d" % [level, ceili(hp), ceili(max_hp)])
	var resume := Button.new()
	var reset := Button.new()
	var confirm := Button.new()
	for button: Button in [confirm, resume, reset]:
		button.custom_minimum_size = Vector2(480, 100)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_override("font", load("res://assets/fonts/NotoSansTC.ttf"))
		button.add_theme_font_size_override("font_size", 36)
		box.add_child(button)
	resume.text = "繼續戰鬥（P）"
	resume.add_theme_color_override("font_color", Color("ffe14a"))
	_bind_key(resume, KEY_P)
	resume.pressed.connect(func():
		layer.queue_free()
		get_tree().paused = false)
	reset.text = "重新開始"
	confirm.text = "放棄本局並重開"
	confirm.add_theme_color_override("font_color", Color("ff847b"))
	confirm.hide()
	reset.pressed.connect(func():
		reset.hide()
		confirm.show())
	confirm.pressed.connect(func():
		if layer.is_queued_for_deletion(): return
		layer.queue_free()
		get_tree().paused = false
		HeroRig.reload_page(get_tree()))

func _level_up() -> void:
	pending_lv -= 1
	var pool: Array = []
	var fresh: Array = []
	for id in SKILL_INFO:
		if not skills.has(id):
			if skills.size() < MAX_SKILLS: fresh.append(["new", id])
		elif int(skills[id]) < MAX_LV: pool.append(["up", id])
	for id in PASSIVE_INFO:
		if int(passives.get(id, 0)) < MAX_LV: pool.append(["pas", id])
	fresh.shuffle()
	pool.shuffle()
	var offers: Array = []
	if skills.is_empty():
		offers = fresh.slice(0, 3)
	else:
		# 技能還不到三招時，保證其中一個選項是新技能
		if skills.size() < 3 and not fresh.is_empty(): offers.append(fresh.pop_front())
		var rest: Array = fresh + pool
		rest.shuffle()
		while offers.size() < 3 and not rest.is_empty(): offers.append(rest.pop_front())
	if offers.is_empty(): return
	sfx.play("wave", -5.0, 1.5)
	if auto_pick:
		_take(_smart_pick(offers) if smart else offers[0])
		return
	var box := _menu("升到 %d 級！選一個" % level)
	var layer := box.get_parent()
	var font: Font = load("res://assets/fonts/NotoSansTC.ttf")
	for o in offers:
		var b := Button.new()
		var index := box.get_child_count()
		_bind_key(b, KEY_1 + index - 1)
		b.text = _offer_text(o)
		b.custom_minimum_size = Vector2(620, 170)
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 34)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"new": Color(0.16, 0.12, 0.3, 0.95), "up": Color(0.1, 0.2, 0.32, 0.95), "pas": Color(0.12, 0.24, 0.14, 0.95)} [o[0]]
		sb.border_color = {"new": Color("c9a0ff"), "up": Color("7fc8ff"), "pas": Color("8fe08f")} [o[0]]
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(14)
		for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func():
			if layer.is_queued_for_deletion(): return
			get_tree().paused = false
			layer.queue_free()
			_take(o))
		box.add_child(b)
	_menu_line(box, "點選卡片或按數字鍵 1～%d" % offers.size())

func _offer_text(o: Array) -> String:
	var id: String = o[1]
	if o[0] == "new": return "【新技能】%s\n%s" % [SKILL_INFO[id][0], SKILL_INFO[id][1]]
	if o[0] == "up": return "【技能升級】%s　%d 級 → %d 級\n威力提高、冷卻縮短" % [SKILL_INFO[id][0], int(skills[id]), int(skills[id]) + 1]
	return "【強化】%s　%d 級\n%s" % [PASSIVE_INFO[id][0], int(passives.get(id, 0)) + 1, PASSIVE_INFO[id][1]]


func _take(o: Array) -> void:
	var id: String = o[1]
	match o[0]:
		"new":
			skills[id] = 1
			cds[id] = 0.5
			_skill_slot(id)
			if id == "clone": _clone_prepare(int(val.cl_n))
			_banner("學會「%s」" % SKILL_INFO[id][0], 1.4)
		"up":
			skills[id] = int(skills[id]) + 1
			for u in SKILL_UP[id]: val[u[0]] = (val[u[0]] as float) * (u[1] as float) + (u[2] as float)
			val.cl_n = minf(4.0, val.cl_n)
			if id == "clone": _clone_prepare(int(val.cl_n))
			_banner("「%s」升到 %d 級" % [SKILL_INFO[id][0], int(skills[id])], 1.2)
		"pas":
			passives[id] = int(passives.get(id, 0)) + 1
			match id:
				"iron":
					base_dmg *= 1.2
					BASE_DMG = base_dmg
				"quick": atk_speed *= 1.12
				"vital": crit_chance += 0.08
				"thick":
					max_hp += 25.0
					hp = max_hp
				"reach":
					attack_range += 0.3
					ring_mesh.inner_radius = attack_range - 0.04
					ring_mesh.outer_radius = attack_range
				"breath": heal_kill += 0.4
			_banner("%s %d 級" % [PASSIVE_INFO[id][0], int(passives[id])], 1.2)

	var parts: Array = []
	for k in passives: parts.append("%s%d" % [PASSIVE_INFO[k][0], int(passives[k])])
	var txt := "等級 %d" % level
	if not parts.is_empty(): txt += "　" + "　".join(parts)
	hud_skills.text = txt

# ---------------- 測試用 ----------------
# 例：godot --path . res://skill_lab.tscn -- --cast=1.0 --shots=1.3,1.5,2.2 （--range= --dmg= --knock= 指定數值、--walk 讓敵人走動）
func _test_args() -> void:
	var shots: Array = []
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		auto_quality = false
		auto_pick = true
		dbg_on = true
		skel.skeleton_updated.connect(_dbg_ring)
	for a in args:
		if a.begins_with("--lod="): EnemyRig.lod_bias = float(a.split("=")[1])
		if a.begins_with("--seed="): seed(int(a.split("=")[1]))      # 固定亂數，測試才能重現（要放在 --spawn 前面）
	for a in args:
		if a == "--god": god = true
		elif a == "--close": close_cam = true
		elif a == "--spikes": spikes = true
		elif a == "--sim": sim = true
		elif a == "--smart": smart = true
		elif a == "--showpick": auto_pick = false
		elif a.begins_with("--skills="):

			var want_ids: Array = SKILL_INFO.keys() if a.split("=")[1] == "all" else Array(a.split("=")[1].split(","))
			for id in want_ids:
				skills[id] = 1
				cds[id] = 0.5
				_skill_slot(id)
				if id == "clone": _clone_prepare(int(val.cl_n))
		elif a.begins_with("--wave="): wave = int(a.split("=")[1]) - 1
		elif a == "--cinezoom": cine_zoom = true      # 終結鏡頭用拉近到肩後的版本
		elif a.begins_with("--weather="): street.set_weather(a.split("=")[1], true)
		elif a.begins_with("--tod="):
			# 指定時段並停住時間：day／dusk／night，或直接給 0～1 的數字
			var v := a.split("=")[1]
			day_t = {"day": 0.15, "dusk": 0.48, "night": 0.72}.get(v, float(v))
			day_run = false
		elif a.begins_with("--spawn="):
			wave = 1
			wave_delay = 99999.0
			for i in int(a.split("=")[1]):
				var roll := randf()
				spawn_enemy("tank" if roll < 0.1 else ("runner" if roll < 0.3 else "grunt"))
		elif a.begins_with("--perf="):
			# 效能量測：跑這麼多秒後印出平均的繪製次數、三角形數、每格運算時間
			_perf(float(a.split("=")[1]))
		elif a.begins_with("--shots="):
			for s in a.split("=")[1].split(","): shots.append(float(s))
	if shots.is_empty(): return
	var i := 0
	for s in shots:
		# 離下一張還久就先不畫（快轉），拍之前 0.3 秒再開始畫；這個雲端環境是軟體繪圖，畫一格很慢
		var gap: float = s - (shots[i - 1] if i > 0 else 0.0)
		if gap > 1.0:
			RenderingServer.render_loop_enabled = false
			await get_tree().create_timer(gap - 0.3).timeout
			RenderingServer.render_loop_enabled = true
			gap = 0.3
		await get_tree().create_timer(gap).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://shot_%d.png" % i)
		print("　等級 %d｜技能 %s｜強化 %s｜第 %d 波" % [level, str(skills), str(passives), wave])
		print("截圖 %d 秒：敵人 %d 擊倒 %d 血量 %d｜主角身體離中心最遠 %.2f 公尺（上限 %.2f）｜敵人被推動的最大速度 %.2f｜敵人出拳 %d 次、打中主角 %d 次、出拳時超出攻擊距離最多 %.2f 公尺" % [s, enemies.size(), kills, hp, dbg_far, attack_range - BODY_HALF, dbg_push, dbg_punches, dbg_hurts, dbg_far_punch])
		i += 1
	get_tree().quit()

# 效能量測（測試用，--perf=遊戲秒數）：照遊戲格數取樣，印出每格平均花的時間。
# 用 --headless --fixed-fps 30 跑可以比較運算量（誤差大，要多跑幾次取最快的）；有畫面時另外看繪製次數和三角形數
var script_us := 0             # 測試用：遊戲腳本累計花的時間
func _perf(sec: float) -> void:
	for i in 20: await get_tree().process_frame
	var n := maxi(1, int(sec * 30.0))
	var en := 0
	var dc := 0.0
	var prim := 0.0
	script_us = 0
	var t0 := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		en += enemies.size() + bodies.size()
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	print("總共每格 %.2f 毫秒｜遊戲腳本 %.2f｜平均角色 %.0f｜格數 %d｜繪製次數 %.0f｜三角形 %.0f 千" % [(Time.get_ticks_usec() - t0) / 1000.0 / n, script_us / 1000.0 / n, float(en) / n, n, dc / n, prim / n / 1000.0])
	get_tree().quit()

# 自動打完整局（測試用，--sim）：升級隨機選，倒下或過關時印出結果。加 --headless --fixed-fps 30 會用最快速度跑
var sim := false
var hurt_by := {}              # 各種敵人總共扣了主角多少血
func _sim_check() -> void:
	if not sim: return
	if wave != sim_wave:
		sim_log += "｜%d波 %d秒 %d血 %d級 " % [wave, real_time, roundi(hp), level]
		sim_wave = wave
	if dead or won or time > 1500.0:
		print("模擬：%s｜第 %d 波｜%.0f 秒｜擊倒 %d｜等級 %d｜剩血 %d／%d｜金幣 %d｜被打 %s｜技能 %s 強化 %s %s" % ["過關" if won else ("倒下" if dead else "逾時"), wave, real_time, kills, level, hp, max_hp, gold, str(hurt_by), str(skills), str(passives), sim_log])
		get_tree().quit()
# 會挑的模擬玩家（--smart）：先湊三招技能，再拿強化，最後升級技能。沒加就是隨便選第一個
var smart := false
func _smart_pick(offers: Array) -> Array:
	var best: Array = offers[0]
	var score := -1.0
	for o in offers:
		var sc: float = {"new": 10.0 if skills.size() < 3 else 4.0, "up": 5.0, "pas": {"iron": 9.0, "quick": 8.0, "thick": 7.0, "breath": 6.0}.get(o[1], 3.0)}[o[0]]
		if sc > score:
			score = sc
			best = o
	return best
var sim_wave := 0
var sim_log := ""

# 開場的「點一下開始」：瀏覽器規定使用者點過畫面之前網頁不能出聲，直接開打的話前面一段會沒有聲音
# （使用者回報「剛開遊戲都沒聲音，按了下面的功能才有」）。所以網頁版先停在這個畫面，點了才開始。
# 倒下後重新開始、從動作檢視器回來都不會再出現；帶測試參數啟動也不會出現
static var started := false
func _start_gate() -> void:
	if started or not OS.has_feature("web") or not OS.get_cmdline_user_args().is_empty(): return
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var b := Button.new()
	b.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.text = "點一下開始"
	b.add_theme_font_size_override("font_size", 56)
	b.add_theme_font_override("font", load("res://assets/fonts/NotoSansTC.ttf"))
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, sb)
	layer.add_child(b)
	# 暫停前先把鏡頭和光線擺好，背景才是正常的遊戲畫面
	street.set_time(day_t)
	_update_camera(1.0 / 30.0)
	anim.advance(0.0)          # 主角先擺出待機姿勢，不然暫停時是張開雙手的原始站姿
	get_tree().paused = true
	b.pressed.connect(func():
		started = true
		get_tree().paused = false
		layer.queue_free())
	# 技能測試場的入口：只在開場畫面出現（要再進去就按「重整」回到這個畫面）
	var lab := Button.new()
	lab.text = "技能測試場"
	lab.add_theme_font_size_override("font_size", 40)
	lab.add_theme_font_override("font", load("res://assets/fonts/NotoSansTC.ttf"))
	lab.focus_mode = Control.FOCUS_NONE
	lab.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	lab.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lab.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lab.offset_bottom = -220
	lab.custom_minimum_size = Vector2(360, 110)
	layer.add_child(lab)
	lab.pressed.connect(func():
		started = true
		get_tree().paused = false
		get_tree().change_scene_to_file("res://skill_lab.tscn"))
