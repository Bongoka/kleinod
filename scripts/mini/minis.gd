class_name Minis
## Verzeichnis aller Werkstatt-Minispiele (für das Werkstatt-Menü).

const LIST := [
	{"id": "schleifen", "name": "Edelstein schleifen", "icon": "obj_wheel", "script": "",
	 "skill": "Formen sehen, Augenmaß, ruhige Präzision"},
	{"id": "schmieden", "name": "Schwert schmieden", "icon": "obj_blade", "script": "res://scripts/mini/forge_rhythm.gd",
	 "skill": "Rhythmusgefühl – im Takt auf die leuchtenden Stellen hämmern"},
	{"id": "abschrecken", "name": "Abschrecken", "icon": "obj_barrel", "script": "res://scripts/mini/quench.gd",
	 "skill": "Inneres Zeitgefühl – ohne Uhr genau die richtige Zeit halten"},
	{"id": "giessen", "name": "Metall gießen", "icon": "obj_crucible", "script": "res://scripts/mini/pour.gd",
	 "skill": "Vorausdenken und Mengen schätzen – das Metall fließt nach"},
	{"id": "esse", "name": "Glut halten", "icon": "obj_bellows", "script": "res://scripts/mini/bellows.gd",
	 "skill": "Feingefühl mit Trägheit, Glühfarben lesen"},
	{"id": "gravur", "name": "Runen gravieren", "icon": "obj_tablet", "script": "res://scripts/mini/engrave.gd",
	 "skill": "Ruhige Hand unter Zeitdruck"},
	{"id": "sortieren", "name": "Erz sortieren", "icon": "ore_mond", "script": "res://scripts/mini/sort.gd",
	 "skill": "Reaktion und Erkennen unter Druck"},
	{"id": "schloss", "name": "Schloss & Riegel", "icon": "obj_lock", "script": "res://scripts/mini/lock.gd",
	 "skill": "Feingefühl und Hinhören – den Punkt finden, an dem der Dietrich greift"},
	{"id": "braeu", "name": "Tränke brauen", "icon": "obj_cauldron", "script": "res://scripts/mini/brew.gd",
	 "skill": "Gedächtnis – Rezepte einprägen und flink nachbrauen"},
	{"id": "abbauen", "name": "Erz abbauen", "icon": "obj_pickaxe", "script": "res://scripts/mini/mine.gd", "cozy": true, "outdoor": true,
	 "skill": "Draußen: Kraft gegen Vorsicht – wuchtig ist schnell, aber Edelsteine zerspringen. Hier nur Übung."},
	{"id": "faellen", "name": "Bäume fällen", "icon": "tree_fichte", "script": "res://scripts/mini/chop.gd", "cozy": true, "outdoor": true,
	 "skill": "Draußen: draufhauen, so schnell du willst. Bessere Äxte sparen viel Zeit. Hier nur Übung."},
	{"id": "einsortieren", "name": "Steine einsortieren", "icon": "obj_backpack", "script": "res://scripts/mini/cabinet.gd", "cozy": true,
	 "skill": "Zum Entspannen: den Rucksack in Ruhe in den Schrank räumen, Fundbuch füllen"},
	{"id": "angeln", "name": "Angeln am Teich", "icon": "fish_barsch", "script": "res://scripts/mini/fishing.gd", "cozy": true,
	 "skill": "Zum Entspannen: auswerfen, abwarten, gemütlich einholen – manche Fische beißen nur zu bestimmten Tageszeiten"},
]

static func by_id(id: String) -> Dictionary:
	for m in LIST:
		if m.id == id:
			return m
	return {}
