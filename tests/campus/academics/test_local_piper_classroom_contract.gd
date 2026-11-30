extends "res://tests/campus/academics/test_live_classroom_teachers.gd"
## Actual-Main adapter integration only, with a clearly controlled waveform.
## This does not replace the Windows real-Piper release test or prove synthesis.
const Contract=preload("res://tests/campus/academics/test_local_piper_provider.gd")
const Renderer=Contract.ControlledRenderer
const Provider=Contract.ControlledProvider

class AutomaticRenderer extends Renderer:
	var waveform: AudioStreamWAV
	func _ready() -> void:
		waveform=AudioStreamWAV.new()
		waveform.format=AudioStreamWAV.FORMAT_16_BITS;waveform.mix_rate=16000
		var pcm:=PackedByteArray();pcm.resize(96000)
		for index in 48000:pcm.encode_s16(index*2,1200 if index%2 else -1200)
		waveform.data=pcm
	func request(channel: String,serial: int,id: String,text: String,key: String,priority: int) -> String:
		var status:=super.request(channel,serial,id,text,key,priority)
		if status=="queued":finish.call_deferred(accepted[-1],waveform)
		return status

class MainContractProvider extends Provider:
	func _make_renderer() -> Node:return AutomaticRenderer.new()
	func _fixture_kind() -> String:return "controlled_main_waveform_no_real_synthesis"

func _provider_for_test() -> Node:
	print("LOCAL_PIPER_CLASSROOM_CONTRACT: controlled waveform; actual Main/Faculty routes, no real speech or OpenAI.")
	return MainContractProvider.new()
