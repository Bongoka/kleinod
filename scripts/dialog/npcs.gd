class_name NpcLayer
extends Node2D
## Dorfbewohner in der Welt: stehen herum, atmen, schauen zur Spielerin, wackeln beim Reden.
## In der Nähe erscheint „Sprechen [E]“; E / Leertaste / Enter oder ein Klick auf die Figur startet
## das Gespräch. Ein gelbes „!“ zeigt, dass die Figur etwas Neues zu erzählen hat.
## Die Gefährten aus der Heldengruppe (Holger, Grimm, Harald) laufen mit: anklicken oder T drücken.
## Wird von main.gd als Kind der Welt angelegt (Koordinaten = Welt-Pixel).

## Wunschplatz jeder Figur (in Kacheln). Ist er belegt, sucht sie sich den nächsten freien Fleck.
const SPOTS := {
	"fuchs": Vector2(21.8, 16.7),    # vor der Schleiferei
	"kroete": Vector2(15.9, 25.7),   # am Teich
	"hahn": Vector2(22.6, 19.0),     # am Osttor zum Wald
}
## Heldengruppe (World.PARTY_ORDER) -> Figur im Dialog. Die Anführerin (Kiesel) spricht selbst.
const PARTY_CAST := {"baer": "baer", "fleder": "rabe", "eule": "eule"}
const TALK_R := 1.6       # so nah muss man ran (Kacheln)
const CLICK_R := 4.0      # Anklicken geht aus etwas größerer Entfernung
const BODY_R := 0.5       # man läuft nicht durch Figuren hindurch

var world: World
var npcs: Array = []
var _near: Dictionary = {}
var _box: DialogBox
var _layer: CanvasLayer
var _talker: Dictionary = {}
var _pending_action := ""
var _gifts: Array = []
var _last_chat := {}
var _t := 0.0

func _ready() -> void:
	world = get_parent() as World
	z_index = 12
	for id in SPOTS:
		_spawn(id, _free_spot(SPOTS[id]))
	_add_companions.call_deferred()

## Gefährten: ihre Sprites gehören der Welt (sie folgen der Spielerin), hier nur fürs Reden gemerkt.
func _add_companions() -> void:
	for i in World.PARTY_ORDER.size():
		var hero: String = World.PARTY_ORDER[i]
		if not PARTY_CAST.has(hero) or i >= world._party_sprites.size():
			continue
		var s: Sprite2D = world._party_sprites[i]
		npcs.append({"id": PARTY_CAST[hero], "companion": true, "pos": s.position / World.TS, "node": s, "sprite": s,
			"base": 1.0, "bump": 0.0, "ph": randf() * TAU, "face": 1.0})

func _spawn(id: String, p: Vector2) -> void:
	var holder := Node2D.new()
	holder.position = p * World.TS
	var sh := Sprite2D.new()
	sh.texture = UI.radial_tex()
	sh.modulate = Color(0.1, 0.12, 0.05, 0.32)
	sh.scale = Vector2(46.0 / 128.0, 46.0 * 0.32 / 128.0)
	holder.add_child(sh)
	var s := Sprite2D.new()
	var t := DialogCast.full(id)
	s.texture = t
	s.centered = false
	var base := 1.0
	if t:
		base = float(DialogCast.get_def(id).get("full_h", 64.0)) / t.get_height()
		s.offset = Vector2(-t.get_width() / 2.0, -t.get_height())
	s.scale = Vector2(base, base)
	holder.add_child(s)
	world._ysort.add_child(holder)
	npcs.append({"id": id, "pos": p, "node": holder, "sprite": s, "base": base, "bump": 0.0,
		"ph": randf() * TAU, "face": 1.0, "hop": 0.0})

## Nächster freier Fleck: begehbar, nicht vor einer Tür, nicht auf einer anderen Figur.
func _free_spot(want: Vector2) -> Vector2:
	for ring in 24:
		var r := ring * 0.25
		var steps := maxi(1, ring * 6)
		for k in steps:
			var a := TAU * k / steps
			var p := want + Vector2(cos(a), sin(a)) * r
			if _spot_ok(p):
				return p
	return want

func _spot_ok(p: Vector2) -> bool:
	if world._blocked(p.x, p.y, 0.35):
		return false
	for b in World.BUILDINGS:
		if p.distance_to(World.door_of(b)) < 1.4:
			return false
	for n in npcs:
		if p.distance_to(n.pos) < 1.5:
			return false
	for n in world.nodes:
		if p.distance_to(n.pos) < 1.4:
			return false
	return true

# ------------------------------------------------------------- Ablauf
func _process(dt: float) -> void:
	_t += dt
	var pp: Vector2 = world.player.pos
	for n in npcs:
		if n.has("companion"):
			n.pos = n.node.position / World.TS
	# nicht durch Figuren laufen: sanft herausschieben
	for n in npcs:
		if n.has("companion"):
			continue
		var d: Vector2 = pp - n.pos
		var len := d.length()
		if len < BODY_R:
			var out: Vector2 = n.pos + (d / maxf(len, 0.001) if len > 0.001 else Vector2(0, 1)) * BODY_R
			if not world._blocked(out.x, out.y, 0.3):
				world.player.pos = out
				pp = out
	_near = {}
	if world.active and _box == null:
		var best := TALK_R
		for n in npcs:
			if n.has("companion"):
				continue
			var d := pp.distance_to(n.pos)
			if d < best:
				best = d
				_near = n
	for n in npcs:
		_animate(n, dt, pp)
	queue_redraw()

func _animate(n: Dictionary, dt: float, pp: Vector2) -> void:
	var s: Sprite2D = n.sprite
	var talking: bool = _box != null and n.id == _talker.get("id", "")
	n.bump = move_toward(n.bump, 0.0, dt * 6.0)
	if n.has("companion"):
		# die Welt setzt Größe und Drehung jedes Bild neu; beim Reden kommt das Wackeln obendrauf
		if talking:
			s.rotation = sin(_t * 16.0) * 0.05
			s.scale.y *= 1.0 + n.bump * 0.07
		return
	# zur Spielerin drehen, wenn sie nah ist (die Bilder schauen von Haus aus nach rechts)
	if pp.distance_to(n.pos) < 4.0 and absf(pp.x - n.pos.x) > 0.3:
		n.face = signf(pp.x - n.pos.x)
	var flip: float = n.face
	var breathe := sin(_t * 2.4 + n.ph) * 0.018
	var sq: float = breathe + n.bump * 0.07
	s.scale = Vector2(n.base * flip * (1.0 - sq * 0.6), n.base * (1.0 + sq))
	s.rotation = (sin(_t * 16.0) * 0.05) if talking else sin(_t * 0.9 + n.ph) * 0.01
	var hop := 0.0
	if talking:
		hop = -n.bump * 4.0
	s.position.y = hop

func _unhandled_input(e: InputEvent) -> void:
	if _box != null or not world.active:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and not _near.is_empty():
			get_viewport().set_input_as_handled()
			talk(_near)
		elif e.physical_keycode == KEY_T:
			var c := _companion_to_talk()
			if not c.is_empty():
				get_viewport().set_input_as_handled()
				talk(c)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var m := get_global_mouse_position()
		for n in npcs:
			if _hit(n, m) and world.player.pos.distance_to(n.pos) < CLICK_R:
				get_viewport().set_input_as_handled()
				world.release_pointer()
				talk(n)
				return

## T: zuerst wer etwas Neues hat, sonst reihum.
var _comp_turn := 0

func _companion_to_talk() -> Dictionary:
	var comps := npcs.filter(func(n): return n.has("companion"))
	if comps.is_empty():
		return {}
	for c in comps:
		if not _next_once(c.id).is_empty():
			return c
	_comp_turn += 1
	return comps[_comp_turn % comps.size()]

func _hit(n: Dictionary, m: Vector2) -> bool:
	var s: Sprite2D = n.sprite
	if s.texture == null:
		return false
	var h: float = s.texture.get_height() * absf(s.scale.y)
	var w: float = s.texture.get_width() * absf(s.scale.x)
	var foot: Vector2 = n.node.position
	return absf(m.x - foot.x) < w * 0.45 and m.y < foot.y + 6.0 and m.y > foot.y - h

# ------------------------------------------------------------- Gespräch
func talk(n: Dictionary) -> void:
	var conv := _pick(n.id)
	if conv.is_empty():
		return
	_talker = n
	_pending_action = ""
	_gifts.clear()
	world.active = false
	world.release_pointer()
	if not n.has("companion"):
		n.face = signf(world.player.pos.x - n.pos.x) if absf(world.player.pos.x - n.pos.x) > 0.1 else n.face
	world.player.face = int(signf(n.pos.x - world.player.pos.x)) if absf(world.player.pos.x - n.pos.x) > 0.1 else world.player.face
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_box = DialogBox.new()
	_box.setup(conv, n.id, {"player": DialogCast.display_name(DialogCast.PLAYER)})
	_box.on_step = _on_step
	_box.letter.connect(_on_letter)
	_box.finished.connect(_on_finished)
	_layer.add_child(_box)
	_zoom_in(n)

## Welches Gespräch kommt jetzt? Erst Neues ("once"), sonst eine zufällige Plauderei.
func _pick(id: String) -> Dictionary:
	var talks: Dictionary = DialogScripts.TALKS.get(id, {})
	var t := _next_once(id)
	if not t.is_empty():
		Game.s.flags["talk_%s_%s" % [id, t.id]] = true
		Game.save()
		return t.talk
	var chats: Array = talks.get("chat", [])
	if chats.is_empty():
		return {}
	var k := randi() % chats.size()
	if chats.size() > 1 and k == _last_chat.get(id, -1):
		k = (k + 1) % chats.size()
	_last_chat[id] = k
	return chats[k]

func _next_once(id: String) -> Dictionary:
	var talks: Dictionary = DialogScripts.TALKS.get(id, {})
	for t in talks.get("once", []):
		if Game.s.flags.get("talk_%s_%s" % [id, t.id], false):
			continue
		if t.has("if") and not cond(t["if"]):
			continue
		return t
	return {}

## Bedingungen aus dialogs.gd: has_gem, socketed, boss1, boss2 oder ein eigener Merker. "!" = nicht.
static func cond(c) -> bool:
	if c is Array:
		for x in c:
			if not cond(x):
				return false
		return true
	var s := str(c)
	var neg := s.begins_with("!")
	var k := s.trim_prefix("!")
	var v := false
	match k:
		"has_gem":
			v = not Game.s.gems.is_empty()
		"socketed":
			for it in Game.s.items:
				if int(it.socket) >= 0:
					v = true
		_:
			v = bool(Game.s.flags.get(k, false))
	return v != neg

## Schritte, die etwas im Spiel bewirken. Rückgabe = Hinweistext im Dialog.
func _on_step(st: Dictionary) -> String:
	if st.has("give"):
		var parts := []
		for k in st.give:
			if k == "stone":
				var gt: String = st.give[k]
				Game.add_stone(gt, 1)
				parts.append("Roh-%s %s" % [Data.GEM_TYPES[gt].name, Data.stars(1)])
			else:
				var n := int(st.give[k])
				Game.s.mats[k] = int(Game.s.mats.get(k, 0)) + n
				var nm: String = Data.METALS[k].name if Data.METALS.has(k) else (Data.WOODS[k].name if Data.WOODS.has(k) else k)
				parts.append("%d × %s" % [n, nm])
		Game.save()
		var txt := "Du erhältst: " + ", ".join(parts)
		_gifts.append(txt)
		return txt
	if st.has("set"):
		Game.s.flags[str(st.set)] = true
		Game.save()
	if st.has("action"):
		_pending_action = str(st.action)
	return ""

func _on_letter(who: String) -> void:
	if not _talker.is_empty() and who == _talker.id:
		_talker.bump = 1.0

func _on_finished() -> void:
	_box = null
	if _layer:
		_layer.queue_free()
		_layer = null
	_talker = {}
	_zoom_out()
	world.active = true
	if _pending_action != "":
		var a := _pending_action
		_pending_action = ""
		world.building_entered.emit(a)

# ------------------------------------------------------------- Kamera
var _cam_tw: Tween

func _zoom_in(n: Dictionary) -> void:
	var cam: Camera2D = world._cam
	if _cam_tw:
		_cam_tw.kill()
	var mid: Vector2 = (n.pos - world.player.pos) * World.TS * 0.5
	_cam_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_cam_tw.tween_property(cam, "zoom", Vector2(2.1, 2.1), 0.5)
	_cam_tw.tween_property(cam, "offset", mid + Vector2(0, 46), 0.5)

func _zoom_out() -> void:
	var cam: Camera2D = world._cam
	if _cam_tw:
		_cam_tw.kill()
	_cam_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tw.tween_property(cam, "zoom", Vector2(1.7, 1.7), 0.45)
	_cam_tw.tween_property(cam, "offset", Vector2.ZERO, 0.45)

# ------------------------------------------------------------- Hinweise über den Köpfen
func _draw() -> void:
	var f := UI.font_head()
	var pp: Vector2 = world.player.pos
	for n in npcs:
		var hgt: float = (n.sprite.texture.get_height() * absf(n.sprite.scale.y)) if n.sprite.texture else 64.0
		var top: Vector2 = n.node.position - Vector2(0, hgt + 10.0)
		var d := pp.distance_to(n.pos)
		if _box != null:
			continue
		# Neues zu erzählen: gelbes „!“ in einer Sprechblase
		if not _next_once(n.id).is_empty() and d < 12.0:
			var bob := sin(_t * 4.0 + n.ph) * 3.0
			var c := top + Vector2(0, -16 + bob)
			draw_circle(c + Vector2(0, 2), 13.0, Color(0, 0, 0, 0.2))
			draw_circle(c, 13.0, Color("#fff4c8"))
			draw_arc(c, 13.0, 0, TAU, 32, Color(UI.INK, 0.8), 2.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-4, 10), c + Vector2(4, 11), c + Vector2(-2, 18)]), Color("#fff4c8"))
			_text(f, c + Vector2(0, 7), "!", 20, UI.WARM_DARK, Color(1, 1, 1, 0))
			if n.has("companion"):
				# Gefährten spricht man mit T an
				var key := Rect2(c + Vector2(11, -20), Vector2(15, 15))
				draw_rect(key, UI.INK)
				_text(f, key.get_center() + Vector2(0, 5), "T", 11, Color("#fcf5e1"), Color(0, 0, 0, 0))
			top.y -= 30.0
		if n.has("companion"):
			continue
		if d < 4.5:
			var a := clampf((4.5 - d) / 1.5, 0.0, 1.0)
			_text(f, top + Vector2(0, -2), DialogCast.display_name(n.id), 15, Color(UI.INK, a), Color(1, 1, 1, 0.85 * a))
		if n.id == _near.get("id", ""):
			var bob2 := sin(_t * 5.0) * 2.0
			var p := top + Vector2(0, -24 + bob2)
			var label := "Sprechen"
			var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 34.0
			var r := Rect2(p - Vector2(w / 2.0, 13), Vector2(w, 22))
			draw_rect(Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.2))
			draw_rect(r, Color("#fcf5e1"))
			draw_rect(r, Color(UI.INK, 0.7), false, 1.5)
			var key := Rect2(r.position + Vector2(4, 3), Vector2(16, 16))
			draw_rect(key, UI.INK)
			_text(f, key.get_center() + Vector2(0, 5), "E", 12, Color("#fcf5e1"), Color(0, 0, 0, 0))
			draw_string(f, Vector2(key.end.x + 5, r.position.y + 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.INK)

func _text(f: Font, center: Vector2, text: String, fs: int, col: Color, outline: Color) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := center - Vector2(w / 2.0, 0)
	if outline.a > 0.0:
		draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, outline)
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
