extends RefCounted
## Evidence boundaries are explicit. Compilation, sampled state, pixels,
## reviewed meaning and audible delivery are distinct observations.

## Spatial regions are valid references; native node surface visibility and
## occlusion are not established by projected bounds and are not inferred.
static func _objects(spec: Dictionary) -> Array[String]:
	var ids: Array[String]=[]
	for element: Dictionary in spec.get("elements",[]):
		ids.append(str(element.get("id","")))
		var pending: Array=element.get("scene",{}).get("objects",[]).duplicate()
		var seen:=0
		while not pending.is_empty() and seen<192:
			var item: Variant=pending.pop_front();seen+=1
			if not item is Dictionary:continue
			ids.append(str(element.get("id",""))+"."+str(item.get("id","")))
			for field in ["objects","children"]:
				if item.get(field) is Array:pending.append_array(item[field])
	return ids

static func _frame_sample(samples: Array,number: int) -> Dictionary:
	for sample in samples:
		if sample is Dictionary and (sample.get("frame") is float or sample.get("frame") is int):
			if float(sample.frame)==float(number):return sample
	return {}

static func _visible_reference(reference: String,candidate: Dictionary,frame: Dictionary) -> bool:
	var visible: Variant=frame.get("visible_objects")
	if not visible is Array:return false
	var container: bool=candidate.get("slide",{}).get("elements",[]).any(func(element):return element is Dictionary and element.get("id")==reference)
	if container:return visible.any(func(id):return id is String and str(id).begins_with(reference+"."))
	return reference in visible

static func _sampled_reference(reference: String,candidate: Dictionary) -> bool:
	for row in candidate.get("numerical_evidence",[]):
		if not row is Dictionary or int(row.get("sample_count",0))<1:continue
		var element:=str(row.get("element",""))
		if element==reference:return true
		for side in ["source","target"]:
			if row.get(side) is Dictionary and element+"."+str(row[side].get("object",""))==reference:return true
	return false

## Frame metadata comes from the same capture whose pixels were supplied.
## A valid frame number alone is not evidence that a cited object was visible.
static func review_evidence_error(decision: Dictionary,candidate: Dictionary,rendered: bool,frame_samples: Array=[]) -> String:
	if not decision.get("valid",false):return ""
	var checks: Variant=decision.get("checks")
	if not checks is Array or checks.is_empty() or checks.size()>12:return "Approval needs concrete checks of the depicted relationships, not only a general reason."
	var ids:=_objects(candidate.get("slide",{}))
	var requirements: Array=candidate.get("animation_world_story_context",{}).get("required_relationships",[])
	var covered: Array=[]
	var rendered_checks:=0
	for check in checks:
		if not check is Dictionary:return "Every review check must identify its relationship, objects, evidence and source."
		var relationship: Variant=check.get("relationship")
		if relationship is int or relationship is float:
			if float(relationship)!=floorf(float(relationship)) or int(relationship)<1 or int(relationship)>requirements.size():return "A review check names an invalid required relationship number."
			relationship=str(requirements[int(relationship)-1])
		if not relationship is String or str(relationship).strip_edges().is_empty():return "A review check omitted its relationship."
		if not check.get("evidence") is String or str(check.evidence).strip_edges().length()<20 or str(check.evidence).length()>1600:return "A review check needs a concrete visible state or change."
		var references: Variant=check.get("objects")
		if not references is Array or references.is_empty() or references.size()>12 or references.any(func(id):return not id is String or id not in ids):return "A review check refers to missing or unspecified geometry."
		var source:=str(check.get("source",""))
		if source not in ["source_spec","sampled_state","rendered_frame"]:return "A review check must distinguish source specification, sampled state and actual rendered frames."
		if source=="rendered_frame":
			if not rendered:return "The reviewer claimed to inspect pixels that were not supplied."
			var frame: Variant=check.get("frame_index")
			if not (frame is int or frame is float) or float(frame)!=floorf(float(frame)) or int(frame)<1:return "A rendered check needs an actual supplied frame number."
			var sample:=_frame_sample(frame_samples,int(frame))
			if sample.is_empty() or sample.get("capture_source")!="isolated_production_renderer":return "A rendered check needs metadata for an actual supplied production-renderer frame."
			if references.any(func(reference):return not _visible_reference(str(reference),candidate,sample)):return "A rendered check cites geometry that was not visible in its supplied frame."
			rendered_checks+=1
		if source=="sampled_state" and references.any(func(reference):return not _sampled_reference(str(reference),candidate)):return "The reviewer cited an object without supplied numerical samples for that object."
		covered.append(str(relationship))
	for required in requirements:
		if str(required) not in covered:return "Review omitted a required relationship: "+str(required)
	if rendered and rendered_checks==0:return "Rendered review needs at least one grounded rendered_frame check; source-only approval does not assess the supplied pixels."
	return ""

## A host-created receipt binds an accepted decision to the exact authored
## source. Transport completion and provider assertions cannot create one.
static func review_receipt(decision: Dictionary,candidate: Dictionary,rendered: bool,frame_samples: Array=[]) -> Dictionary:
	var error:=review_evidence_error(decision,candidate,rendered,frame_samples)
	var valid: bool=decision.get("valid",false) and error.is_empty()
	var checks: Array=[]
	var referenced_frames: Array=[]
	var frame_ids: Array=[]
	var requirements: Array=candidate.get("animation_world_story_context",{}).get("required_relationships",[])
	if valid:
		for original: Dictionary in decision.checks:
			var check: Dictionary={}
			for field in ["relationship","objects","evidence","source","frame_index"]:
				if original.has(field):check[field]=original[field]
			if check.relationship is int or check.relationship is float:check.relationship=requirements[int(check.relationship)-1]
			checks.append(check.duplicate(true))
			if check.source=="rendered_frame" and int(check.frame_index) not in frame_ids:
				frame_ids.append(int(check.frame_index))
				var frame:=_frame_sample(frame_samples,int(check.frame_index))
				var retained: Dictionary={}
				for field in ["frame","beat","beat_index","fraction","scene_times","simulation_times","presentation_seconds","capture_source","visible_objects"]:
					if frame.has(field):retained[field]=frame[field]
				referenced_frames.append(retained.duplicate(true))
	return {"candidate_id":str(candidate.get("id","")),"source_sha256":JSON.stringify(candidate.get("slide",{})).sha256_text(),"valid":valid,"validation_status":"unavailable" if not error.is_empty() else "approved" if valid else "rejected","validation_error":error,"reason":str(decision.get("reason","")).left(1600),"review_input":"rendered_frames" if rendered else "text","rendered_review":valid and rendered and not referenced_frames.is_empty(),"checks":checks,"referenced_frames":referenced_frames,"supplied_frame_count":frame_samples.size() if rendered else 0}

static func compact_numerical(document: Dictionary) -> Array:
	var rows: Array=[]
	var evidence: Dictionary=document.get("generation_validation",{}).get("numerical_evidence",{})
	for element in evidence:
		var report: Dictionary=evidence[element]
		for relation: Dictionary in report.get("relationships",{}).get("relations",[]):
			if rows.size()>=12:return rows
			rows.append({"element":element,"relation":relation.get("id",""),"passed":relation.get("passed",false),"sample_count":relation.get("sample_count",0),"maximum_residual":relation.get("maximum_residual",null),"worst_sample":relation.get("worst_sample",{}),"source":relation.get("source",{}),"target":relation.get("target",{})})
	return rows

static func _layer(status: String,evidence: Variant,limitations: String="") -> Dictionary:
	return {"status":status,"evidence":evidence,"limitations":limitations}

static func generation_layers(report: Dictionary,items: Array) -> Dictionary:
	var coverage: Dictionary=report.get("coverage",{})
	var planned:=int(coverage.get("planned",0))
	var available:=items.size()
	var layers: Dictionary={"document":_layer("passed" if planned>0 and available==planned else "failed" if planned>0 else "unavailable",{"renderable":available,"planned":planned},"Renderable previews may still fail scientific, layout or semantic checks.")}
	var selected: Dictionary={}
	for item: Dictionary in items:
		var id:=str(item.get("scene_id","scene_1"))
		var hash:=JSON.stringify(item.get("slide",{})).sha256_text()
		for audit: Dictionary in report.get("storyboard_audits",[]):
			if str(audit.get("scene_id",""))==id and str(audit.get("source_sha256",""))==hash:selected[id]=audit
	var numeric_rows: Array=[];var layout_rows: Array=[];var choreography_rows: Array=[]
	var numeric_failed:=false;var layout_failed:=false;var choreography_failed:=false
	var numeric_missing:=selected.size()<planned;var layout_missing:=numeric_missing;var choreography_missing:=numeric_missing
	for id in selected:
		var audit: Dictionary=selected[id]
		var numeric: Dictionary=audit.get("numerical_evidence",{})
		if numeric.is_empty():numeric_missing=true
		for element in numeric:
			var evidence: Dictionary=numeric[element]
			numeric_failed=numeric_failed or not evidence.get("ok",false)
			numeric_rows.append({"scene":id,"element":element,"sample_count":evidence.get("sample_count",0),"relationships":evidence.get("relationships",{})})
		var layout: Dictionary=audit.get("layout",{})
		layout_missing=layout_missing or layout.get("status")!="sampled"
		layout_failed=layout_failed or layout.get("issues",[]).any(func(issue):return issue.get("severity","error")=="error")
		layout_rows.append({"scene":id,"report":layout})
		var progression: Dictionary=audit.get("progression",{})
		choreography_missing=choreography_missing or progression.get("status")!="sampled"
		choreography_failed=choreography_failed or not progression.get("errors",[]).is_empty()
		choreography_rows.append({"scene":id,"status":progression.get("status","unavailable"),"errors":progression.get("errors",[]),"timing_source":progression.get("timing_source","representative_estimate")})
	layers.mathematical_physical=_layer("failed" if numeric_failed else "unavailable" if numeric_missing else "passed",numeric_rows,"Bounded numerical counterexample checks; undeclared physical relationships and arbitrary subject accuracy remain unverified.")
	layers.layout_readability=_layer("failed" if layout_failed else "unavailable" if layout_missing else "passed",layout_rows,"Actual font geometry and sampled trajectories; finite sampling does not prove every intermediate state or 3D occlusion.")
	layers.choreography=_layer("failed" if choreography_failed else "unavailable" if choreography_missing else "passed",choreography_rows,"Pre-speech timing uses estimated durations until measured audio is prepared.")
	var reviewed: Dictionary={}
	for item: Dictionary in items:
		var id:=str(item.get("scene_id","scene_1"))
		var hash:=JSON.stringify(item.get("slide",{})).sha256_text()
		for receipt in report.get("review_receipts",[]):
			if not receipt is Dictionary or str(receipt.get("scene_id",""))!=id or str(receipt.get("source_sha256",""))!=hash:continue
			# Receipts are appended chronologically. An unavailable/rejected
			# later attempt must not inherit an earlier passing receipt.
			reviewed[id]=receipt
	var reviewed_all:=planned>0 and reviewed.size()==planned and reviewed.values().all(func(row):return row.get("valid",false) and row.get("validation_status")=="approved")
	var rendered:=reviewed_all and reviewed.values().all(func(row):return row.get("rendered_review",false) and not row.get("referenced_frames",[]).is_empty())
	var rejected:=reviewed.values().any(func(row):return row.get("validation_status")=="rejected")
	layers.rendered_visual=_layer("passed" if rendered and coverage.get("fully_approved",false) else "failed" if rendered else "unavailable",reviewed,"A matching selected-source receipt must contain validated checks citing visible geometry in actual supplied frames. Image transport completion alone is not rendered review.")
	layers.narration_playback=_layer("pending",{},"Speech availability, audible timing and cue continuity are checked after audio preparation and playback.")
	layers.semantic_review=_layer("passed" if reviewed_all and coverage.get("fully_approved",false) else "failed" if rejected or reviewed_all else "unavailable",{"approved_scenes":coverage.get("approved",0),"planned_scenes":planned,"review_inputs":reviewed},"Independent model review is evidence, not a proof; checks belong to the exact selected source and every required relationship.")
	return layers
