class_name DialogVoice
extends AudioStreamPlayer
## Plapper-Stimme wie in Animal Crossing: Jeder Buchstabe spielt eine winzige Silbe.
## Die Laute werden beim ersten Gebrauch aus den Stimm-Werten in DialogCast berechnet
## (kein Sound-Asset nötig): ein Ton mit Vokal-Klangfarbe (a, e, i, o, u), bei harten
## Konsonanten mit kurzem Zisch davor. Gleiche Wörter klingen immer gleich, weil die
## Tonhöhe vom Buchstaben abhängt.

const RATE := 22050
const TABLE := 512
## Formanten (Hz) der fünf Vokale: daran erkennt das Ohr den Vokal.
const VOWELS := {
	"a": [800.0, 1200.0, 2500.0],
	"e": [480.0, 1900.0, 2600.0],
	"i": [300.0, 2250.0, 2900.0],
	"o": [500.0, 880.0, 2450.0],
	"u": [330.0, 760.0, 2350.0],
}
const ORDER := ["a", "e", "i", "o", "u"]
const SOFT_TO_VOWEL := {"ä": "e", "ö": "o", "ü": "i", "y": "i"}
const HARD := "kptscfzxhqß"

static var _banks := {}    # Figur -> {"a": AudioStreamWAV, "a_h": ..., ...}

## Mindestabstand zwischen zwei Silben: Nicht jeder Buchstabe piept, das klingt ruhiger.
const MIN_GAP := 0.09

var _id := ""
var _vary := 2.0
var _last := -1.0

func _ready() -> void:
	volume_db = DialogCast.VOICE_DB

## Stimme wechseln (berechnet die Laute beim ersten Mal, ca. 50 ms).
func use(id: String) -> void:
	_id = id
	var v: Dictionary = DialogCast.get_def(id).voice
	_vary = v.get("vary", 2.0)
	if not _banks.has(id):
		_banks[id] = _build(v)

## Einen Buchstaben „sprechen“. mood_pitch: >1 aufgeregt, <1 traurig.
func say(ch: String, mood_pitch: float = 1.0) -> void:
	if _id == "":
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last < MIN_GAP / maxf(mood_pitch, 0.5):
		return
	_last = now
	var c := ch.to_lower()
	var code := c.unicode_at(0)
	var vowel: String = c if VOWELS.has(c) else SOFT_TO_VOWEL.get(c, ORDER[code % 5])
	var hard := HARD.contains(c)
	stream = _banks[_id][vowel + ("_h" if hard else "")]
	# Tonhöhe pro Buchstabe fest (Wörter klingen wiedererkennbar), dazu etwas Zufall
	var fixed := (fposmod(sin(code * 12.9898) * 43758.5453, 1.0) - 0.5) * 2.0
	var semis := fixed * _vary + randf_range(-0.35, 0.35)
	pitch_scale = maxf(0.1, mood_pitch * pow(2.0, semis / 12.0))
	play()

# ------------------------------------------------------------- Synthese
static func _build(v: Dictionary) -> Dictionary:
	var bank := {}
	for k in ORDER:
		var table := _cycle(k, v)
		bank[k] = _render(table, v, false, k.unicode_at(0))
		bank[k + "_h"] = _render(table, v, true, k.unicode_at(0) + 7)
	return bank

## Eine Schwingungs-Periode mit der Klangfarbe des Vokals (Obertöne nach Formanten gewichtet).
static func _cycle(vowel: String, v: Dictionary) -> PackedFloat32Array:
	var f0: float = v.pitch
	var shift: float = v.get("formant", 1.0)
	var bright: float = v.get("bright", 1.0)
	var fs: Array = VOWELS[vowel]
	var weights := [1.0, 0.75, 0.25]
	var out := PackedFloat32Array()
	out.resize(TABLE)
	var h := 1
	while h * f0 < 3200.0 and h < TABLE / 2:
		var f := h * f0
		var g := 0.0
		for i in 3:
			var ff: float = fs[i] * shift
			var bw := 80.0 + ff * 0.09
			g += weights[i] / (1.0 + pow((f - ff) / bw, 2.0))
		g = g * pow(h, -0.95 / bright) + 0.08 / h
		for n in TABLE:
			out[n] += g * sin(TAU * h * n / TABLE)
		h += 1
	var peak := 0.0001
	for n in TABLE:
		peak = maxf(peak, absf(out[n]))
	for n in TABLE:
		out[n] /= peak
	return out

static func _render(table: PackedFloat32Array, v: Dictionary, hard: bool, seed_value: int) -> AudioStreamWAV:
	var dur: float = v.get("len", 0.07)
	var pre := 0.016 if hard else 0.0
	var f0: float = v.pitch
	var wobble: float = v.get("wobble", 0.0)
	var croak: float = v.get("croak", 0.0)
	var rasp: float = v.get("rasp", 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 977 + int(f0)
	var count := int((dur + pre) * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var last_noise := 0.0
	var smooth := 0.0
	for i in count:
		var t := float(i) / RATE
		var s := 0.0
		if t < pre:
			# harter Konsonant: kurzes, helles Zischen
			var nz := rng.randf_range(-1.0, 1.0)
			s = (nz - last_noise) * 0.07 * (1.0 - t / pre)
			last_noise = nz
		else:
			var tv := t - pre
			var k := tv / dur
			var f := f0 * (1.0 + 0.07 * sin(PI * k) - 0.03 * k)
			f *= 1.0 + wobble * sin(TAU * 6.5 * tv)
			f *= 1.0 + croak * 0.18 * sin(TAU * 34.0 * tv)
			phase = fmod(phase + f / RATE, 1.0)
			var x := phase * TABLE
			var i0 := int(x)
			s = lerpf(table[i0 % TABLE], table[(i0 + 1) % TABLE], x - i0)
			if croak > 0.0:
				s *= 1.0 - croak * 0.55 * (0.5 + 0.5 * sin(TAU * 34.0 * tv))
			if rasp > 0.0:
				s = s * (1.0 - rasp * 0.35) + rng.randf_range(-1.0, 1.0) * rasp * 0.6 * absf(s)
			var env := minf(1.0, tv / 0.014)
			if k > 0.4:
				env *= pow(maxf(0.0, 1.0 - (k - 0.4) / 0.6), 2.0)
			s *= env * 0.7
		# weicher machen (Tiefpass): nimmt das Piepsige raus
		smooth += (s - smooth) * 0.35
		s = smooth
		data.encode_s16(i * 2, int(clampf(s * 1.6, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav
