extends SceneTree
## Synthetic audio exercises the real AudioServer bus/capture/C# processing
## path. This is deliberately NOT a physical microphone or permission test.
const Capture=preload("res://scripts/campus/voice/microphone_capture.gd")
const Activity=preload("res://scripts/campus/computers/TeacherVoiceActivity.cs")
var packets:=0
var pcm_bytes:=0
var peak_rms:=0.0
func _initialize() -> void:run.call_deferred()

func verify_native_owner_lifetime() -> void:
 # Observe actual native lifetimes, without collecting the managed GC or
 # sleeping. Temporary tree removal is not permanent service destruction.
 var owner: Node=Capture.new()
 root.add_child(owner)
 var processor_ref: WeakRef=weakref(owner.processor)
 var activity_ref: WeakRef=weakref(owner.activity)
 var processor_id: int=owner.processor.get_instance_id()
 var activity_id: int=owner.activity.get_instance_id()
 root.remove_child(owner)
 assert(processor_ref.get_ref()!=null and activity_ref.get_ref()!=null,"Leaving the tree preserves native capture helpers")
 root.add_child(owner)
 assert(owner.processor.get_instance_id()==processor_id and owner.activity.get_instance_id()==activity_id,"Re-entering the tree reuses the same native capture helpers")
 owner._stop_device(false);owner._stop_device(false)
 assert(owner.processor.FlushPcm().is_empty() and owner.activity.Flush().is_empty(),"Native capture helpers remain callable after re-entry and repeated cleanup")
 owner.free()
 assert(processor_ref.get_ref()==null and activity_ref.get_ref()==null,"Permanent capture destruction synchronously releases both native wrappers before engine shutdown")
 var detached: Node=Capture.new()
 var detached_processor: WeakRef=weakref(detached.processor)
 var detached_activity: WeakRef=weakref(detached.activity)
 detached.free()
 assert(detached_processor.get_ref()==null and detached_activity.get_ref()==null,"Capture helpers are also released when their owner never entered the tree")

# Independent native GDScript reference for the old keyboard geometry. Do
# not reintroduce the old undisposed C# return-value path just to compare it.
func reference_keyboard_mesh(key: BoxMesh,columns: int,rows: int) -> ArrayMesh:
 var arrays:=key.surface_get_arrays(0)
 var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
 var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
 var coordinates: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
 var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
 var surface:=SurfaceTool.new()
 surface.begin(Mesh.PRIMITIVE_TRIANGLES)
 for row in rows:
  for column in columns:
   var offset:=Vector3(-.174+column*.038,.031,-.108+row*.041)
   for index in indices:
    var uv:=coordinates[index]*.92+Vector2(.04+column,.04+row)
    surface.set_uv(Vector2(uv.x/columns,uv.y/rows))
    surface.set_normal(normals[index])
    surface.add_vertex(vertices[index]+offset)
 surface.index()
 return surface.commit()

func verify_other_native_owners() -> void:
 var router: Node=preload("res://scripts/campus/voice/npc_voice_router.gd").new()
 var segmenter_ref: WeakRef=weakref(router.segmenter)
 router.free()
 assert(segmenter_ref.get_ref()==null,"Permanently destroying a voice router must release its segmenter.")
 var ink: Control=preload("res://scripts/paper_ink.gd").new()
 assert(ink.rasterizer==null,"Unused paper allocated a native renderer during startup.")
 ink.rasterizer=preload("res://scripts/ui/paper_workspace/PaperStrokeCoverage.cs").new()
 var renderer_ref: WeakRef=weakref(ink.rasterizer)
 var mask: Dictionary=ink.rasterizer.Rasterize(PackedVector2Array([Vector2(.2,.2),Vector2(.8,.8)]),Vector2(128,128),2.,.8)
 assert(not mask.is_empty() and is_instance_valid(mask.texture),"Disposing temporary managed image wrappers invalidated the returned texture.")
 ink.free()
 assert(renderer_ref.get_ref()==null and is_instance_valid(mask.texture),"Paper ownership either leaked or freed a caller-owned mask.")
 var geometry_script=preload("res://scripts/campus/items/EquipmentSurfaceGeometry.cs")
 var geometry=geometry_script.new()
 var geometry_ref: WeakRef=weakref(geometry)
 var old_key:=BoxMesh.new();old_key.size=Vector3(.029,.006,.027)
 var reference:=reference_keyboard_mesh(old_key,10,4)
 var receiver:=MeshInstance3D.new()
 geometry.BuildKeyboardMesh(receiver,old_key.size,10,4)
 geometry.Release();geometry=null
 assert(geometry_ref.get_ref()==null,"Keyboard mesh worker was not released.")
 assert(is_instance_valid(receiver.mesh) and receiver.mesh.get_surface_count()==1,"The completed keyboard mesh did not survive disposal of its builder.")
 assert(receiver.mesh.get_aabb().is_equal_approx(reference.get_aabb()),"Keyboard mesh bounds changed.")
 var actual: Array=receiver.mesh.surface_get_arrays(0)
 var original: Array=reference.surface_get_arrays(0)
 assert(actual[Mesh.ARRAY_INDEX]==original[Mesh.ARRAY_INDEX],"Keyboard mesh indexing changed during lifetime repair.")
 for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV]:
  assert(actual[channel].size()==original[channel].size(),"Keyboard mesh vertex count changed.")
  for index in actual[channel].size():
   assert(actual[channel][index].is_equal_approx(original[channel][index]),"Keyboard mesh coordinates, normals or UVs changed.")
 receiver.free()
 var editor: Control=preload("res://scripts/ui/store_bundles_equipment/mesh_editor.gd").new()
 var editor_ref: WeakRef=weakref(editor.geometry)
 editor.free()
 assert(editor_ref.get_ref()==null,"Permanent decoration editor destruction leaked its native geometry worker.")

func run() -> void:
 verify_native_owner_lifetime()
 verify_other_native_owners()
 # Capture classification must use full 20ms source blocks regardless of
 # render cadence, while explicit release retains the last partial block.
 assert(Capture.capture_chunk_size(800,48000)==0)
 assert(Capture.capture_chunk_size(960,48000)==960)
 assert(Capture.capture_chunk_size(1200,48000)==960)
 assert(Capture.capture_chunk_size(800,48000,true)==800)
 assert(Capture.capture_chunk_size(881,44100)==0)
 assert(Capture.capture_chunk_size(882,44100)==882)
 var mic: Node=Capture.shared(root)
 mic.configure({"microphone_device":"Default","microphone_mode":"manual","microphone_muted":false,"teacher_mic_sensitivity":1.0})
 assert(mic._device_available("Default"))
 mic.subscribe("manual_test",true)
 mic.subscribe("meter_test",true)
 var device: AudioStreamPlayer=mic.player
 assert(is_instance_valid(device) and mic.is_active())
 assert(not AudioServer.is_bus_mute(AudioServer.get_bus_index(Capture.BUS)))
 assert(is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Capture.BUS))))
 assert(AudioServer.is_bus_mute(AudioServer.get_bus_index(Capture.SINK)))
 device.stop()
 var stream:=AudioStreamGenerator.new();stream.mix_rate=48000;stream.buffer_length=.5
 device.stream=stream;device.play()
 mic.packet_ready.connect(func(pcm: PackedByteArray,data: Dictionary):packets+=1;pcm_bytes+=pcm.size();peak_rms=maxf(peak_rms,float(data.get("rms",0.0))))
 var generator: AudioStreamGeneratorPlayback=device.get_stream_playback()
 # Real gameplay settings pause the tree. This synthetic source exercises
 # the same audio effect and drain while paused (not a physical mic test).
 paused=true
 await process_frame
 assert(mic.can_process() and device.can_process(),"The meter source must remain active while singleplayer is paused")
 var live_meter_peak:=0.
 for block in 25:
  var frames:=PackedVector2Array();frames.resize(1920)
  for i in frames.size():
   var value:=sin(float(block*1920+i)*TAU*220.0/48000.0)*.08
   frames[i]=Vector2(value,value)
  generator.push_buffer(frames)
  await create_timer(.04).timeout
  live_meter_peak=maxf(live_meter_peak,mic.live_meter_rms())
 assert(live_meter_peak>.01,"Settings meter observes current audio independently of packet processing")
 assert(packets>10 and pcm_bytes>6400 and peak_rms>.01,"Actual capture effects must preserve microphone amplitude while settings pause gameplay")
 paused=false
 await process_frame
 var before:=int(mic.diagnostic.frames_received)
 mic.subscribe("meter_test",false)
 assert(mic.player==device and mic.is_active() and mic.consumers.has("manual_test"))
 assert(int(mic.diagnostic.frames_received)==before,"Closing another consumer must not clear recording state")
 var preferences: Dictionary=mic.preferences.duplicate();preferences.teacher_mic_sensitivity=1.5
 mic.configure(preferences)
 assert(mic.player==device and int(mic.diagnostic.frames_received)==before,"Sensitivity changes must not restart a valid recording")
 mic.drain_pending()
 # Settings actually received PCM while its meter was subscribed. Ending all
 # settings/recording consumers must leave the capture stream initialized,
 # without requiring gameplay to subscribe before the test closes.
 assert(mic.consumers.has("settings_handoff"),"Real settings frames must arm the device handoff")
 var prior_epoch:=int(mic.capture_epoch)
 mic.subscribe("manual_test",false)
 assert(mic.player==device and mic.is_active() and int(mic.capture_epoch)==prior_epoch)
 assert(not mic._has_recording_consumer(),"The handoff may not authorize PCM packets")
 var count_before:=packets
 var idle_frames:=PackedVector2Array();idle_frames.resize(1920)
 for i in idle_frames.size():
  idle_frames[i]=Vector2(.06,.06)
 generator.push_buffer(idle_frames)
 await create_timer(.05).timeout
 assert(mic.pending.is_empty() and packets==count_before,"Idle device must discard PCM without transmitting it")
 assert(mic.live_meter_rms()==0.,"An idle ready lease must not expose microphone level")
 # Gameplay claims the ready lease before releasing the settings handoff.
 mic.subscribe("device_ready",true)
 mic.subscribe("settings_handoff",false)
 assert(mic.player==device and mic.is_active() and int(mic.capture_epoch)==prior_epoch)
 mic.configure({"microphone_device":"Default","microphone_mode":"push_to_talk","microphone_muted":false})
 mic.subscribe("human_voice",true)
 assert(mic.player==device and int(mic.capture_epoch)==prior_epoch,"Settings-to-gameplay PTT must reuse the active device")
 mic.subscribe("npc_conversation",true)
 mic.subscribe("human_voice",false)
 assert(mic.consumers.has("npc_conversation"),"Human PTT release cannot remove the NPC recording consumer")
 mic.subscribe("npc_conversation",false)
 assert(mic.is_active(),"Idle ready lease must keep the device initialized")
 mic.subscribe("device_ready",false)
 assert(not mic.is_active())
 # Exhausted recovery stays bounded even when gameplay asks every frame.
 mic.subscribe("device_ready",true)
 mic._stop_device(false)
 mic.capture_attempts=Capture.MAX_CAPTURE_ATTEMPTS
 mic.next_start_at=0
 var stopped_epoch:=int(mic.capture_epoch)
 for attempt in 20:mic._sync_device()
 assert(int(mic.capture_epoch)==stopped_epoch and not mic.is_active(),"Automatic recovery must not loop indefinitely")
 mic.retry_capture()
 assert(int(mic.capture_epoch)==stopped_epoch+1 and int(mic.capture_attempts)==1,"Explicit retry starts a fresh bounded attempt")
 mic.subscribe("device_ready",false)
 # One brief onset must emit a final discard; otherwise an NPC stays paused.
 var vad=Activity.new();var packet:=PackedByteArray();packet.resize(640)
 var onset:=false
 for index in 3:onset=bool(vad.PushPcm(packet,true).get("onset",false)) or onset
 assert(onset)
 var discarded: Dictionary=vad.Flush()
 assert(discarded.get("discarded",false) and discarded.has("audio") and discarded.audio.is_empty() and not discarded.continued)
 # A 1.98-second normal pause remains one turn, then ends at two seconds.
 for index in 12:vad.PushPcm(packet,true)
 for index in 99:assert(not vad.PushPcm(packet,false).has("audio"))
 var ended: Dictionary=vad.PushPcm(packet,false)
 assert(ended.has("audio") and not ended.continued and not ended.audio.is_empty())
 vad.Release();vad=null
 # The final retry intentionally starts/stops a device within one frame.
 # Release synthetic playback and let AudioServer retire stopped streams
 # while the capture bus still exists before destroying the fixture.
 device.stream=null;generator=null;stream=null
 await create_timer(.1).timeout
 var processor_ref: WeakRef=weakref(mic.processor)
 var activity_ref: WeakRef=weakref(mic.activity)
 var mixer=preload("res://scripts/campus/voice/audio_voice_mixer.gd")
 var dsp_ref: WeakRef=weakref(mixer.processor())
 assert(dsp_ref.get_ref()!=null,"The shared native DSP is present")
 var temporary: Node=Capture.new();root.add_child(temporary);temporary.free()
 assert(dsp_ref.get_ref()!=null,"Destroying a temporary capture does not release process-wide DSP")
 root.remove_child(mic)
 assert(dsp_ref.get_ref()==null and processor_ref.get_ref()==null and activity_ref.get_ref()==null,"Autoload tree exit releases native wrappers before Mono shutdown")
 root.add_child(mic)
 assert(is_instance_valid(mic.processor) and is_instance_valid(mic.activity),"Re-entering the shared capture recreates native wrappers")
 processor_ref=weakref(mic.processor);activity_ref=weakref(mic.activity)
 mic.queue_free();await process_frame
 assert(processor_ref.get_ref()==null and activity_ref.get_ref()==null,"The active capture service releases native wrappers during queued destruction")
 await create_timer(.1).timeout
 print("MICROPHONE_CAPTURE_LIFECYCLE PASS (native ownership/re-entry, synthetic audio through real bus, independent consumers, two-second silence and short-onset recovery)")
 quit(0)
