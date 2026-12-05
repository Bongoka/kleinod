class_name Minis
## Verzeichnis aller Werkstatt-Minispiele (für das Werkstatt-Menü).

const LIST := [
	{"id": "schleifen", "name": "Edelstein schleifen", "icon": "obj_wheel", "script": "",
	 "skill": "Formen sehen, Augenmaß, ruhige Präzision"},
	{"id": "schmieden", "name": "Schwert schmieden", "icon": "obj_blade", "script": "res://scripts/mini/forge_rhythm.gd",
	 "skill": "Rhythmusgefühl – im Takt auf die leuchtenden Stellen hämmern"},
	{"id": "giessen", "name": "Metall gießen", "icon": "obj_crucible", "script": "res://scripts/mini/pour.gd",
	 "skill": "Vorausdenken und Mengen schätzen – das Metall fließt nach"},
	{"id": "esse", "name": "Glut halten", "icon": "obj_bellows", "script": "res://scripts/mini/bellows.gd",
	 "skill": "Feingefühl mit Trägheit, Glühfarben lesen"},
	{"id": "gravur", "name": "Runen gravieren", "icon": "obj_tablet", "script": "res://scripts/mini/engrave.gd",
	 "skill": "Ruhige Hand unter Zeitdruck"},
	{"id": "sortieren", "name": "Erz sortieren", "icon": "ore_mond", "script": "res://scripts/mini/sort.gd",
	 "skill": "Reaktion und Erkennen unter Druck"},
]

static func by_id(id: String) -> Dictionary:
	for m in LIST:
		if m.id == id:
			return m
	return {}
