class_name SkillBase
extends Node3D
# 十招技能的判定、表演、共用狀態，以及打擊特效。遊戲（game.gd）和技能測試場（skill_lab.gd）都繼承它，
# 所以技能只要在這裡改一次，兩邊就一起變。

var BASE_DMG := 5.0
var val := {"range": 2.5, "dmg": 1.5, "knock": 2.0, "p_len": 4.0, "p_dmg": 0.5, "p_wid": 0.8, "f_hits": 8.0, "f_dmg": 0.6, "f_fin": 2.0, "s_range": 3.5, "s_time": 2.5, "s_amp": 2.0, "c_jumps": 6.0, "c_dist": 2.5, "c_dmg": 1.5, "fl_ang": 90.0, "fl_len": 4.0, "fl_burn": 3.0, "g_time": 3.0, "g_ref": 1.0, "g_knock": 1.0, "cl_n": 2.0, "cl_time": 4.0, "cl_dmg": 0.6, "pm_r": 2.6, "pm_dmg": 3.0, "pm_knock": 2.0, "u_r": 5.0, "u_dmg": 3.0, "u_knock": 3.5}

var street: Plaza
var sfx: Sfx
var hero: Node3D
var anim: AnimationPlayer
var cam: Camera3D
var fx_root: Node3D
var gore: Gore
var skel: Skeleton3D
var hero_glow: StandardMaterial3D     # 主角蓄力時身上發光用的疊加材質
var orb = null                 # 蓄力時拳頭上的光球（跟著拳頭走）
var fx_sh := {}
var fx_quad: QuadMesh = null
var fx_strip: ArrayMesh = null
var zoom := 0.0                # 命中瞬間鏡頭拉近的量（度），很快彈回
var slow_t := 0.0              # 慢動作還剩幾秒（真實時間）
var enemies: Array = []
var cast = null                # 施放中：{t, hit_at, total, target}
var hero_yaw := 0.0
var shake := 0.0
var shake_dir := Vector2.ZERO
var hitstop := 0.0
var last_hits := 0
var last_kills := 0
var num_font: Font = null
var time := 0.0

# ---------------- 技能：震地 ----------------
func _cast_quake() -> void:
	_cast("quake", "fly")

func _cast_pierce() -> void:
	_cast("pierce", "cross")

func _cast_flurry() -> void:
	_show_skill("flurry")
	if cast != null: return
	var target = null
	var best := 1000000000.0
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var d: float = (e.pos as Vector3).distance_to(hero.position)
		if d < best:
			best = d
			target = e
	if target == null or best > 2.8: return        # 要有敵人在面前才打得出來
	var to: Vector3 = (target.pos as Vector3) - hero.position
	hero_yaw = atan2(to.x, to.z)
	hero.rotation.y = hero_yaw
	last_hits = 0
	last_kills = 0
	var n := int(val.f_hits)
	cast = {"skill": "flurry", "t": 0.0, "target": target, "n": n, "i": 0, "done": false, "fin_t": FLURRY_CHARGE + n * FLURRY_GAP + FLURRY_PAUSE, "total": FLURRY_CHARGE + n * FLURRY_GAP + FLURRY_PAUSE + 1.0, "wind_speed": 1.0, "hit_at": 0.0, "fin_started": false}
	anim.play("jab", 0.1)
	anim.seek(4.0 / 30.0, true)
	anim.speed_scale = 0.15
	sfx.play("whoosh", -7.0, 0.7)
	_flurry_charge()

func _cast(which: String, move: String) -> void:
	_show_skill(which)
	if cast != null: return
	# 找最近的敵人當落點；場上沒有敵人就踢向正前方
	var target = null
	var best := 1000000000.0
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var d: float = (e.pos as Vector3).distance_to(hero.position)
		if d < best:
			best = d
			target = e
	var tm := HeroRig.move_time(move)
	if target != null:
		var to: Vector3 = (target.pos as Vector3) - hero.position
		hero_yaw = atan2(to.x, to.z)
	hero.rotation.y = hero_yaw
	anim.play(move, 0.07)
	anim.seek(HeroRig.MOVES[move][4] / 30.0, true)
	var wind_speed := HeroRig.WIND_SPEED
	var hit_at: float = tm[0]
	var total: float = tm[1] + 0.25
	if which == "pierce":
		# 穿透拳有一段蓄力：拉拳的動作放慢，讓人看得出是在集氣放大招
		# 光柱要跟揮拳同步（使用者：現在是揮完拳才出氣功）。量過這個動作：第 12～17 格是前手先探一下，
		# 真正的後手直拳在第 20～24 格才打出去。原本從第 12 格開始播、第 24 格才發射，看起來就像「先打一拳，隔一下才出光柱」。
		# 所以改成：跳過前手那一段，停在後手拉滿的姿勢蓄力（第 18→20 格慢慢走），蓄滿後後手高速打出去，
		# 拳頭一送出去光柱就跟著轟出來，手臂伸直停住直到光柱打完才收回。
		anim.seek(PIERCE_F_CHARGE / 30.0, true)
		wind_speed = (PIERCE_F_THRUST - PIERCE_F_CHARGE) / 30.0 / PIERCE_CHARGE_TIME
		hit_at = PIERCE_CHARGE_TIME + (PIERCE_F_FIRE - PIERCE_F_THRUST) / 30.0 / PIERCE_THRUST_SPEED
		total = PIERCE_CHARGE_TIME + (PIERCE_F_OUT - PIERCE_F_THRUST) / 30.0 / PIERCE_THRUST_SPEED + PIERCE_HOLD + (HeroRig.MOVES[move][5] - PIERCE_F_OUT) / 30.0 / HeroRig.RECOVER_SPEED + 0.35
		_charge_fx(hit_at)
	anim.speed_scale = wind_speed
	sfx.play("whoosh_kick" if move == "fly" else "whoosh", -7.0)
	cast = {"t": 0.0, "hit_at": hit_at, "total": total, "target": target, "done": false, "skill": which, "wind_speed": wind_speed}

# 震波一律是以主角為圓心的正圓，從腳下往外擴（使用者要求：不管強或弱都是圓圈震波往外震）。
# 範圍調大調小只是圓的半徑不同；敵人被往正外側推，震波掃到誰、誰才受傷（離得越遠越晚被打到）。
const WAVE_TIME := 0.9         # 震波從腳下擴到最外圈花的時間（同時從最亮淡到看不見）
func _quake() -> void:
	var fwd := Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var center := Vector3(hero.position.x, 0, hero.position.z)
	var r: float = val.range
	for k in 6:
		var a := TAU * k / 6.0 + randf() * 0.5
		var d := r * randf_range(0.45, 0.8)
		_sprite_fx("rocks", center + Vector3(cos(a) * d, 0.6, sin(a) * d), 1.4, 0.6)
	last_hits = 0
	last_kills = 0
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var off: Vector3 = (e.pos as Vector3) - center
		off.y = 0
		if off.length() > r: continue
		last_hits += 1
		var dir := off.normalized() if off.length() > 0.05 else fwd
		# 震波的前緣到了才生效
		# 光環是先快後慢地擴出去的，照同一條曲線算它掃到這個敵人的時間
		var delay := WAVE_TIME * (1.0 - pow(1.0 - clampf(off.length() / r, 0.0, 1.0), 1.0 / 3.0))
		_after(delay).timeout.connect(_quake_hit.bind(e, dir))
	# 表現：定格一下、鏡頭震動、聲音、圓形震波
	hitstop = 0.08
	shake = 0.5
	shake_dir = Vector2(fwd.x, fwd.z)
	sfx.play("boom", 1.0)
	_wave_fx(center, r)

func _quake_hit(e: Dictionary, dir: Vector3) -> void:
	if e.dead or not is_instance_valid(e.node): return
	var dmg: float = _amp(e, BASE_DMG * (val.dmg as float))
	e.hp -= dmg
	e.flash = 0.12
	e.stun = 0.5
	_sk_number((e.pos as Vector3) + Vector3(0, 2.0, 0), dmg)
	var ea: AnimationPlayer = e.anim
	ea.speed_scale = 1.0
	if e.hp <= 0.0:
		_sk_kill(e, dir, val.knock as float)
	elif e.frozen <= 0.0:
		ea.play("hit", 0.05, 2.0)
		ea.seek(0.12, true)
	e.push = {"t": 0.0, "from": e.pos, "to": (e.pos as Vector3) + dir * (val.knock as float)}

# ---------------- 技能：穿透拳 ----------------
# 正直拳打中最近的敵人（照常一拳的傷害），力道穿過去，打到他正後方一直線上的敵人。
# 後排吃的傷害是一拳的幾成（p_dmg），不擊退——推人是震地的事，兩個技能的手感才分得開。
# 被打倒的照遊戲的規則順著出拳方向飛出去倒下。
const PIERCE_SPEED := 26.0     # 力道往後傳的速度（公尺／秒），後排依距離先後被打到
func _pierce() -> void:
	var fwd := Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var tg = cast.target
	last_hits = 0
	last_kills = 0
	if tg == null or tg.dead or (tg.pos as Vector3).distance_to(hero.position) > 2.8:
		# 揮空（蓄力期間目標先被別的攻擊打死、或跑遠了）：蓄力的光球和身上的光也要收掉，不然光球會留在原地
		sfx.play("whoosh", -6.0)       # 揮空
		_orb_clear()
		create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.25)
		return
	var origin: Vector3 = tg.pos
	origin.y = 0
	var dir: Vector3 = origin - Vector3(hero.position.x, 0, hero.position.z)
	dir = dir.normalized() if dir.length() > 0.05 else fwd
	var side := dir.cross(Vector3.UP)
	# 第一個目標：完整的一拳
	last_hits = 1
	_strike(tg, dir, BASE_DMG)
	# 後排：在目標後方 p_len 公尺內、離這條直線不超過半個寬度（再加敵人自己的半個身寬）
	var far := 0.0
	for e in enemies:
		if e.dead or e == tg: continue
		var off: Vector3 = (e.pos as Vector3) - origin
		off.y = 0
		var along := off.dot(dir)
		if along <= 0.05 or along > (val.p_len as float): continue
		if absf(off.dot(side)) > (val.p_wid as float) * 0.5 + 0.3 * (e.mul as float): continue
		last_hits += 1
		far = maxf(far, along)
		_after(along / PIERCE_SPEED).timeout.connect(_strike.bind(e, dir, BASE_DMG * (val.p_dmg as float)))
	# 爆發：定格、鏡頭大力震加瞬間拉近、定格後接一小段慢動作、聲音疊兩層
	hitstop = 0.05      # 發射的瞬間只頓一下：拳頭還在往前送，定太久會停在半路
	shake = 0.5
	zoom = 5.0
	slow_t = 0.4
	shake_dir = Vector2(dir.x, dir.z)
	sfx.play("boom", 2.0)
	sfx.play("crit", 0.0)
	_hit_fx(origin + Vector3(0, 1.25, 0), dir, 1.6)
	_beam_fx(dir, origin)

# 一個敵人挨一下（不擊退；打倒的話順著方向飛出去倒下）
func _strike(e: Dictionary, dir: Vector3, dmg: float, col := Color(1.0, 0.82, 0.3)) -> void:
	if e.dead or not is_instance_valid(e.node): return
	# 每一個被打到的都有自己的命中感：閃光、噴血、鏡頭再震一下
	var at: Vector3 = (e.pos as Vector3) + Vector3(0, 1.25, 0)
	if dmg < BASE_DMG:
		_hit_fx(at, dir, 1.1, col)
		sfx.play("hit", -3.0)
		shake = maxf(shake, 0.28)
	gore.burst(at, dir, 16 if dmg >= BASE_DMG else 10, 1.2)
	dmg = _amp(e, dmg)
	e.hp -= dmg
	e.flash = 0.12
	e.stun = 0.35
	_sk_number((e.pos as Vector3) + Vector3(0, 2.0, 0), dmg)
	var ea: AnimationPlayer = e.anim
	ea.speed_scale = 1.0
	if e.hp <= 0.0:
		_sk_kill(e, dir, 1.9)
	elif e.frozen <= 0.0:
		ea.play("hit", 0.05, 2.4)
		ea.seek(0.12, true)

# ================= 穿透拳的表演：氣功砲 =================
# 使用者選的方向是「氣功砲」，並指出上一版太陽春、沒有層次、主角沒有戲。所以分成三段：
#   蓄力（主角慢慢拉拳、拳頭上聚出光球、四周的光往拳頭收、身上發光、鏡頭推近）
#   爆發（砲口閃光＋一道粗的能量光柱轟出去貫穿整排、砲口炸開兩圈衝擊環、定格與慢動作）
#   餘波（光柱從尾端收掉並變細、沿路有火星往上飄）
var PIERCE_CHARGE_TIME := 0.5
const PIERCE_THRUST_SPEED := 1.5       # 出拳那一下的播放倍率
const PIERCE_HOLD := 0.34              # 手臂伸直停住多久（光柱在打的時間）
const PIERCE_F_CHARGE := 18.0          # 正直拳動作的格數：蓄力從這一格開始（後手拉滿的姿勢）
const PIERCE_F_THRUST := 20.0          # 後手開始打出去
const PIERCE_F_FIRE := 21.5            # 拳頭送出去到一半：光柱在這一格發射
const PIERCE_F_OUT := 24.0             # 手臂完全伸直
const KI_COL := Color(1.0, 0.62, 0.15)  # 能量的顏色（金橘，跟遊戲的命中特效同一個色系）

# 拳頭在世界座標的位置。front=true 取比較前面的那隻手（出拳的手），false 取後面的（蓄力拉著的手）
func _fist(front: bool) -> Vector3:
	var fwd := Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var best := hero.position + Vector3(0, 1.3, 0)
	var best_d := -1000000000.0 if front else 1000000000.0
	for bn in ["LeftHand", "RightHand"]:
		var bi := skel.find_bone(bn)
		if bi < 0: continue
		var p: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
		var d := (p - hero.position).dot(fwd)
		if (front and d > best_d) or (not front and d < best_d):
			best_d = d
			best = p
	return best

# 命中點：命中那一格主角離敵人最近的手或腳（真的碰到的那個部位）的高度，位置放在敵人身體朝主角的那一面。
# 之前固定用腰的高度，拳打在頭、腳踢在腰，特效位置都對不上
func _strike_point(e: Dictionary, dir: Vector3) -> Vector3:
	var c: Vector3 = e.pos
	var r: float = float(e.get("r", 0.35 * float(e.get("mul", 1.0))))
	var best_h := 1.3 * float(e.get("mul", 1.0))
	var best_d := 1000000000.0
	for bn in ["LeftHand", "RightHand", "LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"]:
		var bi := skel.find_bone(bn)
		if bi < 0: continue
		var p: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
		var dd := Vector2(p.x - c.x, p.z - c.z).length()
		if dd < best_d:
			best_d = dd
			best_h = p.y
	best_h = clampf(best_h, 0.45, 2.0 * float(e.get("mul", 1.0)))
	var d := Vector3(dir.x, 0, dir.z)
	d = d.normalized() if d.length() > 0.05 else Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	return Vector3(c.x, best_h, c.z) - d * r * 0.85

# 用著色器畫的一片特效；回傳 [節點, 材質]
func _fx_shader_piece(mesh: Mesh, shader: String, col: Color) -> Array:
	# 柔光光球一律換成特效素材包的光球動畫（循環播放），顏色換成原本指定的色；呼叫的人照樣調 alpha、縮放
	if shader == "fx_glow" and use_sheet_glow and SHEETS.has("orb"):
		return _orb_piece(col)
	if not fx_sh.has(shader): fx_sh[shader] = load("res://shaders/%s.gdshader" % shader)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = fx_sh[shader]
	m.set_shader_parameter("color", col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(mi)
	if shader == "fx_glow":
		mi.set_meta("born", sk_clock)
		mi.set_meta("col", col)
	return [mi, m]

# 逐格特效大圖：[欄, 列, 格數, 寬高比]（由 tools/fx_atlas.py 拼成）
const SHEETS := {
	"ice_burst": [4, 4, 15, 0.978],     # 藍色爆光（戰吼）
	"gold_spark": [5, 4, 19, 1.011],    # 金色光點散開（天降掌）
	"rocks": [4, 3, 11, 1.244],         # 碎石彈起落下（震地）
	"bolt_pillar": [2, 2, 4, 0.415],    # 劈下來的閃電（雷鏈，換成綠色）
	"gold_pillar": [4, 3, 11, 0.688],   # 金色閃電轉光柱（金鐘罩）
	"swirl": [2, 2, 4, 1.508],          # 金色漩渦環（重擊打飛方向上的火焰環，染成橘色）
	"light_beam": [2, 2, 3, 0.807],

	"hit": [3, 2, 5, 0.971],
	"crit": [3, 3, 9, 0.525],
	"finisher": [3, 3, 8, 0.97],
	"muzzle": [3, 3, 8, 1.491],
	"fire_boom": [4, 3, 11, 0.989],
	"zap": [3, 3, 8, 1.165],
	"gold_ring": [3, 3, 9, 1.005],
	"purple_smoke": [3, 3, 8, 0.923],
	"purple_vortex": [3, 3, 9, 0.98],
	"light_column": [4, 4, 13, 0.421],
	"dust": [3, 2, 6, 0.991],
	"slash": [3, 3, 7, 0.996],
	"orb": [3, 2, 6, 1.138],
	"blue_vortex": [3, 3, 9, 0.922],
	"big_boom": [3, 3, 8, 0.644],
}
var sheet_tex := {}
# 在 pos 播一次逐格特效：size＝高度（公尺），dur＝播完的秒數。recolor＝把原色換成 tint
# mode："once" 播完就刪；"hold" 播完停在最後一格（呼叫的人自己刪）；"loop" 一直循環（呼叫的人自己刪）
# flat＝平貼地面（不面向鏡頭），size 是直徑
func _sprite_fx(name: String, pos: Vector3, size: float, dur: float, tint := Color.WHITE, recolor := false, boost := 1.0, mode := "once", flat := false) -> MeshInstance3D:
	if not SHEETS.has(name): return null
	_fx_meshes()
	if not sheet_tex.has(name): sheet_tex[name] = load("res://assets/fx/sheets/%s.png" % name)
	var info: Array = SHEETS[name]
	var f := _fx_shader_piece(fx_quad, "fx_sprite", Color.WHITE)
	var mi: MeshInstance3D = f[0]
	var m: ShaderMaterial = f[1]
	m.set_shader_parameter("tex", sheet_tex[name])
	m.set_shader_parameter("cols", float(info[0]))
	m.set_shader_parameter("rows", float(info[1]))
	m.set_shader_parameter("frames", float(info[2]))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("recolor", 1.0 if recolor else 0.0)
	m.set_shader_parameter("boost", boost)
	mi.position = pos
	if flat:
		m.set_shader_parameter("billboard", 0.0)
		mi.rotation = Vector3(-PI * 0.5, randf() * TAU, 0)
		mi.scale = Vector3(size, size, 1.0)
	else:
		mi.scale = Vector3(size * float(info[3]), size, 1.0)
	var n: float = float(info[2])
	var tw := mi.create_tween() if mode == "loop" else create_tween()
	var step := func(v: float) -> void: m.set_shader_parameter("frame", v)
	tw.tween_method(step, 0.0, n - 0.999, dur)
	if mode == "loop": tw.set_loops()
	elif mode == "once": tw.tween_callback(mi.queue_free)
	return mi

var use_sheet_glow := true
func _orb_piece(col: Color) -> Array:
	if not fx_sh.has("fx_sprite"): fx_sh["fx_sprite"] = load("res://shaders/fx_sprite.gdshader")
	if not sheet_tex.has("orb"): sheet_tex["orb"] = load("res://assets/fx/sheets/orb.png")
	var info: Array = SHEETS["orb"]
	var mi := MeshInstance3D.new()
	mi.mesh = fx_quad
	var m := ShaderMaterial.new()
	m.shader = fx_sh["fx_sprite"]
	m.set_shader_parameter("tex", sheet_tex["orb"])
	m.set_shader_parameter("cols", float(info[0]))
	m.set_shader_parameter("rows", float(info[1]))
	m.set_shader_parameter("frames", float(info[2]))
	m.set_shader_parameter("tint", Color(col.r, col.g, col.b, 1.0))
	m.set_shader_parameter("recolor", 0.85)
	m.set_shader_parameter("boost", 1.35)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(mi)
	mi.set_meta("born", sk_clock)
	mi.set_meta("col", col)
	var n: float = float(info[2])
	var tw := mi.create_tween()       # 綁在光球自己身上：光球刪掉時循環也跟著停
	var step := func(v: float) -> void: m.set_shader_parameter("frame", v)
	tw.tween_method(step, 0.0, n - 0.999, 0.45)
	tw.set_loops()
	return [mi, m]
# ================= 打擊特效（版本 102 起照使用者給的參考動圖做，104 改成全立體，105 集中在打擊方向） =================
# (1) 命中點一瞬間的小亮光；(2) 立體尖刺；(3) 重擊以上沿打擊方向拉長的衝擊波球殼；(4) 火花線；
# (5) 暴擊以上的立體漩渦環；(6) 收尾的黑色墨線。全部往打擊方向、一瞬間就結束，不往四周放射（會像煙火）。
# level：0 一般、1 重擊、2 暴擊、3 收尾。col：火花的顏色（技能各自的色系）
const SPARK_MAX := 520
var sparks: Array = []           # {p, v, t, life, len, w, col, g}
var spark_mm: MultiMeshInstance3D = null
var ink_mm: MultiMeshInstance3D = null
var inks: Array = []
const SPARK_COL := Color(1.0, 0.42, 0.04)

var hit_spikes: Array = []
var spike_mm: MultiMeshInstance3D = null
const SPIKE_MAX := 160

# 一根立體細錐：底在原點（白熱）、尖端在 +Y（橘、透明），六個面
func _spike_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 6
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		st.set_color(Color(1.0, 0.95, 0.8, 1.0)); st.add_vertex(p0)
		st.set_color(Color(1.0, 0.95, 0.8, 1.0)); st.add_vertex(p1)
		st.set_color(Color(1.0, 0.45, 0.08, 0.0)); st.add_vertex(Vector3(0, 1, 0))
	return st.commit()

func _spark_init() -> void:
	if spark_mm != null: return
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.no_depth_test = false
	var sk := _spike_mesh()
	sk.surface_set_material(0, sm)
	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	smm.use_colors = true
	smm.mesh = sk
	smm.instance_count = SPIKE_MAX
	smm.visible_instance_count = 0
	spike_mm = MultiMeshInstance3D.new()
	spike_mm.multimesh = smm
	spike_mm.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 40, 120))
	spike_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(spike_mm)
	var q := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fx_streak.gdshader")
	q.material = mat
	for which in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.instance_count = SPARK_MAX if which == 0 else 40
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 40, 120))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if which == 0:
			mm.mesh = q
			spark_mm = mi
		else:
			# 墨線：同樣的形狀，但用一般混色畫成黑色
			var q2 := QuadMesh.new()
			var m2 := ShaderMaterial.new()
			var sh := Shader.new()
			sh.code = (load("res://shaders/fx_streak.gdshader") as Shader).code.replace("blend_add", "blend_mix").replace("ALBEDO = col * k * boost * COLOR.a;", "ALBEDO = vec3(0.02);")
			m2.shader = sh
			q2.material = m2
			mm.mesh = q2
			ink_mm = mi
		fx_root.add_child(mi)

func _raw_glow(pos: Vector3, size0: float, size1: float, life: float, col: Color, a0: float) -> void:
	if not fx_sh.has("fx_glow"): fx_sh["fx_glow"] = load("res://shaders/fx_glow.gdshader")
	_fx_meshes()
	var mi := MeshInstance3D.new()
	mi.mesh = fx_quad
	var m := ShaderMaterial.new()
	m.shader = fx_sh["fx_glow"]
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("alpha", a0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = Vector3.ONE * size0
	fx_root.add_child(mi)
	var tw := mi.create_tween()       # 綁在光球自己身上：光球刪掉時循環也跟著停
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size1, life).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): m.set_shader_parameter("alpha", v), a0, 0.0, life)
	tw.chain().tween_callback(mi.queue_free)

func _hit_burst(pos: Vector3, dir: Vector3, level: int, col := SPARK_COL, scale := 1.0) -> void:
	# 版本 104：打擊特效全部是 3D 的（使用者：我們是 3D 遊戲，特效也要做成 3D；煙太多，要著重在打擊）
	# 中心一點小亮光 → 立體放射尖刺 → 重擊以上一顆邊緣發亮的衝擊波球殼 → 3D 火花線 → 暴擊以上立體圓環 → 收尾墨線
	_spark_init()
	level = clampi(level, 0, 3)
	var d := Vector3(dir.x, 0, dir.z)
	d = d.normalized() if d.length() > 0.05 else Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	# 中心小亮點（只有一瞬間）
	_raw_glow(pos, 0.25 * scale, [0.6, 0.75, 0.95, 1.2][level] * scale, 0.06, Color(1.0, 0.8, 0.5), 0.8)
	# 立體放射尖刺：大部分朝打擊方向的錐形，一瞬間刺出再變細消失
	var ns: int = [6, 8, 10, 13][level]
	for i in ns:
		var r := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.7), randf_range(-1, 1)).normalized()
		var v := (d + r * 0.55).normalized()        # 全部在打擊方向的錐形裡（不往後、不往四周）
		if hit_spikes.size() >= SPIKE_MAX: hit_spikes.pop_front()
		hit_spikes.append({"p": pos, "dir": v, "t": 0.0, "life": randf_range(0.1, 0.16) * (1.0 + level * 0.15),
			"len": randf_range(0.5, 1.1) * (1.0 + level * 0.3) * scale, "w": randf_range(0.05, 0.09) * (1.0 + level * 0.2) * scale, "col": col.lerp(Color.WHITE, 0.35)})
	# 衝擊波球殼（重擊以上）：邊緣亮、中間透明，從命中點快速撐開淡掉
	if level >= 1:
		var sh := _fx_shader_piece(_shell_mesh(), "fx_shell", col.lerp(Color(1.0, 0.7, 0.3), 0.5))
		var shell: MeshInstance3D = sh[0]
		var shm: ShaderMaterial = sh[1]
		# 沿打擊方向拉長的橢球（像被打出去的一股氣），中心往前挪一點
		var side := d.cross(Vector3.UP).normalized()
		var r_end: float = [0, 1.1, 1.5, 2.0][level] * scale
		shell.position = pos + d * 0.25 * scale
		var step := func(v: float) -> void:
			var rr := lerpf(0.25 * scale, r_end, v)
			shell.basis = Basis(side * rr * 0.7, Vector3.UP * rr * 0.7, d * rr * 1.5)
			shell.position = pos + d * (0.25 * scale + v * r_end * 0.45)
		step.call(0.0)
		var tw := shell.create_tween()
		tw.set_parallel(true)
		tw.tween_method(step, 0.0, 1.0, 0.16).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(v: float): shm.set_shader_parameter("alpha", v), 0.9, 0.0, 0.18)
		tw.chain().tween_callback(shell.queue_free)
	# (2) 火花線：全部集中在打擊方向的錐形裡往前噴，一瞬間就沒了（版本 105：之前四成往四周、還有火星往下掉，使用者說像煙火）
	var n: int = [8, 12, 18, 26][level]
	var sp: float = [13.0, 15.0, 17.0, 19.0][level]
	for i in n:
		var r := Vector3(randf_range(-1, 1), randf_range(-0.35, 0.6), randf_range(-1, 1)).normalized()
		var v := (d + r * randf_range(0.15, 0.6)).normalized()
		var speed := sp * randf_range(0.6, 1.1) * scale
		if sparks.size() >= SPARK_MAX: sparks.pop_front()
		sparks.append({"p": pos + v * 0.1, "v": v * speed, "t": 0.0,
			"life": randf_range(0.1, 0.18) * (1.0 + level * 0.1),
			"len": randf_range(0.6, 1.3) * (1.0 + level * 0.15) * scale,
			"w": randf_range(0.07, 0.12) * (1.0 + level * 0.15) * scale, "col": col, "g": 0.0})
	# 暴擊和收尾：出拳那隻腳下踩出一團白煙
	if level >= 2:
		var big := 1.25 if level == 3 else 1.0
		for k in (2 if level == 2 else 3):
			var at := pos + d * (0.35 + k * 0.7) * scale
			_ring3d(at, d, 0.5 * scale * big, (1.7 - k * 0.3) * scale * big, 0.26, Color(1.0, 0.5, 0.12), 1.0, k * 0.035)
	# (5) 收尾：黑色墨線
	if level >= 3:
		for i in 6:
			var r2 := (d + Vector3(randf_range(-0.7, 0.7), randf_range(-0.3, 0.5), randf_range(-0.7, 0.7))).normalized()
			if inks.size() >= 40: inks.pop_front()
			inks.append({"p": pos + r2 * 0.3, "v": r2 * randf_range(6.0, 10.0) * scale, "t": 0.0, "life": randf_range(0.14, 0.22),
				"len": randf_range(1.2, 2.2) * scale, "w": randf_range(0.05, 0.09) * scale, "col": Color.BLACK, "g": 0.0})

# 立體圓環：圈面垂直於 normal（例如打擊方向），從直徑 d0 擴到 d1、life 秒內淡掉。透視由 3D 擺放自然產生
func _ring3d(pos: Vector3, normal: Vector3, d0: float, d1: float, life: float, col: Color, swirl := 0.0, delay := 0.0) -> void:
	if not fx_sh.has("fx_ring3d"): fx_sh["fx_ring3d"] = load("res://shaders/fx_ring3d.gdshader")
	_fx_meshes()
	var n := normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var side := n.cross(Vector3.UP)
	if side.length() < 0.05: side = n.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(n).normalized()
	var mi := MeshInstance3D.new()
	mi.mesh = fx_quad
	var m := ShaderMaterial.new()
	m.shader = fx_sh["fx_ring3d"]
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("swirl", swirl)
	m.set_shader_parameter("t", 0.0)
	m.set_shader_parameter("alpha", 0.0 if delay > 0.0 else 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 圈面轉一個隨機角度，每一圈的筆觸位置不同
	var spin := Basis(n, randf() * TAU)
	mi.basis = spin * Basis(side * d0, up * d0, n)
	mi.position = pos
	fx_root.add_child(mi)
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func(): m.set_shader_parameter("alpha", 1.0))
	var step := func(v: float) -> void:
		m.set_shader_parameter("t", v)
		var dd := lerpf(d0, d1, 1.0 - pow(1.0 - v, 2.0))
		mi.basis = spin * Basis(side * dd, up * dd, n)
	tw.tween_method(step, 0.0, 1.0, life)
	tw.tween_callback(mi.queue_free)

func _spark_draw(list: Array, mi: MultiMeshInstance3D, dt: float) -> void:
	if mi == null: return
	var mm := mi.multimesh
	var i := list.size() - 1
	while i >= 0:
		var s: Dictionary = list[i]
		s.t += dt
		if s.t >= s.life:
			list.remove_at(i)
		else:
			var v: Vector3 = s.v
			v *= maxf(0.0, 1.0 - dt * 5.0)          # 很快減速
			v.y -= (s.g as float) * dt
			s.v = v
			s.p = (s.p as Vector3) + v * dt
		i -= 1
	var n := mini(list.size(), mm.instance_count)
	for k in n:
		var s: Dictionary = list[k]
		var v: Vector3 = s.v
		var spd := v.length()
		var dv := v / spd if spd > 0.01 else Vector3.UP
		var u: float = (s.t as float) / (s.life as float)
		var ln: float = (s.len as float) * clampf(0.35 + spd * 0.09, 0.35, 1.0) * (1.0 - u * 0.5)
		var side := dv.cross(Vector3.UP)
		if side.length() < 0.05: side = Vector3.RIGHT
		var b := Basis(side.normalized() * (s.w as float), dv * ln, side.cross(dv).normalized())
		mm.set_instance_transform(k, Transform3D(b, (s.p as Vector3) - dv * ln * 0.5))
		var c: Color = s.col
		c.a = (1.0 - u) * (1.0 - u * 0.3)
		mm.set_instance_color(k, c)
	mm.visible_instance_count = n

# 立體尖刺：一瞬間刺出再變細消失
func _spike_update(dt: float) -> void:
	if spike_mm == null: return
	var mm := spike_mm.multimesh
	var i := hit_spikes.size() - 1
	while i >= 0:
		var s: Dictionary = hit_spikes[i]
		s.t += dt
		if s.t >= s.life: hit_spikes.remove_at(i)
		i -= 1
	var n := mini(hit_spikes.size(), mm.instance_count)
	for k in n:
		var s: Dictionary = hit_spikes[k]
		var u: float = (s.t as float) / (s.life as float)
		# 長度：前 30% 迅速刺出到全長，之後收短；粗細：一路變細
		var grow := minf(1.0, u / 0.3)
		var ln: float = (s.len as float) * grow * (1.0 - maxf(0.0, u - 0.3) * 0.6)
		var w: float = (s.w as float) * (1.0 - u * 0.85)
		var dv: Vector3 = s.dir
		var side := dv.cross(Vector3.UP)
		if side.length() < 0.05: side = Vector3.RIGHT
		side = side.normalized()
		var b := Basis(side * w, dv * ln, side.cross(dv).normalized() * w)
		mm.set_instance_transform(k, Transform3D(b, s.p))
		var c: Color = s.col
		c.a = 1.0 - u * u
		mm.set_instance_color(k, c)
	mm.visible_instance_count = n

func _spark_update(dt: float) -> void:
	if spark_mm == null: return
	_spike_update(dt)
	_spark_draw(sparks, spark_mm, dt)
	_spark_draw(inks, ink_mm, dt)

# 光球的保險清除：柔光光球都是一閃而過的（最久的是瞬影千擊的記號約 3 秒），
# 活超過 GLOW_MAX_LIFE 秒的一定是哪裡漏收了，直接淡掉刪除（使用者回報過光球留在原地不消失）
const GLOW_MAX_LIFE := 4.0
var sk_clock := 0.0
var glow_sweep_t := 0.0
var glow_leaks := 0               # 測試用：被保險清掉的光球數
func _glow_sweep() -> void:
	glow_sweep_t -= 1.0
	if glow_sweep_t > 0.0: return
	glow_sweep_t = 15.0           # 每 15 格檢查一次就好
	if fx_root == null: return
	for c in fx_root.get_children():
		if not c.has_meta("born") or c.is_queued_for_deletion(): continue
		if sk_clock - float(c.get_meta("born")) < GLOW_MAX_LIFE: continue
		glow_leaks += 1
		if OS.has_feature("editor") or OS.get_cmdline_user_args().size() > 0:
			print("光球漏收：顏色 %s 位置 %s 活了 %.1f 秒" % [c.get_meta("col"), (c as Node3D).global_position, sk_clock - float(c.get_meta("born"))])
		c.remove_meta("born")
		var tw := create_tween()
		tw.tween_property(c, "scale", (c as Node3D).scale * 0.1, 0.2)
		tw.tween_callback(c.queue_free)

func _fx_meshes() -> void:
	if fx_quad != null: return
	fx_quad = QuadMesh.new()
	# 光柱用的長方片：尾端在原點、沿 Y 軸往前一個單位
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [[Vector3(-0.5, 0, 0), Vector2(0, 0)], [Vector3(0.5, 0, 0), Vector2(1, 0)], [Vector3(0.5, 1, 0), Vector2(1, 1)], [Vector3(-0.5, 1, 0), Vector2(0, 1)]]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_uv(pts[k][1])
		st.add_vertex(pts[k][0])
	fx_strip = st.commit()

# ---- 第一段：蓄力 ----
func _orb_clear() -> void:
	if orb != null and is_instance_valid(orb):
		var o: Node3D = orb
		var tw := create_tween()
		tw.tween_property(o, "scale", o.scale * 0.2, 0.12)
		tw.tween_callback(o.queue_free)
	orb = null

# ---- 第一段：蓄力 ----
func _charge_fx(dur: float) -> void:
	_fx_meshes()
	var at := _fist(false)
	# 拳頭上的光球：從很小長到很大
	_orb_clear()
	var o := _fx_shader_piece(fx_quad, "fx_glow", KI_COL)
	orb = o[0]
	var om: ShaderMaterial = o[1]
	(orb as Node3D).global_position = at
	(orb as Node3D).scale = Vector3.ONE * 0.25
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3.ONE * 1.7, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float): om.set_shader_parameter("alpha", v), 0.35, 1.0, dur)
	# 四周的光往拳頭收：一條條細光從外面飛進來
	for i in 14:
		var d := Vector3(randf_range(-1, 1), randf_range(-0.3, 1.0), randf_range(-1, 1)).normalized()
		var start := at + d * randf_range(1.6, 2.8)
		var st := MeshInstance3D.new()
		var bm := _box(Vector3(0.05, 0.05, 1.0))
		st.mesh = bm
		var m2 := _add_mat(Color(1.0, 0.85, 0.45, 0.0))
		st.material_override = m2
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(st)
		st.look_at_from_position(start, at, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
		st.scale = Vector3(1, 1, randf_range(0.4, 0.8))
		var delay := randf_range(0.0, dur * 0.6)
		var fly := dur * 0.38
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(st, "position", at, fly).set_delay(delay).set_ease(Tween.EASE_IN)
		t2.tween_property(m2, "albedo_color:a", 0.9, fly * 0.4).set_delay(delay)
		t2.tween_property(st, "scale", Vector3(1, 1, 0.1), fly).set_delay(delay)
		t2.chain().tween_callback(st.queue_free)
	# 主角身上發光：越蓄越亮
	hero_glow.albedo_color = Color(1.0, 0.72, 0.25, 0.0)      # 穿透拳是金色（連環拳會把它改成紅色，這裡要改回來）
	var t4 := create_tween()
	t4.tween_property(hero_glow, "albedo_color:a", 0.5, dur).set_ease(Tween.EASE_IN)

# ---- 第二段＋第三段：爆發與餘波 ----
func _beam_fx(dir: Vector3, target_pos: Vector3) -> void:
	_fx_meshes()
	# 蓄力的光球收掉，主角身上的光先閃到最亮再退
	if orb != null and is_instance_valid(orb): (orb as Node3D).queue_free()
	orb = null
	hero_glow.albedo_color.a = 0.9
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.5)
	var muzzle := _fist(true)
	# 光柱跟出拳方向平行、高度在拳頭的高度，從拳頭一路打到目標後方的穿透距離
	var length: float = Vector2(target_pos.x - muzzle.x, target_pos.z - muzzle.z).length() + (val.p_len as float)
	var wid: float = maxf(1.5, (val.p_wid as float) * 2.4)
	var look := -cam.global_transform.basis.z
	var sx := dir.cross(look)
	if sx.length() < 0.05: sx = dir.cross(Vector3.UP)
	sx = sx.normalized()
	# 砲口的閃光（逐格特效）
	_sprite_fx("muzzle", muzzle, 2.6, 0.3, Color.WHITE, false, 1.3)
	var f := _fx_shader_piece(fx_quad, "fx_glow", KI_COL)
	var fl: MeshInstance3D = f[0]
	var flm: ShaderMaterial = f[1]
	fl.global_position = muzzle
	fl.scale = Vector3.ONE * 1.2
	var tf := create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 4.2, 0.2).set_ease(Tween.EASE_OUT)
	tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.3)
	tf.chain().tween_callback(fl.queue_free)


	var beam := _sprite_fx("light_beam", muzzle + dir * length * 0.5, 1.0, 0.24, Color(1.0, 0.95, 0.75), false, 2.0, "loop")
	if beam != null:
		var bm: ShaderMaterial = beam.material_override
		bm.set_shader_parameter("billboard", 2.0)
		beam.basis = Basis(sx * wid * 1.5, dir * length, sx.cross(dir).normalized())
		var tb := create_tween()
		tb.tween_interval(0.35)
		tb.set_parallel(true)
		tb.tween_method(func(v: float): bm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.25)
		tb.chain().tween_callback(beam.queue_free)
	# 砲口炸開的光圈（特效素材）
	for k in 2:
		_ring3d(muzzle + dir * (0.3 + k * 0.9), dir, 0.4, 2.4 - k * 0.6, 0.3, Color(1.0, 0.75, 0.3), 0.0, k * 0.06)
	var side := dir.cross(Vector3.UP).normalized()
	# 地上不放任何特效（使用者要求：地上的特效不要）——蓄力時腳下的光圈、打完後的灼痕都拿掉了
	# 餘波：沿路的火星往上飄
	for i in 18:
		var e := _fx_shader_piece(fx_quad, "fx_glow", Color(1.0, 0.7, 0.25))
		var en: MeshInstance3D = e[0]
		var em: ShaderMaterial = e[1]
		var p0 := muzzle + dir * randf_range(0.3, length) + side * randf_range(-0.35, 0.35)
		en.global_position = p0
		en.scale = Vector3.ONE * randf_range(0.12, 0.26)
		var delay := randf_range(0.05, 0.3)
		var life := randf_range(0.5, 0.9)
		var te := create_tween()
		te.set_parallel(true)
		te.tween_property(en, "position", p0 + Vector3(randf_range(-0.3, 0.3), randf_range(0.6, 1.5), randf_range(-0.3, 0.3)), life).set_delay(delay).set_ease(Tween.EASE_OUT)
		te.tween_method(func(v: float): em.set_shader_parameter("alpha", v), 0.9, 0.0, life).set_delay(delay)
		em.set_shader_parameter("alpha", 0.0)
		te.chain().tween_callback(en.queue_free)

# ================= 技能：連環拳（紅色） =================
# 對付血厚的單一目標：對最近的敵人打出一陣高速連打，最後一記重拳把他轟飛，沿路撞到的敵人一起受傷倒退。
# 表演一樣分三段：蓄力（壓著架式、雙拳聚紅光、身上發紅）→ 連打（左右拳輪流、每一下都有紅色命中閃光）→ 收尾（頓一下再一拳轟飛）。
# 目標被打死就馬上換下一個：每一拳都打在活人身上。對一群小兵是一路掃過去，對肉盾是全部打在他身上。
var FLURRY_CHARGE := 0.32    # 蓄力幾秒
const FLURRY_GAP := 0.085      # 連打每一下的間隔（秒）
const FLURRY_PAUSE := 0.2      # 連打完到收尾那一拳之間的停頓
const FLURRY_LAUNCH := 4.0     # 收尾把目標轟飛多遠（公尺）
const FLURRY_COL := Color(1.0, 0.16, 0.1)
var fist_orbs: Array = []      # 連打期間兩個拳頭上的紅光（跟著拳頭走）

func _flurry_charge() -> void:
	_fx_meshes()
	hero_glow.albedo_color = Color(FLURRY_COL.r, FLURRY_COL.g, FLURRY_COL.b, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.45, FLURRY_CHARGE)
	for bn in ["LeftHand", "RightHand"]:
		var o := _fx_shader_piece(fx_quad, "fx_glow", FLURRY_COL)
		var node: MeshInstance3D = o[0]
		var m: ShaderMaterial = o[1]
		node.scale = Vector3.ONE * 0.2
		node.set_meta("bone", skel.find_bone(bn))
		m.set_shader_parameter("alpha", 0.9)
		create_tween().tween_property(node, "scale", Vector3.ONE * 0.85, FLURRY_CHARGE).set_ease(Tween.EASE_OUT)
		fist_orbs.append(node)
	# 四周的紅光往身上收
	var at := hero.position + Vector3(0, 1.2, 0)
	for i in 10:
		var d := Vector3(randf_range(-1, 1), randf_range(-0.2, 0.9), randf_range(-1, 1)).normalized()
		var st := MeshInstance3D.new()
		var bm := _box(Vector3(0.05, 0.05, 1.0))
		st.mesh = bm
		var m2 := _add_mat(Color(1.0, 0.3, 0.2, 0.9))
		st.material_override = m2
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(st)
		var start := at + d * randf_range(1.4, 2.2)
		st.look_at_from_position(start, at, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
		st.scale = Vector3(1, 1, randf_range(0.4, 0.7))
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(st, "position", at, FLURRY_CHARGE).set_ease(Tween.EASE_IN)
		t2.tween_property(st, "scale", Vector3(1, 1, 0.1), FLURRY_CHARGE)
		t2.chain().tween_callback(st.queue_free)

# 連環拳的目標：拳頭打得到的範圍內（FLURRY_REACH）離主角最近的活人；沒有就回傳 null
const FLURRY_REACH := 2.8
func _flurry_target():
	var best = null
	var bd := FLURRY_REACH
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var d: float = (e.pos as Vector3).distance_to(hero.position)
		if d < bd:
			bd = d
			best = e
	return best

func _flurry_update(dt: float, real: float) -> void:
	cast.t += dt
	# 目標被打死就馬上換下一個（使用者確認的規則）：主角原地轉身，只換打得到的範圍內最近的；
	# 範圍內沒人了，剩下的拳數不打，直接進收尾
	if not cast.done and (cast.target == null or cast.target.dead):
		cast.target = _flurry_target()
		if cast.target == null and cast.i < cast.n and cast.t >= FLURRY_CHARGE:
			cast.n = cast.i
			cast.fin_t = (cast.t as float) + FLURRY_PAUSE
			cast.total = (cast.fin_t as float) + 1.0
	var fwd0 := Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var dir := fwd0
	var tg = cast.target
	if tg != null:
		dir = (tg.pos as Vector3) - hero.position
		dir.y = 0
		dir = dir.normalized() if dir.length() > 0.05 else fwd0
		# 轉身面對目標（很快，但不是瞬間）
		hero_yaw = lerp_angle(hero_yaw, atan2(dir.x, dir.z), minf(1.0, dt * 22.0))
		hero.rotation.y = hero_yaw
	# 拳頭上的紅光跟著拳頭
	for o in fist_orbs:
		if is_instance_valid(o): (o as Node3D).global_position = skel.global_transform * skel.get_bone_global_pose(int(o.get_meta("bone"))).origin
	if cast.t < FLURRY_CHARGE:
		anim.speed_scale = 0.15
		zoom = minf(2.0, zoom + real * 20.0)
		return
	# 連打：時間到就出下一拳，左右輪流
	while cast.i < cast.n and cast.t >= FLURRY_CHARGE + cast.i * FLURRY_GAP:
		var left: bool = cast.i % 2 == 0
		if left:
			anim.play("jab", 0.02)
			anim.seek(9.0 / 30.0, true)
			anim.speed_scale = (13.0 - 9.0) / 30.0 / FLURRY_GAP * 1.6
		else:
			anim.play("cross", 0.02)
			anim.seek(21.0 / 30.0, true)
			anim.speed_scale = (24.0 - 21.0) / 30.0 / FLURRY_GAP * 1.6
		if tg != null: _flurry_hit(tg, dir, cast.i)
		cast.i += 1
	if cast.i >= cast.n and not cast.fin_started and cast.t >= FLURRY_CHARGE + cast.n * FLURRY_GAP + 0.02:
		# 收尾前：拉回後手蓄一下
		cast.fin_started = true
		anim.play("cross", 0.06)
		anim.seek(18.0 / 30.0, true)
		anim.speed_scale = (20.0 - 18.0) / 30.0 / (FLURRY_PAUSE - 0.06)
		sfx.play("whoosh", -5.0, 0.8)
	if cast.fin_started and not cast.done:
		zoom = minf(3.0, zoom + real * 20.0)
		if cast.t >= cast.fin_t - 0.05: anim.speed_scale = 1.6
		if cast.t >= cast.fin_t:
			cast.done = true
			cast["fin_at"] = cast.t
			if tg != null and not tg.dead:
				_flurry_finish(tg, dir)
			else:
				# 面前已經沒有活的敵人：收尾空揮，光收掉、提早結束
				_flurry_end_glow()
				sfx.play("whoosh", -5.0)
				cast.total = (cast.t as float) + 0.45
	elif cast.done:
		# 手臂伸直停一下再收
		anim.speed_scale = 0.02 if cast.t < (cast.fin_at as float) + 0.3 else HeroRig.RECOVER_SPEED
	if cast.t >= cast.total:
		cast = null
		anim.play("idle", 0.25)
		anim.speed_scale = HeroRig.IDLE_SPEED

# 連打的其中一下
func _flurry_hit(e: Dictionary, dir: Vector3, i: int) -> void:
	if not is_instance_valid(e.node): return
	var dmg: float = _amp(e, BASE_DMG * (val.f_dmg as float))
	e.hp = (e.hp as float) - dmg
	e.flash = 0.07
	e.stun = 0.4
	last_hits += 1
	var at: Vector3 = (e.pos as Vector3) + Vector3(randf_range(-0.25, 0.25), randf_range(0.95, 1.6), randf_range(-0.25, 0.25))
	_sk_number(at + Vector3(0, 0.6, 0), dmg)
	_hit_fx(at, dir, 0.75, Color(1.0, 0.3, 0.2))
	gore.burst(at, dir, 5, 0.9)
	var ea: AnimationPlayer = e.anim
	ea.speed_scale = 1.0
	if e.hp <= 0.0:
		# 打死了：照一般的規則當下就倒下、順著方向飛出去（下一拳會換目標）
		_sk_kill(e, dir, 1.9)
		gore.burst(at, dir, 12, 1.2)
		shake = maxf(shake, 0.26)
	elif e.frozen <= 0.0:
		ea.play("hit", 0.02, 3.0)
		ea.seek(0.1, true)
	shake = maxf(shake, 0.16)
	shake_dir = Vector2(dir.x, dir.z) * (1.0 if i % 2 == 0 else -1.0)
	sfx.play("hit", -4.0, 1.0 + i * 0.05)                # 音高一下比一下高

# 收尾：一拳把目標轟飛，沿路撞到的敵人一起受傷倒退
func _flurry_end_glow() -> void:
	for o in fist_orbs:
		if is_instance_valid(o): (o as Node).queue_free()
	fist_orbs.clear()
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.4)

func _flurry_finish(e: Dictionary, dir: Vector3) -> void:
	_flurry_end_glow()
	hero_glow.albedo_color.a = 0.9
	hitstop = 0.12
	shake = 0.5
	zoom = 5.5
	slow_t = 0.4
	shake_dir = Vector2(dir.x, dir.z)
	sfx.play("boom", 2.0)
	sfx.play("crit", 0.0)
	if not is_instance_valid(e.node): return
	var p0: Vector3 = e.pos
	var at := p0 + Vector3(0, 1.25, 0)
	_hit_fx(at, dir, 2.2, Color(1.0, 0.25, 0.15))
	# 命中點炸一團紅光
	var f := _fx_shader_piece(fx_quad, "fx_glow", FLURRY_COL)
	var fl: MeshInstance3D = f[0]
	var flm: ShaderMaterial = f[1]
	fl.global_position = at
	fl.scale = Vector3.ONE * 1.4
	var tf := create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 5.0, 0.22).set_ease(Tween.EASE_OUT)
	tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.32)
	tf.chain().tween_callback(fl.queue_free)
	gore.burst(at, dir, 30, 1.6)
	var dmg: float = _amp(e, BASE_DMG * (val.f_fin as float))
	e.hp = (e.hp as float) - dmg
	e.flash = 0.14
	e.stun = 0.8
	_sk_number(at + Vector3(0, 0.9, 0), dmg)
	var ea: AnimationPlayer = e.anim
	ea.speed_scale = 1.0
	if e.hp <= 0.05:
		e.hp = 0.0
		_sk_kill(e, dir, FLURRY_LAUNCH)
	elif e.frozen <= 0.0:
		ea.play("hit", 0.05, 1.6)
		ea.seek(0.12, true)
	e.push = {"t": 0.0, "from": p0, "to": p0 + dir * FLURRY_LAUNCH}
	# 沿路撞到的：離飛行路線 0.9 公尺內的敵人吃一拳的傷害、往旁邊倒退，依距離先後被撞到
	var side := dir.cross(Vector3.UP).normalized()
	for o in enemies:
		if o.dead or o == e: continue
		var off: Vector3 = (o.pos as Vector3) - p0
		off.y = 0
		var along := off.dot(dir)
		if along < 0.2 or along > FLURRY_LAUNCH + 0.5: continue
		var lat := off.dot(side)
		if absf(lat) > 0.9: continue
		var away := (dir * 0.6 + side * (1.0 if lat >= 0.0 else -1.0)).normalized()
		_after(along / 11.0).timeout.connect(_bowled.bind(o, away))

# ================= 技能：戰吼（冰凍） =================
# 主角大喝一聲，一圈寒氣從身上往外衝，掃到的敵人整個凍住（動作停住、不走不打），凍住期間受到的傷害加倍；時間到或被打死冰就碎掉。
# 本身不打傷害，是控場加增傷——先吼再接別的技能。顏色是冰藍（震地與穿透拳金橘、連環拳紅）。
# 主角沒有專用的吼叫動作，借用上勾拳：量過這個動作，第 5～9 格是往下蹲（髖部從 0.89 降到 0.81 公尺），
# 第 10～14 格左拳往上衝到最高（1.72 公尺）。所以蓄力＝慢慢蹲下去，爆發＝起身舉拳的瞬間寒氣衝出去，舉著拳停一下再收。
const ROAR_COL := Color(0.45, 0.8, 1.0)
var ROAR_CHARGE := 0.4
const ROAR_F_CHARGE := 5.0         # 上勾拳動作的格數：從這一格開始蹲
const ROAR_F_LOW := 9.5            # 蹲到最低
const ROAR_F_FIRE := 13.0          # 拳頭往上衝到一半：寒氣在這一格衝出去
const ROAR_F_OUT := 14.5           # 拳頭舉到最高
const ROAR_BURST_SPEED := 1.6      # 起身那一下的播放倍率
const ROAR_HOLD := 0.4             # 舉著拳停多久
const ROAR_WAVE := 0.35            # 寒氣從身上擴到範圍邊緣花的時間
var ice_mat: ShaderMaterial = null
var crystal_mat: StandardMaterial3D = null

# 凍住的敵人受到的傷害加倍
func _amp(e: Dictionary, dmg: float) -> float:
	if e.frozen <= 0.0: return dmg
	_hit_fx((e.pos as Vector3) + Vector3(0, 1.3, 0), Vector3.UP, 0.5, ROAR_COL)      # 冰面被打裂的一點碎光
	return dmg * (val.s_amp as float)

func _chest() -> Vector3:
	var bi := skel.find_bone("Spine2")
	if bi < 0: bi = skel.find_bone("Head")
	return skel.global_transform * skel.get_bone_global_pose(bi).origin

func _cast_roar() -> void:
	_show_skill("roar")
	if cast != null: return
	last_hits = 0
	last_kills = 0
	var fire_t := ROAR_CHARGE + (ROAR_F_FIRE - ROAR_F_LOW) / 30.0 / ROAR_BURST_SPEED
	var out_t := ROAR_CHARGE + (ROAR_F_OUT - ROAR_F_LOW) / 30.0 / ROAR_BURST_SPEED
	cast = {"skill": "roar", "t": 0.0, "done": false, "fire_t": fire_t, "out_t": out_t, "total": out_t + ROAR_HOLD + (30.0 - ROAR_F_OUT) / 30.0 / HeroRig.RECOVER_SPEED + 0.1}
	anim.play("upper", 0.1)
	anim.seek(ROAR_F_CHARGE / 30.0, true)
	anim.speed_scale = (ROAR_F_LOW - ROAR_F_CHARGE) / 30.0 / ROAR_CHARGE
	sfx.play("whoosh", -6.0, 0.6)
	# 蓄力：胸口聚出一團寒光、四周的冷光往身上收、身上泛起冰藍色
	_fx_meshes()
	_orb_clear()
	var o := _fx_shader_piece(fx_quad, "fx_glow", ROAR_COL)
	orb = o[0]
	var om: ShaderMaterial = o[1]
	(orb as Node3D).global_position = _chest()
	(orb as Node3D).scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3.ONE * 1.5, ROAR_CHARGE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float): om.set_shader_parameter("alpha", v), 0.3, 1.0, ROAR_CHARGE)
	var at := _chest()
	for i in 16:
		var d := Vector3(randf_range(-1, 1), randf_range(-0.2, 0.9), randf_range(-1, 1)).normalized()
		var start := at + d * randf_range(1.8, 3.0)
		var st := MeshInstance3D.new()
		var bm := _box(Vector3(0.05, 0.05, 1.0))
		st.mesh = bm
		var m2 := _add_mat(Color(0.7, 0.92, 1.0, 0.0))
		st.material_override = m2
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(st)
		st.look_at_from_position(start, at, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
		st.scale = Vector3(1, 1, randf_range(0.4, 0.8))
		var delay := randf_range(0.0, ROAR_CHARGE * 0.6)
		var fly := ROAR_CHARGE * 0.38
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(st, "position", at, fly).set_delay(delay).set_ease(Tween.EASE_IN)
		t2.tween_property(m2, "albedo_color:a", 0.9, fly * 0.4).set_delay(delay)
		t2.tween_property(st, "scale", Vector3(1, 1, 0.1), fly).set_delay(delay)
		t2.chain().tween_callback(st.queue_free)
	hero_glow.albedo_color = Color(0.45, 0.8, 1.0, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.5, ROAR_CHARGE).set_ease(Tween.EASE_IN)

func _roar_update(dt: float, real: float) -> void:
	cast.t += dt
	var t: float = cast.t
	if t < ROAR_CHARGE:
		anim.speed_scale = (ROAR_F_LOW - ROAR_F_CHARGE) / 30.0 / ROAR_CHARGE
		zoom = minf(2.4, zoom + real * 20.0)
	elif t < (cast.out_t as float): anim.speed_scale = ROAR_BURST_SPEED
	elif t < (cast.out_t as float) + ROAR_HOLD: anim.speed_scale = 0.02
	else: anim.speed_scale = HeroRig.RECOVER_SPEED
	if not cast.done and orb != null and is_instance_valid(orb): (orb as Node3D).global_position = _chest()
	if not cast.done and t >= (cast.fire_t as float):
		cast.done = true
		_roar()
	if t >= (cast.total as float):
		cast = null
		anim.play("idle", 0.25)
		anim.speed_scale = HeroRig.IDLE_SPEED

# 爆發：寒氣衝出去
func _roar() -> void:
	var fwd := Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var center := Vector3(hero.position.x, 0, hero.position.z)
	var r: float = val.s_range
	var at := _chest()
	if orb != null and is_instance_valid(orb): (orb as Node).queue_free()
	orb = null
	_sprite_fx("ice_burst", at, 4.2, 0.5, Color(0.85, 0.95, 1.0), false, 1.15)
	hero_glow.albedo_color.a = 0.9
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.6)
	hitstop = 0.1
	shake = 0.6
	shake_dir = Vector2(fwd.x, fwd.z)
	zoom = 5.0
	slow_t = 0.25
	sfx.play("boom", 1.0, 0.75)
	sfx.play("crit", -2.0, 0.7)
	# 身上炸一團寒光
	var f := _fx_shader_piece(fx_quad, "fx_glow", ROAR_COL)
	var fl: MeshInstance3D = f[0]
	var flm: ShaderMaterial = f[1]
	fl.global_position = at
	fl.scale = Vector3.ONE * 1.2
	var tf := create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 5.5, 0.22).set_ease(Tween.EASE_OUT)
	tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.3)
	tf.chain().tween_callback(fl.queue_free)
	# 兩層寒氣的球殼從身上往外擴：邊擴邊淡，擴到範圍邊緣剛好淡到看不見（跟震波同一個原則）
	for k in 2:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 48
		sm.rings = 24
		var s := _fx_shader_piece(sm, "fx_shell", ROAR_COL)
		var sh: MeshInstance3D = s[0]
		var shm: ShaderMaterial = s[1]
		sh.position = center + Vector3(0, 0.9, 0)
		sh.scale = Vector3.ONE * 0.4
		var delay := k * 0.07
		var ts := create_tween()
		ts.set_parallel(true)
		ts.tween_property(sh, "scale", Vector3(r, r * 0.7, r), ROAR_WAVE).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		ts.tween_method(func(v: float): shm.set_shader_parameter("alpha", v), [1.0, 0.6][k], 0.0, ROAR_WAVE).set_delay(delay)
		ts.chain().tween_callback(sh.queue_free)
	# 一圈往外射的冷風
	for i in 22:
		var a := TAU * i / 22.0 + randf_range(-0.1, 0.1)
		var d := Vector3(cos(a), randf_range(-0.05, 0.25), sin(a)).normalized()
		var st := MeshInstance3D.new()
		var bm := _box(Vector3(0.06, 0.06, 1.0))
		st.mesh = bm
		var m2 := _add_mat(Color(0.8, 0.95, 1.0, 0.9) if i % 2 == 0 else Color(0.45, 0.8, 1.0, 0.9))
		st.material_override = m2
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(st)
		var p0 := Vector3(at.x, randf_range(0.6, 1.6), at.z) + d * 0.5
		st.look_at_from_position(p0, p0 + d, Vector3.UP)
		st.scale = Vector3(1, 1, randf_range(0.6, 1.1))
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(st, "position", p0 + d * (r - 0.5), ROAR_WAVE).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		t2.tween_property(m2, "albedo_color:a", 0.0, ROAR_WAVE)
		t2.chain().tween_callback(st.queue_free)
	# 寒氣掃到誰、誰才凍住（離得越遠越晚）
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var off: Vector3 = (e.pos as Vector3) - center
		off.y = 0
		if off.length() > r: continue
		var delay2 := ROAR_WAVE * (1.0 - pow(1.0 - clampf(off.length() / r, 0.0, 1.0), 1.0 / 3.0))
		_after(delay2).timeout.connect(_freeze.bind(e))

# 冰晶的形狀：六角柱，底部略窄、中段最寬、上端收成小的六角平頂；每一面都是平的（不做平滑），才有稜有角。
# 底在原點、高 1、最寬處半徑 1，用的時候再縮放
var crystal_mesh: ArrayMesh = null
func _crystal_mesh() -> ArrayMesh:
	if crystal_mesh != null: return crystal_mesh
	var prof := [[0.0, 0.78], [0.62, 1.0], [0.9, 0.55], [1.0, 0.22]]      # [高度, 半徑]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 6:
		var a0 := TAU * k / 6.0
		var a1 := TAU * (k + 1) / 6.0
		for j in prof.size() - 1:
			var p00 := Vector3(cos(a0) * prof[j][1], prof[j][0], sin(a0) * prof[j][1])
			var p01 := Vector3(cos(a1) * prof[j][1], prof[j][0], sin(a1) * prof[j][1])
			var p10 := Vector3(cos(a0) * prof[j + 1][1], prof[j + 1][0], sin(a0) * prof[j + 1][1])
			var p11 := Vector3(cos(a1) * prof[j + 1][1], prof[j + 1][0], sin(a1) * prof[j + 1][1])
			for v in [p00, p10, p11, p00, p11, p01]: st.add_vertex(v)
		var top: float = prof[-1][1]
		for v in [Vector3(0, 1, 0), Vector3(cos(a1) * top, 1, sin(a1) * top), Vector3(cos(a0) * top, 1, sin(a0) * top)]: st.add_vertex(v)
	st.generate_normals()
	crystal_mesh = st.commit()
	return crystal_mesh

# 凍住一個敵人：身上結一層冰、腳邊冒出幾根冰晶
func _freeze(e: Dictionary) -> void:
	if e.dead or not is_instance_valid(e.node): return
	_sk_materials()
	last_hits += 1
	var fresh: bool = e.frozen <= 0.0
	e.frozen = val.s_time
	e.punch = -1.0
	e.flash = 0.12
	e.stun = 0.0
	e.push = null
	(e.anim as AnimationPlayer).speed_scale = 0.0
	var mul: float = e.mul
	var pos: Vector3 = e.pos
	if fresh:
		var holder := Node3D.new()
		holder.position = pos
		fx_root.add_child(holder)
		e.ice = holder
		# 多角形的冰晶（使用者：原本的尖錐太尖，要多角形的冰晶）：六角柱、上端收成有稜有角的平頂，粗短、大小不一、略微歪斜
		for i in 7:
			var a := TAU * i / 7.0 + randf_range(-0.35, 0.35)
			var big: bool = i % 2 == 0
			var h := (randf_range(0.5, 0.8) if big else randf_range(0.25, 0.42)) * mul
			var w := (randf_range(0.15, 0.2) if big else randf_range(0.1, 0.14)) * mul
			var c := MeshInstance3D.new()
			c.mesh = _crystal_mesh()
			c.material_override = crystal_mat
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(c)
			var out := Vector3(cos(a), 0, sin(a))
			var tilt := randf_range(0.1, 0.4)
			c.basis = Basis(out.cross(Vector3.UP).normalized(), -tilt) * Basis(Vector3.UP, randf() * TAU)
			c.position = out * randf_range(0.32, 0.55) * mul
			var full := Vector3(w, h, w)
			c.scale = full * 0.05
			create_tween().tween_property(c, "scale", full, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 結冰瞬間的一團白霧
	var f := _fx_shader_piece(fx_quad, "fx_glow", Color(0.75, 0.93, 1.0))
	var fl: MeshInstance3D = f[0]
	var flm: ShaderMaterial = f[1]
	fl.global_position = pos + Vector3(0, 1.1 * mul, 0)
	fl.scale = Vector3.ONE * 0.8
	var tf := create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 2.6 * mul, 0.3).set_ease(Tween.EASE_OUT)
	tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 0.8, 0.0, 0.3)
	tf.chain().tween_callback(fl.queue_free)
	sfx.play("hit", -9.0, 1.7)

# 解凍：冰碎掉，碎片往四周噴、落地、淡掉
func _thaw(e: Dictionary) -> void:
	e.frozen = 0.0
	if e.ice != null and is_instance_valid(e.ice): (e.ice as Node).queue_free()
	e.ice = null
	if not e.dead and is_instance_valid(e.node):
		(e.anim as AnimationPlayer).speed_scale = 1.0
		for m in e.meshes: (m as MeshInstance3D).material_overlay = null
	var pos: Vector3 = e.pos
	var mul: float = e.mul
	for i in 12:
		var a := randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var st := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var sz := randf_range(0.07, 0.16)
		bm.size = Vector3(sz, sz * randf_range(1.0, 2.2), sz)
		st.mesh = bm
		var m2 := _add_mat(Color(0.7, 0.92, 1.0, 0.95))
		st.material_override = m2
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(st)
		st.position = pos + d * 0.3 * mul + Vector3(0, randf_range(0.3, 1.7) * mul, 0)
		st.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var to := st.position + d * randf_range(0.6, 1.5)
		var life := randf_range(0.38, 0.55)
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(st, "position:x", to.x, life).set_ease(Tween.EASE_OUT)
		t2.tween_property(st, "position:z", to.z, life).set_ease(Tween.EASE_OUT)
		t2.tween_property(st, "position:y", 0.06, life).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t2.tween_property(st, "rotation:x", st.rotation.x + randf_range(-6, 6), life)
		t2.tween_property(m2, "albedo_color:a", 0.0, life * 0.5).set_delay(life * 0.5)
		t2.chain().tween_callback(st.queue_free)
	sfx.play("hit", -10.0, 2.0)

# ================= 技能：雷鏈（連鎖閃電） =================
# 主角一掌打向最近的敵人，電流從他身上跳到旁邊最近的敵人，再跳到下一個，一路串下去（綠色）。
# 不看隊形：敵人站得越密跳得越多，散開就跳不遠。每跳一次傷害少一點，被電到的短暫麻痺。
# 動作用正直拳，時間點跟穿透拳一樣（後手拉滿蓄力 → 後手打出去、送到一半就放電 → 手臂伸直停住）。
const CHAIN_COL := Color(0.2, 1.0, 0.35)
var CHAIN_CHARGE := 0.4          # 蓄力幾秒
const CHAIN_GAP := 0.075           # 每一跳之間隔多久（秒）
const CHAIN_DECAY := 0.15          # 每跳一次傷害少幾成
const CHAIN_STUN := 0.5            # 被電到麻痺幾秒
const CHAIN_HOLD := 0.3            # 手臂伸直停多久（火在噴的時間）
var chain_sparks := 0.0            # 蓄力時身上竄電弧的計時

func _cast_chain() -> void:
	_show_skill("chain")
	if cast != null: return
	var target = null
	var best := 1000000000.0
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var d: float = (e.pos as Vector3).distance_to(hero.position)
		if d < best:
			best = d
			target = e
	if target != null:
		var to: Vector3 = (target.pos as Vector3) - hero.position
		hero_yaw = atan2(to.x, to.z)
	hero.rotation.y = hero_yaw
	last_hits = 0
	last_kills = 0
	var fire_t := CHAIN_CHARGE + (PIERCE_F_FIRE - PIERCE_F_THRUST) / 30.0 / PIERCE_THRUST_SPEED
	var out_t := CHAIN_CHARGE + (PIERCE_F_OUT - PIERCE_F_THRUST) / 30.0 / PIERCE_THRUST_SPEED
	cast = {"skill": "chain", "t": 0.0, "done": false, "target": target, "fire_t": fire_t, "out_t": out_t,
		"total": out_t + CHAIN_HOLD + (HeroRig.MOVES["cross"][5] - PIERCE_F_OUT) / 30.0 / HeroRig.RECOVER_SPEED + 0.3}
	anim.play("cross", 0.08)
	anim.seek(PIERCE_F_CHARGE / 30.0, true)
	anim.speed_scale = (PIERCE_F_THRUST - PIERCE_F_CHARGE) / 30.0 / CHAIN_CHARGE
	sfx.play("whoosh", -6.0, 0.7)
	# 蓄力：後拉的拳頭上聚一團綠色的電光、身上泛綠
	_fx_meshes()
	_orb_clear()
	var o := _fx_shader_piece(fx_quad, "fx_glow", CHAIN_COL)
	orb = o[0]
	var om: ShaderMaterial = o[1]
	(orb as Node3D).global_position = _fist(false)
	(orb as Node3D).scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3.ONE * 1.4, CHAIN_CHARGE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float): om.set_shader_parameter("alpha", v), 0.3, 1.0, CHAIN_CHARGE)
	hero_glow.albedo_color = Color(0.2, 1.0, 0.35, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.45, CHAIN_CHARGE).set_ease(Tween.EASE_IN)
	chain_sparks = 0.0

func _chain_update(dt: float, real: float) -> void:
	cast.t += dt
	var t: float = cast.t
	if t < CHAIN_CHARGE:
		anim.speed_scale = (PIERCE_F_THRUST - PIERCE_F_CHARGE) / 30.0 / CHAIN_CHARGE
		zoom = minf(2.4, zoom + real * 20.0)
	elif t < (cast.out_t as float): anim.speed_scale = PIERCE_THRUST_SPEED
	elif t < (cast.out_t as float) + CHAIN_HOLD: anim.speed_scale = 0.02
	else: anim.speed_scale = HeroRig.RECOVER_SPEED
	if not cast.done:
		var f := _fist(false)
		if orb != null and is_instance_valid(orb): (orb as Node3D).global_position = f
		# 身上竄細小的電弧：從拳頭跳到身體四周，越蓄越密
		chain_sparks -= dt
		if chain_sparks <= 0.0:
			chain_sparks = lerpf(0.09, 0.035, clampf(t / CHAIN_CHARGE, 0.0, 1.0))
			var q := hero.position + Vector3(randf_range(-0.55, 0.55), randf_range(0.3, 1.9), randf_range(-0.55, 0.55))
			_bolt(f, q, 0.26, 0.12, 4, 0.12)
		if t >= (cast.fire_t as float):
			cast.done = true
			_chain()
	if t >= (cast.total as float):
		cast = null
		anim.play("idle", 0.25)
		anim.speed_scale = HeroRig.IDLE_SPEED

# 爆發：算出電流會跳到哪些人，再一個接一個電過去
func _chain() -> void:
	var fwd := Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var from := _fist(true)
	if orb != null and is_instance_valid(orb): (orb as Node).queue_free()
	orb = null
	hero_glow.albedo_color.a = 0.85
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.5)
	hitstop = 0.05      # 發射的瞬間只頓一下：拳頭還在往前送，定太久會停在半路
	shake = 0.5
	shake_dir = Vector2(fwd.x, fwd.z)
	zoom = 4.5
	slow_t = 0.3
	sfx.play("boom", 0.0, 1.2)
	sfx.play("crit", 0.0, 1.4)
	# 掌前的電光
	var f := _fx_shader_piece(fx_quad, "fx_glow", CHAIN_COL)
	var fl: MeshInstance3D = f[0]
	var flm: ShaderMaterial = f[1]
	fl.global_position = from
	fl.scale = Vector3.ONE * 1.0
	var tf := create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 3.6, 0.2).set_ease(Tween.EASE_OUT)
	tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.28)
	tf.chain().tween_callback(fl.queue_free)
	var tg = cast.target
	if tg == null or tg.dead:
		# 面前沒有人：電打向前方的空中就散了
		_bolt_flicker(from, from + fwd * 2.5 + Vector3(0, 0.2, 0), 0.5)
		return
	# 從第一個目標開始，每次跳到還沒被電過、離現在這個最近、而且在跳距內的敵人
	var path: Array = [tg]
	var cur = tg
	while path.size() < int(val.c_jumps):
		var nxt = null
		var best: float = val.c_dist
		for e in enemies:
			if e.dead or path.has(e): continue
			var d: float = (e.pos as Vector3).distance_to(cur.pos)
			if d <= best:
				best = d
				nxt = e
		if nxt == null: break
		path.append(nxt)
		cur = nxt
	for i in path.size():
		var prev = null if i == 0 else path[i - 1]
		_after(i * CHAIN_GAP).timeout.connect(_chain_hit.bind(path[i], prev, from, i))

func _chain_hit(e: Dictionary, prev, from: Vector3, i: int) -> void:
	if not is_instance_valid(e.node): return
	var at: Vector3 = (e.pos as Vector3) + Vector3(0, 1.25 * (e.mul as float), 0)
	var src := from
	if prev != null: src = (prev.pos as Vector3) + Vector3(0, 1.25 * (prev.mul as float), 0)
	_bolt_flicker(src, at, 0.62 if i == 0 else 0.5)
	var hgt := 2.6 * (e.mul as float)
	_sprite_fx("bolt_pillar", Vector3(at.x, hgt * 0.5, at.z), hgt, 0.26, CHAIN_COL, true, 1.3)
	_sprite_fx("zap", at, 1.8, 0.35, CHAIN_COL, true, 1.3)
	if e.dead: return
	var dir := at - src
	dir.y = 0
	dir = dir.normalized() if dir.length() > 0.05 else Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var dmg: float = _amp(e, BASE_DMG * (val.c_dmg as float) * pow(1.0 - CHAIN_DECAY, i))
	e.hp = (e.hp as float) - dmg
	e.flash = 0.12
	e.stun = CHAIN_STUN
	last_hits += 1
	_sk_number(at + Vector3(0, 0.8, 0), dmg)
	_hit_fx(at, dir, 0.9, Color(0.5, 1.0, 0.55))
	# 被電到的那一下：身上一團綠光
	var f := _fx_shader_piece(fx_quad, "fx_glow", CHAIN_COL)
	var fl: MeshInstance3D = f[0]
	var flm: ShaderMaterial = f[1]
	fl.global_position = at
	fl.scale = Vector3.ONE * 0.9
	var tf := create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 2.8, 0.18).set_ease(Tween.EASE_OUT)
	tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 0.9, 0.0, 0.24)
	tf.chain().tween_callback(fl.queue_free)
	shake = maxf(shake, 0.24)
	shake_dir = Vector2(dir.x, dir.z)
	sfx.play("hit", -4.0, 1.3 + i * 0.07)
	var ea: AnimationPlayer = e.anim
	ea.speed_scale = 1.0
	if e.hp <= 0.0:
		_sk_kill(e, dir, 1.9)
	elif e.frozen <= 0.0:
		ea.play("hit", 0.03, 2.6)
		ea.seek(0.1, true)
	# 餘波：身上殘留幾道小電弧
	for k in 4:
		_after(0.1 + k * 0.11 + randf() * 0.04).timeout.connect(_residual.bind(e))

func _residual(e: Dictionary) -> void:
	if not is_instance_valid(e.node) or e.dead: return
	var m: float = e.mul
	var c: Vector3 = e.pos
	var a := c + Vector3(randf_range(-0.4, 0.4), randf_range(0.3, 1.8), randf_range(-0.4, 0.4)) * m
	var b := c + Vector3(randf_range(-0.4, 0.4), randf_range(0.3, 1.8), randf_range(-0.4, 0.4)) * m
	_bolt(a, b, 0.24, 0.14, 4, 0.14)

# 一道閃電會閃兩三下（每次的鋸齒形狀都不一樣），最後一下慢一點淡掉
func _bolt_flicker(a: Vector3, b: Vector3, width: float) -> void:
	_bolt(a, b, width, 0.09, 9, 0.3, true)
	_after(0.05).timeout.connect(_bolt.bind(a, b, width * 0.9, 0.09, 9, 0.3, false))
	_after(0.1).timeout.connect(_bolt.bind(a, b, width * 0.8, 0.38, 9, 0.3, true))

# 畫一道鋸齒狀的閃電：a 到 b 之間切成幾段，中間的點隨機偏移；每段是兩片交叉的發光片（fx_bolt）。
# width 粗細、life 多久淡掉、segs 幾段、jag 偏移的幅度、branch 要不要長分岔
func _bolt(a: Vector3, b: Vector3, width: float, life: float, segs := 9, jag := 0.3, branch := false) -> void:
	_fx_meshes()
	if not fx_sh.has("fx_bolt"): fx_sh["fx_bolt"] = load("res://shaders/fx_bolt.gdshader")
	var holder := Node3D.new()
	fx_root.add_child(holder)
	var mat := ShaderMaterial.new()
	mat.shader = fx_sh["fx_bolt"]
	mat.set_shader_parameter("color", CHAIN_COL)
	var len := a.distance_to(b)
	var n := clampi(int(len / 0.3) + 2, 3, segs)
	var pts: Array = [a]
	for k in range(1, n):
		var off := Vector3(randf_range(-1, 1), randf_range(-0.7, 0.7), randf_range(-1, 1)) * jag * minf(1.0, len * 0.5)
		pts.append(a.lerp(b, float(k) / n) + off)
	pts.append(b)
	for k in pts.size() - 1: _bolt_seg(holder, mat, pts[k], pts[k + 1], width)
	if branch and len > 0.8:
		# 分岔：從中間某一點岔出去一小段細的
		for j in 2:
			var p: Vector3 = pts[randi_range(1, pts.size() - 2)]
			var q := p + Vector3(randf_range(-1, 1), randf_range(-0.2, 0.6), randf_range(-1, 1)).normalized() * randf_range(0.4, 0.9)
			var mid := p.lerp(q, 0.5) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.12
			_bolt_seg(holder, mat, p, mid, width * 0.55)
			_bolt_seg(holder, mat, mid, q, width * 0.4)
	var tw := create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("alpha", v), 1.0, 0.0, life)
	tw.tween_callback(holder.queue_free)

func _bolt_seg(holder: Node3D, mat: ShaderMaterial, p: Vector3, q: Vector3, width: float) -> void:
	var d := q - p
	var l := d.length()
	if l < 0.01: return
	var y := d / l
	var x := y.cross(Vector3.UP)
	if x.length() < 0.05: x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	for turn in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = fx_strip
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bx := x if turn == 0 else z
		var bz := z if turn == 0 else -x
		mi.transform = Transform3D(Basis(bx * width, y * l, bz), p)
		holder.add_child(mi)

# ================= 技能：烈焰掌（扇形噴火、燒傷） =================
# 主角一掌往前推，噴出一片扇形的火（寫實的火：中心黃白、往外橘、紅、邊緣帶黑煙）。
# 燒到的敵人當下只受一點傷，主要是著火後持續扣血——會邊走過來邊燒、走到一半倒下。
# 動作用正直拳，時間點跟穿透拳、雷鏈一樣。火焰全部在空中，不在地上留東西。
const FLAME_COL := Color(1.0, 0.45, 0.08)
var FLAME_CHARGE := 0.4
const FLAME_HOLD := 0.42           # 手臂伸直停多久（火在噴的時間）
const FLAME_SPEED := 13.0          # 火往前衝的速度（公尺／秒），離得越遠越晚被燒到
const FLAME_HIT := 0.5             # 被火掃到當下的傷害（一拳的幾倍）
const FLAME_TICK := 0.5            # 燒傷每幾秒扣一次
const FLAME_TICK_DMG := 0.3        # 燒傷每次扣一拳的幾倍
var burn_mat: StandardMaterial3D = null
var flame_puffs := 0.0

func _cast_flame() -> void:
	_show_skill("flame")
	if cast != null: return
	var target = null
	var best := 1000000000.0
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var d: float = (e.pos as Vector3).distance_to(hero.position)
		if d < best:
			best = d
			target = e
	if target != null:
		var to: Vector3 = (target.pos as Vector3) - hero.position
		hero_yaw = atan2(to.x, to.z)
	hero.rotation.y = hero_yaw
	last_hits = 0
	last_kills = 0
	var fire_t := FLAME_CHARGE + (PIERCE_F_FIRE - PIERCE_F_THRUST) / 30.0 / PIERCE_THRUST_SPEED
	var out_t := FLAME_CHARGE + (PIERCE_F_OUT - PIERCE_F_THRUST) / 30.0 / PIERCE_THRUST_SPEED
	cast = {"skill": "flame", "t": 0.0, "done": false, "fire_t": fire_t, "out_t": out_t,
		"total": out_t + FLAME_HOLD + (HeroRig.MOVES["cross"][5] - PIERCE_F_OUT) / 30.0 / HeroRig.RECOVER_SPEED + 0.3}
	anim.play("cross", 0.08)
	anim.seek(PIERCE_F_CHARGE / 30.0, true)
	anim.speed_scale = (PIERCE_F_THRUST - PIERCE_F_CHARGE) / 30.0 / FLAME_CHARGE
	sfx.play("whoosh", -6.0, 0.65)
	# 蓄力：後拉的拳頭上聚一團火、身上泛青綠
	_fx_meshes()
	_orb_clear()
	var o := _fx_shader_piece(fx_quad, "fx_glow", FLAME_COL)
	orb = o[0]
	var om: ShaderMaterial = o[1]
	(orb as Node3D).global_position = _fist(false)
	(orb as Node3D).scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3.ONE * 1.5, FLAME_CHARGE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float): om.set_shader_parameter("alpha", v), 0.3, 1.0, FLAME_CHARGE)
	hero_glow.albedo_color = Color(1.0, 0.42, 0.08, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.4, FLAME_CHARGE).set_ease(Tween.EASE_IN)
	flame_puffs = 0.0

func _flame_update(dt: float, real: float) -> void:
	cast.t += dt
	var t: float = cast.t
	var out_t: float = cast.out_t
	if t < FLAME_CHARGE:
		anim.speed_scale = (PIERCE_F_THRUST - PIERCE_F_CHARGE) / 30.0 / FLAME_CHARGE
		zoom = minf(2.4, zoom + real * 20.0)
	elif t < out_t: anim.speed_scale = PIERCE_THRUST_SPEED
	elif t < out_t + FLAME_HOLD: anim.speed_scale = 0.02
	else: anim.speed_scale = HeroRig.RECOVER_SPEED
	flame_puffs -= dt
	if not cast.done:
		var f := _fist(false)
		if orb != null and is_instance_valid(orb): (orb as Node3D).global_position = f
		# 拳頭上的火苗往上竄
		if flame_puffs <= 0.0:
			flame_puffs = 0.05
			_flame_puff(f + Vector3(randf_range(-0.1, 0.1), 0.05, randf_range(-0.1, 0.1)), Vector3(randf_range(-0.3, 0.3), 1.5, randf_range(-0.3, 0.3)), 0.25, 0.5, 0.32, false, 2.0)
		if t >= (cast.fire_t as float):
			cast.done = true
			_flame()
	elif t < out_t + FLAME_HOLD * 0.75:
		# 噴火期間持續從掌前往扇形裡噴
		if flame_puffs <= 0.0:
			flame_puffs = 0.03
			_flame_jet()
	if t >= (cast.total as float):
		cast = null
		anim.play("idle", 0.25)
		anim.speed_scale = HeroRig.IDLE_SPEED

# 一團火：從 pos 出發、以 vel 飛，大小從 s0 長到 s1，life 秒內被雜訊蝕光
func _flame_puff(pos: Vector3, vel: Vector3, s0: float, s1: float, life: float, smoke := false, stretch := 1.7) -> void:
	_fx_meshes()
	var f := _fx_shader_piece(fx_strip, "fx_fire", Color.WHITE)
	var mi: MeshInstance3D = f[0]
	var m: ShaderMaterial = f[1]
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("smoke", 1.0 if smoke else 0.0)
	# 火舌順著飛的方向拉長（往上竄的就是直立的），寬的那一面盡量朝向鏡頭
	var axis := vel.normalized() if vel.length() > 0.05 else Vector3.UP
	var set_k := func(k: float):
		var e := 1.0 - (1.0 - k) * (1.0 - k)
		var p := pos + vel * life * e
		var sz := lerpf(s0, s1, e)
		var x := axis.cross(cam.position - p)
		x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
		mi.transform = Transform3D(Basis(x * sz, axis * sz * stretch, x.cross(axis)), p - axis * sz * stretch * 0.25)
		m.set_shader_parameter("t", k)
	set_k.call(0.0)
	var tw := create_tween()
	tw.tween_method(set_k, 0.0, 1.0, life)
	tw.tween_callback(mi.queue_free)

# 火的光暈：一團暖色的柔光（加亮），讓火有發光的感覺
func _fire_glow(pos: Vector3, size: float, life: float, strength := 0.5) -> void:
	var f := _fx_shader_piece(fx_quad, "fx_glow", Color(1.0, 0.42, 0.08))
	var mi: MeshInstance3D = f[0]
	var m: ShaderMaterial = f[1]
	mi.position = pos
	mi.scale = Vector3.ONE * size * 0.6
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size, life).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): m.set_shader_parameter("alpha", v), strength, 0.0, life)
	tw.chain().tween_callback(mi.queue_free)

# 扇形的火：不是把火舌橫著射出去（試過，從上面看像一片橘色的色塊，使用者說不自然），
# 而是一道火牆從掌前往外燒過去——火的前緣在 FLAME_FRONT 秒內推到扇形的邊緣，
# 經過的地方冒出一道道直立往上竄的火舌（跟敵人身上燒的火同一種，那個使用者說可以）。掌前另有幾道往前衝的短火舌當噴口。
const FLAME_FRONT := 0.26
func _flame_jet() -> void:
	var from := _fist(true)
	var half := deg_to_rad(val.fl_ang as float) * 0.5
	var l: float = val.fl_len
	var k := 0.0
	if cast != null and cast.skill == "flame": k = clampf(((cast.t as float) - (cast.fire_t as float)) / FLAME_FRONT, 0.0, 1.0)
	var front := maxf(0.6, l * (1.0 - (1.0 - k) * (1.0 - k)))
	var base := Vector3(hero.position.x, 0, hero.position.z)
	for i in 7:
		var a := hero_yaw + randf_range(-half, half)
		var d := Vector3(sin(a), 0, cos(a))
		# 前緣還在推進時火集中在前緣，推到底之後整片扇形都在燒
		var r := front * (randf_range(0.7, 1.0) if k < 1.0 else sqrt(randf_range(0.04, 1.0)))
		var far := r / l
		var p := base + d * r + Vector3(0, randf_range(0.15, 0.7), 0)
		var s1 := randf_range(1.0, 1.5) * (0.75 + 0.5 * far)
		_flame_puff(p, d * randf_range(0.6, 1.6) + Vector3(0, randf_range(1.1, 2.0), 0), s1 * 0.55, s1, randf_range(0.32, 0.5), false, 1.8)
	# 噴口：掌前往前衝的短火舌
	for i in 2:
		var a2 := hero_yaw + randf_range(-half, half) * 0.6
		var d2 := Vector3(sin(a2), 0, cos(a2))
		_flame_puff(from + d2 * 0.15, d2 * randf_range(4.0, 6.5) + Vector3(0, 0.4, 0), 0.3, 0.6, randf_range(0.16, 0.24), false, 2.4)
	var a3 := hero_yaw + randf_range(-half, half) * 0.7
	_fire_glow(base + Vector3(sin(a3), 0, cos(a3)) * front * randf_range(0.4, 0.9) + Vector3(0, 0.9, 0), randf_range(2.2, 3.2), 0.3, 0.3)

# 爆發：火噴出去，扇形裡的敵人依距離先後著火
func _flame() -> void:
	var fwd := Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	if orb != null and is_instance_valid(orb): (orb as Node).queue_free()
	orb = null
	hero_glow.albedo_color.a = 0.8
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.7)
	hitstop = 0.05
	shake = 0.45
	shake_dir = Vector2(fwd.x, fwd.z)
	zoom = 4.0
	slow_t = 0.25
	sfx.play("boom", 0.0, 0.9)
	sfx.play("whoosh_kick", 0.0, 0.6)
	for i in 2: _flame_jet()
	# 一盞會閃爍的火光，照亮地面和附近的敵人（噴火期間亮著，之後暗掉）
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.5, 0.15)
	lamp.omni_range = (val.fl_len as float) + 3.0
	lamp.omni_attenuation = 1.4
	lamp.shadow_enabled = false
	lamp.position = hero.position + fwd * (val.fl_len as float) * 0.4 + Vector3(0, 1.4, 0)
	fx_root.add_child(lamp)
	var tl := create_tween()
	for k in 9: tl.tween_property(lamp, "light_energy", randf_range(2.2, 3.6), 0.05)
	tl.tween_property(lamp, "light_energy", 0.0, 0.35)
	tl.tween_callback(lamp.queue_free)
	# 掌前的火光
	var f := _fx_shader_piece(fx_quad, "fx_glow", FLAME_COL)
	var fl: MeshInstance3D = f[0]
	var flm: ShaderMaterial = f[1]
	fl.global_position = _fist(true)
	fl.scale = Vector3.ONE * 1.0
	var tf := create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 4.0, 0.22).set_ease(Tween.EASE_OUT)
	tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.3)
	tf.chain().tween_callback(fl.queue_free)
	var half := deg_to_rad(val.fl_ang as float) * 0.5
	var l: float = val.fl_len
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var off: Vector3 = (e.pos as Vector3) - hero.position
		off.y = 0
		var d := off.length()
		if d > l + 0.3 * (e.mul as float): continue
		if d > 0.3 and absf(angle_difference(hero_yaw, atan2(off.x, off.z))) > half: continue
		_after(d / FLAME_SPEED).timeout.connect(_ignite.bind(e))

# 被火掃到：當下受一點傷，然後著火
func _ignite(e: Dictionary) -> void:
	if e.dead or not is_instance_valid(e.node): return
	_sk_materials()
	last_hits += 1
	e.burn = val.fl_burn
	e.burn_tick = FLAME_TICK
	e.burn_fx = 0.0
	var dir: Vector3 = (e.pos as Vector3) - hero.position
	dir.y = 0
	dir = dir.normalized() if dir.length() > 0.05 else Vector3(sin(hero_yaw), 0, cos(hero_yaw))
	var at: Vector3 = (e.pos as Vector3) + Vector3(0, 1.2 * (e.mul as float), 0)
	_hit_fx(at, dir, 0.6, Color(1.0, 0.6, 0.2))
	_fire_glow(at, 2.2, 0.3, 0.6)
	for i in 3: _flame_puff(at + Vector3(randf_range(-0.3, 0.3), randf_range(-0.5, 0.3), randf_range(-0.3, 0.3)), Vector3(randf_range(-0.3, 0.3), 1.6, randf_range(-0.3, 0.3)), 0.5, 1.0, 0.45, false, 2.0)
	sfx.play("hit", -7.0, 0.8)
	_burn_damage(e, BASE_DMG * FLAME_HIT, dir)

# 火造成的傷害（當下那一下和之後每一跳都走這裡）；回傳有沒有燒死
func _burn_damage(e: Dictionary, base: float, dir: Vector3) -> bool:
	var dmg: float = _amp(e, base)
	e.hp = (e.hp as float) - dmg
	e.flash = 0.06
	_sk_number((e.pos as Vector3) + Vector3(randf_range(-0.2, 0.2), 2.0 * (e.mul as float), 0), dmg)
	if e.hp > 0.0: return false
	_sk_kill(e, dir, 0.9)
	# 燒完冒一縷煙
	for i in 3: _flame_puff((e.pos as Vector3) + Vector3(0, 0.8, 0), Vector3(randf_range(-0.3, 0.3), 1.2, randf_range(-0.3, 0.3)), 0.8, 1.7, 0.9, true, 1.3)
	return true

# 著火中的敵人每格更新：身上冒火、時間到扣一次血。回傳 true 表示燒死了
func _burn_update(e: Dictionary, dt: float) -> bool:
	e.burn -= dt
	e.burn_fx -= dt
	var m: float = e.mul
	if e.burn_fx <= 0.0:
		e.burn_fx = 0.05
		var p: Vector3 = (e.pos as Vector3) + Vector3(randf_range(-0.3, 0.3), randf_range(0.5, 1.7), randf_range(-0.3, 0.3)) * m
		_flame_puff(p, Vector3(randf_range(-0.15, 0.15), randf_range(0.9, 1.6), randf_range(-0.15, 0.15)), 0.55 * m, 0.95 * m, randf_range(0.34, 0.5), false, 1.7)
		if randf() < 0.25: _fire_glow(p + Vector3(0, 0.3, 0), 1.6 * m, 0.3, 0.3)
	e.burn_tick -= dt
	if e.burn_tick <= 0.0:
		e.burn_tick += FLAME_TICK
		var dir: Vector3 = (e.pos as Vector3) - hero.position
		dir.y = 0
		dir = dir.normalized() if dir.length() > 0.05 else Vector3.FORWARD
		if _burn_damage(e, BASE_DMG * FLAME_TICK_DMG, dir): return true
	if e.burn <= 0.0:
		e.burn = 0.0
		for i in 2: _flame_puff((e.pos as Vector3) + Vector3(0, 1.4 * m, 0), Vector3(randf_range(-0.2, 0.2), 1.0, randf_range(-0.2, 0.2)), 0.6, 1.3, 0.8, true, 1.3)
	return false

# ================= 技能：金鐘罩（護體、反震） =================
# 第一個防禦型技能：主角運氣，身上罩一口金色的鐘，期間不受傷；敵人的拳頭打在罩子上會被反震——受傷、踉蹌、被震退。
# 罩子開著的時候主角照樣可以放別的技能。測試場的敵人平常不出拳，按「走動」之後走到面前的敵人才會出拳。
# 動作借用上勾拳前段的下蹲（第 5～9.5 格）當「氣沉丹田」，罩子在蹲到最低時撐開。
const GUARD_COL := Color(1.0, 0.8, 0.25)
var GUARD_CHARGE := 0.35
var shield_t := 0.0
var shield: MeshInstance3D = null
var shield_mat: ShaderMaterial = null
var bell_mesh: ArrayMesh = null
var blocked := 0               # 罩子擋下幾拳
var hurts := 0                 # 沒開罩子時主角被打中幾拳

# 鐘的形狀：下面寬、往上收、頂端圓（車削出來的，法線平滑，才有邊緣亮、正面透的球殼感）
func _bell_mesh() -> ArrayMesh:
	if bell_mesh != null: return bell_mesh
	var prof := [[1.3, 0.0], [1.22, 0.12], [1.12, 0.5], [1.05, 1.1], [0.98, 1.7], [0.8, 2.2], [0.5, 2.52], [0.2, 2.66], [0.0, 2.7]]     # [半徑, 高度]
	var seg := 36
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in prof.size():
		for k in seg + 1:
			var a := TAU * k / seg
			st.set_uv(Vector2(float(k) / seg, float(j) / (prof.size() - 1)))
			st.add_vertex(Vector3(cos(a) * prof[j][0], prof[j][1], sin(a) * prof[j][0]))
	for j in prof.size() - 1:
		for k in seg:
			var i0 := j * (seg + 1) + k
			var i1 := i0 + 1
			var i2 := i0 + seg + 1
			var i3 := i2 + 1
			for idx in [i0, i2, i1, i1, i2, i3]: st.add_index(idx)
	st.generate_normals()
	bell_mesh = st.commit()
	return bell_mesh

func _cast_guard() -> void:
	_show_skill("guard")
	if cast != null: return
	cast = {"skill": "guard", "t": 0.0, "done": false, "total": GUARD_CHARGE + 0.45}
	anim.play("upper", 0.1)
	anim.seek(5.0 / 30.0, true)
	anim.speed_scale = (9.5 - 5.0) / 30.0 / GUARD_CHARGE
	sfx.play("whoosh", -6.0, 0.6)
	# 蓄力：金光從四周往身上收、身上泛金
	var at := _chest()
	for i in 14:
		var d := Vector3(randf_range(-1, 1), randf_range(-0.2, 0.9), randf_range(-1, 1)).normalized()
		var start := at + d * randf_range(1.6, 2.6)
		var stn := MeshInstance3D.new()
		var bm := _box(Vector3(0.05, 0.05, 1.0))
		stn.mesh = bm
		var m2 := _add_mat(Color(1.0, 0.85, 0.4, 0.0))
		stn.material_override = m2
		stn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(stn)
		stn.look_at_from_position(start, at, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
		stn.scale = Vector3(1, 1, randf_range(0.4, 0.8))
		var delay := randf_range(0.0, GUARD_CHARGE * 0.6)
		var fly := GUARD_CHARGE * 0.38
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(stn, "position", at, fly).set_delay(delay).set_ease(Tween.EASE_IN)
		t2.tween_property(m2, "albedo_color:a", 0.9, fly * 0.4).set_delay(delay)
		t2.tween_property(stn, "scale", Vector3(1, 1, 0.1), fly).set_delay(delay)
		t2.chain().tween_callback(stn.queue_free)
	hero_glow.albedo_color = Color(1.0, 0.8, 0.25, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.5, GUARD_CHARGE).set_ease(Tween.EASE_IN)

func _guard_cast_update(dt: float, real: float) -> void:
	cast.t += dt
	var t: float = cast.t
	if t < GUARD_CHARGE:
		anim.speed_scale = (9.5 - 5.0) / 30.0 / GUARD_CHARGE
		zoom = minf(2.0, zoom + real * 20.0)
	elif not cast.done:
		cast.done = true
		_guard_on()
		anim.play("idle", 0.3)
		anim.speed_scale = HeroRig.IDLE_SPEED
	if t >= (cast.total as float): cast = null

# 爆發：罩子撐開
func _guard_on() -> void:
	_fx_meshes()
	_sprite_fx("gold_pillar", Vector3(hero.position.x, 2.0, hero.position.z), 4.0, 0.55, Color(1, 1, 1, 0.7), false, 1.0)
	shield_t = val.g_time
	blocked = 0
	if shield == null or not is_instance_valid(shield):
		var f := _fx_shader_piece(_bell_mesh(), "fx_shell", GUARD_COL)
		shield = f[0]
		shield_mat = f[1]
	shield.position = Vector3(hero.position.x, 0, hero.position.z)
	shield.scale = Vector3.ONE * 0.3
	shield_mat.set_shader_parameter("alpha", 1.0)
	create_tween().tween_property(shield, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	hero_glow.albedo_color = Color(1.0, 0.8, 0.25, 0.8)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.22, 0.4)
	hitstop = 0.05
	shake = 0.35
	zoom = 3.5
	sfx.play("boom", 0.0, 1.35)
	sfx.play("crit", -3.0, 1.5)
	# 撐開的瞬間：一團金光、一圈往外擴又淡掉的鐘形光殼
	var g := _fx_shader_piece(fx_quad, "fx_glow", GUARD_COL)
	var gl: MeshInstance3D = g[0]
	var glm: ShaderMaterial = g[1]
	gl.global_position = _chest()
	gl.scale = Vector3.ONE * 1.2
	var tg := create_tween()
	tg.set_parallel(true)
	tg.tween_property(gl, "scale", Vector3.ONE * 5.0, 0.24).set_ease(Tween.EASE_OUT)
	tg.tween_method(func(v: float): glm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.3)
	tg.chain().tween_callback(gl.queue_free)
	_guard_ripple(1.0, 1.9, 0.4, 0.8)

# 一圈從罩子往外擴、邊擴邊淡的鐘形光殼（撐開、被打到、消失時都用）
func _guard_ripple(s0: float, s1: float, life: float, strength: float) -> void:
	var f := _fx_shader_piece(_bell_mesh(), "fx_shell", GUARD_COL)
	var mi: MeshInstance3D = f[0]
	var m: ShaderMaterial = f[1]
	mi.position = Vector3(hero.position.x, 0, hero.position.z)
	mi.scale = Vector3.ONE * s0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(s1, s0 + (s1 - s0) * 0.5, s1), life).set_ease(Tween.EASE_OUT)

	var step := func(v: float) -> void:
		m.set_shader_parameter("alpha", v)
		if is_instance_valid(mi): mi.position = Vector3(hero.position.x, 0, hero.position.z)
	tw.tween_method(step, strength, 0.0, life)
	tw.chain().tween_callback(mi.queue_free)

# 罩子持續期間：敵人擋在罩子外面，漣漪也跟著主角走（金鐘罩要跟著主角移動）
const GUARD_R := 1.3            # 鐘形罩子最外圈的半徑（_bell_mesh 的底部）
func _guard_reach(e: Dictionary) -> float:
	if shield_t <= 0.0 or shield == null: return 0.0
	return GUARD_R * (shield as Node3D).scale.x + float(e.get("r", 0.35 * float(e.get("mul", 1.0))))

# 已經在罩子裡面的敵人（罩子剛撐開時貼在身邊的）往外推到罩子邊緣，很快但不是瞬移
func _guard_keep(e: Dictionary, dt: float) -> void:
	var need := _guard_reach(e)
	if need <= 0.0: return
	var off: Vector3 = (e.pos as Vector3) - hero.position
	off.y = 0
	var d := off.length()
	if d >= need: return
	var dir := off / d if d > 0.01 else Vector3.FORWARD
	var p: Vector3 = e.pos
	var to := Vector3(hero.position.x, p.y, hero.position.z) + dir * need
	e.pos = p.move_toward(to, dt * 14.0)

# 遊戲裡施放技能不集氣（使用者要求）：把各技能的蓄力時間縮到一瞬間，動作直接出手
func _sk_no_charge() -> void:
	PIERCE_CHARGE_TIME = 0.05
	FLURRY_CHARGE = 0.04
	ROAR_CHARGE = 0.05
	CHAIN_CHARGE = 0.05
	FLAME_CHARGE = 0.05
	GUARD_CHARGE = 0.05
	CLONE_CHARGE = 0.05
	ULT_CHARGE = 0.08

# 罩子持續期間：慢慢轉、微微脈動；快結束時閃爍；時間到就散掉
func _guard_update(dt: float) -> void:
	if shield_t <= 0.0: return
	shield_t -= dt
	if shield == null or not is_instance_valid(shield): return
	# 罩子罩在主角身上，主角衝刺、轉位時一起走（使用者要求）
	shield.position = Vector3(hero.position.x, 0, hero.position.z)
	shield.rotation.y += dt * 0.8
	var a := 0.36 + 0.07 * sin(time * 5.0)
	if shield_t < 0.7: a *= 0.45 + 0.55 * absf(sin(time * 16.0))
	shield_mat.set_shader_parameter("alpha", a)
	if shield_t <= 0.0:
		shield_t = 0.0
		var old := shield
		var om := shield_mat
		shield = null
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(old, "scale", Vector3.ONE * 1.25, 0.3).set_ease(Tween.EASE_OUT)
		var step := func(v: float) -> void:
			om.set_shader_parameter("alpha", v)
			if is_instance_valid(old): old.position = Vector3(hero.position.x, 0, hero.position.z)
		tw.tween_method(step, a, 0.0, 0.3)
		tw.chain().tween_callback(old.queue_free)
		create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.3)
		sfx.play("whoosh", -8.0, 0.7)

# 敵人的拳頭打到了：有罩子就反震，沒有就是主角挨打
func _enemy_punch_lands(e: Dictionary) -> void:
	var dir: Vector3 = (e.pos as Vector3) - hero.position
	dir.y = 0
	if dir.length() > 2.2: return
	dir = dir.normalized() if dir.length() > 0.05 else Vector3.FORWARD
	if shield_t <= 0.0:
		hurts += 1
		hero_glow.albedo_color = Color(1.0, 0.15, 0.1, 0.6)
		create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.25)
		shake = maxf(shake, 0.2)
		shake_dir = Vector2(-dir.x, -dir.z)
		sfx.play("hurt", -2.0)
		return
	blocked += 1
	# 拳頭碰到罩子的那一點：金光、火星，整口鐘震出一圈漣漪
	var at := Vector3(hero.position.x, 1.3, hero.position.z) + dir * 1.05
	_hit_fx(at, dir, 1.0, Color(1.0, 0.85, 0.35))
	_ring3d(at, dir, 0.3, 1.8, 0.3, Color(1.0, 0.8, 0.3))
	var g := _fx_shader_piece(fx_quad, "fx_glow", GUARD_COL)
	var gl: MeshInstance3D = g[0]
	var glm: ShaderMaterial = g[1]
	gl.global_position = at
	gl.scale = Vector3.ONE * 0.8
	var tg := create_tween()
	tg.set_parallel(true)
	tg.tween_property(gl, "scale", Vector3.ONE * 2.6, 0.18).set_ease(Tween.EASE_OUT)
	tg.tween_method(func(v: float): glm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.24)
	tg.chain().tween_callback(gl.queue_free)
	_guard_ripple(1.0, 1.35, 0.3, 0.7)
	shake = maxf(shake, 0.26)
	shake_dir = Vector2(dir.x, dir.z)
	sfx.play("crit", -2.0, 1.7)
	sfx.play("heavy", -5.0, 1.3)
	_strike(e, dir, BASE_DMG * (val.g_ref as float))
	e.stun = maxf(e.stun, 0.7)
	if not e.dead and (val.g_knock as float) > 0.0:
		e.push = {"t": 0.0, "from": e.pos, "to": (e.pos as Vector3) + dir * (val.g_knock as float)}

# ================= 技能：分身（殘影助拳） =================
# 主角分出幾個半透明的殘影站在身旁，持續幾秒，跟真身一樣各自衝向離自己最近的敵人去打（打擊感、噴血照常，傷害是一拳的幾成）。
# 第一個「召喚」型：自己不多出一招，而是多了幾個幫手——主角不走位，分身等於把打得到的範圍往兩旁撐開。
# 殘影就是另外建的主角模型，全身換成半透明的單色材質（`fx_ghost`）；第一次施放時才建，之後藏起來重複用。
const CLONE_COL := Color(0.62, 0.42, 1.0)
var CLONE_CHARGE := 0.3
const CLONE_DIST := 1.5            # 分身站在離主角多遠
const CLONE_RING := 3.5            # 分身跟主角一樣只在攻擊圈裡活動（跟遊戲的黃圈同半徑）
const CLONE_MOVES := ["jab", "cross", "hook", "jab", "upper"]
var clones: Array = []
var clone_t := 0.0
var clone_mat: ShaderMaterial = null

func _cast_clone() -> void:
	_show_skill("clone")
	if cast != null: return
	last_hits = 0
	last_kills = 0
	cast = {"skill": "clone", "t": 0.0, "done": false, "total": CLONE_CHARGE + 0.4}
	anim.play("upper", 0.1)
	anim.seek(5.0 / 30.0, true)
	anim.speed_scale = (9.5 - 5.0) / 30.0 / CLONE_CHARGE
	sfx.play("whoosh", -6.0, 0.8)
	hero_glow.albedo_color = Color(0.62, 0.42, 1.0, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.6, CLONE_CHARGE).set_ease(Tween.EASE_IN)

func _clone_cast_update(dt: float, real: float) -> void:
	cast.t += dt
	if (cast.t as float) < CLONE_CHARGE:
		anim.speed_scale = (9.5 - 5.0) / 30.0 / CLONE_CHARGE
		zoom = minf(2.0, zoom + real * 20.0)
	elif not cast.done:
		cast.done = true
		_clone_on()
		anim.play("idle", 0.3)
		anim.speed_scale = HeroRig.IDLE_SPEED
	if (cast.t as float) >= (cast.total as float): cast = null

# 爆發：殘影從主角身上分出去
func _clone_on() -> void:
	_fx_meshes()
	var n := int(val.cl_n)
	_clone_prepare(n)
	clone_t = val.cl_time
	_clone_place(n)


func _clone_prepare(n: int) -> void:
	if clone_mat == null:
		clone_mat = ShaderMaterial.new()
		clone_mat.shader = load("res://shaders/fx_ghost.gdshader")
		clone_mat.set_shader_parameter("color", CLONE_COL)
	while clones.size() < n:
		var h := HeroRig.build()
		var node: Node3D = h.node
		add_child(node)
		for m in node.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).material_override = clone_mat
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		clones.append({"node": node, "anim": h.anim, "act": null, "i": clones.size(), "home": Vector3.ZERO, "pos": Vector3.ZERO, "yaw": 0.0, "on": false})

func _clone_place(n: int) -> void:
	clone_mat.set_shader_parameter("alpha", 1.0)
	var base := Vector3(hero.position.x, 0, hero.position.z)
	for i in clones.size():
		var c: Dictionary = clones[i]
		var node: Node3D = c.node
		c.on = i < n
		node.visible = c.on
		if not c.on: continue
		# 兩個＝左右各一；其他數量就平均圍在身旁
		var a := hero_yaw + PI * 0.5 + TAU * i / float(n)
		c.home = base + Vector3(sin(a), 0, cos(a)) * CLONE_DIST
		c.pos = c.home
		c.yaw = hero_yaw
		c.act = null
		node.position = base
		node.rotation.y = hero_yaw
		(c.anim as AnimationPlayer).play("idle")
		(c.anim as AnimationPlayer).speed_scale = HeroRig.IDLE_SPEED
		create_tween().tween_property(node, "position", c.home, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		# 分出去的路上留下一個個角色的殘影（使用者要求：啟動跟收回的特效用角色的殘影表現）
		for k in 2: _after(0.03 + k * 0.08).timeout.connect(_afterimage.bind(node, 0.75 - k * 0.15, 0.36))
		_sprite_fx("purple_smoke", c.home + Vector3(0, 1.1, 0), 2.6, 0.45, Color.WHITE, false, 1.2)
	_afterimage(hero, 0.8, 0.45)
	_sprite_fx("purple_vortex", base + Vector3(0, 1.0, 0), 3.0, 0.5, Color.WHITE, false, 1.1)
	hero_glow.albedo_color.a = 0.85
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.45)
	hitstop = 0.04
	shake = 0.3
	zoom = 3.5
	sfx.play("boom", -2.0, 1.5)
	sfx.play("whoosh_kick", -2.0, 1.3)

# 角色的殘影：把某個角色「當下的姿勢」定格成一個半透明的影子留在原地，很快淡掉。
# 做法是把蒙皮後的網格烘成靜態網格（`bake_mesh_from_current_skeleton_pose`），所以姿勢跟那一瞬間一模一樣
func _afterimage(src: Node3D, a0 := 0.7, life := 0.34, col := CLONE_COL) -> void:
	if not is_instance_valid(src) or not src.visible: return
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fx_ghost.gdshader")
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("alpha", a0)
	var holder := Node3D.new()
	fx_root.add_child(holder)
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var baked: ArrayMesh = (mi as MeshInstance3D).bake_mesh_from_current_skeleton_pose()
		if baked == null: continue
		var g := MeshInstance3D.new()
		g.mesh = baked
		g.material_override = m
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(g)
		g.global_transform = (mi as MeshInstance3D).global_transform
	var tw := create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("alpha", v), a0, 0.0, life)
	tw.tween_callback(holder.queue_free)

func _clone_update(dt: float) -> void:
	if clone_t <= 0.0: return
	clone_t -= dt
	# 快結束時閃爍
	if clone_t < 0.6 and clone_t > 0.0: clone_mat.set_shader_parameter("alpha", 0.4 + 0.6 * absf(sin(time * 16.0)))
	for c in clones:
		if not c.on: continue
		var node: Node3D = c.node
		var ca: AnimationPlayer = c.anim
		if clone_t <= 0.0:
			# 時間到：殘影收回主角身上、淡掉
			c.on = false
			c.act = null
			for k in 2: _after(k * 0.08).timeout.connect(_afterimage.bind(node, 0.75 - k * 0.15, 0.36))
			_sprite_fx("purple_smoke", node.position + Vector3(0, 1.1, 0), 2.2, 0.4, Color.WHITE, false, 1.1)
			var tw := create_tween()
			tw.tween_property(node, "position", Vector3(hero.position.x, 0, hero.position.z), 0.18).set_ease(Tween.EASE_IN)
			tw.tween_callback(func(): node.visible = false)
			continue
		var base := Vector3(hero.position.x, 0, hero.position.z)
		if c.act == null:
			# 跟真身一樣：找離自己最近的敵人（只看攻擊圈裡的），別的分身已經在打的先跳過，沒別人可打才一起打
			var tg = null
			var best := 1000000000.0
			var busy = null
			var busy_d := 1000000000.0
			for e in enemies:
				if e.dead: continue
				if (e.pos as Vector3).distance_to(base) > CLONE_RING + 0.3: continue
				var d: float = (e.pos as Vector3).distance_to(c.pos)
				var taken := false
				for o in clones:
					if o != c and o.on and o.act != null and o.act.target == e: taken = true
				if taken:
					if d < busy_d:
						busy_d = d
						busy = e
				elif d < best:
					best = d
					tg = e
			if tg == null: tg = busy
			if tg == null:
				if ca.current_animation != "idle":
					ca.play("idle", 0.2)
					ca.speed_scale = HeroRig.IDLE_SPEED
				continue
			var move: String = CLONE_MOVES[int(c.i) % CLONE_MOVES.size()]
			var tm := HeroRig.move_time(move)
			c.act = {"move": move, "t": 0.0, "hit_at": tm[0], "total": tm[1], "done": false, "target": tg}
			ca.play(move, 0.06)
			ca.seek(HeroRig.MOVES[move][4] / 30.0, true)
			ca.speed_scale = HeroRig.WIND_SPEED
		if c.act != null:
			var act: Dictionary = c.act
			var e = act.target
			# 蓄力期間衝到目標面前（跟遊戲裡主角的衝刺一樣，不出攻擊圈）
			if not act.done and e != null and is_instance_valid(e.node):
				var to: Vector3 = (e.pos as Vector3) - (c.pos as Vector3)
				to.y = 0
				var d := maxf(0.001, to.length())
				c.yaw = atan2(to.x, to.z)
				node.rotation.y = c.yaw
				var goal: Vector3 = (e.pos as Vector3) - to / d * (0.5 * (e.mul as float) + 0.42 + 0.15)
				var off := goal - base
				off.y = 0
				var lim := CLONE_RING - 0.35 - 0.15
				if off.length() > lim: goal = base + off * (lim / off.length())
				var left := maxf(dt, (act.hit_at as float) - (act.t as float))
				var mv: Vector3 = goal - (c.pos as Vector3)
				mv.y = 0
				c.pos = (c.pos as Vector3) + mv * minf(1.0, dt / left)
				node.position = c.pos
			act.t += dt
			if not act.done and (act.t as float) >= (act.hit_at as float):
				act.done = true
				ca.speed_scale = HeroRig.RECOVER_SPEED
				if e != null and not e.dead and is_instance_valid(e.node):
					var dir: Vector3 = (e.pos as Vector3) - (c.pos as Vector3)
					dir.y = 0
					if dir.length() <= 2.4:
						dir = dir.normalized() if dir.length() > 0.05 else Vector3.FORWARD
						last_hits += 1
						var dmg: float = BASE_DMG * (val.cl_dmg as float)
						if dmg >= BASE_DMG:
							_hit_fx((e.pos as Vector3) + Vector3(0, 1.25, 0), dir, 1.1, CLONE_COL)
							sfx.play("hit", -3.0)
						_strike(e, dir, dmg, CLONE_COL)
						shake_dir = Vector2(dir.x, dir.z)
			if (act.t as float) >= (act.total as float):
				c.act = null
				c.i = int(c.i) + 1
	if clone_t <= 0.0:
		clone_t = 0.0
		sfx.play("whoosh", -8.0, 1.2)

# ================= 技能：天降掌（從天而降的巨掌） =================
# 使用者指定：從天而降的手掌。主角舉掌向天，一隻半透明的金色巨掌在敵人最密的地方上空成形，拍下來——
# 範圍內的敵人受重傷、被壓扁一下、往外擊飛。是目前傷害最高、範圍最集中的大招，也是唯一能打到遠處一群的招。
# 巨掌是一張平面的手掌圖，手指朝主角面對的方向。
# 動作借用上勾拳往上衝的那段（第 9.5→14.5 格）當「舉掌向天」，舉著停到巨掌拍下去才收。
const PALM_COL := Color(1.0, 0.82, 0.3)
const PALM_CAST := 6.5             # 主角多遠以內的敵人群可以當落點
const PALM_FORM := 0.5             # 巨掌在天上成形的時間
const PALM_FALL := 0.2             # 拍下來花的時間
const PALM_SKY := 9.0              # 成形的高度
const PALM_STAY := 0.22            # 拍到底壓著多久才散掉

# 巨掌是一張平面的手掌圖（使用者選的：立體拼出來的手試過兩版都說醜，最後說「用平面的圖就好」）。
# 圖由 tools/palm_texture.py 產生（assets/fx/palm.png：手指朝上的手掌剪影，有輪廓亮邊、指節與掌紋），
# 貼在一片水平的面上，手指朝主角面對的方向。回傳的節點：+Z 是指尖的方向。
func _palm_node(mat: ShaderMaterial) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.5, 2.5)
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 面朝上；圖的上方（指尖）對到 +Z
	mi.rotation = Vector3(-PI * 0.5, PI, 0)
	root.add_child(mi)
	return root

func _cast_palm() -> void:
	_show_skill("palm")
	if cast != null: return
	last_hits = 0
	last_kills = 0
	var r: float = val.pm_r
	var base := Vector3(hero.position.x, 0, hero.position.z)
	# 落點：敵人最密的地方（以某個敵人為中心、範圍內人數最多的；一樣多就挑近的）
	var spot := base + Vector3(sin(hero_yaw), 0, cos(hero_yaw)) * 2.5
	var best_n := 0
	var best_d := 1000000000.0
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var d0: float = (e.pos as Vector3).distance_to(base)
		if d0 > PALM_CAST: continue
		var n := 0
		for o in enemies:
			if not o.dead and (o.pos as Vector3).distance_to(e.pos) <= r: n += 1
		if n > best_n or (n == best_n and d0 < best_d):
			best_n = n
			best_d = d0
			spot = Vector3((e.pos as Vector3).x, 0, (e.pos as Vector3).z)
	var to := spot - base
	if to.length() > 0.2: hero_yaw = atan2(to.x, to.z)
	hero.rotation.y = hero_yaw
	cast = {"skill": "palm", "t": 0.0, "done": false, "spot": spot, "total": PALM_FORM + PALM_FALL + 0.9}
	anim.play("upper", 0.08)
	anim.seek(9.5 / 30.0, true)
	anim.speed_scale = (14.5 - 9.5) / 30.0 / 0.22
	sfx.play("whoosh", -5.0, 0.6)
	hero_glow.albedo_color = Color(1.0, 0.82, 0.3, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.55, PALM_FORM).set_ease(Tween.EASE_IN)
	_fx_meshes()
	# 巨掌在天上成形：從淡到實、從小到大，然後拍下來
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fx_palm.gdshader")
	mat.set_shader_parameter("tex", load("res://assets/fx/palm.png"))
	mat.set_shader_parameter("color", PALM_COL)
	mat.set_shader_parameter("alpha", 0.0)
	var palm := _palm_node(mat)
	fx_root.add_child(palm)
	palm.position = spot + Vector3(0, PALM_SKY, 0)
	palm.rotation = Vector3(-0.3, hero_yaw, 0)           # 成形時指尖微微上翹，拍下去才放平
	palm.scale = Vector3.ONE * r * 0.75
	cast["palm"] = palm
	cast["mat"] = mat
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float): mat.set_shader_parameter("alpha", v), 0.0, 1.0, PALM_FORM)
	tw.tween_property(palm, "scale", Vector3.ONE * r * 1.12, PALM_FORM).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(palm, "position:y", 0.55, PALM_FALL).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(palm, "rotation:x", 0.0, PALM_FALL)
	# 巨掌的影子：成形時淡淡一片，越接近地面越深（也是告訴玩家會拍在哪裡）
	var sh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.02
	cm.radial_segments = 40
	sh.mesh = cm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0, 0, 0, 0.0)
	sh.material_override = sm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sh.position = spot + Vector3(0, 0.03, 0)
	sh.scale = Vector3(r * 0.9, 1, r * 0.9)
	fx_root.add_child(sh)
	var ts := create_tween()
	ts.tween_property(sm, "albedo_color:a", 0.16, PALM_FORM)
	ts.tween_property(sm, "albedo_color:a", 0.42, PALM_FALL)
	ts.tween_property(sm, "albedo_color:a", 0.0, 0.3)
	ts.tween_callback(sh.queue_free)
	# 天上聚光
	var g := _fx_shader_piece(fx_quad, "fx_glow", PALM_COL)
	var gl: MeshInstance3D = g[0]
	var glm: ShaderMaterial = g[1]
	gl.position = spot + Vector3(0, PALM_SKY, 0)
	gl.scale = Vector3.ONE * r * 1.2
	var tg := create_tween()
	tg.set_parallel(true)
	tg.tween_property(gl, "scale", Vector3.ONE * r * 3.2, PALM_FORM)
	tg.tween_method(func(v: float): glm.set_shader_parameter("alpha", v), 0.0, 0.55, PALM_FORM)
	tg.chain().tween_method(func(v: float): glm.set_shader_parameter("alpha", v), 0.55, 0.0, 0.25)
	tg.chain().tween_callback(gl.queue_free)

func _palm_update(dt: float, real: float) -> void:
	cast.t += dt
	var t: float = cast.t
	var hit_t := PALM_FORM + PALM_FALL
	if t < 0.22: anim.speed_scale = (14.5 - 9.5) / 30.0 / 0.22
	elif t < hit_t + 0.2: anim.speed_scale = 0.02          # 舉著掌，等巨掌拍下去
	else: anim.speed_scale = HeroRig.RECOVER_SPEED
	if t < hit_t: zoom = minf(2.2, zoom + real * 16.0)
	if not cast.done and t >= hit_t:
		cast.done = true
		_palm_hit()
	if t >= (cast.total as float):
		cast = null
		anim.play("idle", 0.25)
		anim.speed_scale = HeroRig.IDLE_SPEED

# 拍到地上
func _palm_hit() -> void:
	var spot: Vector3 = cast.spot
	var r: float = val.pm_r
	_sprite_fx("gold_spark", Vector3(spot.x, 1.2, spot.z), r * 2.2, 0.7, Color.WHITE, false, 1.4)
	_sprite_fx("light_column", Vector3(spot.x, 2.2, spot.z), 4.4, 0.5, Color.WHITE, false, 1.2)
	var palm: Node3D = cast.palm
	var mat: ShaderMaterial = cast.mat
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.5)
	hitstop = 0.14
	shake = 0.85
	shake_dir = Vector2(0.3, 1.0).normalized()
	zoom = 6.0
	slow_t = 0.4
	sfx.play("boom", 3.0, 0.7)
	sfx.play("boom", 0.0, 1.0)
	sfx.play("crit", 0.0, 0.8)
	# 巨掌壓著一下，然後往上散掉
	var tp := create_tween()
	tp.tween_interval(PALM_STAY)
	tp.tween_method(func(v: float): mat.set_shader_parameter("alpha", v), 1.0, 0.0, 0.35)
	tp.parallel().tween_property(palm, "position:y", 1.6, 0.35).set_ease(Tween.EASE_OUT)
	tp.parallel().tween_property(palm, "scale", palm.scale * 1.12, 0.35)
	tp.tween_callback(palm.queue_free)
	# 落點的金光
	var g := _fx_shader_piece(fx_quad, "fx_glow", PALM_COL)
	var gl: MeshInstance3D = g[0]
	var glm: ShaderMaterial = g[1]
	gl.position = spot + Vector3(0, 0.8, 0)
	gl.scale = Vector3.ONE * r * 1.6
	var tg := create_tween()
	tg.set_parallel(true)
	tg.tween_property(gl, "scale", Vector3.ONE * r * 4.2, 0.26).set_ease(Tween.EASE_OUT)
	tg.tween_method(func(v: float): glm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.34)
	tg.chain().tween_callback(gl.queue_free)
	# 一圈貼著地面往外衝的氣浪（壓扁的球殼，邊擴邊淡）
	for k in 2:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 48
		sm.rings = 16
		var f := _fx_shader_piece(sm, "fx_shell", PALM_COL)
		var mi: MeshInstance3D = f[0]
		var m: ShaderMaterial = f[1]
		mi.position = spot + Vector3(0, 0.3, 0)
		mi.scale = Vector3(r * 0.6, 0.5, r * 0.6)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "scale", Vector3(r * 1.7, 0.9, r * 1.7), 0.42).set_delay(k * 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_method(func(v: float): m.set_shader_parameter("alpha", v), [1.0, 0.6][k], 0.0, 0.42).set_delay(k * 0.07)
		tw.chain().tween_callback(mi.queue_free)
	# 揚起的塵土：一圈往外翻的煙
	for i in 20:
		var a := TAU * i / 20.0 + randf_range(-0.12, 0.12)
		var d := Vector3(cos(a), 0, sin(a))
		_sprite_fx("dust", spot + d * r * randf_range(0.55, 0.95) + Vector3(0, 0.8, 0), randf_range(1.6, 2.4), randf_range(0.6, 0.9), Color(0.85, 0.78, 0.6, 0.85), false)
	# 範圍裡的敵人：受傷、被壓扁一下、往外擊飛
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var off: Vector3 = (e.pos as Vector3) - spot
		off.y = 0
		if off.length() > r + 0.3 * (e.mul as float): continue
		last_hits += 1
		var dir := off.normalized() if off.length() > 0.1 else Vector3(sin(hero_yaw), 0, cos(hero_yaw))
		var dmg: float = BASE_DMG * (val.pm_dmg as float)
		_hit_fx((e.pos as Vector3) + Vector3(0, 1.2, 0), dir, 1.0, Color(1.0, 0.88, 0.45))
		_strike(e, dir, dmg, PALM_COL)
		e.stun = maxf(e.stun, 0.9)
		var node: Node3D = e.node
		var s0 := node.scale
		var tq := create_tween()
		tq.tween_property(node, "scale", Vector3(s0.x * 1.18, s0.y * 0.55, s0.z * 1.18), 0.05)
		tq.tween_property(node, "scale", s0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if (val.pm_knock as float) > 0.0:
			var far: float = (val.pm_knock as float) + (1.9 if e.dead else 0.0)
			e.push = {"t": 0.0, "from": e.pos, "to": (e.pos as Vector3) + dir * far}

# ================= 技能：瞬影千擊（大絕招） =================
# 使用者要「一招最厲害的」。全場一起收：畫面暗下來、時間停住（敵人全部定格），
# 主角化成一道道殘影，瞬間出現在範圍內每一個敵人面前各打一擊（這時還不結算），回到原位站定——
# 停一拍，時間恢復，所有被打過的敵人同時爆開、往外擊飛。
# 用的都是使用者認可過的表現：角色殘影（分身那招）、定格與慢動作、把敵人打飛。
# 主角瞬移的站位點一樣不超出攻擊圈；圈外的敵人從圈邊隔空斬過去（一道長的斬擊光）。
const ULT_COL := Color(0.72, 0.9, 1.0)
var ULT_CHARGE := 0.45
const ULT_STEP := 0.06             # 每打一個隔多久
const ULT_HOLD := 0.45             # 打完回到原位後停多久才爆開
const ULT_RING := 3.0              # 主角瞬移的站位點離中心最遠多少（攻擊圈內）
var time_stop := false
var dim: ColorRect = null
var ult_marks: Array = []

func _dim_rect() -> ColorRect:
	if dim != null: return dim
	var layer := CanvasLayer.new()
	layer.layer = 0                 # 在 3D 畫面上、介面底下
	add_child(layer)
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(0.02, 0.04, 0.1, 0.0)
	layer.add_child(dim)
	return dim

# 一道筆直的斬擊光（兩片交叉的發光片），很快淡掉
func _slash(a: Vector3, b: Vector3, width: float, life: float, col := ULT_COL) -> void:
	_sprite_fx("slash", (a + b) * 0.5, maxf(1.6, a.distance_to(b) * 0.9) + width, maxf(0.22, life), col, true, 1.3)

func _cast_ult() -> void:
	_show_skill("ult")
	if cast != null: return
	last_hits = 0
	last_kills = 0
	var base := Vector3(hero.position.x, 0, hero.position.z)
	# 目標：範圍內所有活著的敵人，照繞著主角的角度排，瞬移起來才是一圈掃過去而不是亂跳
	var list: Array = []
	for e in enemies:
		if e.dead: continue        # 這一格剛被打倒的交給 _update_bodies 處理
		var off: Vector3 = (e.pos as Vector3) - base
		if off.length() <= (val.u_r as float): list.append(e)
	list.sort_custom(func(x, y):
		var ax := atan2(((x.pos as Vector3) - base).x, ((x.pos as Vector3) - base).z)
		var ay := atan2(((y.pos as Vector3) - base).x, ((y.pos as Vector3) - base).z)
		return ax < ay)
	var n := list.size()
	cast = {"skill": "ult", "t": 0.0, "done": false, "list": list, "i": 0, "home": base, "yaw": hero_yaw, "back": false, "boom_t": ULT_CHARGE + n * ULT_STEP + ULT_STEP + ULT_HOLD, "total": ULT_CHARGE + n * ULT_STEP + ULT_STEP + ULT_HOLD + 1.0}
	anim.play("upper", 0.1)
	anim.seek(5.0 / 30.0, true)
	anim.speed_scale = (9.5 - 5.0) / 30.0 / ULT_CHARGE
	sfx.play("whoosh", -4.0, 0.5)
	hero_glow.albedo_color = Color(0.72, 0.9, 1.0, 0.0)
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.7, ULT_CHARGE).set_ease(Tween.EASE_IN)
	# 畫面暗下來、時間停住
	create_tween().tween_property(_dim_rect(), "color:a", 0.5, ULT_CHARGE)
	time_stop = true
	for e in enemies:
		if not e.dead: (e.anim as AnimationPlayer).speed_scale = 0.0

func _ult_update(dt: float, real: float) -> void:
	cast.t += dt
	var t: float = cast.t
	var list: Array = cast.list
	var base: Vector3 = cast.home
	if t < ULT_CHARGE:
		anim.speed_scale = (9.5 - 5.0) / 30.0 / ULT_CHARGE
		zoom = minf(2.0, zoom + real * 12.0)
		return
	# 瞬移連擊：時間到就閃到下一個敵人面前
	while (cast.i as int) < list.size() and t >= ULT_CHARGE + (cast.i as int) * ULT_STEP:
		var k: int = cast.i
		var e: Dictionary = list[k]
		cast.i = k + 1
		if not is_instance_valid(e.node) or e.dead: continue
		if k % 2 == 0: _afterimage(hero, 0.8, 0.55, ULT_COL)
		var off: Vector3 = (e.pos as Vector3) - base
		off.y = 0
		var d := maxf(0.001, off.length())
		var dir := off / d
		var stand := base + dir * minf(maxf(0.0, d - (0.5 * (e.mul as float) + 0.57)), ULT_RING)
		hero.position = stand
		hero_yaw = atan2(dir.x, dir.z)
		hero.rotation.y = hero_yaw
		var move: String = ["jab", "cross", "hook", "upper"][k % 4]
		anim.play(move, 0.0)
		anim.seek(HeroRig.MOVES[move][1] / 30.0, true)
		anim.speed_scale = 0.02
		# 一道斬擊光劃過目標（站位點到不了的就從圈邊隔空斬過去）
		var mid: Vector3 = (e.pos as Vector3) + Vector3(0, 1.2 * (e.mul as float), 0)
		var side := dir.cross(Vector3.UP).normalized() * (1.0 if k % 2 == 0 else -1.0)
		_slash(stand + Vector3(0, 1.2, 0) - side * 0.6, mid + dir * 0.9 + side * 0.7, 0.42, 0.3)
		# 記號：身上一點光，等爆開
		var g := _fx_shader_piece(fx_quad, "fx_glow", ULT_COL)
		var gl: MeshInstance3D = g[0]
		(g[1] as ShaderMaterial).set_shader_parameter("alpha", 0.9)
		gl.position = mid
		gl.scale = Vector3.ONE * 0.9
		create_tween().tween_property(gl, "scale", Vector3.ONE * 0.45, 0.2)
		ult_marks.append([e, gl, dir])
		gl.remove_meta("born")
		shake = maxf(shake, 0.14)
		shake_dir = Vector2(dir.x, dir.z)
		sfx.play("whoosh", -7.0, 1.2 + minf(1.0, k * 0.04))
		sfx.play("hit", -9.0, 1.6)
	# 打完：回到原位站定
	if not cast.back and (cast.i as int) >= list.size() and t >= ULT_CHARGE + list.size() * ULT_STEP + ULT_STEP:
		cast.back = true
		_afterimage(hero, 0.8, 0.55, ULT_COL)
		hero.position = base
		hero_yaw = cast.yaw
		hero.rotation.y = hero_yaw
		anim.play("idle", 0.0)
		anim.speed_scale = 0.3
		sfx.play("whoosh_kick", -4.0, 0.6)
	if not cast.done and t >= (cast.boom_t as float):
		cast.done = true
		_ult_boom()
	if t >= (cast.total as float):
		cast = null
		anim.play("idle", 0.25)
		anim.speed_scale = HeroRig.IDLE_SPEED

# 時間恢復：所有被打過的同時爆開
func _ult_boom() -> void:
	var base: Vector3 = cast.home
	time_stop = false
	# 暗幕瞬間變成一片白光再退掉
	var dr := _dim_rect()
	dr.color = Color(0.85, 0.95, 1.0, 0.55)
	var td := create_tween()
	td.tween_property(dr, "color:a", 0.0, 0.35)
	td.tween_callback(func(): dr.color = Color(0.02, 0.04, 0.1, 0.0))
	create_tween().tween_property(hero_glow, "albedo_color:a", 0.0, 0.6)
	anim.speed_scale = HeroRig.IDLE_SPEED
	_sprite_fx("blue_vortex", base + Vector3(0, 1.2, 0), 5.0, 0.6, Color.WHITE, false, 1.2)
	hitstop = 0.16
	shake = 1.0
	shake_dir = Vector2(0.4, 1.0).normalized()
	zoom = 6.5
	slow_t = 0.55
	sfx.play("boom", 4.0, 0.7)
	sfx.play("boom", 1.0, 1.1)
	sfx.play("crit", 1.0, 0.9)
	# 一圈從主角往外衝的氣浪
	for k in 2:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 48
		sm.rings = 16
		var f := _fx_shader_piece(sm, "fx_shell", ULT_COL)
		var mi: MeshInstance3D = f[0]
		var m: ShaderMaterial = f[1]
		mi.position = base + Vector3(0, 0.6, 0)
		mi.scale = Vector3(0.8, 0.6, 0.8)
		var r: float = val.u_r
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "scale", Vector3(r * 1.2, 1.2, r * 1.2), 0.5).set_delay(k * 0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_method(func(v: float): m.set_shader_parameter("alpha", v), [1.0, 0.6][k], 0.0, 0.5).set_delay(k * 0.08)
		tw.chain().tween_callback(mi.queue_free)
	for it in ult_marks:
		var e: Dictionary = it[0]
		var gl: MeshInstance3D = it[1]
		var dir: Vector3 = it[2]
		if is_instance_valid(gl): gl.queue_free()
		if e.dead or not is_instance_valid(e.node): continue
		last_hits += 1
		var at: Vector3 = (e.pos as Vector3) + Vector3(0, 1.25 * (e.mul as float), 0)
		_hit_fx(at, dir, 1.0, Color(0.8, 0.93, 1.0))
		_sprite_fx("big_boom", at, 1.9 * (e.mul as float), 0.45, Color(1, 1, 1, 0.85), false, 1.0)
		var g := _fx_shader_piece(fx_quad, "fx_glow", ULT_COL)
		var fl: MeshInstance3D = g[0]
		var flm: ShaderMaterial = g[1]
		fl.position = at
		fl.scale = Vector3.ONE * 1.0
		var tf := create_tween()
		tf.set_parallel(true)
		tf.tween_property(fl, "scale", Vector3.ONE * 3.6, 0.22).set_ease(Tween.EASE_OUT)
		tf.tween_method(func(v: float): flm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.3)
		tf.chain().tween_callback(fl.queue_free)
		_strike(e, dir, BASE_DMG * (val.u_dmg as float), ULT_COL)
		e.stun = maxf(e.stun, 1.0)
		if (val.u_knock as float) > 0.0:
			e.push = {"t": 0.0, "from": e.pos, "to": (e.pos as Vector3) + dir * ((val.u_knock as float) + (1.9 if e.dead else 0.0))}
	ult_marks.clear()

func _bowled(e: Dictionary, away: Vector3) -> void:
	if e.dead or not is_instance_valid(e.node): return
	last_hits += 1
	_strike(e, away, BASE_DMG)
	if not e.dead: e.push = {"t": 0.0, "from": e.pos, "to": (e.pos as Vector3) + away * 1.2}

# 震波的畫面：以圓心為中心的正圓。光環從最小的時候最亮，一路往外擴、一路變淡，擴到最大（技能的範圍）時剛好淡到看不見。
# （使用者要求：震波要從最小開始就慢慢變淡到最大。之前是先擴到最大、再停在那裡淡掉，看起來很突然；
#   也試過停留一秒多再淡、和到邊緣立刻消失，都不對。）所以也不再留邊界線。
func _wave_fx(center: Vector3, r: float) -> void:
	# 震波：貼地的立體圓環（程式畫的，形狀穩定；之前用素材的逐格光環，每格形狀不同，擴到最後變慢時看起來會抖）
	# 從最小、最亮開始，一路往外擴一路淡，擴到範圍邊緣剛好淡完；兩圈前後錯開
	for pass_i in 2:
		_ring3d(center + Vector3(0, 0.06 + pass_i * 0.02, 0), Vector3.UP, 0.3, r * 2.0 / 0.92, WAVE_TIME, Color(1.0, 0.75, 0.3), 0.0, pass_i * 0.09)
	# 繞著圓圈的煙塵：騎在震波前緣往外推、繞圈旋轉、微微揚起後散掉。
	# 每團的參數都在出生時決定一次（版本 107：之前角度平均、同時出現、半徑每格重抽亂數，看起來太規律還會抖），
	# 角度有疏有密、開始時間錯開、大小／高度／轉速／壽命／落後前緣的程度都不一樣
	var n := randi_range(14, 20)
	var base_spin := 0.8 if randf() < 0.5 else -0.8
	var a_cur := randf() * TAU
	for i in n:
		a_cur += TAU / n * randf_range(0.3, 1.7)        # 角度間隔不平均：有的擠在一起、有的空一段
		var a0 := a_cur
		var delay := randf_range(0.0, 0.3) * randf_range(0.4, 1.0)
		var life := WAVE_TIME * randf_range(0.85, 1.4)
		var lag := randf_range(0.82, 1.03)               # 有的跟在前緣，有的落後一點
		var rise := randf_range(0.2, 0.9)
		var spin := base_spin * randf_range(0.5, 1.4)
		var s0 := randf_range(0.7, 1.1)
		var s1 := randf_range(1.6, 2.6)
		var peak := randf_range(0.55, 0.85)
		var hb := randf_range(0.25, 0.5)
		var puff := _sprite_fx("dust", center + Vector3(0, hb, 0), 1.0, life, Color(0.82, 0.76, 0.64, 0.0), true, 1.25, "hold")
		if puff == null: continue
		var m: ShaderMaterial = puff.material_override
		puff.visible = false
		var step := func(v: float) -> void:
			puff.visible = true
			var rr := r * lag * (1.0 - pow(1.0 - v, 3.0))
			var ang := a0 + spin * v
			puff.position = center + Vector3(cos(ang) * rr, hb + v * rise, sin(ang) * rr)
			puff.scale = Vector3.ONE * lerpf(s0, s1, sqrt(v))
			m.set_shader_parameter("tint", Color(0.82, 0.76, 0.64, peak * sin(PI * minf(1.0, v * 1.1))))
		var tw := puff.create_tween()
		tw.tween_interval(delay)
		tw.tween_method(step, 0.0, 1.0, life)
		tw.tween_callback(puff.queue_free)

func _hit_fx(pos: Vector3, dir: Vector3, size: float, col := Color(1.0, 0.82, 0.3)) -> void:
	var lv := 0
	if size >= 2.0: lv = 3
	elif size >= 1.5: lv = 2
	elif size >= 1.0: lv = 1
	var gold := Color(1.0, 0.82, 0.3)
	var c := SPARK_COL
	if absf(col.r - gold.r) + absf(col.g - gold.g) + absf(col.b - gold.b) > 0.25: c = col
	_hit_burst(pos, dir, lv, c, 1.4)

func _add_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = c
	return m

func _sk_number(pos: Vector3, amount: float) -> void:
	if num_font == null: num_font = load("res://assets/fonts/NotoSansTC.ttf")
	var lb := Label3D.new()
	lb.text = str(snappedf(amount, 0.1)).trim_suffix(".0")
	lb.font = num_font
	lb.font_size = 64
	lb.pixel_size = 0.0105
	lb.outline_size = 14
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.shaded = false
	lb.position = pos
	fx_root.add_child(lb)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lb, "position", pos + Vector3(0, 1.5, 0), 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(lb, "modulate:a", 0.0, 0.25).set_delay(0.3)
	tw.tween_property(lb, "outline_modulate:a", 0.0, 0.25).set_delay(0.3)
	tw.chain().tween_callback(lb.queue_free)

# ---------------- 自動戰鬥 ----------------
# 攻擊範圍內的敵人（黃色圈以擂台中心為圓心；貼身的敵人就算在圈外也要反擊），依離主角的距離排序
func _show_skill(_which: String) -> void:
	pass


func _sk_init() -> void:
	hero_glow = _add_mat(Color(1.0, 0.72, 0.25, 0.0))
	for m in hero.find_children("*", "MeshInstance3D", true, false): (m as MeshInstance3D).material_overlay = hero_glow



func _sk_kill(e: Dictionary, dir: Vector3, far: float) -> void:
	e.dead = true
	e.life = 2.8
	e.burn = 0.0
	last_kills += 1
	for m in e.meshes: (m as MeshInstance3D).material_overlay = null
	EnemyRig.set_lying(e.rig, true)
	(e.node as Node3D).set_meta("down", true)
	(e.node as Node3D).rotation.y = atan2(-dir.x, -dir.z)
	var ea: AnimationPlayer = e.anim
	ea.speed_scale = 1.0
	ea.play("fall", 0.06, EnemyRig.FALL_SPEED)
	ea.seek(EnemyRig.FALL_ENTER / 30.0, true)
	if far > 0.0: e.push = {"t": 0.0, "from": e.pos, "to": (e.pos as Vector3) + dir * far}


func _sk_slide(e: Dictionary, dt: float) -> void:
	if e.push == null: return
	e.push.t += dt
	var k: float = 1.0 - pow(1.0 - minf(1.0, e.push.t / 0.4), 3.0)
	e.pos = (e.push.from as Vector3).lerp(e.push.to, k)
	if e.push.t >= 0.4: e.push = null



func _sk_status(e: Dictionary, dt: float) -> bool:
	_sk_slide(e, dt)
	if e.burn > 0.0 and _burn_update(e, dt): return true
	if e.frozen > 0.0:
		e.frozen -= dt
		(e.anim as AnimationPlayer).speed_scale = 0.0
		(e.node as Node3D).position = e.pos
		if e.ice != null and is_instance_valid(e.ice): (e.ice as Node3D).position = e.pos
		if e.frozen <= 0.0: _thaw(e)
		return true
	return false


func _sk_overlay(e: Dictionary) -> Material:
	if e.frozen > 0.0: return ice_mat
	if e.burn > 0.0: return burn_mat
	return null


func _sk_tick(dt: float, real: float) -> void:
	if cast != null and cast.skill == "flurry":
		_flurry_update(dt, real)
	elif cast != null and cast.skill == "roar":
		_roar_update(dt, real)
	elif cast != null and cast.skill == "chain":
		_chain_update(dt, real)
	elif cast != null and cast.skill == "flame":
		_flame_update(dt, real)
	elif cast != null and cast.skill == "guard":
		_guard_cast_update(dt, real)
	elif cast != null and cast.skill == "clone":
		_clone_cast_update(dt, real)
	elif cast != null and cast.skill == "palm":
		_palm_update(dt, real)
	elif cast != null and cast.skill == "ult":
		_ult_update(dt, real)
	elif cast != null:
		cast.t += dt
		anim.speed_scale = (cast.wind_speed as float) if not cast.done else HeroRig.RECOVER_SPEED
		if cast.skill == "pierce":
			# 穿透拳的動作分四段：蓄力（慢）→ 出拳（快）→ 手臂伸直停住（光柱在打）→ 收拳
			var t_thrust: float = PIERCE_CHARGE_TIME
			var t_out: float = t_thrust + (PIERCE_F_OUT - PIERCE_F_THRUST) / 30.0 / PIERCE_THRUST_SPEED
			if cast.t < t_thrust: anim.speed_scale = cast.wind_speed
			elif cast.t < t_out: anim.speed_scale = PIERCE_THRUST_SPEED
			elif cast.t < t_out + PIERCE_HOLD: anim.speed_scale = 0.02
			else: anim.speed_scale = HeroRig.RECOVER_SPEED
		# 蓄力的光球跟著後拉的那隻拳頭；蓄力期間鏡頭慢慢推近
		if not cast.done and cast.skill == "pierce":
			if orb != null and is_instance_valid(orb): (orb as Node3D).global_position = _fist(false)
			zoom = minf(2.6, zoom + real * 6.0 + real * 14.0)
		if not cast.done and cast.t >= cast.hit_at:
			cast.done = true
			if cast.skill == "pierce": _pierce()
			else: _quake()
		if cast.t >= cast.total:
			cast = null
			anim.play("idle", 0.25)
			anim.speed_scale = HeroRig.IDLE_SPEED
	_sk_world(dt)

# 不受主角定格影響、一直在進行的部分：罩子、分身、光球清理。
# 火花與尖刺（_spark_update）由遊戲／測試場在每格最後呼叫，定格時也照常播，才會跟閃光、衝擊波同時爆開
func _sk_world(dt: float) -> void:
	sk_clock += dt
	_glow_sweep()
	# 保險：技能已經結束但蓄力的光球還在（任何中途結束的情況），一律收掉
	if cast == null and orb != null: _orb_clear()
	_guard_update(dt)
	_clone_update(dt)

# 技能裡的延遲動作一律用這個：暫停時（升級選技能）計時也跟著停，不會在選單後面繼續打到人
func _after(sec: float) -> SceneTreeTimer:
	return get_tree().create_timer(sec, false)

# ---------------- 效能：共用網格、預先編譯 ----------------
# 衝擊波球殼共用一顆單位球（每次命中都新建網格的話，手機要重新上傳一次）
var shell_mesh: SphereMesh = null
func _shell_mesh() -> SphereMesh:
	if shell_mesh == null:
		shell_mesh = SphereMesh.new()
		shell_mesh.radius = 0.5
		shell_mesh.height = 1.0
		shell_mesh.radial_segments = 20
		shell_mesh.rings = 10
	return shell_mesh

# 同樣大小的方塊網格只建一次（技能每放一次都要幾十條光條，每條都新建網格很浪費）
var box_cache := {}
func _box(size: Vector3) -> BoxMesh:
	if not box_cache.has(size):
		var b := BoxMesh.new()
		b.size = size
		box_cache[size] = b
	return box_cache[size]


func _sk_materials() -> void:
	if burn_mat == null: burn_mat = _add_mat(Color(1.0, 0.32, 0.04, 0.3))
	if ice_mat == null:
		ice_mat = ShaderMaterial.new()
		ice_mat.shader = load("res://shaders/fx_ice.gdshader")
		crystal_mat = StandardMaterial3D.new()
		crystal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		crystal_mat.albedo_color = Color(0.42, 0.7, 0.95, 0.88)
		crystal_mat.roughness = 0.3
		crystal_mat.metallic_specular = 0.8
		crystal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		crystal_mat.emission_enabled = true
		crystal_mat.emission = Color(0.25, 0.55, 0.9)
		crystal_mat.emission_energy_multiplier = 0.18



func _sk_warmup() -> void:
	_fx_meshes()
	_sk_materials()
	var at := hero.position + Vector3(0, 1.0, 0)
	var made: Array = []
	var sm := SphereMesh.new()
	sm.radial_segments = 8
	sm.rings = 4
	for nm in SHEETS: if not sheet_tex.has(nm): sheet_tex[nm] = load("res://assets/fx/sheets/%s.png" % nm)
	for sh in ["fx_glow", "fx_fire", "fx_bolt", "ki_beam", "fx_shell", "fx_ghost", "fx_palm", "fx_sprite", "fx_ring3d", "fx_streak"]:
		var mesh: Mesh = fx_quad if sh == "fx_glow" else (sm if sh in ["fx_shell", "fx_ghost"] else fx_strip)
		var pc := _fx_shader_piece(mesh, sh, Color.WHITE)
		if sh == "fx_palm": (pc[1] as ShaderMaterial).set_shader_parameter("tex", load("res://assets/fx/palm.png"))
		(pc[0] as Node3D).position = at
		(pc[0] as Node3D).scale = Vector3.ONE * 0.02
		made.append(pc[0])
	for mat in [ice_mat, crystal_mat, burn_mat, _add_mat(Color(1, 1, 1, 0.5))]:
		var mi := MeshInstance3D.new()
		mi.mesh = _box(Vector3(0.05, 0.05, 1.0))
		mi.material_override = mat
		mi.position = at
		mi.scale = Vector3.ONE * 0.02
		fx_root.add_child(mi)
		made.append(mi)

	var metas: Array = hero.find_children("*", "MeshInstance3D", true, false)
	for m in metas: (m as MeshInstance3D).material_overlay = ice_mat
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.01
	lamp.omni_range = 0.5
	lamp.position = at
	fx_root.add_child(lamp)
	made.append(lamp)
	await get_tree().process_frame
	await get_tree().process_frame
	for m in metas: (m as MeshInstance3D).material_overlay = burn_mat
	await get_tree().process_frame
	await get_tree().process_frame
	for m in metas: (m as MeshInstance3D).material_overlay = hero_glow
	for n2 in made: (n2 as Node).queue_free()
