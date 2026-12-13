extends RefCounted
## Matching trims for the native microphone banks and airboxes. Keep insertion
## gains independent of the player's saved bus volumes.
## x = low shelf, y = presence shelf, z = induction, w = microphone trim.
const VOICING := {
	"aurora": Vector4(.04,1.64,.31,.89),
	"veloce": Vector4(.12,.22,.081,.87),
	"nord": Vector4(.27,.18,.27,.87),
	"tempest": Vector4(.31,.53,.26,.88),
	"pinnacle": Vector4(.47,.33,.23,.90),
	"kerbside": Vector4(.30,.05,.33,.86),
	"cinder": Vector4(.73,-.12,.41,.81),
	"volt": Vector4(.43,-.29,.38,.76),
	"stratos": Vector4(.05,.81,.29,.88),
	"apex-gt": Vector4(.41,.19,.28,.87)
}
const ROOT := "res://assets/audio/race/"

static func intake(id: String) -> PackedFloat32Array:
	return preload("res://scripts/audio/native_audio_model.gd").pcm_loop(ROOT+id+"-intake.wav").get("samples",PackedFloat32Array())

static func clip(id: String) -> AudioStreamWAV:
	return load(ROOT+id+".wav") as AudioStreamWAV
