extends Node
## Prüft das stufenweise Freischalten der Schwierigkeiten (eigener Test-Spielstand).
## Start: Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/tier_test.tscn

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func grades() -> Array:
	var g := []
	for st in Game.s.stones:
		g.append(int(st.grade))
	g.sort()
	return g

func _ready() -> void:
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.new_game()
	check(Game.tier() == 1, "neues Spiel startet auf Leicht")
	check(grades() == [1], "nur ein leichter Rohstein")
	check(Game.s.stones[0].shape == "quadrat", "erster Auftrag ist das Quadrat")
	check(Game.check_unlock({"grade": 1, "rarity": 1}) == 0, "Ungewöhnlich schaltet nichts frei")
	check(Game.check_unlock({"grade": 1, "rarity": 2}) == 2, "Selten auf Leicht öffnet Mittel")
	check(grades() == [1, 2], "jetzt liegt auch ein mittlerer Stein bereit")
	check(Game.check_unlock({"grade": 1, "rarity": 4}) == 0, "leichter Stein öffnet nicht Schwer")
	check(Game.check_unlock({"grade": 2, "rarity": 3}) == 3, "Episch auf Mittel öffnet Schwer")
	check(grades() == [1, 2, 3], "alle drei Stufen liegen bereit")
	check(Game.check_unlock({"grade": 3, "rarity": 4}) == 0, "über Schwer hinaus nichts")
	# alter Spielstand ohne Stufe: höchste schon geschliffene Stufe bleibt offen
	Game.new_game()
	Game.s.erase("tier")
	Game.s.gems.append({"id": 99, "grade": 2, "rarity": 1, "q": 0.3})
	Game.save()
	Game.load_game()
	check(Game.tier() == 2, "alter Stand mit mittlerem Stein -> Mittel offen")
	print("TIER_TEST ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit()
