extends Node
## Autoload "Sfx": Soundeffekte, Loops und Musik.
## Sfx.play("perfect", 1.2)  -> einmaliger Effekt (pitch optional)
## Sfx.loop("grind_loop", volume_db, pitch) -> Dauerton steuern, Sfx.stop_loop("grind_loop")

const LOOPS := ["grind_loop", "wheel_hum", "buzz_loop", "music_village", "music_battle",
	"forge_90", "forge_112", "forge_136", "pour_loop", "fire_loop", "engrave_loop", "bubble_loop", "hum_loop", "reel_loop", "rub_loop", "pond_loop"]

## Klang als Stream (z. B. für einen eigenen Player mit genauer Taktung).
func stream(name: String) -> AudioStream:
	return _stream(name)

## Musik ausblenden (Minispiele mit eigener Takt-Spur).
func music_off() -> void:
	_music_name = ""
	create_tween().tween_property(_music, "volume_db", -40.0, 0.3)

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _loops := {}
var _music: AudioStreamPlayer
var _music_name := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -8.0
	add_child(_music)

func _stream(name: String) -> AudioStream:
	if _streams.has(name):
		return _streams[name]
	var path := "res://assets/sfx/%s.wav" % name
	var s: AudioStreamWAV = load(path) if ResourceLoader.exists(path) else null
	if s and name in LOOPS:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	_streams[name] = s
	return s

## Einmaliger Effekt. jitter = zufällige Tonhöhen-Streuung (wirkt lebendiger).
func play(name: String, pitch: float = 1.0, volume_db: float = 0.0, jitter: float = 0.05) -> void:
	var s := _stream(name)
	if s == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.pitch_scale = maxf(0.05, pitch * (1.0 + randf_range(-jitter, jitter)))
			p.volume_db = volume_db
			p.play()
			return

## Dauerton starten oder anpassen (Lautstärke/Tonhöhe pro Frame setzbar).
func loop(name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var p: AudioStreamPlayer = _loops.get(name)
	if p == null:
		p = AudioStreamPlayer.new()
		p.stream = _stream(name)
		add_child(p)
		_loops[name] = p
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.05, pitch)
	if not p.playing:
		p.play()

func stop_loop(name: String) -> void:
	var p: AudioStreamPlayer = _loops.get(name)
	if p and p.playing:
		p.stop()

## Musik mit kurzem Überblenden wechseln.
func music(name: String) -> void:
	if name == _music_name:
		return
	_music_name = name
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", -40.0, 0.4)
	tw.tween_callback(func():
		_music.stream = _stream(name)
		_music.play())
	tw.tween_property(_music, "volume_db", -8.0, 0.8)
