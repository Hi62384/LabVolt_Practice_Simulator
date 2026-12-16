extends SceneTree
## Exercise the production workbench with each FIRST recorded Dec 11 response.
## The provider never supplies a replacement plan and deliberately refuses
## independent approval. This measures local recovery and request behavior,
## not fresh AI quality, provider latency, or reference visual parity.
const Generation=preload("res://scripts/campus/academics/animation_world_generation.gd")
const Contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const CORPUS:="res://tests/procedural_animation/recorded_director_failures_20261211.json"
var checks:=0
var failures: Array[String]=[]
var rows: Array=[]
var overflow_case: Dictionary={}

class FirstResponseProvider extends Node:
	var source: Dictionary={}
	var purposes: Array[String]=[]
	var compositions:=0
	var reviews:=0
	var review_packets: Array=[]
	var frame_calls:=0
	var frame_bytes:=0
	var last_candidate: Dictionary={}
	func ready_for_class() -> bool:return true
	func supports_lecture_frames() -> bool:return true
	func respond_lecture_frames(prompt: String,jpeg: PackedByteArray,timeout: float,output_limit: int,guard: Callable) -> Dictionary:
		frame_calls+=1;frame_bytes+=jpeg.size()
		var response:=respond_lecture_content(prompt,timeout,output_limit,"segment_review",guard)
		var prefix:=prompt.substr(0,prompt.rfind("\n["))
		var body: Variant=JSON.parse_string(prefix.substr(prefix.rfind("\n")+1))
		var restored:=decode_frame_evidence(body) if body is Dictionary else {"ok":false}
		var beats: Array=last_candidate.get("slide",{}).get("beats",[])
		var alignment_errors: Array=[]
		for frame: Dictionary in restored.get("frame_map",[]):
			var matching: Array=beats.filter(func(beat):return beat.get("id")==frame.get("beat"))
			if matching.size()!=1:alignment_errors.append("Unknown captured beat: "+str(frame.get("beat")));continue
			var windows: Dictionary=matching[0].get("animation_windows",{})
			var final: bool=not beats.is_empty() and matching[0].get("id")==beats.back().get("id")
			for element in frame.get("scene_times",{}):
				if not windows.get(element) is Array or windows[element].size()!=2:alignment_errors.append("Missing capture window: "+str(element));continue
				var at:=float(frame.scene_times[element]);var window: Array=windows[element]
				if at<float(window[0])-.001 or at>float(window[1])+.001 or (not final and at>=float(window[1])):alignment_errors.append(str(frame.beat)+" "+str(at)+" outside "+str(window))
		restored.beat_alignment_errors=alignment_errors
		if not review_packets.is_empty():review_packets.back().frame_evidence=restored
		return response
	# An independent decoder verifies the actual provider packet, not the
	# serializer's own intermediate objects. Digests cover all evidence.
	static func unpack_rows(packed: Dictionary) -> Array:
		var result: Array=[];result.resize(int(packed.get("count",0)))
		if packed.has("columns") or packed.has("sparse") or packed.has("repeated") or packed.has("common"):
			for i in result.size():result[i]=packed.get("common",{}).duplicate(true)
			for field in packed.get("columns",{}):
				var values: Array=packed.columns[field]
				if values.size()!=result.size():return []
				for i in result.size():result[i][field]=values[i]
			for field in packed.get("sparse",{}):
				var data: Array=packed.sparse[field]
				if data.size()!=2 or data[0].size()!=data[1].size():return []
				for i in data[0].size():
					var index:=int(data[0][i])
					if index<0 or index>=result.size() or result[index].has(field):return []
					result[index][field]=data[1][i]
			for field in packed.get("repeated",{}):
				for group in packed.repeated[field]:
					if not group is Array or group.size()!=2:return []
					for row_index in group[1]:
						var index:=int(row_index)
						if index<0 or index>=result.size() or result[index].has(field):return []
						result[index][field]=group[0]
			return result
		for entry in packed.get("originals",[]):
			if not entry is Array or entry.size()!=2 or int(entry[0])<0 or int(entry[0])>=result.size() or result[int(entry[0])]!=null:return []
			result[int(entry[0])]=entry[1]
		for table: Dictionary in packed.get("tables",[]):
			if table.rows.size()!=table.indices.size():return []
			for i in table.rows.size():
				var index:=int(table.indices[i])
				if index<0 or index>=result.size() or result[index]!=null or table.rows[i].size()!=table.fields.size():return []
				var row: Dictionary=table.common.duplicate(true)
				for field in table.fields.size():row[table.fields[field]]=table.rows[i][field]
				result[index]=row
		return result if result.all(func(row):return row is Dictionary) else []
	static func restore_tracks(item: Dictionary,pool: Array) -> bool:
		for channel in item.get("tracks",{}):
			var value: Variant=item.tracks[channel]
			if value is int or value is float:
				if int(value)<0 or int(value)>=pool.size() or float(value)!=float(int(value)):return false
				value=pool[int(value)]
			if not value is Array:return false
			if not value.is_empty() and not value[0] is Array:
				if value.size()%2!=0:return false
				var frames: Array=[]
				for i in range(0,value.size(),2):frames.append([value[i],value[i+1]])
				value=frames
			item.tracks[channel]=value.duplicate(true)
		return true
	static func decode_candidate(encoded: Dictionary) -> Dictionary:
		var candidate:=encoded.duplicate(true)
		var encoding: Dictionary=candidate.get("review_geometry_encoding",{})
		if encoding.get("kind")!="lossless_director_tables":return {"ok":false,"error":"Expected a documented reversible director packet."}
		candidate.erase("review_geometry_encoding")
		var slide: Dictionary=candidate.get("slide",{})
		if slide.has("beat_rows"):slide.beats=unpack_rows(slide.beat_rows);slide.erase("beat_rows")
		for element: Dictionary in slide.get("elements",[]):
			var scene: Dictionary=element.get("scene",{})
			if scene.has("object_rows"):scene.objects=unpack_rows(scene.object_rows);scene.erase("object_rows")
			for object: Dictionary in scene.get("objects",[]):
				var spatial: Variant=object.get("spatial")
				if spatial is Dictionary and spatial.has("node_rows"):
					spatial.nodes=unpack_rows(spatial.node_rows);spatial.erase("node_rows")
				if encoding.get("track_vectors",false):
					var pool: Array=scene.get("review_track_pool",[])
					if not restore_tracks(object,pool):return {"ok":false,"error":"Invalid object track"}
					if spatial is Dictionary:
						for node in spatial.get("nodes",[]):
							if not restore_tracks(node,pool):return {"ok":false,"error":"Invalid native track"}
			scene.erase("review_track_pool")
		if candidate.has("semantic_identity_rows"):
			var identities: Dictionary={}
			for identity: Dictionary in unpack_rows(candidate.semantic_identity_rows):
				var name: String=identity.semantic_name;identity.erase("semantic_name");identities[name]=identity
			candidate.erase("semantic_identity_rows");candidate.semantic_identities=identities
		if candidate.has("semantic_identity_groups"):
			var packed: Dictionary=candidate.semantic_identity_groups
			var identities: Dictionary=packed.originals.duplicate(true)
			for group: Dictionary in packed.groups:
				if group.names.size()!=group.indices.size():return {"ok":false,"error":"Identity group size does not match its body indices."}
				for i in group.names.size():
					var name: String=group.prefix+(("/"+str(group.names[i])) if not str(group.names[i]).is_empty() else "")
					var index:=int(group.indices[i])
					if identities.has(name) or index<0 or index>=group.bodies.size():return {"ok":false,"error":"Identity group contains an invalid or duplicate mapping."}
					identities[name]={"group":group.group,"body":str(group.group)+"_"+str(group.bodies[index])}
			candidate.erase("semantic_identity_groups");candidate.semantic_identities=identities
		if encoding.get("narration_from_beats",false):candidate.narration=" ".join(slide.get("beats",[]).map(func(beat):return str(beat.get("narration",""))))
		return {"ok":JSON.stringify(candidate).sha256_text()==encoding.get("candidate_sha256") and JSON.stringify(slide).sha256_text()==encoding.get("compiled_slide_sha256"),"candidate":candidate}
	static func decode_frame_evidence(encoded: Dictionary,include_payload: bool=false) -> Dictionary:
		var evidence:=encoded.duplicate(true)
		var encoding: Dictionary=evidence.get("review_evidence_encoding",{})
		if encoding.get("kind")!="lossless_director_evidence":return {"ok":false,"error":"Expected the full reversibly encoded visual evidence."}
		evidence.erase("review_evidence_encoding")
		var prefix: String=evidence.get("object_prefix","");evidence.erase("object_prefix")
		var ids: Array=evidence.get("object_ids",[]).map(func(id):return prefix+str(id));evidence.erase("object_ids")
		if evidence.has("frame_rows"):evidence.frames=unpack_rows(evidence.frame_rows);evidence.erase("frame_rows")
		for frame: Dictionary in evidence.get("frames",[]):
			if encoding.get("simulation_times_from_scene_times",false):frame.simulation_times=frame.scene_times.duplicate(true)
			var objects: Array=[]
			for index in frame.visible_objects:
				if int(index)<0 or int(index)>=ids.size():return {"ok":false,"error":"Visible object pool index is invalid."}
				objects.append(ids[int(index)])
			frame.visible_objects=objects
		if evidence.has("finding_rows"):
			for finding: Dictionary in unpack_rows(evidence.finding_rows):
				var frame_index:=int(finding.review_frame_index);var field: String=finding.review_field;var entry_index:=int(finding.review_entry_index)
				if frame_index<0 or frame_index>=evidence.frames.size() or entry_index<0:return {"ok":false,"error":"Finding locator is invalid."}
				finding.erase("review_frame_index");finding.erase("review_field");finding.erase("review_entry_index")
				var entries: Array=evidence.frames[frame_index].get_or_add(field,[])
				if entries.size()<=entry_index:entries.resize(entry_index+1)
				if entries[entry_index]!=null:return {"ok":false,"error":"Finding locator was duplicated."}
				entries[entry_index]=finding
			evidence.erase("finding_rows")
		var motion: Dictionary=evidence.get("motion",{})
		if motion.has("moving_object_rows"):
			var objects: Dictionary={}
			for object: Dictionary in unpack_rows(motion.moving_object_rows):
				var index:=int(object.object_index);object.erase("object_index")
				if index<0 or index>=ids.size():return {"ok":false,"error":"Motion object pool index is invalid."}
				objects[ids[index]]=object
			motion.erase("moving_object_rows");motion.moving_objects=objects
		if motion.has("event_rows"):motion.events=unpack_rows(motion.event_rows);motion.erase("event_rows")
		var layout_errors: Array=[]
		for frame: Dictionary in evidence.get("frames",[]):
			for issue: Dictionary in frame.get("layout_issues",[]):
				if issue.get("severity","error")=="error":layout_errors.append({"frame":frame.get("frame"),"code":issue.get("code"),"object_id":issue.get("object_id"),"actual":issue.get("actual",{})})
		var result: Dictionary={"ok":JSON.stringify(evidence).sha256_text()==encoding.get("evidence_sha256"),"frames":evidence.get("frames",[]).size(),"frame_map":evidence.get("frames",[]).map(func(frame):return {"frame":frame.get("frame"),"beat":frame.get("beat"),"scene_times":frame.get("scene_times",{})}),"motion_details_retained":motion.has("moving_objects") and motion.has("events"),"layout_errors":layout_errors,"wire_chars":JSON.stringify(encoded).length(),"decoded_chars":JSON.stringify(evidence).length()}
		if include_payload:result.evidence=evidence
		return result
	func respond_lecture_content(prompt: String,_timeout: float,_output_limit: int,purpose: String,_guard: Callable) -> Dictionary:
		purposes.append(purpose)
		if purpose=="segment_review":
			reviews+=1
			var offset:=prompt.rfind("\n[")
			var payload: Variant=JSON.parse_string(prompt.substr(offset+1)) if offset>=0 else null
			var decoded: Dictionary=decode_candidate(payload[0]) if payload is Array and payload.size()==1 and payload[0] is Dictionary else {"ok":false}
			var restored: Dictionary=decoded.get("candidate",{})
			last_candidate=restored
			review_packets.append({"fits_budget":Plans._fits_prompt(prompt),"prompt_chars":prompt.length(),"prompt_encoded_chars":JSON.stringify(prompt).length(),"wire_chars":JSON.stringify(payload).length(),"decoded_chars":JSON.stringify([restored]).length(),"roundtrip_exact":decoded.get("ok",false),"narration":restored.get("narration",""),"beat_count":restored.get("slide",{}).get("beats",[]).size(),"numeric_evidence_retained":restored.has("numerical_evidence"),"identities_retained":not restored.get("semantic_identities",{}).is_empty()})
			return {"ok":true,"text":JSON.stringify({"decisions":[{"id":"semantic_scene","valid":false,"reason":"This synthetic first-response replay deliberately refuses independent scientific approval.","problem_type":"visual"}]})}
		if purpose=="teaching_content":
			compositions+=1
			if compositions==1:return {"ok":true,"text":JSON.stringify(source)}
		return {"ok":false,"error":"Only the first recorded composition is available; no repair or replacement was supplied.","retryable":false}

func _initialize() -> void:run.call_deferred()

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func check_guidance() -> void:
	var candidate: Dictionary={"id":"scene","slide":{"elements":[{"id":"visual","scene":{"objects":[{"id":"first"},{"id":"second"}]}}]}}
	var samples: Array=[{"frame":1,"capture_source":"isolated_production_renderer","visible_objects":["visual.first"]},{"frame":2,"capture_source":"isolated_production_renderer","visible_objects":["visual.second"]}]
	var decision: Dictionary={"id":"scene","valid":true,"checks":[{"relationship":"A visible transition","objects":["visual.first"],"source":"rendered_frame","frame_index":1,"evidence":"The first structure is visible in the supplied first rendered tile."}]}
	check(Plans._director_reply_error(JSON.stringify({"decisions":[decision]}),[candidate],true,samples).is_empty(),"Exact visible frame citations pass")
	decision.checks[0].frame_index=2
	check(not Plans._director_reply_error(JSON.stringify({"decisions":[decision]}),[candidate],true,samples).is_empty(),"Cross-frame geometry citations require correction, not approval")
	decision.checks[0].frame_index=9
	check(not Plans._director_reply_error(JSON.stringify({"decisions":[decision]}),[candidate],true,samples).is_empty(),"Nonexistent rendered frame requires correction")
	check(not Plans._director_reply_error(JSON.stringify({"decisions":[decision,decision]}),[candidate],true,samples).is_empty(),"Multiple decisions for one candidate require correction")
	check(Plans._director_reply_error(JSON.stringify({"decisions":[{"id":"scene","valid":false,"reason":"Incorrect geometry"}]}),[candidate],true,samples).is_empty(),"A real scientific rejection is not a protocol retry")
	var budget:=Generation.RequestCapture.new()
	budget.request_ceiling=3
	check(budget.reserve_review_contract_retry() and not budget.reserve_review_contract_retry(),"Review contract correction is bounded to one per generation")
	budget.free()
	var Rendered=preload("res://scripts/campus/academics/rendered_presentation_review.gd")
	var visible: Array=[]
	for i in 24:visible.append("visual.part"+str(i))
	var evidence:=Rendered.provider_evidence({"samples":[{"frame":1,"beat":"beat1","visible_objects":visible,"focus_ids":["visual.part23","visual.hidden"]}]})
	check(evidence.frames[0].visible_objects[0]=="visual.part23" and "visual.hidden" not in evidence.frames[0].visible_objects,"Actual visible focus survives evidence truncation without inventing hidden geometry")
	var mixed: Array=[]
	for i in 24:
		var row: Dictionary={"id":"d1_item"+str(i),"type":"circle" if i%2==0 else "path","parent":"d1","x":float(i)*2.5,"tracks":{"alpha":[[0.,0.],[4.,0.],[4.25,1.],[7.65,1.],[8.,0.]]}}
		if i%3==0:row.fill="123456"
		if i%5==0:row.extra=null
		if i%7==0:row.points=[]
		if i%4==0:row.tracks.stroke=[[0.,1.],[1.,2.],[2.,1.]]
		mixed.append(row)
	var mixed_packed:=Plans._review_rows(mixed)
	check(JSON.stringify(FirstResponseProvider.unpack_rows(mixed_packed))==JSON.stringify(mixed),"Heterogeneous rows preserve exact values, nulls, and absent properties")
	var mixed_candidate: Dictionary={"id":"mixed","slide":{"elements":[{"id":"visual","scene":{"objects":mixed}}],"beats":[]}}
	var packed_mixed: Array=Plans._director_review_wire([mixed_candidate],{},{})
	var decoded_mixed:=FirstResponseProvider.decode_candidate(packed_mixed[0])
	check(decoded_mixed.get("ok",false) and JSON.stringify(decoded_mixed.get("candidate"))==JSON.stringify(mixed_candidate),"Shared tracks and heterogeneous columns restore the exact candidate digest")
	check(JSON.stringify(packed_mixed).length()<JSON.stringify([mixed_candidate]).length()*.85,"Track pooling and columns reduce the actual transport")
	var native_nodes: Array=[]
	for i in 12:native_nodes.append({"id":"part"+str(i),"type":"box","position":[i,0,0],"size":[1,1,1],"material":"metal","color":"82c8dc"})
	var native_candidate: Dictionary={"id":"native","narration":"The same twelve parts remain connected.","slide":{"elements":[{"id":"visual","kind":"animation","scene":{"objects":[{"id":"native","type":"spatial","spatial":{"nodes":native_nodes}}]}}],"beats":[{"id":"beat1","narration":"The same twelve parts remain connected."}]}}
	var native_wire: Array=Plans._director_review_wire([native_candidate],{},{})
	var native_decoded: Dictionary=FirstResponseProvider.decode_candidate(native_wire[0])
	check(native_decoded.get("ok",false) and JSON.stringify(native_decoded.get("candidate",{}))==JSON.stringify(native_candidate),"Nested native node tables restore every original geometry field and exact candidate digest")
	check(JSON.stringify(native_wire).length()<JSON.stringify([native_candidate]).length(),"Repeated native mesh dictionaries reduce review payload without losing geometry")
	var prompt:=Generation.semantic_prompt("Explain a DC-to-AC circuit and show a native assembly beside its shared current graph.","segment","standard",.85)
	check("assembly + graph" in prompt and "only two native assemblies can share" not in prompt,"Authoring guidance admits the supported mechanism and shared-model graph view")
	check("qualitative:true" in prompt and "omit those measurements" in prompt and "never invent volts, amps or ohms" in prompt,"Qualitative circuit guidance omits unsupported measurements")
	check("set_mode(target,mode:dc/ac)" in prompt and "reverse_probes changes measurement polarity only" in prompt,"Source-mode changes are distinguished from meter lead reversal")
	check("Reuse engine recipes and their panel IDs across beats" in prompt,"Authoring guidance favors reusable engine mechanisms")
	var action: Dictionary=Contract.response_format().schema.properties.beats.items.properties.actions.items
	check(action.properties.mode.enum==["dc","ac"] and "set_mode" in action.properties.op.enum,"The provider contract exposes the exact source-mode operation")
	check(Generation.semantic_prompt("Explain an atom.","topic","brief",.9).length()<6500,"Generic semantic authoring remains within its existing compact prompt budget")
	var fixture: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/animation_world/recorded_director_review_evidence_20261212.json"))
	check(fixture is Dictionary and fixture.get("provider_evidence") is Dictionary,"Actual production frame evidence before the text-size fix is retained for serializer regression")
	if fixture is Dictionary and fixture.get("provider_evidence") is Dictionary:
		var encoded:=Plans._director_visual_wire(fixture.provider_evidence)
		var decoded:=FirstResponseProvider.decode_frame_evidence(encoded)
		check(decoded.get("ok",false),"Packing actual layout failures preserves the entire original evidence digest")
		check(decoded.get("layout_errors",[]).size()==22 and int(decoded.get("frames",0))==8,"All22 observed readability failures and all8 frame mappings survive compression")
		check(JSON.stringify(encoded).length()<JSON.stringify(fixture.provider_evidence).length(),"Repeated observed diagnostics consume fewer transport characters without removing findings")
		print("RECORDED_DIRECTOR_EVIDENCE_CODEC "+JSON.stringify({"original_chars":JSON.stringify(fixture.provider_evidence).length(),"wire_chars":JSON.stringify(encoded).length(),"layout_errors_preserved":decoded.get("layout_errors",[]).size(),"roundtrip_exact":decoded.get("ok",false)}))

func replay(recording: Dictionary) -> void:
	var attempts: Variant=recording.get("attempts")
	check(attempts is Array and not attempts.is_empty() and attempts[0].get("source") is Dictionary,str(recording.id)+": exact first response exists")
	if not attempts is Array or attempts.is_empty() or not attempts[0].get("source") is Dictionary:return
	var source: Dictionary=attempts[0].source
	var original:=JSON.stringify(source)
	var script: String=" ".join(source.beats.map(func(beat):return str(beat.say)))
	var provider:=FirstResponseProvider.new();provider.source=source;root.add_child(provider)
	var result:=await Generation.generate(provider,script,"segment",func():return true,Callable(),{"semantic_authoring":true})
	var report: Dictionary=result.get("diagnostics",{})
	var previews: Array=result.get("preview_items",[])
	var preview_script: String=" ".join(previews.map(func(item):return str(item.get("narration",""))))
	var compilation: Array=report.get("semantic_compile_attempts",[])
	var row: Dictionary={"id":recording.id,"attempt":attempts[0].get("attempt",1),"requests":provider.purposes.size(),"purposes":provider.purposes.duplicate(),"compositions":provider.compositions,"reviews":provider.reviews,"frame_calls":provider.frame_calls,"frame_bytes":provider.frame_bytes,"review_packets":provider.review_packets.duplicate(true),"compile_attempts":compilation.size(),"original_words":script.split(" ",false).size(),"complete_preview":result.get("playable_preview",false) and not result.get("partial_preview",true),"exact_narration":result.get("narration","")==script and preview_script==script,"approved":result.get("ok",false),"coverage":report.get("coverage",{}),"elapsed_ms":report.get("elapsed_ms",0),"errors":result.get("errors",[]),"rendered_review_budget":report.get("validation_history",[]).filter(func(entry):return entry.get("rendered_review_budget") is Dictionary).map(func(entry):return entry.rendered_review_budget)}
	# Keep the exact structure rejection in CI output instead of hiding it
	# behind later recovery coverage errors.
	row.structure_failures=report.get("validation_history",[]).filter(func(entry):return entry.get("phase")=="structure" and not entry.get("ok",false)).map(func(entry):return entry.get("errors",[]))
	check(JSON.stringify(source)==original,str(recording.id)+": workbench leaves the original provider response immutable")
	check(provider.compositions==1,str(recording.id)+": all repairs are local; no second composition or replacement plan")
	check(provider.purposes==["teaching_content","segment_review"],str(recording.id)+": one composition and one independent review, got "+str(provider.purposes)+" / "+str(row.errors))
	check(provider.reviews==1,str(recording.id)+": the real independent-review branch executes")
	if DisplayServer.get_name()!="headless":check(provider.frame_calls==1 and provider.frame_bytes>1000,str(recording.id)+": native review receives the actual rendered JPEG instead of silently falling back to text")
	check(provider.review_packets.size()==1 and provider.review_packets[0].roundtrip_exact,str(recording.id)+": decoding the actual reviewer packet reproduces the complete original candidate and slide digests")
	if provider.review_packets.size()==1:
		var packet: Dictionary=provider.review_packets[0]
		check(packet.fits_budget and packet.wire_chars<packet.decoded_chars,str(recording.id)+": full review stays within unchanged transport caps through reversible compression")
		check(packet.narration==script and packet.beat_count>=ceili(float(row.original_words)/18.),str(recording.id)+": reviewer receives every exact spoken word and matched paced beat")
		check(packet.numeric_evidence_retained and packet.identities_retained,str(recording.id)+": reviewer retains physical/numeric diagnostics and semantic object mapping")
		if DisplayServer.get_name()!="headless":
			var frames: Dictionary=packet.get("frame_evidence",{})
			check(frames.get("ok",false),str(recording.id)+": decoded full frame evidence matches its original digest, including every camera/layout/numeric finding")
			check(int(frames.get("frames",0))>=2 and frames.get("motion_details_retained",false),str(recording.id)+": image review retains actual frame mapping and complete provided moving-object/event details")
			check(frames.get("layout_errors",["unavailable"]).is_empty(),str(recording.id)+": actual production review frames pass readability without waiving findings: "+JSON.stringify(frames.get("layout_errors",[])))
			check(frames.get("beat_alignment_errors",["unavailable"]).is_empty(),str(recording.id)+": every captured nonfinal endpoint stays inside its own narration window: "+JSON.stringify(frames.get("beat_alignment_errors",[])))
	check(compilation.size()==1 and compilation[0].get("ok",false),str(recording.id)+": the first recorded response compiles in one local attempt")
	check(report.get("pipeline")=="semantic_animation_v1",str(recording.id)+": actual semantic production pipeline handles the source")
	check(row.complete_preview,str(recording.id)+": every original clause is available in the rejected preview: "+str(row.errors))
	check(row.exact_narration,str(recording.id)+": returned and playable narration preserve every original word in order")
	check(not result.get("ok",false) and int(row.coverage.get("approved",0))==0 and not row.coverage.get("fully_approved",false),str(recording.id)+": a rejecting reviewer cannot award approval or teaching coverage")
	var session: Variant=result.get("session_state")
	check(session!=null and session.approved_items.is_empty() and not session.overall_review.get("ok",false),str(recording.id)+": host session retains no approved content")
	rows.append(row)
	print("RECORDED_DIRECTOR_GENERATION_CASE "+JSON.stringify(row))
	provider.queue_free();await process_frame

func check_rendered_budget_overflow(source: Dictionary) -> void:
	if DisplayServer.get_name()=="headless":return
	var provider:=FirstResponseProvider.new();provider.source=source;root.add_child(provider)
	var request: String="Explain the stated charge, time and current with the same two fixed flow experiments. Keep the quantities, units, counted crossings, and calculation synchronized throughout. ".repeat(14)
	var script: String=" ".join(source.beats.map(func(beat):return str(beat.say)))
	var result:=await Generation.generate(provider,request,"topic",func():return true,Callable(),{"semantic_authoring":true,"animation_length_mode":"standard"})
	var report: Dictionary=result.get("diagnostics",{})
	var budgets: Array=report.get("validation_history",[]).filter(func(entry):return entry.get("rendered_review_budget") is Dictionary)
	var captures: Array=report.get("rendered_captures",[])
	overflow_case={"requests":provider.purposes.duplicate(),"reviews":provider.reviews,"image_calls":provider.frame_calls,"budget_findings":budgets,"complete_preview":result.get("playable_preview",false) and not result.get("partial_preview",true),"narration_preserved":result.get("narration","")==script,"approved":result.get("ok",false),"errors":result.get("errors",[])}
	check(captures.any(func(capture):return capture.get("status")=="captured" and int(capture.get("image_bytes",0))>1000),"Overflow regression reaches actual captured pixels before testing the evidence boundary")
	check(budgets.size()==1 and int(budgets[0].rendered_review_budget.prompt_encoded_chars)>Plans.MAX_PROMPT_ENCODED_CHARS,"Rendered evidence overflow is reported explicitly against the unchanged budget")
	var retained:=false
	var folder: String=report.get("recovery_folder","")
	var directory:=DirAccess.open(folder) if not folder.is_empty() else null
	if directory!=null and budgets.size()==1:
		var expected: Variant=JSON.parse_string(JSON.stringify(budgets[0].rendered_review_budget))
		for filename in directory.get_files():
			if not filename.ends_with(".json"):continue
			var event: Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(filename)))
			if event is Dictionary and event.get("event")=="validation" and event.get("data",{}).get("rendered_review_budget") is Dictionary:
				retained=JSON.stringify(event.data.rendered_review_budget)==JSON.stringify(expected)
	check(retained,"Rendered-budget details are flushed in the durable validation checkpoint")
	overflow_case.durable_budget_finding=retained
	check(provider.purposes==["teaching_content"] and provider.frame_calls==0,"An oversized captured review spends no text-only substitute review or repair request")
	check(overflow_case.complete_preview and overflow_case.narration_preserved,"The complete exact spoken preview survives rendered review unavailability")
	check(not result.get("ok",false) and int(report.get("coverage",{}).get("approved",0))==0,"Rendered review overflow cannot promote a source-only approval")
	print("RECORDED_DIRECTOR_REVIEW_OVERFLOW "+JSON.stringify(overflow_case))
	provider.queue_free();await process_frame

func run() -> void:
	create_timer(150.).timeout.connect(func():printerr("RECORDED_DIRECTOR_GENERATION timeout");quit(1))
	check_guidance()
	var corpus: Variant=JSON.parse_string(FileAccess.get_file_as_string(CORPUS))
	check(corpus is Array and corpus.size()==10,"All ten Dec 11 first responses participate in the production workbench replay")
	if not corpus is Array:quit(1);return
	for recording: Dictionary in corpus:await replay(recording)
	await check_rendered_budget_overflow(corpus[2].attempts[0].source)
	var output:=OS.get_environment("LABVOLT_ANIMATION_TEST_OUTPUT")
	var file: FileAccess
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		file=FileAccess.open(output.path_join("recorded-director-generation.json"),FileAccess.WRITE)
		check(file!=null,"Production first-response replay report is writable")
	var report: Dictionary={"evidence":"Godot production workbench with synthetic in-process responses: each exact first recorded composition followed by deliberate independent rejection. No fresh model inference, paid TTS, or provider latency/cost claim.","checks":checks,"failures":failures,"passed":failures.is_empty(),"primary_cases":rows,"rendered_budget_overflow":overflow_case}
	if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	print("RECORDED_DIRECTOR_GENERATION "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks)+" cases="+str(rows.size()))
	quit(0 if failures.is_empty() else 1)
