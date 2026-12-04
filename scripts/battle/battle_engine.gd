class_name BattleEngine
extends RefCounted
## Kampflogik ohne Grafik (Port aus engine.js). Echtzeit, Positionen in einer 360x440-Arena.
## Die Ansicht (battle_view.gd) ruft tick() auf und liest heroes/enemies/teles/events.

const AW := 640.0
const AH := 360.0

class Unit:
	var team := "h"
	var i := 0              # Held: Index in der Party
	var id := 0             # Gegner: laufende Nummer
	var def: Dictionary = {}
	var st: Dictionary = {}
	var uname := ""
	var kind := ""
	var pos := Vector2.ZERO
	var r := 12.0
	var hp := 0.0
	var max_hp := 1.0
	var atk := 0.0
	var atk_int := 1.0
	var atk_t := 0.0
	var reach_range := 6.0
	var speed := 80.0
	var boss := false
	var mode := "threat"
	var target: Unit = null
	var reeval := 0.0
	var threat := [0.0, 0.0, 0.0, 0.0]
	var forced := 0.0
	var forced_by := -1
	var dead := false
	var face := 1
	var moving := false
	var spawn_from := Vector2.ZERO
	var cmd := {"t": "idle"}
	var cd := {}
	var queued := ""
	var taunt := 0.0
	var dots: Array = []

var t := 0.0
var enc: Dictionary
var heroes: Array[Unit] = []
var enemies: Array[Unit] = []
var teles: Array = []       # Telegraphen (lila Kreise)
var events: Array = []      # für die Anzeige: Schaden, Heilung, Ringe ...
var done := ""              # "", "win", "lose"
var waves: Array = []
var abil: Array = []
var _nid := 1

func _init(encounter: Dictionary, party: Array) -> void:
	enc = encounter
	var start := [Vector2(200, 190), Vector2(165, 270), Vector2(95, 120), Vector2(70, 235)]
	for idx in party.size():
		var p: Dictionary = party[idx]
		var h := Unit.new()
		h.team = "h"
		h.i = idx
		h.def = p.def
		h.st = p.stats
		h.uname = p.def.name
		h.pos = start[idx]
		h.r = p.def.r
		h.hp = p.stats.maxhp
		h.max_hp = p.stats.maxhp
		h.atk_t = 0.3 + idx * 0.1
		h.speed = p.def.speed
		for a in p.def.ab:
			h.cd[a.id] = a.cd * 0.4
		heroes.append(h)
	waves = enc.waves.duplicate(true)
	_spawn_wave()
	for a in enc.abilities:
		var c: Dictionary = a.duplicate()
		c.t = a.first
		abil.append(c)

# ------------------------------------------------------------- Hilfen
func alive_heroes() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in heroes:
		if not u.dead:
			out.append(u)
	return out

func alive_enemies() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in enemies:
		if not u.dead:
			out.append(u)
	return out

func _ev(k: String, p: Vector2, v: float = 0.0, extra: Dictionary = {}) -> void:
	var e := {"k": k, "pos": p, "v": roundi(v)}
	e.merge(extra)
	events.append(e)

func _mk_enemy(u: Dictionary, p: Vector2) -> Unit:
	var e := Unit.new()
	e.team = "e"
	e.id = _nid
	_nid += 1
	e.uname = u.name
	e.kind = u.kind
	e.pos = p
	e.r = u.get("r", 12.0)
	e.hp = u.hp
	e.max_hp = u.hp
	e.atk = u.atk
	e.atk_int = u.spd
	e.reach_range = u.get("range", 6.0)
	e.speed = u.get("speed", 80.0)
	e.boss = u.get("boss", false)
	e.mode = u.get("mode", "threat")
	e.atk_t = u.spd * (0.4 + randf() * 0.8) + 0.6
	e.face = -1
	for h in heroes:
		if h.def.role == "Tank":
			e.threat[h.i] = 25.0
	enemies.append(e)
	return e

func _spawn_wave() -> void:
	if waves.is_empty():
		return
	var w: Array = waves.pop_front()
	var n := w.size()
	for k in n:
		var u: Dictionary = w[k]
		var x := 500.0 if u.get("boss", false) else 480.0 + (k % 2) * 70.0
		var y := 185.0 if u.get("boss", false) else clampf(70.0 + (k + 0.5) * (230.0 / n), 50.0, 320.0)
		var e := _mk_enemy(u, Vector2(x + 220.0, y))  # kommen von rechts hereingeflogen
		e.spawn_from = e.pos
		e.pos = Vector2(x, y)

func _move_toward(u: Unit, tp: Vector2, dt: float, stop: float) -> void:
	var d := u.pos.distance_to(tp)
	if d > stop:
		var step := minf(u.speed * dt, d - stop)
		var dir := (tp - u.pos) / d
		u.pos += dir * step
		u.moving = true
		if absf(tp.x - u.pos.x) > 1.0:
			u.face = 1 if tp.x > u.pos.x else -1

static func _reach(a: Unit, b: Unit, rg: float) -> float:
	return a.r + b.r + rg

func _threat_mul(h: Unit) -> float:
	return 2.2 if h.def.role == "Tank" else 1.0

func _dmg_enemy(e: Unit, amt: float, h: Unit) -> void:
	if e.dead:
		return
	e.hp -= amt
	e.threat[h.i] += amt * _threat_mul(h)
	_ev("dmg", e.pos - Vector2(0, e.r), amt, {"u": e, "big": amt >= 50.0})
	if e.hp <= 0:
		e.hp = 0
		e.dead = true
		_ev("die", e.pos, 0, {"u": e})

func _kill_hero(h: Unit) -> void:
	h.hp = 0
	h.dead = true
	h.dots = []
	h.cmd = {"t": "idle"}
	h.queued = ""

func _dmg_hero(h: Unit, amt: float, kind: String) -> void:
	if h.dead:
		return
	var d := amt
	if kind == "burst":
		d *= 1.0 - h.st.armor
	if h.taunt > 0:
		d *= 0.6
	h.hp -= d
	_ev("hdmg", h.pos - Vector2(0, 40), d, {"u": h, "big": kind == "burst"})
	if h.hp <= 0:
		_kill_hero(h)
		_ev("die", h.pos, 0, {"u": h})

func _heal_hero(src: Unit, tg: Unit, amt: float) -> void:
	if tg.dead:
		return
	tg.hp += minf(tg.max_hp - tg.hp, amt)
	_ev("heal", tg.pos - Vector2(0, 40), amt, {"u": tg})
	for e in alive_enemies():
		e.threat[src.i] += amt * 0.3

func _nearest_enemy(h: Unit, maxd: float = 1e9) -> Unit:
	var best: Unit = null
	var bd := maxd
	for e in alive_enemies():
		var d := h.pos.distance_to(e.pos) - e.r
		if d < bd:
			bd = d
			best = e
	return best

func _lowest_ally(h: Unit, maxd: float = 1e9) -> Unit:
	var best: Unit = null
	var ratio := 2.0
	for a in alive_heroes():
		if h.pos.distance_to(a.pos) > maxd:
			continue
		var q := a.hp / a.max_hp
		if q < ratio:
			ratio = q
			best = a
	return best

# ------------------------------------------------------------- Befehle des Spielers
func cmd_move(hi: int, p: Vector2) -> void:
	var h := heroes[hi]
	if h.dead:
		return
	h.cmd = {"t": "move", "p": Vector2(clampf(p.x, 14, AW - 14), clampf(p.y, 14, AH - 14))}

func cmd_attack(hi: int, e: Unit) -> void:
	var h := heroes[hi]
	if h.dead or e == null or e.dead:
		return
	if h.def.role == "Heilerin":
		h.cmd = {"t": "move", "p": Vector2(maxf(20.0, e.pos.x - 150.0), e.pos.y)}
		return
	h.cmd = {"t": "attack", "target": e}

func cmd_support(hi: int, tg: Unit) -> void:
	var h := heroes[hi]
	if h.dead or tg == null or tg.dead:
		return
	if h.def.role != "Heilerin":
		h.cmd = {"t": "move", "p": tg.pos + Vector2(-34, 0)}
		return
	h.cmd = {"t": "support", "target": tg}

func cast_ability(hi: int, id: String) -> bool:
	var h := heroes[hi]
	if h.dead or done != "":
		return false
	return _try_cast(h, id, false)

func _cmd_target(h: Unit, kind: String) -> Unit:
	if h.cmd.t == kind and h.cmd.target != null and not h.cmd.target.dead:
		return h.cmd.target
	return null

## Fähigkeit auslösen. Bei Cooldown wird sie vorgemerkt (nochmal tippen = abbrechen).
func _try_cast(h: Unit, id: String, from_queue: bool) -> bool:
	var ab: Dictionary = {}
	for a in h.def.ab:
		if a.id == id:
			ab = a
	if ab.is_empty():
		return false
	if h.cd.get(id, 0.0) > 0:
		h.queued = "" if (not from_queue and h.queued == id) else id
		return false
	var tg: Unit = null
	if id == "wucht" or id == "sturm":
		tg = _cmd_target(h, "attack")
		if tg == null:
			tg = _nearest_enemy(h, 250.0 if id == "sturm" else 160.0)
		if tg == null:
			h.queued = id
			return false
		var rg := 170.0 if id == "sturm" else 12.0
		if h.pos.distance_to(tg.pos) > _reach(h, tg, rg):
			h.cmd = {"t": "attack", "target": tg}
			h.queued = id
			return false
	if id == "heil":
		tg = _cmd_target(h, "support")
		if tg == null:
			tg = _lowest_ally(h, 260.0)
		if tg == null:
			h.queued = id
			return false
		if h.pos.distance_to(tg.pos) > _reach(h, tg, 190.0):
			h.cmd = {"t": "support", "target": tg}
			h.queued = id
			return false
	var dm: float = h.st.dmg
	match id:
		"spott":
			for e in alive_enemies():
				if h.pos.distance_to(e.pos) < 190.0 + e.r:
					e.forced = 5.0
					e.forced_by = h.i
					e.threat[h.i] += 200.0
			h.taunt = 5.0
			_ev("txt", h.pos - Vector2(0, 52), 0, {"s": "Spott!"})
		"erdstoss":
			for e in alive_enemies():
				if h.pos.distance_to(e.pos) < 75.0 + e.r:
					_dmg_enemy(e, 60.0 * dm, h)
			_ev("ring", h.pos, 75)
		"wirbel":
			for e in alive_enemies():
				if h.pos.distance_to(e.pos) < 62.0 + e.r:
					_dmg_enemy(e, 50.0 * dm, h)
			_ev("ring", h.pos, 62)
		"wucht":
			_dmg_enemy(tg, 100.0 * dm, h)
			_ev("ring", tg.pos, 24)
		"sturm":
			for e in alive_enemies():
				if tg.pos.distance_to(e.pos) < 70.0 + e.r:
					_dmg_enemy(e, 55.0 * dm, h)
			_ev("ring", tg.pos, 70)
		"heil":
			_heal_hero(h, tg, 150.0 * h.st.heal)
		"brise":
			for a in alive_heroes():
				if h.pos.distance_to(a.pos) < 150.0:
					_heal_hero(h, a, 65.0 * h.st.heal)
			_ev("ring", h.pos, 150, {"heal": true})
	h.cd[id] = ab.cd
	h.queued = ""
	return true

# ------------------------------------------------------------- Simulation
func _strike(h: Unit, e: Unit) -> void:
	if h.atk_t > 0:
		return
	h.atk_t = h.def.spd
	_ev("swing", h.pos, 0, {"u": h, "t": e})
	if h.def.range > 50:
		_ev("shot", h.pos - Vector2(0, 30), 0, {"to": e.pos - Vector2(0, 10)})
	_dmg_enemy(e, h.def.atk * h.st.dmg, h)
	if h.pos.x != e.pos.x:
		h.face = 1 if e.pos.x > h.pos.x else -1

func _mend(h: Unit, tg: Unit) -> void:
	if h.atk_t > 0:
		return
	h.atk_t = h.def.spd
	_heal_hero(h, tg, h.def.heal * h.st.heal)

func _update_hero(h: Unit, dt: float) -> void:
	if h.dead:
		return
	h.moving = false
	for k in h.cd:
		if h.cd[k] > 0:
			h.cd[k] -= dt
	if h.taunt > 0:
		h.taunt -= dt
	h.atk_t -= dt
	var keep: Array = []
	for d in h.dots:
		var x: float = d.dps * (1.0 - h.st.ward) * dt
		h.hp -= x
		d.acc = d.get("acc", 0.0) + x
		d.t -= dt
		if d.acc >= 8.0:
			_ev("dot", h.pos - Vector2(0, 40), d.acc)
			d.acc = 0.0
		if d.t > 0:
			keep.append(d)
	h.dots = keep
	if h.hp <= 0:
		_kill_hero(h)
		return
	if h.queued != "" and h.cd.get(h.queued, 0.0) <= 0:
		_try_cast(h, h.queued, true)
	var c: Dictionary = h.cmd
	var heals: bool = h.def.role == "Heilerin"
	match c.t:
		"move":
			if h.pos.distance_to(c.p) > 3.0:
				_move_toward(h, c.p, dt, 0.0)
			else:
				h.cmd = {"t": "idle"}
		"attack":
			var e: Unit = c.target
			if e == null or e.dead:
				h.cmd = {"t": "idle"}
			else:
				var rg := _reach(h, e, h.def.range)
				if h.pos.distance_to(e.pos) > rg - 2.0:
					_move_toward(h, e.pos, dt, rg - 4.0)
				else:
					_strike(h, e)
		"support":
			var tg: Unit = c.target
			if tg == null or tg.dead:
				h.cmd = {"t": "idle"}
			else:
				var rg := _reach(h, tg, h.def.range)
				if h.pos.distance_to(tg.pos) > rg - 2.0:
					_move_toward(h, tg.pos, dt, rg - 6.0)
				else:
					_mend(h, tg)
	if h.cmd.t == "idle":
		if heals:
			var tg := _lowest_ally(h, h.r + 12.0 + h.def.range)
			if tg != null and tg.hp / tg.max_hp < 0.92:
				_mend(h, tg)
		else:
			var e := _nearest_enemy(h, h.def.range + h.r)
			if e != null:
				_strike(h, e)

func _update_enemy(e: Unit, dt: float) -> void:
	if e.dead:
		return
	e.moving = false
	e.atk_t -= dt
	e.reeval -= dt
	if e.forced > 0:
		e.forced -= dt
	var hs := alive_heroes()
	if hs.is_empty():
		return
	if e.forced > 0 and e.forced_by >= 0 and not heroes[e.forced_by].dead:
		e.target = heroes[e.forced_by]
	elif e.reeval <= 0 or e.target == null or e.target.dead:
		e.reeval = 0.8
		var best: Unit = null
		if e.mode == "weakest":
			var ratio := 9.0
			for h in hs:
				if h.hp / h.max_hp < ratio:
					ratio = h.hp / h.max_hp
					best = h
			e.target = best
		else:
			var tv := -1.0
			for h in hs:
				if e.threat[h.i] > tv:
					tv = e.threat[h.i]
					best = h
			# Zielwechsel erst bei >25 % mehr Bedrohung
			if not (e.target != null and not e.target.dead and e.threat[e.target.i] * 1.25 >= tv):
				e.target = best
	var tg := e.target
	if tg == null or tg.dead:
		return
	var rg := _reach(e, tg, e.reach_range)
	if e.pos.distance_to(tg.pos) > rg - 2.0:
		_move_toward(e, tg.pos, dt, rg - 4.0)
	elif e.atk_t <= 0:
		e.atk_t = e.atk_int
		_ev("swing", e.pos, 0, {"u": e, "t": tg})
		if e.reach_range > 50:
			_ev("shot", e.pos - Vector2(0, 20), 0, {"to": tg.pos - Vector2(0, 20), "e": true})
		_dmg_hero(tg, e.atk, "melee")
		if tg.pos.x != e.pos.x:
			e.face = 1 if tg.pos.x > e.pos.x else -1

func _has_tele(src: String) -> bool:
	for tl in teles:
		if tl.src == src:
			return true
	return false

func tick(dt: float) -> void:
	if done != "":
		return
	t += dt
	for h in heroes:
		_update_hero(h, dt)
	for e in enemies:
		_update_enemy(e, dt)
	var boss: Unit = null
	for e in enemies:
		if e.boss and not e.dead:
			boss = e
	# Boss-Fähigkeiten
	for a in abil:
		a.t -= dt
		if a.t > 0:
			continue
		var hs := alive_heroes()
		if hs.is_empty():
			continue
		match a.type:
			"crush":
				if _has_tele("crush"):
					continue
				var tg: Unit = hs.pick_random()
				_ev("warn", tg.pos)
				teles.append({"src": "crush", "pos": tg.pos, "r": 58.0, "t": a.warn, "max": a.warn, "dmg": a.dmg, "name": "Zermalmen"})
				a.t = a.every
			"scream":
				if boss == null or _has_tele("ring"):
					continue
				_ev("warn", boss.pos)
				teles.append({"src": "ring", "pos": boss.pos, "r": 140.0, "t": a.warn, "max": a.warn, "dmg": a.dmg, "name": "Schrei"})
				a.t = a.every
			"rot":
				var pool := hs.duplicate()
				for n in a.count:
					if pool.is_empty():
						break
					var h: Unit = pool.pop_at(randi() % pool.size())
					h.dots = h.dots.filter(func(d): return d.src != "rot")
					h.dots.append({"src": "rot", "dps": a.dps, "t": a.dur})
					_ev("txt", h.pos - Vector2(0, 52), 0, {"s": "Gift!"})
				a.t = a.every
			"moths":
				if boss == null:
					continue
				for n in a.count:
					_mk_enemy({"name": "Motte", "kind": "mothling", "hp": 220.0, "atk": 12.0, "spd": 1.5, "r": 10.0, "speed": 95.0},
						boss.pos + Vector2(-30, 50 if n else -50))
				_ev("txt", boss.pos - Vector2(0, 60), 0, {"s": "Kokons platzen!"})
				a.t = a.every
	# Telegraphen auslösen
	var keep: Array = []
	for tl in teles:
		tl.t -= dt
		if tl.t > 0:
			keep.append(tl)
			continue
		for h in alive_heroes():
			if h.pos.distance_to(tl.pos) <= tl.r + h.r * 0.4:
				_dmg_hero(h, tl.dmg, "burst")
		_ev("boom", tl.pos, tl.r, {"big": true})
	teles = keep
	# Überlappung auflösen
	var all: Array[Unit] = alive_heroes()
	all.append_array(alive_enemies())
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a := all[i]
			var c := all[j]
			var d := a.pos.distance_to(c.pos)
			var m := a.r + c.r - 3.0
			if d < m and d > 0.01:
				var push := m - d
				var n := (a.pos - c.pos) / d
				var ma := a.r * a.r
				var mc := c.r * c.r
				a.pos += n * push * mc / (ma + mc)
				c.pos -= n * push * ma / (ma + mc)
			elif d <= 0.01:
				a.pos.x += 1.0
	for u in all:
		u.pos.x = clampf(u.pos.x, u.r, AW - u.r)
		u.pos.y = clampf(u.pos.y, u.r + 10.0, AH - u.r * 0.4)
	if not waves.is_empty() and alive_enemies().size() <= 1:
		_spawn_wave()
	if alive_enemies().is_empty() and waves.is_empty():
		done = "win"
	elif alive_heroes().is_empty():
		done = "lose"
