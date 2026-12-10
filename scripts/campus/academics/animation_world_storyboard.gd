extends RefCounted
## Animation World only: separate renderability from educational admission.
## Drafts are still compiled by the production scene/beat compilers, never
## executed as model-authored code or promoted into a lecture.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const MathText=preload("res://scripts/campus/academics/speech_math.gd")
const Ledger=preload("res://scripts/campus/academics/animation_world_ledger.gd")
const GraphGeometry=preload("res://scripts/procedural_animation/graph_geometry.gd")
const Choreography=preload("res://scripts/campus/academics/animation_choreography.gd")
const VisualLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
const PresentationLayout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const PresentationEvidence=preload("res://scripts/campus/academics/presentation_evidence.gd")
const READABLE_AREA:=Rect2(0.,76.,960.,427.)
const MAX_TEXT_OCCUPANCY:=0.34

static func normalized(text: String) -> String:
	return RegEx.create_from_string("\\s+").sub(Speech.presentation_text(MathText.display(text))," ",true).strip_edges()

static func compile_draft(item: Dictionary,stage: Dictionary) -> Dictionary:
	var spec: Variant=item.get("slide")
	if not stage.has("animation_world_text") or not Slide.generated_input_error(spec).is_empty():return {}
	var source:=Slide.normalize_generated(spec)
	source.prepared_direct=true
	source.session_id=str(stage.get("presentation_session_id",""))
	# Malformed optional storyboard windows must not reach the runtime.
	# They can be omitted in a clearly unvalidated preview only.
	if not window_errors(source).is_empty():
		for beat: Dictionary in source.beats:beat.erase("animation_windows")
	var document:=Slide.compile(source,int(stage.get("index",0)))
	var preview_notes: Array=[]
	if not document.get("ok",false):
		# The original candidate remains in the ledger. Only a failed
		# presentation wrapper may be removed, and only if the entire
		# underlying declarative geometry compiles. Never alter physics.
		var fallback: Dictionary=source.duplicate(true)
		for element: Dictionary in fallback.elements:
			if element.get("kind")!="animation" or not element.get("scene") is Dictionary or not element.scene.has("composition"):continue
			var original:=Document.compile(element.scene)
			if original.get("ok",false):continue
			var issue: Dictionary=original.get("issues",[{}])[0] if not original.get("issues",[]).is_empty() else {}
			if issue.get("code")!="composition_layout":continue
			var bare: Dictionary=element.scene.duplicate(true)
			bare.erase("composition")
			if not Document.compile(bare).get("ok",false):continue
			element.scene=bare
			preview_notes.append(str(element.id)+": automatic composition failed; diagnostic uses original safe geometry without presentation framing.")
		if preview_notes.is_empty():return {}
		source=Slide.normalize_generated(fallback)
		if not window_errors(source).is_empty():
			for beat: Dictionary in source.beats:beat.erase("animation_windows")
		document=Slide.compile(source,int(stage.get("index",0)))
	if not document.get("ok",false):return {}
	if normalized(str(document.get("narration","")))!=normalized(str(stage.animation_world_text)):return {}
	if not document.get("elements",[]).any(func(element):return element.get("kind","") in ["animation","diagram","equation"]):return {}
	var preview: Dictionary={"id":str(item.get("id","debug_preview")),"method":"brief_explanation","purpose":str(item.get("purpose","Debug preview")),"narration":str(document.narration),"slide":source,"prepared_slide":document,"slide_document":document,"preview_only":true,"completion_requirements":[]}
	if not preview_notes.is_empty():preview.preview_limitations=preview_notes;document.preview_limitations=preview_notes
	document.origin="animation_world_unvalidated_preview"
	document.preview_only=true
	return preview

## Windows refer to authored scene seconds, NOT guessed speech seconds.
## Only forward bounded windows on scenes without autonomous pause cues are
## allowed. Ordinary continuous playback remains available for cyclic or
## stateful demonstrations.
static func window_errors(spec: Dictionary) -> Array[String]:
	var errors: Array[String]=[]
	var scenes: Dictionary={}
	for element in spec.get("elements",[]):
		if not element is Dictionary or not element.get("id") is String:return ["Malformed storyboard element."]
		if element.get("kind","")=="animation" and element.get("scene") is Dictionary:scenes[str(element.id)]=element.scene
	var last: Dictionary={}
	var visible: Array=[]
	var previous_stage:=-1
	for beat in spec.get("beats",[]):
		if not beat is Dictionary or not Slide._valid_stage(beat.get("stage",0)):return ["Malformed storyboard beat."]
		for field in ["hide_ids","reveal_ids","animation_commands"]:
			if not beat.get(field,[]) is Array:return ["Malformed storyboard beat "+field+"."]
		var stage:=int(beat.get("stage",0))
		if previous_stage!=stage:
			visible=visible.filter(func(id):return spec.elements.any(func(element):return element.id==id and element.get("persistent",false)))
		previous_stage=stage
		for target in beat.get("hide_ids",[]):visible.erase(target)
		for target in beat.get("reveal_ids",[]):
			if target not in visible:visible.append(target)
		var windows: Variant=beat.get("animation_windows",{})
		if not windows is Dictionary or windows.size()>4:
			errors.append("animation_windows must map at most four animation IDs to [start,end] seconds.")
			continue
		for id in windows:
			var value: Variant=windows[id]
			if not id is String or not scenes.has(id) or not value is Array or value.size()!=2:
				errors.append("Invalid storyboard window target "+str(id)+".");continue
			if id not in visible:errors.append("Storyboard window "+id+" refers to a hidden animation.")
			var scene: Dictionary=scenes[id]
			var duration: Variant=scene.get("duration")
			if not Document._number(duration,1.,180.) or not Document._number(value[0],0.,float(duration)) or not Document._number(value[1],0.,float(duration)) or float(value[1])<float(value[0]):
				errors.append("Window for "+id+" must be forward and within its scene duration.");continue
			if float(value[0])+0.001<float(last.get(id,0.)) and beat.get("transition","") not in ["reset_replay","return_state"]:errors.append("Window for "+id+" runs backward; declare reset_replay or return_state for a deliberate discontinuity.")
			last[id]=float(value[1])
			if scene.get("cues",[]) is Array and scene.get("cues",[]).any(func(cue):return cue is Dictionary and cue.get("pause",false)):
				errors.append("Window "+id+" cannot override autonomous pause cues.")
			for action in beat.get("animation_commands",[]):
				if not action is Dictionary or not action.get("command") is Dictionary:
					errors.append("Malformed storyboard command.");continue
				if action.get("target","")==id and action.command.get("op","") not in ["play","pause","highlight"]:
					errors.append("Window "+id+" cannot be combined with scene edits, seeks, or parameter commands on the same beat.")
	return errors

static func _visible_labels(player: RefCounted) -> Dictionary:
	var state:=VisualLayout.sample(player,Transform2D.IDENTITY,READABLE_AREA)
	var words:=0
	var occupied_area:=0.
	var smallest_font:=INF
	var regions: Array=[0.,0.,0.,0.,0.,0.]
	for label: Dictionary in state.labels:
		words+=maxi(1,str(label.text).split(" ",false).size())
		var box: Rect2=label.rect
		occupied_area+=box.intersection(READABLE_AREA).get_area()
		smallest_font=minf(smallest_font,float(label.font_pixels))
		for region_index in 6:
			var cell:=Rect2(float(region_index%3)*320.,76.+float(region_index/3)*213.5,320.,213.5)
			regions[region_index]+=box.intersection(cell).get_area()/cell.get_area()
	var issues:=VisualLayout.sample_issues(state,18.)
	var overlaps: Array[String]=[]
	var arrow_overlaps: Array[String]=[]
	for issue: Dictionary in issues:
		if issue.code=="label_overlap":overlaps.append(str(issue.field))
		if issue.code=="label_ink_obstruction":arrow_overlaps.append(str(issue.field))
	var plots: Array=[]
	for graph: Dictionary in state.graphs:
		plots.append({"object_id":graph.id,"width":graph.plot_pixels.x,"height":graph.plot_pixels.y,"axis_font":20.})
	return {"count":state.labels.size(),"words":words,"overlaps":overlaps,"arrow_overlaps":arrow_overlaps,"text_occupancy":occupied_area/READABLE_AREA.get_area(),"max_region_occupancy":regions.max(),"smallest_font":smallest_font if is_finite(smallest_font) else 0.,"graph_plots":plots,"issues":issues,"semantic_units":state.semantic_units.size()}

static func _display_dimensions(options: Dictionary) -> Vector2:
	# The review contact sheet is a thumbnail, not the learner's display.
	# Callers with an actual workbench/whiteboard size can supply it here.
	var value: Variant=options.get("display_size",Vector2(1600.,700.))
	var dimensions:=Vector2(1600.,700.)
	if value is Vector2 or value is Vector2i:dimensions=Vector2(value)
	elif value is Array and value.size()==2 and Document._number(value[0],1.,8192.) and Document._number(value[1],1.,8192.):dimensions=Vector2(float(value[0]),float(value[1]))
	return dimensions if dimensions.is_finite() and dimensions.x>0. and dimensions.y>0. else Vector2(1600.,700.)

static func _focused_graph(player: RefCounted,element_id: String,id: String,focus: Array) -> bool:
	if focus.is_empty() or element_id in focus:return true
	var target:=id
	while not target.is_empty():
		if element_id+"."+target in focus:return true
		target=str(player.objects.get(target,{}).get("parent",""))
	return false

static func _outer_text(element: Dictionary,mapping: Transform2D,allowed: Rect2) -> Array:
	var labels: Array=[]
	var font: Font=ThemeDB.fallback_font
	var region: Rect2=element.rect
	var gain:=minf(mapping.x.length(),mapping.y.length())
	if element.has("math_operations"):
		for index in element.math_operations.size():
			var operation: Array=element.math_operations[index]
			if operation[0]!="text":continue
			var pixels:=int(operation[3])
			var baseline: Vector2=region.position+operation[2]
			var rect:=Rect2(baseline-Vector2(0.,font.get_ascent(pixels)),Vector2(font.get_string_size(str(operation[1]),HORIZONTAL_ALIGNMENT_LEFT,-1.,pixels).x,font.get_height(pixels)))
			var label:=VisualLayout._label(str(element.id)+"::math::"+str(index),str(element.id),rect,mapping,float(pixels)*gain,"equation",str(operation[1]))
			label.allowed=allowed;labels.append(label)
		return labels
	var pixels:=int(element.get("font_size",34))
	var baseline:=region.position+Vector2(12.,10.+font.get_ascent(pixels))
	var index:=0
	for text in str(element.get("text","")).split("\n",true):
		var rect:=Rect2(baseline-Vector2(0.,font.get_ascent(pixels)),Vector2(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,pixels).x,font.get_height(pixels)))
		var label:=VisualLayout._label(str(element.id)+"::line::"+str(index),str(element.id),rect,mapping,float(pixels)*gain,"slide_text",text)
		label.allowed=allowed;labels.append(label)
		baseline.y+=float(element.get("line_height",font.get_height(pixels)))
		index+=1
	return labels

## Reproduce the outer educational renderer, including element cells,
## stage visibility, authored windows and the destination's uniform fit.
## A readable 24px source label can become 7px inside a small slide cell.
static func presentation_layout_report(spec: Dictionary,options: Dictionary={}) -> Dictionary:
	if not spec.get("beats",[]) is Array or spec.get("beats",[]).is_empty():return {"ok":false,"status":"unavailable","issues":[],"samples":[],"sample_count":0,"reason":"Narration beats are required to reconstruct visible slide regions; source layout evidence remains available."}
	var source:=Slide.normalize_generated(spec)
	source.prepared_direct=true
	var document:=Slide.compile(source,0)
	if not document.get("ok",false):return {"ok":false,"status":"unavailable","issues":[],"samples":[],"reason":"Presentation must compile before measuring its outer display layout."}
	var dimensions:=_display_dimensions(options)
	var gain:=minf(dimensions.x/1600.,dimensions.y/700.)
	var frame:=Transform2D(0.,Vector2.ONE*gain,0.,(dimensions-Vector2(1600.,700.)*gain)*.5)
	var players: Dictionary={}
	for element: Dictionary in document.get("elements",[]):
		if element.kind!="animation":continue
		var player:=Player.new()
		if player.load_scene(element.scene):player.playing=false;players[element.id]=player
	var issues: Array=[];var seen: Dictionary={};var samples: Array=[]
	var elapsed:=0.;var demonstration_elapsed:=0.
	var source_times: Dictionary={}
	for id in players:source_times[id]=Document.layout_sample_times(players[id].scene)
	for beat_index in document.get("beats",[]).size():
		var beat: Dictionary=document.beats[beat_index]
		var current:=Slide.apply_beat(document,beat_index)
		for action: Dictionary in beat.get("animation_commands",[]):
			if players.has(action.get("target","")):players[action.target].command(action.command)
		var starts: Dictionary={}
		for id in players:starts[id]={"clock":players[id].clock,"speed":players[id].speed,"playing":players[id].playing}
		var seconds:=PresentationEvidence.beat_duration(beat,beat_index,options)
		var spoken:=maxf(.05,seconds-float(beat.get("inspection_ms",0))*.001)
		var parts:=PresentationEvidence._parts(beat_index,options)
		if not parts.is_empty():
			seconds=float(parts[-1].start)+float(parts[-1].duration)+float(parts[-1].hold)
			spoken=float(parts[-1].spoken_start)+float(parts[-1].duration)
		var timing: Dictionary={"duration":seconds,"spoken_duration":spoken,"parts":parts}
		var windows: Dictionary=beat.get("animation_windows",{})
		var fractions: Array[float]=[0.,.125,.25,.375,.5,.625,.75,.875,1.]
		for id in players:
			var start:=float(starts[id].clock)
			var finish:=start+(spoken*float(starts[id].speed) if starts[id].playing else 0.)
			if windows.has(id) and windows[id] is Array and windows[id].size()==2:start=float(windows[id][0]);finish=float(windows[id][1])
			if finish-start<.0001:continue
			for at in source_times[id]:
				if at<start or at>finish or fractions.size()>=33:continue
				var fraction: float=(at-start)/(finish-start)
				if fraction not in fractions:fractions.append(fraction)
		fractions.sort()
		for fraction in fractions:
			for id in players:
				var at:=float(starts[id].clock)
				if windows.has(id) and windows[id] is Array and windows[id].size()==2:at=lerpf(float(windows[id][0]),float(windows[id][1]),fraction)
				elif starts[id].playing:at+=spoken*fraction*float(starts[id].speed)
				players[id].seek(at,demonstration_elapsed+spoken*fraction)
			var actual_seconds:=elapsed+PresentationEvidence.offset_for_fraction(timing,fraction)
			var state: Dictionary={"labels":[],"shapes":[],"graphs":[],"semantic_units":[],"scene_time":demonstration_elapsed+spoken*fraction}
			var cells: Array=[]
			for element: Dictionary in current.get("elements",[]):
				if element.id not in current.get("visible_ids",[]):continue
				var region: Rect2=element.rect
				var expanded:=str(current.get("expanded_animation",""))
				if not expanded.is_empty():
					if expanded!=str(element.id):continue
					region=Slide.CONTENT
				var allowed: Rect2=frame*region
				if element.kind!="animation":
					if element.kind in ["text","equation"]:state.labels.append_array(_outer_text(element,frame,allowed))
					continue
				if not players.has(element.id):continue
				var player: RefCounted=players[element.id]
				var mapping:=frame*PresentationLayout.transform(region,bool(element.get("presentation_mode",false)))
				var inner:=VisualLayout.sample(player,mapping,allowed)
				var smallest:=INF
				for label: Dictionary in inner.labels:
					label.id=str(element.id)+"."+str(label.id);label.owner=str(element.id)+"."+str(label.owner)
					smallest=minf(smallest,float(label.font_pixels))
				for shape: Dictionary in inner.shapes:shape.id=str(element.id)+"."+str(shape.id)
				for graph: Dictionary in inner.graphs:
					graph.primary=_focused_graph(player,str(element.id),str(graph.id),beat.get("focus_ids",[]))
					graph.id=str(element.id)+"."+str(graph.id)
				state.labels.append_array(inner.labels);state.shapes.append_array(inner.shapes);state.graphs.append_array(inner.graphs)
				for unit in inner.semantic_units:state.semantic_units.append(str(element.id)+"."+str(unit))
				cells.append({"element":str(element.id),"rect_pixels":[allowed.position.x,allowed.position.y,allowed.size.x,allowed.size.y],"artwork_scale":mapping.x.length(),"minimum_font_pixels":smallest if is_finite(smallest) else null})
			for issue: Dictionary in VisualLayout.sample_issues(state,18.):
				# A small secondary graph remains possible when its labels are
				# readable and it has an adequate actual inset plot. A focused
				# instructional graph always receives the full readability gate.
				if issue.code=="graph_plot_size":
					for graph: Dictionary in state.graphs:
						if graph.id==issue.field and not graph.primary and graph.plot_pixels.x>=120. and graph.plot_pixels.y>=70.:
							issue.severity="warning";issue.code="supporting_graph_inset"
							issue.message="A secondary inset uses a small plotting area; the focused explanation and all labels remain subject to full readability checks."
				issue.beat_id=str(beat.id);issue.viewport_pixels=[dimensions.x,dimensions.y];issue.coordinate_space="display_pixels"
				var key:=str(issue.code)+":"+str(issue.field)
				if not seen.has(key) and issues.size()<80:seen[key]=true;issues.append(issue)
			samples.append({"beat":str(beat.id),"fraction":fraction,"presentation_seconds":actual_seconds/clampf(float(options.get("playback_rate",1.)),.1,4.),"demonstration_seconds":demonstration_elapsed+spoken*fraction,"cells":cells,"visible_labels":state.labels.size(),"graphs":state.graphs.map(func(graph):return {"id":graph.id,"plot_pixels":[graph.plot_pixels.x,graph.plot_pixels.y],"primary":graph.primary})})
		elapsed+=seconds;demonstration_elapsed+=spoken
	return {"ok":not issues.any(func(issue):return issue.severity=="error"),"status":"sampled","issues":issues,"samples":samples,"sample_count":samples.size(),"viewport_pixels":[dimensions.x,dimensions.y],"timing_source":str(options.get("timing_source","representative_estimate")),"limitations":"Actual outer composition and sampled source evaluator transforms at the supplied display size. Does not establish glyph occlusion or exact speech alignment when timings are estimated."}

## Sample the same evaluator the renderer uses. This is a bounded readability
## and choreography check, not a claim that code can verify arbitrary science.
static func audit(spec: Dictionary,options: Dictionary={}) -> Dictionary:
	var errors:=window_errors(spec)
	var samples: Array=[]
	var findings: Array=[]
	var scenes: Dictionary={}
	var numerical: Dictionary={}
	var layout_findings: Dictionary={}
	var has_presentation: bool=spec.get("beats",[]) is Array and not spec.get("beats",[]).is_empty()
	for element: Dictionary in spec.get("elements",[]):
		if element.get("kind","")!="animation":continue
		var player:=Player.new()
		if not player.load_scene(element.get("scene",{})):
			errors.append(str(element.get("id","scene"))+": scene is not structurally renderable.")
			continue
		scenes[str(element.id)]=player
		var numeric:=Document.numerical_report(player.scene)
		numerical[str(element.id)]=numeric
		for issue: Dictionary in numeric.get("issues",[]):
			errors.append(str(element.id)+"."+str(issue.get("field","scene"))+": "+str(issue.get("message","Numerical validation failed.")))
			findings.append(issue.merged({"scene_id":str(element.id)},true))
		var max_labels:=0
		var max_words:=0
		var max_occupancy:=0.
		var max_region_occupancy:=0.
		var minimum_font:=INF
		var overlaps: Array[String]=[]
		var arrow_overlaps: Array[String]=[]
		var graph_plots: Dictionary={}
		var duration:=float(player.scene.duration)
		var timeline_samples:=Document.layout_sample_times(player.scene)
		for at in timeline_samples:
			player.seek(at)
			var counts:=_visible_labels(player)
			for issue: Dictionary in counts.issues:
				# Final pixel sizes depend on the compiled slide's allocated
				# region. Evaluate them below after the actual outer transform.
				if has_presentation and issue.code in ["rendered_text_size","graph_plot_size"]:continue
				var key:=str(element.id)+":"+str(issue.code)+":"+str(issue.field)
				if layout_findings.has(key):continue
				layout_findings[key]=issue.merged({"scene_id":str(element.id)},true)
				findings.append(layout_findings[key])
				if issue.severity=="error":errors.append(str(element.id)+"."+str(issue.field)+": "+str(issue.message)+" Evidence: "+JSON.stringify(issue.get("actual",{})))
			max_labels=maxi(max_labels,int(counts.count))
			max_words=maxi(max_words,int(counts.words))
			max_occupancy=maxf(max_occupancy,float(counts.text_occupancy))
			max_region_occupancy=maxf(max_region_occupancy,float(counts.max_region_occupancy))
			if float(counts.smallest_font)>0.:minimum_font=minf(minimum_font,float(counts.smallest_font))
			for overlap in counts.overlaps:
				if overlap not in overlaps:overlaps.append(overlap)
			for overlap in counts.arrow_overlaps:
				if overlap not in arrow_overlaps:arrow_overlaps.append(overlap)
			for plot: Dictionary in counts.graph_plots:
				var previous: Dictionary=graph_plots.get(str(plot.object_id),{})
				if previous.is_empty() or float(plot.height)<float(previous.height):graph_plots[str(plot.object_id)]=plot
		samples.append({"scene":str(element.id),"max_visible_labels":max_labels,"max_visible_words":max_words,"duration_seconds":duration,"sample_count":timeline_samples.size(),"text_occupancy":max_occupancy,"max_region_occupancy":max_region_occupancy,"minimum_rendered_font":minimum_font if is_finite(minimum_font) else 0.,"readability_evidence":"actual transformed font bounds and overlaps, not a label-count quota","sampled_label_overlaps":overlaps,"sampled_arrow_label_overlaps":arrow_overlaps})
		if not arrow_overlaps.is_empty():errors.append(str(element.id)+": arrow ink crosses label text in sampled frames: "+", ".join(arrow_overlaps)+". Reserve room for the full arrow motion or move the label.")
		if not overlaps.is_empty():errors.append(str(element.id)+": labels intersect in sampled animation frames: "+", ".join(overlaps)+". Use separate positions or nonoverlapping reveal times.")
		if max_occupancy>MAX_TEXT_OCCUPANCY and max_region_occupancy>.48:
			errors.append(str(element.id)+": text occupies %.0f%% of the available artwork with %.0f%% in its busiest region. Enlarge the diagram or distribute essential labels across separate views."%[max_occupancy*100.,max_region_occupancy*100.])
		for plot: Dictionary in graph_plots.values():
			var minimum_height:=maxf(80.,4.*float(plot.axis_font))
			if float(plot.height)>=minimum_height and float(plot.width)>=120.:continue
			# A useful inset may be small. Report the actual plotting area to
			# review without changing its scientific scale or banning insets.
			findings.append({"code":"small_plot_area","severity":"warning","scene_id":str(element.id),"object_id":plot.object_id,"actual":plot,"expected":{"plot_height_guide":minimum_height,"plot_width_guide":120.},"repair_scope":["x","y","width","height"],"reason":"The actual plotting area is small after axes and labels. Check whether the taught relationship is readable; enlarge or reflow the view when necessary. An intentional secondary inset may remain small. Preserve units, ranges and numerical mapping."})
	var beats: Array=spec.get("beats",[])
	if beats.size()>=3:
		var first: Dictionary=beats[0]
		var repeated:=true
		for index in range(1,beats.size()):
			var beat: Dictionary=beats[index]
			if beat.get("focus_ids",[])!=first.get("focus_ids",[]) or not beat.get("reveal_ids",[]).is_empty() or not beat.get("hide_ids",[]).is_empty() or not beat.get("animation_commands",[]).is_empty() or beat.has("animation_windows"):
				repeated=false;break
		if repeated and beats.any(func(beat):return beat.get("intent","") not in Ledger.STATIC_INTENTS):
			errors.append("Every later narration beat repeats the same visual focus without a new reveal, action, or timed window. Build the explanation in distinct steps instead of showing a completed diagram throughout.")
	# Measure actual visible change within authored beat windows, including
	# transforms and opacity, not merely the presence of keyframe metadata.
	for beat: Dictionary in beats:
		var windows: Variant=beat.get("animation_windows",{})
		if not windows is Dictionary:continue
		for id in windows:
			var value: Variant=windows[id]
			if not scenes.has(id) or not value is Array or value.size()!=2 or not Document._number(value[0],0.,180.) or not Document._number(value[1],0.,180.) or float(value[1])-float(value[0])<.05:continue
			var player: RefCounted=scenes[id]
			var first_state: Dictionary={}
			var changed:=false
			for index in 5:
				player.seek(lerpf(float(value[0]),float(value[1]),float(index)/4.))
				for object: Dictionary in player.scene.objects:
					if object.type in ["camera","group","text","equation","value","table"]:continue
					var pose: Dictionary=player.object_pose(object)
					var visible: bool=player.visible_at_time(object) and float(pose.alpha)>=.15
					var state: Array=[visible]
					if visible:
						state.append_array([pose.transform,pose.alpha,player.object_bounds(object),player.property(object,"progress",1.),player.property(object,"turns",1.)])
						if object.type=="graph" and object.has("marker"):
							var cursor: Vector2=player.graph_cursor(object)
							state.append(cursor if cursor.is_finite() else "hidden_cursor")
						if object.type=="graph" and (object.has("function") or object.has("model")):
							var lo: float=player.property(object,"u_min" if object.has("x_function") else "x_min")
							var hi: float=player.property(object,"u_max" if object.has("x_function") else "x_max")
							for sample in [0.,.5,1.]:
								var point: Vector2=player.sample_point(str(object.id),lerpf(lo,hi,sample*clampf(player.property(object,"progress"),0.,1.)))
								state.append(point if point.is_finite() else "undefined_sample")
						if object.type=="particles":state.append(player.particle_samples(object))
						if object.type=="spatial":state.append(Spatial.state_signature(player.compiled.spatial_scenes[object.id],player.inputs,player.clock))
						if object.get("tracks",{}).has("points"):state.append(player.morph_points(str(object.id),str(object.get("easing","smooth"))))
					if index==0:first_state[object.id]=state
					elif state!=first_state.get(object.id,[]):changed=true
			if not changed and beat.get("intent","") not in Ledger.STATIC_INTENTS:errors.append(str(beat.get("id","beat"))+": the timed window has no changing explanatory geometry. Use a real action, or identify an intentional introduction/inspection hold with intent.")
	var progression: Dictionary={}
	if not beats.is_empty() and not scenes.is_empty():
		progression=Choreography.probe(spec,options)
		errors.append_array(progression.get("errors",[]))
		findings.append_array(progression.get("findings",[]))
	var outer_layout:=presentation_layout_report(spec,options)
	for issue: Dictionary in outer_layout.get("issues",[]):
		var key:="display:"+str(issue.code)+":"+str(issue.field)
		layout_findings[key]=issue;findings.append(issue)
		if issue.severity=="error":errors.append(str(issue.field)+": "+str(issue.message)+" Display evidence: "+JSON.stringify(issue.get("actual",{})))
	return {"ok":errors.is_empty(),"errors":errors,"samples":samples,"findings":findings,"progression":progression,"numerical_evidence":numerical,"layout":{"status":"sampled" if not scenes.is_empty() else "unavailable","issues":layout_findings.values(),"viewport_pixels":outer_layout.get("viewport_pixels",[1600,700]),"generated_graph_annotations":true,"outer_presentation":outer_layout},"limitations":"Bounded deterministic samples; native frames and semantic review remain separate evidence."}

## Allocate a single beat window over its actual speech parts. Parts may
## become ready asynchronously. Text-length weights are used only to divide
## multi-part beats; each individual part uses its measured playback fraction.
static func part_fraction(parts: Array,owners: Array,index: int,fraction: float,durations: Array=[]) -> float:
	var beat:=int(owners[index])
	var previous:=0.
	var total:=0.
	var own:=0.
	for i in parts.size():
		if int(owners[i])!=beat:continue
		var weight:=maxf(.001,float(durations[i])) if durations.size()==parts.size() else float(maxi(1,str(parts[i]).length()))
		total+=weight
		if i<index:previous+=weight
		elif i==index:own=weight
	return clampf((previous+own*clampf(fraction,0.,1.))/maxf(total,.001),0.,1.)


## Legacy generated, nonloop scenes sometimes omit their time windows. Map
## the complete finite authored event sequence across its visible narration,
## but never override explicit playback edits, loops, pause cues or clocks.
## This only changes presentation pacing, not source formulas or approval.
static func compatibility_windows(document: Dictionary) -> Dictionary:
	var result:=document.duplicate(true)
	var beats: Variant=result.get("beats")
	if not beats is Array or beats.is_empty():return result
	var allocated: Dictionary={}
	for element in result.get("elements",[]):
		if not element is Dictionary or element.get("kind")!="animation" or not element.get("scene") is Dictionary:continue
		var scene: Dictionary=element.scene
		var id: String=str(element.get("id",""))
		if id.is_empty() or scene.get("loop",false) or scene.has("simulation") or not scene.get("cues",[]).is_empty():continue
		if not Document._number(scene.get("duration"),1.,180.):continue
		if beats.any(func(beat):return beat.get("animation_windows",{}).has(id)):continue
		var controlled:=false
		for beat: Dictionary in beats:
			for command: Dictionary in beat.get("animation_commands",[]):
				if command.get("target")==id and command.get("command",{}).get("op") not in ["play","highlight"]:controlled=true
		if controlled:continue
		# Only an explicitly timed/revealed finite scene needs this
		# compatibility path. A static picture or continuous free-running
		# oscillator without authored endpoints keeps its normal clock.
		var finite_events:=_has_finite_authored_events(scene)
		if not finite_events:continue
		var active:=false
		var previous_stage:=-1
		var indices: Array[int]=[]
		for i in beats.size():
			var beat: Dictionary=beats[i]
			if previous_stage!=int(beat.get("stage",0)) and not element.get("persistent",false):active=false
			previous_stage=int(beat.get("stage",0))
			if id in beat.get("hide_ids",[]):active=false
			if id in beat.get("reveal_ids",[]):active=true
			if active:indices.append(i)
		if indices.is_empty():continue
		var duration:=float(scene.duration)
		for i in indices.size():
			var beat: Dictionary=beats[indices[i]]
			beat.get_or_add("animation_windows",{})[id]=[duration*float(i)/float(indices.size()),duration*float(i+1)/float(indices.size())]
		allocated[id]=indices
	if not allocated.is_empty():
		# Keep the replay/export source equivalent to the actual installed
		# pacing. Imported/manual documents are not modified by this helper.
		if result.get("source_spec") is Dictionary and result.source_spec.get("beats") is Array and result.source_spec.beats.size()==beats.size():
			for i in beats.size():
				if beats[i].has("animation_windows"):result.source_spec.beats[i].animation_windows=beats[i].animation_windows.duplicate(true)
		result.compatibility_timing={"source":"compiler_allocated_finite_event_windows","scenes":allocated,"limitations":"Narration alignment follows prepared audio; no precise word timestamps are invented."}
	return result


## A path expression such as t*pace is a continuously evaluated physical
## clock, not an explicit authored endpoint. Retiming it changes its law.
## Only finite, time-indexed changes provide unambiguous endpoint evidence.
## Include native geometry tracks/visibility, but exclude camera-only motion.
static func _has_finite_authored_events(scene: Dictionary) -> bool:
	for object in scene.get("objects",[]):
		if not object is Dictionary or object.get("type")=="camera":continue
		if _finite_object_events(object):return true
		if object.get("type")=="spatial" and object.get("spatial") is Dictionary:
			for node in object.spatial.get("nodes",[]):
				if node is Dictionary and _finite_object_events(node):return true
	return false

static func _finite_object_events(object: Dictionary) -> bool:
	if object.has("start") and float(object.start)>0.:return true
	if object.has("end"):return true
	var tracks: Variant=object.get("tracks",{})
	if not tracks is Dictionary:return false
	for channel in tracks:
		var keys: Variant=tracks[channel]
		if keys is Array and keys.size()>1 and keys[-1] is Array and keys[0] is Array and keys[0].size()==2 and keys[-1].size()==2:
			if JSON.stringify(keys[0][1])!=JSON.stringify(keys[-1][1]):return true
			# A complete cycle may return to its starting value. Its intermediate
			# keys are still explicitly timed events that must not be skipped.
			if keys.size()>2:
				for key in keys:
					if key is Array and key.size()==2 and JSON.stringify(key[1])!=JSON.stringify(keys[0][1]):return true
	return false
