extends Node
## Plays the small sound effects and the ambient loop shipped in
## res://assets/audio (generated WAV files). Other scripts find this node with
## get_tree().get_first_node_in_group("audio") and call play_sfx(name).

const SOUND_DIR := "res://assets/audio/"
const SOUND_NAMES: Array[String] = ["swing", "hit", "block", "hurt", "enemy_die", "chime", "click"]
const POOL_SIZE := 8

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _ambient: AudioStreamPlayer = null
var _last_click_ms: int = 0


func _ready() -> void:
	add_to_group("audio")
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sound_name in SOUND_NAMES:
		var path := SOUND_DIR + sound_name + ".wav"
		if ResourceLoader.exists(path):
			_streams[sound_name] = load(path)
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		add_child(player)
		_players.append(player)
	_start_ambient()


func _start_ambient() -> void:
	var path := SOUND_DIR + "ambience.wav"
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
	_ambient = AudioStreamPlayer.new()
	_ambient.name = "Ambient"
	_ambient.stream = stream
	_ambient.volume_db = -21.0
	add_child(_ambient)
	_ambient.play()


func play_sfx(sound_name: String, volume_db: float = -7.0) -> void:
	if not _streams.has(sound_name) or _players.is_empty():
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _streams[sound_name] as AudioStream
	player.volume_db = volume_db
	player.play()


func _input(event: InputEvent) -> void:
	# Soft click when a menu button is pressed (mouse cursor visible).
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			var now := Time.get_ticks_msec()
			if now - _last_click_ms > 90:
				_last_click_ms = now
				play_sfx("click", -15.0)
