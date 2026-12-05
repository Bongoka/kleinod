extends Node
## Hauptszene: verbindet Welt, HUD und alle Fenster (Schleiferei, Heim, Kampf, Dialoge).

var world: World
var npcs: NpcLayer
var _layer: Control          # hier liegen Fenster/Minispiele über der Welt
var _mats: Label
var _hint: Label
var _toast: Label
var _toast_tween: Tween
var _theme := UI.make_theme()

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#93b88a"))
	world = World.new()
	add_child(world)
	world.building_entered.connect(_open_building)
	world.node_entered.connect(_open_node)
	world.fight_requested.connect(_on_roamer_fight)
	world.boss_approached.connect(_briefing)
	world.toast.connect(toast)
	npcs = NpcLayer.new()      # Dorfbewohner mit Dialogen (scripts/dialog/)
	world.add_child(npcs)

	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 1
	add_child(hud_layer)
	var hud := Control.new()
	hud.theme = _theme
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud)
	var top := UI.vbox(6)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 10
	top.offset_top = 10
	top.offset_right = -10
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top)
	var row := UI.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(UI.button("Helden", _panel_home, "good", 16))
	row.add_child(UI.button("Werkstatt", _panel_workshop, "good", 16))
	var mats_panel := _pill()
	_mats = UI.label("", 14)
	_mats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mats_panel.add_child(_mats)
	mats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(mats_panel)
	top.add_child(row)
	var hint_panel := _pill()
	_hint = UI.label("", 14, UI.INK, true)
	hint_panel.add_child(_hint)
	top.add_child(hint_panel)
	# Hintergrund der Pillen in der HUD-Zeile soll Clicks nicht schlucken
	_toast = UI.label("", 18, UI.CREAM, false, true)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_stylebox_override("normal", UI.wood_box(Color(0.5, 0.4, 0.34)))
	_toast.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.03, 0.85))
	_toast.add_theme_constant_override("outline_size", 4)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast.offset_bottom = -40
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_toast)

	var over_layer := CanvasLayer.new()
	over_layer.layer = 5
	add_child(over_layer)
	_layer = Control.new()
	_layer.theme = _theme
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_layer.add_child(_layer)

	Game.changed.connect(_update_hud)
	_update_hud()
	if not Game.s.flags.get("intro", false):
		Game.s.flags.intro = true
		Game.save()
		_intro()

func _pill() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.paper_box(6))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

# ------------------------------------------------------------- Fenster-Verwaltung
func _show(ctrl: Control) -> void:
	for c in _layer.get_children():
		c.queue_free()
	_layer.add_child(ctrl)
	world.active = false
	world.release_pointer()

func _close() -> void:
	for c in _layer.get_children():
		c.queue_free()
	world.active = true
	_update_hud()

func toast(text: String) -> void:
	_toast.text = "  " + text + "  "
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.2)
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.3)

func _update_hud() -> void:
	var m: Dictionary = Game.s.mats
	_mats.text = "Eisen %d · Silberstahl %d · Mondmetall %d · Fichte %d · Eiche %d · Glutholz %d · Rohsteine %d · Steine %d" % [
		m.eisen, m.silber, m.mond, m.get("fichte", 0), m.get("eiche", 0), m.get("glut", 0), Game.s.stones.size(), Game.s.gems.size()]
	_hint.text = _hint_text()

func _hint_text() -> String:
	var socketed := false
	for it in Game.s.items:
		if it.socket >= 0:
			socketed = true
	if Game.s.gems.is_empty():
		return "Ziel: Geh in die Schleiferei (oben rechts im Dorf, mit dem Schleifstein) und schleife einen Edelstein."
	if not socketed:
		return "Ziel: Setze den Stein im Heim (oder über „Helden“) in Waffe oder Rüstung ein."
	if not Game.s.flags.get("boss1", false):
		return "Erkunde den Wald im Osten: Kristalle und Erz abbauen (stehen bleiben), Wespen besiegen. Der Panzerkäfer wartet am Tor."
	if not Game.s.flags.get("boss2", false):
		return "Das Tor ist offen. In der Höhle lauert am Ende die Mottenkönigin."
	return "Die Königin ist besiegt. Schleife weiter nach Perfektion!"

# ------------------------------------------------------------- Gebäude
func _open_building(kind: String) -> void:
	match kind:
		"grind": _panel_grind()
		"home": _panel_home()
		"forge": _panel_forge()
		"pond": _open_mini("angeln", _close)
		_:
			if not Minis.by_id(kind).is_empty():
				world.active = false
				_open_mini(kind, _close)

## Schmiede: Äxte schmieden, Schwert schmieden, und die Übersicht aller Proben.
func _panel_forge() -> void:
	var sh := UI.sheet("Schmiede", _close, 640.0)
	var body: VBoxContainer = sh.body
	body.add_child(_axe_card())
	body.add_child(UI.button("Schwert schmieden", _open_mini.bind("schmieden", _panel_forge), "good", 18))
	body.add_child(UI.label("Jede Werkstatt im Dorf hat ihr eigenes Haus. Hier kannst du alle Proben auch direkt üben:", 14, UI.SOFT, true))
	body.add_child(UI.button("Alle Werkstatt-Proben", _panel_workshop, "alt", 15))
	_show(sh.root)

## Alle Werkstatt-Minispiele mit Bestwerten je Stufe.
func _panel_workshop() -> void:
	var sh := UI.sheet("Werkstatt", _close, 760.0)
	var body: VBoxContainer = sh.body
	body.add_child(UI.label("Schnelle Handwerks-Proben. Jede hat drei Stufen und merkt sich deine Bestwerte. Im Spiel: R = sofort nochmal, Esc = zurück.", 14, UI.SOFT, true))
	body.add_child(_axe_card())
	var cozy_head := false
	var out_head := false
	for m in Minis.LIST:
		if m.get("outdoor", false) and not out_head:
			out_head = true
			body.add_child(UI.label("Draußen (hier zum Üben, Ausbeute gibt es nur in der Welt):", 16, UI.INK, true))
		elif m.get("cozy", false) and not m.get("outdoor", false) and not cozy_head:
			cozy_head = true
			body.add_child(UI.label("Zum Entspannen – ohne Uhr, ohne Wertung:", 16, UI.INK, true))
		var card := UI.card()
		var row := UI.hbox()
		row.add_child(UI.tex_rect(Data.tex(m.icon), Vector2(64, 56)))
		var info := UI.vbox(0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label(m.name, 19))
		info.add_child(UI.label(m.skill, 13, UI.SOFT, true))
		if m.script != "" and not m.get("cozy", false):
			var bests := []
			for t in [1, 2, 3]:
				var b := Game.mini_best(m.id, t)
				bests.append("–" if b < 0.0 else "%d%%" % roundi(b * 100.0))
			info.add_child(UI.label("Bestwerte: " + " · ".join(bests), 13, UI.INK, true))
		row.add_child(info)
		var btn := UI.button("Spielen", _open_mini.bind(m.id))
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(btn)
		card.add_child(row)
		body.add_child(card)
	_show(sh.root)

## Werkzeug: aktuelle Axt und die nächste zum Schmieden.
func _axe_card() -> Control:
	var lvl := int(Game.s.get("axe", 1))
	var card := UI.card()
	var row := UI.hbox()
	row.add_child(UI.tex_rect(Data.tex(Data.AXES[lvl].tex), Vector2(48, 60)))
	var info := UI.vbox(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UI.label("Deine Axt: %s" % Data.AXES[lvl].name, 18))
	if lvl < Data.AXES.size() - 1:
		var nx: Dictionary = Data.AXES[lvl + 1]
		var parts := []
		var can := true
		for k in nx.cost:
			var have := int(Game.s.mats.get(k, 0))
			can = can and have >= int(nx.cost[k])
			parts.append("%d %s (du hast %d)" % [nx.cost[k], Data.METALS[k].name if Data.METALS.has(k) else Data.WOODS[k].name, have])
		info.add_child(UI.label("Nächste: %s – hackt schneller und schafft härteres Holz. Kostet %s." % [nx.name, ", ".join(parts)], 13, UI.SOFT, true))
		row.add_child(info)
		var b := UI.button("Schmieden", _craft_axe.bind(lvl + 1), "good" if can else "alt", 15)
		b.disabled = not can
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	else:
		info.add_child(UI.label("Die beste Axt, die es gibt.", 13, UI.SOFT, true))
		row.add_child(info)
	card.add_child(row)
	return card

func _craft_axe(level: int) -> void:
	if Game.craft_axe(level):
		Sfx.play("anvil", 1.0, -2.0)
		toast("%s geschmiedet!" % Data.AXES[level].name)
		_update_hud()
		_panel_workshop()

func _open_mini(id: String, back: Callable = Callable()) -> void:
	var m := Minis.by_id(id)
	if m.script == "":
		_panel_grind()
		return
	var mg: MiniGame = load(m.script).new()
	mg.closed.connect(back if back.is_valid() else _panel_workshop)
	_show(mg)

## Draußen: Erz abbauen oder Baum fällen (echte Ausbeute).
func _open_node(n: Dictionary) -> void:
	world.active = false
	if n.kind == "tree":
		var cg := ChopGame.new()
		cg.tree = {"wood": n.wood, "practice": false}
		cg.closed.connect(_close)
		_show(cg)
		return
	var mg := MineGame.new()
	var types: Array = world.node_types(n)
	mg.deposit = {"kind": n.kind, "zone": n.zone, "types": types, "practice": false}
	mg.closed.connect(_close)
	_show(mg)

func _panel_grind() -> void:
	var sh := UI.sheet("Schleiferei", _close)
	var body: VBoxContainer = sh.body
	if Game.s.stones.is_empty():
		body.add_child(UI.label("Keine Rohsteine.", 15, UI.SOFT, true))
	for st in Game.s.stones:
		var gt: Dictionary = Data.GEM_TYPES[st.type]
		var card := UI.card()
		var row := UI.hbox()
		row.add_child(GemIcon.make(st, 56))
		var info := UI.vbox(0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label("Roh-" + gt.name, 18))
		var wip := "  ·  angeschliffen" if st.has("mask") else ""
		info.add_child(UI.label("%s %s · Auftrag: %s%s" % [Data.stars(st.grade), Data.TIERS[st.grade], Data.shape_of(st).name, wip], 13, UI.SOFT, true))
		row.add_child(info)
		var b := UI.button("Schleifen", _open_grind.bind(st))
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		card.add_child(row)
		body.add_child(card)
	if Game.tier() < 3:
		var nt := Game.tier() + 1
		body.add_child(UI.label("%s %s öffnet sich mit einem Stein ab %s." % [Data.stars(nt), Data.TIERS[nt], Data.RARITIES[Game.UNLOCK_RARITY].name], 13, UI.SOFT, true))
	body.add_child(UI.label("Fertige Steine (%d)" % Game.s.gems.size(), 20))
	var gems: Array = Game.s.gems.duplicate()
	gems.reverse()
	for g in gems:
		body.add_child(_gem_row(g, Callable()))
	_show(sh.root)

func _gem_row(g: Dictionary, on_click: Callable, extra: String = "") -> Control:
	var row := UI.hbox()
	row.add_child(GemIcon.make(g, 44))
	var info := UI.vbox(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := UI.label("%s  ·  %s" % [Data.gem_label(g), Data.rarity_name(g)], 17)
	title.add_theme_color_override("font_color", UI.INK.lerp(Data.rarity_color(g), 0.65))
	info.add_child(title)
	info.add_child(UI.label("%s · %.1f ct · %s%s" % [Data.stars(g.grade), float(g.get("ct", 0.0)), Data.gem_desc(g), extra], 13, UI.SOFT, true))
	row.add_child(info)
	if on_click.is_valid():
		var b := UI.button("Wählen", on_click, "alt", 15)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	return row

func _open_grind(st: Dictionary) -> void:
	var bench := GrindBench.new()
	bench.setup(st)
	bench.finished.connect(_grind_back)
	bench.cancelled.connect(_panel_grind)
	_show(bench)

func _grind_back(_gem: Dictionary) -> void:
	_panel_grind()

# ------------------------------------------------------------- Heim / Ausrüstung
func _panel_home() -> void:
	var sh := UI.sheet("Helden & Ausrüstung", _close, true)
	var body: VBoxContainer = sh.body
	var pack := UI.button("Rucksack auspacken und Steine einsortieren", _open_mini.bind("einsortieren", _panel_home), "alt", 15)
	body.add_child(pack)
	for h in Data.HERO_DEFS:
		var g := Game.gear(h.id)
		var st := Game.stats_for(h)
		var raw: Dictionary = st.raw
		var card := UI.card()
		var v := UI.vbox(6)
		var top := UI.hbox()
		top.add_child(UI.tex_rect(Data.tex(h.tex), Vector2(80, 80)))
		var info := UI.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label("%s  ·  %s" % [h.name, h.role], 20))
		info.add_child(UI.label("Leben %d · Schaden +%d%% · Heilkraft +%d%%" % [st.maxhp, roundi(raw.dmg), roundi(raw.heal)], 13, UI.SOFT, true))
		info.add_child(UI.label("Wucht-Schutz %d%% · Gift-Schutz %d%%" % [roundi(st.armor * 100), roundi(st.ward * 100)], 13, UI.SOFT, true))
		top.add_child(info)
		v.add_child(top)
		for slot in [["w", "gw", "Waffe"], ["a", "ga", "Rüstung"]]:
			var it: Dictionary = g[slot[0]]
			var gem: Dictionary = g[slot[1]]
			var row := UI.hbox()
			var il := UI.vbox(0)
			il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			il.add_child(UI.label(Data.item_label(it), 15))
			il.add_child(UI.label("%d%% · %s" % [roundi(it.q * 100), Data.item_desc(it)], 12, UI.SOFT, true))
			row.add_child(il)
			var sock := Button.new()
			sock.focus_mode = Control.FOCUS_NONE
			sock.custom_minimum_size = Vector2(190, 56)
			sock.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, 0.03), 3, Color(UI.INK, 0.3) if gem.is_empty() else Data.GEM_TYPES[gem.type].color.darkened(0.2), 1, 4))
			sock.add_theme_stylebox_override("hover", UI.box(Color(UI.INK, 0.07), 3, UI.INK, 1, 4))
			sock.add_theme_stylebox_override("pressed", UI.box(Color(UI.INK, 0.12), 3, UI.INK, 1, 4))
			var sr := UI.hbox(6)
			sr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			sr.offset_left = 6
			if not gem.is_empty():
				var gi := GemIcon.make(gem, 44)
				gi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sr.add_child(gi)
			var sl := UI.label(Data.gem_label(gem) + "\n" + Data.gem_desc(gem) if not gem.is_empty() else "Fassung leer\n(Stein wählen)", 13, UI.INK if not gem.is_empty() else UI.SOFT)
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sr.add_child(sl)
			sock.add_child(sr)
			sock.pressed.connect(_pick_gem.bind(it))
			row.add_child(sock)
			v.add_child(row)
		card.add_child(v)
		body.add_child(card)
	body.add_child(UI.button("Spielstand zurücksetzen", _confirm_reset, "alt", 14))
	_show(sh.root)

func _pick_gem(item: Dictionary) -> void:
	var sh := UI.sheet("Stein für " + Data.item_label(item), _panel_home)
	var body: VBoxContainer = sh.body
	if item.socket >= 0:
		body.add_child(UI.button("Stein entfernen", _unsocket.bind(item), "alt"))
	if Game.s.gems.is_empty():
		body.add_child(UI.label("Noch keine geschliffenen Steine. Geh zur Schleiferei.", 15, UI.SOFT, true))
	var gems: Array = Game.s.gems.duplicate()
	gems.sort_custom(func(a, b): return gem_bonus_sort(a) > gem_bonus_sort(b))
	for g in gems:
		var where := ""
		for it in Game.s.items:
			if it.socket == g.id:
				where = " · steckt in " + Data.item_label(it)
		body.add_child(_gem_row(g, _socket.bind(item, g.id), where))
	_show(sh.root)

func gem_bonus_sort(g: Dictionary) -> float:
	return Data.gem_bonus(g) + float(g.get("q", 0.0)) * 0.01

func _unsocket(item: Dictionary) -> void:
	item.socket = -1
	Game.save()
	_panel_home()

func _socket(item: Dictionary, gem_id: int) -> void:
	Game.socket_gem(item, gem_id)
	_panel_home()

func _confirm_reset() -> void:
	var sh := UI.sheet("Spielstand zurücksetzen?", _panel_home)
	sh.body.add_child(UI.label("Alle Steine, Fortschritt und Bosse werden gelöscht.", 15, UI.SOFT, true))
	sh.body.add_child(UI.button("Ja, neu anfangen", _do_reset, "warm"))
	_show(sh.root)

func _do_reset() -> void:
	Game.reset()
	get_tree().reload_current_scene()

# ------------------------------------------------------------- Kämpfe
func _on_roamer_fight(enc: Dictionary, roamer: Dictionary) -> void:
	_fight(enc, _roamer_done.bind(roamer))

func _roamer_done(res: String, roamer: Dictionary) -> void:
	world.roamer_result(roamer, res == "win")

func _briefing(boss: Dictionary) -> void:
	var enc := Data.encounter(boss.boss)
	var sh := UI.sheet(enc.name, Callable())
	var body: VBoxContainer = sh.body
	var pic := UI.tex_rect(Data.tex(boss.tex), Vector2(220, 150))
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(pic)
	body.add_child(UI.label(enc.desc, 16, UI.INK, true))
	body.add_child(UI.label("Tipp: " + enc.hint, 14, UI.SOFT, true))
	var row := UI.hbox()
	var no := UI.button("Noch vorbereiten", _brief_back.bind(boss), "alt")
	var go := UI.button("Kämpfen", _fight.bind(enc, _boss_done.bind(boss)))
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(no)
	row.add_child(go)
	body.add_child(row)
	_show(sh.root)

func _brief_back(boss: Dictionary) -> void:
	_close()
	world.step_back_from(boss)

func _boss_done(res: String, boss: Dictionary) -> void:
	if res == "win":
		world.boss_defeated(boss)
		if boss.boss == "koenigin":
			_ending()

func _fight(enc: Dictionary, cb: Callable) -> void:
	var view := BattleView.new()
	view.setup(enc)
	view.ended.connect(_end_battle.bind(enc, cb))
	_show(view)

func _end_battle(res: String, enc: Dictionary, cb: Callable) -> void:
	var lines := []
	if res == "win":
		var loot: Dictionary = enc.loot
		for i in loot.n:
			if randf() < loot.chance:
				var t: String = loot.types.pick_random()
				var gr: int = mini(int(loot.grades.pick_random()), Game.tier())   # nur freigeschaltete Stufen
				Game.add_stone(t, gr)
				lines.append("Roh-%s %s" % [Data.GEM_TYPES[t].name, Data.stars(gr)])
		var metal: Array = loot.metal
		Game.s.mats[metal[0]] += metal[1]
		lines.append("+%d %s" % [metal[1], Data.METALS[metal[0]].name])
	Game.save()
	var title := "Sieg!" if res == "win" else ("Rückzug" if res == "flee" else "Niederlage")
	var sh := UI.sheet(title, Callable())
	var body: VBoxContainer = sh.body
	body.add_child(UI.label("Die Insekten sind besiegt." if res == "win" else "Deine Helden erwachen im Dorf. Prüfe deine Steine – oder dein Timing.", 16, UI.INK, true))
	if not lines.is_empty():
		body.add_child(UI.label("Beute: " + ", ".join(lines), 16, UI.INK, true))
	body.add_child(UI.button("Weiter", _battle_done.bind(res, cb)))
	_show(sh.root)

func _battle_done(res: String, cb: Callable) -> void:
	_close()
	if res != "win":
		world.respawn_player()
	cb.call("win" if res == "win" else "lose")

func _ending() -> void:
	var sh := UI.sheet("Die Mottenkönigin ist besiegt", Callable())
	sh.body.add_child(UI.label("Der Spuk ist vorbei. Aber ein Stein ohne Namen ist nur ein Stein – schleife weiter, bis jedes Stück perfekt ist.", 16, UI.INK, true))
	sh.body.add_child(UI.button("Weiterspielen", _close))
	_show(sh.root)

func _intro() -> void:
	var sh := UI.sheet("Kleinod", Callable())
	var body: VBoxContainer = sh.body
	body.add_child(UI.label("Halte die Maus (oder den Finger) gedrückt, wohin deine Helden laufen sollen. WASD oder Pfeiltasten gehen auch.", 16, UI.INK, true))
	body.add_child(UI.label("Im Dorf: Schleiferei für Edelsteine, Heim zum Einsetzen der Steine. Draußen: Kristalle und Erz abbauen (daneben stehen bleiben), Wespen besiegen, den Panzerkäfer bezwingen.", 15, UI.SOFT, true))
	body.add_child(UI.label("Kämpfe sind schwer. Gutes Handwerk entscheidet.", 15, UI.SOFT, true))
	body.add_child(UI.button("Los geht's", _close))
	_show(sh.root)
