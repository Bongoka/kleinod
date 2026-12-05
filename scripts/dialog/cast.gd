class_name DialogCast
## Alle Figuren, die sprechen können: Name, Farbe fürs Namensschild, Bilder und Stimme.
##
## Stimme (wie in Animal Crossing: jede Silbe ein kurzer Laut):
##   pitch   Grundton in Hz (tief = groß/alt, hoch = klein/jung)
##   formant Klangfarbe (unter 1 = dunkler, größerer Körper; über 1 = heller, kleiner)
##   speed   Buchstaben pro Sekunde
##   vary    wie stark die Tonhöhe von Silbe zu Silbe springt (Halbtöne)
##   bright  Obertöne (über 1 = blechern/strahlend, unter 1 = weich)
##   rasp    Rauschen in der Stimme (krächzen)
##   croak   Brummen/Quaken (Tonhöhe flattert schnell)
##   wobble  Altersvibrato
##   len     Länge einer Silbe in Sekunden

const PLAYER := "maus"

## Lautstärke aller Stimmen (dB). Leiser: kleinere Zahl, z. B. -22.
const VOICE_DB := -17.0

const CAST := {
	"maus": {"name": "Kiesel", "color": Color("#d9534a"), "full_h": 58.0,
		"voice": {"pitch": 300.0, "formant": 1.08, "speed": 32.0, "vary": 2.0, "bright": 0.8, "len": 0.07}},
	"eule": {"name": "Harald", "color": Color("#34497f"), "full_h": 74.0,
		"voice": {"pitch": 135.0, "formant": 0.92, "speed": 21.0, "vary": 1.5, "bright": 0.6, "wobble": 0.04, "len": 0.09}},
	"fuchs": {"name": "Funkel", "color": Color("#e07a2c"), "full_h": 60.0,
		"voice": {"pitch": 250.0, "formant": 1.04, "speed": 36.0, "vary": 3.0, "bright": 0.85, "len": 0.065}},
	"baer": {"name": "Holger", "color": Color("#4c7a3a"), "full_h": 78.0,
		"voice": {"pitch": 88.0, "formant": 0.8, "speed": 19.0, "vary": 1.2, "bright": 0.6, "len": 0.1}},
	"kroete": {"name": "Gustl", "color": Color("#7f8f2e"), "full_h": 56.0,
		"voice": {"pitch": 102.0, "formant": 0.85, "speed": 15.0, "vary": 1.5, "bright": 0.7, "croak": 0.3, "len": 0.11}},
	"hahn": {"name": "Sir Gockel", "color": Color("#2f5db3"), "full_h": 68.0,
		"voice": {"pitch": 190.0, "formant": 1.0, "speed": 29.0, "vary": 2.2, "bright": 0.95, "len": 0.075}},
	"rabe": {"name": "Grimm", "color": Color("#62398a"), "full_h": 70.0,
		"voice": {"pitch": 160.0, "formant": 0.9, "speed": 23.0, "vary": 2.5, "bright": 0.8, "rasp": 0.18, "len": 0.085}},
}

static func get_def(id: String) -> Dictionary:
	return CAST.get(id, CAST[PLAYER])

static func display_name(id: String) -> String:
	return get_def(id).name

static var _tex := {}

## Dialog-Porträt (quadratisch, mit Aquarell-Hintergrund).
static func portrait(id: String) -> Texture2D:
	return _load("res://assets/characters/%s_portrait.jpg" % id)

## Ganzkörper, freigestellt (für die Welt).
static func full(id: String) -> Texture2D:
	return _load("res://assets/characters/%s_full.png" % id)

static func _load(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]
