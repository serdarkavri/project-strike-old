extends Node
## Autoload "Sfx". Plays the files in res://assets/sounds. Names ending in _0,
## _1, ... are variations of one sound and are picked at random.

const FOLDER := "res://assets/sounds/"
const VOICES := 28
const FAR_DISTANCE := 22.0
const NAMES: Array[String] = [
	"shot_ranger_0", "shot_ranger_1", "shot_hammer_0", "shot_hammer_1", "shot_hammer_2",
	"shot_wasp_0", "shot_wasp_1", "shot_wasp_2", "shot_breacher_0", "shot_breacher_1",
	"shot_longbow_0", "shot_longbow_1", "shot_bulwark_0", "shot_bulwark_1", "shot_bulwark_2",
	"shot_sidekick_0", "shot_sidekick_1", "shot_sidekick_2", "shot_marshal_0", "shot_marshal_1",
	"shot_ranger_far", "shot_hammer_far", "shot_wasp_far", "shot_breacher_far",
	"shot_longbow_far", "shot_bulwark_far", "shot_sidekick_far", "shot_marshal_far",
	"step_0", "step_1", "step_2", "hit_metal_0", "hit_metal_1", "hit_metal_2",
	"hit_wood_0", "hit_wood_1", "hit_wood_2", "hit_flesh_0", "hit_flesh_1", "hit_flesh_2",
	"hit_concrete_0", "hit_concrete_1", "hit_concrete_2", "explosion",
	"reload_rifle", "reload_pistol", "reload_shell", "dry", "marker", "marker_head", "marker_kill",
]

var _streams: Dictionary[StringName, Array] = {}
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _voices_ui: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_ui := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_buses()
	for file in NAMES:
		var stream := load(FOLDER + file + ".ogg") as AudioStream
		var group := file
		if file.right(1).is_valid_int():
			group = file.left(file.rfind("_"))
		if not _streams.has(group):
			_streams[StringName(group)] = []
		_streams[StringName(group)].append(stream)
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"World"
		voice.unit_size = 9.0
		voice.max_distance = 110.0
		voice.attenuation_filter_cutoff_hz = 7000.0
		add_child(voice)
		_voices_3d.append(voice)
	for i in 12:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices_ui.append(voice)


func play_at(sound: StringName, at: Vector3, pitch := 1.0, volume_db := 0.0) -> void:
	var voice := _voices_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _voices_3d.size()
	voice.stream = _pick(sound)
	voice.global_position = at
	voice.pitch_scale = pitch * randf_range(0.96, 1.04)
	voice.volume_db = volume_db
	voice.play()


func play(sound: StringName, pitch := 1.0, volume_db := 0.0, bus: StringName = &"Master") -> void:
	var voice := _voices_ui[_next_ui]
	_next_ui = (_next_ui + 1) % _voices_ui.size()
	voice.stream = _pick(sound)
	voice.pitch_scale = pitch
	voice.volume_db = volume_db
	voice.bus = bus
	voice.play()


## Gunshots: the player's own are full-range, others switch to the recording
## made at a distance when they are far away.
func shot(data: WeaponData, at: Vector3, own: bool) -> void:
	var sound := StringName("shot_" + data.id)
	if own:
		play(sound, randf_range(0.97, 1.03), -3.0, &"World")
		return
	var camera := get_viewport().get_camera_3d()
	var far := camera != null and camera.global_position.distance_to(at) > FAR_DISTANCE
	play_at(StringName(sound + "_far") if far else sound, at, 1.0, 3.0 if far else -1.0)


func stop_all() -> void:
	for voice in _voices_3d:
		voice.stop()
	for voice in _voices_ui:
		voice.stop()


func _pick(sound: StringName) -> AudioStream:
	return _streams[sound].pick_random()


func _build_buses() -> void:
	if AudioServer.get_bus_index(&"World") >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, &"World")
	AudioServer.set_bus_send(index, &"Master")
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.55
	reverb.damping = 0.6
	reverb.wet = 0.12
	reverb.dry = 1.0
	AudioServer.add_bus_effect(index, reverb)
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
