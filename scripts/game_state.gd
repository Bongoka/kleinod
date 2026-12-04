extends Node
## Autoload "Game": der Spielstand (Inventar, Ausrüstung, Fortschritt) und Speichern/Laden.

signal changed

var SAVE_PATH := "user://kleinod_save.json"  # Tests nutzen eine andere Datei
const VERSION := 1

var s: Dictionary = {}

func _ready() -> void:
	if not load_game():
		new_game()

func new_game() -> void:
	s = {"v": VERSION, "stones": [], "gems": [], "items": [],
		"mats": {"eisen": 0, "silber": 0, "mond": 0},
		"equip": {}, "crafts": 0, "flags": {}, "seq": 1}
	# Grundausrüstung: einfache Eisen-Waffe und -Rüstung pro Held (die Schmiede kommt später).
	for h in Data.HERO_DEFS:
		var w := _new_item("weapon", h.weapon, "eisen", 0.6)
		var a := _new_item("armor", "", "eisen", 0.6)
		s.equip[h.id] = {"weapon": w.id, "armor": a.id}
	for t in ["rubin", "topas", "smaragd"]:
		add_stone(t, 1)
	save()

func _new_item(kind: String, type: String, metal: String, q: float) -> Dictionary:
	var it := {"id": next_id(), "kind": kind, "type": type, "metal": metal, "q": q, "name": "", "socket": -1}
	s.items.append(it)
	return it

func next_id() -> int:
	var id: int = s.seq
	s.seq = id + 1
	return id

## Neuer Rohstein ins Inventar. Form ist aus der id reproduzierbar.
func add_stone(type: String, grade: int) -> Dictionary:
	var id := next_id()
	var g := Data.gen_rough(grade, id * 7919 + 13)
	var st := {"id": id, "type": type, "grade": grade, "N": g.N, "off": g.off, "R": g.R}
	s.stones.append(st)
	changed.emit()
	return st

## Meisterschaft: steigt alle 3 hergestellten Stücke.
func mastery() -> int:
	return 1 + int(s.crafts / 3)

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
	for k in s.mats:
		s.mats[k] = int(s.mats[k])
	for st in s.stones:
		for k in ["id", "grade", "N", "off"]:
			st[k] = int(st[k])
	for g in s.gems:
		for k in ["id", "grade", "N"]:
			g[k] = int(g[k])
	for it in s.items:
		it.id = int(it.id)
		it.socket = int(it.socket)
	for h in s.equip:
		s.equip[h].weapon = int(s.equip[h].weapon)
		s.equip[h].armor = int(s.equip[h].armor)
	# Ohne Steine kann man nicht schleifen: leere Stände bekommen die Start-Rohsteine.
	if s.stones.is_empty() and s.gems.is_empty():
		for t in ["rubin", "topas", "smaragd"]:
			add_stone(t, 1)
		save()
	return true

func reset() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	new_game()
