extends Node
## Autoload "Game": der Spielstand (Inventar, Ausrüstung, Fortschritt) und Speichern/Laden.

signal changed

var SAVE_PATH := "user://kleinod_save.json"  # Tests nutzen eine andere Datei
const VERSION := 1

var s: Dictionary = {}

func _ready() -> void:
	# Test-Szenen (res://tests/...) fassen den echten Spielstand nie an.
	for a in OS.get_cmdline_args():
		if a.begins_with("res://tests/"):
			SAVE_PATH = "user://kleinod_test.json"
	if not load_game():
		_backup_unreadable()
		new_game()

## Ein Spielstand, der sich nicht laden lässt, wird vor dem Neuanfang zur Seite gelegt statt überschrieben.
func _backup_unreadable() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var bak := SAVE_PATH.get_basename() + "_backup_%d.json" % Time.get_unix_time_from_system()
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(bak))

func new_game() -> void:
	s = {"v": VERSION, "stones": [], "gems": [], "items": [],
		"mats": {"eisen": 0, "silber": 0, "mond": 0, "fichte": 0, "eiche": 0, "glut": 0},
		"equip": {}, "crafts": 0, "flags": {}, "seq": 1, "tier": 1, "axe": 1}
	# Grundausrüstung: einfache Eisen-Waffe und -Rüstung pro Held (die Schmiede kommt später).
	for h in Data.HERO_DEFS:
		var w := _new_item("weapon", h.weapon, "eisen", 0.6)
		var a := _new_item("armor", "", "eisen", 0.6)
		s.equip[h.id] = {"weapon": w.id, "armor": a.id}
	_starter_stones()
	save()

## Zum Einstieg nur ein leichter Stein, und der erste Auftrag ist immer das Quadrat.
func _starter_stones() -> void:
	refill_stones()
	for st in s.stones:
		st.shape = "quadrat"

## Freigeschaltete Schwierigkeit (1 = Leicht ... 3 = Schwer). Es geht leicht los;
## die nächste Stufe öffnet sich mit dem ersten Stein ab UNLOCK_RARITY auf der höchsten Stufe.
const UNLOCK_RARITY := 2   # Selten

func tier() -> int:
	return clampi(int(s.get("tier", 1)), 1, 3)

## Nach dem Schleifen aufrufen. Gibt die neu freigeschaltete Stufe zurück (0 = keine).
func check_unlock(gem: Dictionary) -> int:
	if int(gem.grade) == tier() and int(gem.rarity) >= UNLOCK_RARITY and tier() < 3:
		s.tier = tier() + 1
		refill_stones()
		return tier()
	return 0

## In der Schleiferei liegt immer mindestens ein Rohstein jeder freigeschalteten Schwierigkeit.
## Neue Steine sind zufällig: Art (Farbe), Größe, Form des Rohlings und Zielform.
func refill_stones() -> void:
	for grade in range(1, tier() + 1):
		var have := false
		for st in s.stones:
			if int(st.grade) == grade:
				have = true
		if not have:
			add_stone(Data.GEM_TYPES.keys().pick_random(), grade)

func _new_item(kind: String, type: String, metal: String, q: float) -> Dictionary:
	var it := {"id": next_id(), "kind": kind, "type": type, "metal": metal, "q": q, "name": "", "socket": -1}
	s.items.append(it)
	return it

func next_id() -> int:
	var id: int = s.seq
	s.seq = id + 1
	return id

## Neuer Rohstein ins Inventar. Größe, Form und Zielform sind jedes Mal zufällig.
func add_stone(type: String, grade: int) -> Dictionary:
	var id := next_id()
	var g := Data.gen_rough(grade, randi())
	var st := {"id": id, "type": type, "grade": grade, "shape": g.shape, "R": g.R}
	s.stones.append(st)
	changed.emit()
	return st

func item_by_id(id: int) -> Dictionary:
	for it in s.items:
		if it.id == id:
			return it
	return {}

func gem_by_id(id: int) -> Dictionary:
	for g in s.gems:
		if g.id == id:
			return g
	return {}

## Ausrüstung eines Helden: Waffe, Rüstung und die eingesetzten Steine.
func gear(hero_id: String) -> Dictionary:
	var e: Dictionary = s.equip[hero_id]
	var w := item_by_id(e.weapon)
	var a := item_by_id(e.armor)
	return {"w": w, "a": a,
		"gw": gem_by_id(w.socket) if not w.is_empty() else {},
		"ga": gem_by_id(a.socket) if not a.is_empty() else {}}

func stats_for(def: Dictionary) -> Dictionary:
	var g := gear(def.id)
	return Data.hero_stats(def, g.w, g.a, g.gw, g.ga)

## Setzt einen Stein in ein Item. Steckt er schon woanders, wird er dort entfernt.
func socket_gem(item: Dictionary, gem_id: int) -> void:
	for it in s.items:
		if it.socket == gem_id:
			it.socket = -1
	item.socket = gem_id
	save()

## Bestes vorhandenes Holz fürs Schmiedefeuer ("" = keins). Besseres Holz brennt heißer.
func best_wood() -> String:
	for k in ["glut", "eiche", "fichte"]:
		if int(s.mats.get(k, 0)) > 0:
			return k
	return ""

## Neue Axt schmieden, wenn genug Material da ist.
func craft_axe(level: int) -> bool:
	var cost: Dictionary = Data.AXES[level].cost
	for k in cost:
		if int(s.mats.get(k, 0)) < int(cost[k]):
			return false
	for k in cost:
		s.mats[k] = int(s.mats[k]) - int(cost[k])
	s.axe = maxi(int(s.get("axe", 1)), level)
	save()
	return true

## Güte einer geschmiedeten Waffe aus dem Ergebnis des Rhythmus-Schmiedens (0..1).
## Die Grundausrüstung hat 60 %; das entspricht etwa 43 % Treffsicherheit.
func forge_quality(score: float) -> float:
	return clampf(0.3 + 0.7 * score, 0.3, 1.0)

## Neue Waffe für einen Helden. Der Stein aus der alten Waffe wandert mit, die alte Waffe verschwindet.
func forge_weapon(hero_id: String, metal: String, cost: int, q: float) -> void:
	s.mats[metal] = int(s.mats[metal]) - cost
	var def := Data.hero_def(hero_id)
	var old := item_by_id(int(s.equip[hero_id].weapon))
	var w := _new_item("weapon", def.weapon, metal, q)
	if not old.is_empty():
		w.socket = int(old.socket)
		s.items.erase(old)
	s.equip[hero_id].weapon = w.id
	s.crafts = int(s.crafts) + 1
	save()

# ---------------------------------------------------------------- Werkstatt-Minispiele
## Bestwert (0..1) eines Minispiels auf einer Stufe, -1 = noch nie gespielt.
func mini_best(id: String, t: int) -> float:
	return float(s.get("mini_best", {}).get("%s_%d" % [id, t], -1.0))

## Die letzten Ergebnisse (ältestes zuerst, höchstens 8).
func mini_hist(id: String, t: int) -> Array:
	return s.get("mini_hist", {}).get("%s_%d" % [id, t], [])

func mini_record(id: String, t: int, score: float) -> void:
	var key := "%s_%d" % [id, t]
	if not s.has("mini_best"):
		s.mini_best = {}
	if not s.has("mini_hist"):
		s.mini_hist = {}
	s.mini_best[key] = maxf(score, mini_best(id, t))
	var h: Array = s.mini_hist.get(key, [])
	h.append(snappedf(score, 0.001))
	while h.size() > 8:
		h.pop_front()
	s.mini_hist[key] = h
	save()

func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(s))
	changed.emit()

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY or int(data.get("v", 0)) != VERSION:
		return false
	s = data
	# JSON kennt nur float: ids und Zähler zurück in int wandeln.
	s.seq = int(s.seq)
	s.crafts = int(s.crafts)
	# Alte Stände ohne Stufe: alles, was schon geschliffen wurde, bleibt freigeschaltet.
	if not s.has("tier"):
		var t := 1
		for g in s.gems:
			t = maxi(t, int(g.grade))
		s.tier = t
	s.tier = int(s.tier)
	for k in ["fichte", "eiche", "glut"]:
		if not s.mats.has(k):
			s.mats[k] = 0
	for k in s.mats:
		s.mats[k] = int(s.mats[k])
	s.axe = int(s.get("axe", 1))
	for st in s.stones:
		for k in ["id", "grade"]:
			st[k] = int(st[k])
		# Alte Stände (vor den Zielformen): Form aus der Schwierigkeit ableiten.
		if not st.has("shape"):
			st.shape = Data.TIER_SHAPES[clampi(st.grade, 1, 3)][0]
	for g in s.gems:
		for k in ["id", "grade"]:
			g[k] = int(g[k])
		if not g.has("rarity"):
			g.rarity = Data.rarity_of(float(g.get("q", 0.0)))
		g.rarity = int(g.rarity)
	for it in s.items:
		it.id = int(it.id)
		it.socket = int(it.socket)
	for h in s.equip:
		s.equip[h].weapon = int(s.equip[h].weapon)
		s.equip[h].armor = int(s.equip[h].armor)
	# Zum Üben liegt immer je ein Rohstein jeder freigeschalteten Schwierigkeit bereit.
	var n: int = s.stones.size()
	refill_stones()
	if s.stones.size() != n:
		save()
	return true

func reset() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	new_game()
