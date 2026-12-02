extends SceneTree
const Legacy=preload("res://tests/campus/academics/dossier/legacy_population_fixture.gd")
const Population=preload("res://scripts/campus/academics/student_population.gd")
const Profiles=preload("res://scripts/campus/academics/class_character_profile.gd")
const Discipline=preload("res://scripts/campus/academics/classroom_discipline.gd")
const Social=preload("res://scripts/campus/academics/classmate_social.gd")
var failures: Array[String]=[]

func check(ok: bool,message: String) -> void:
	if not ok:failures.append(message)

func _initialize() -> void:
	var attendance=preload("res://scripts/campus/academics/classroom_students.gd")
	var rng:=RandomNumberGenerator.new()
	rng.seed=124
	check(attendance.valid_attendance(-1) and attendance.valid_attendance(0) and attendance.valid_attendance(6),"Valid host attendance choices rejected.")
	check(not attendance.valid_attendance(7) and not attendance.valid_attendance(-2) and not attendance.valid_attendance("3"),"Invalid host attendance choice accepted.")
	check(attendance.attendance_count(0,6,1,rng)==0 and attendance.attendance_count(6,2,1,rng)==2,"Explicit attendance did not honor zero or available seats.")
	for i in 20:
		var count: int=attendance.attendance_count(-1,3,1,rng)
		check(count>=1 and count<=3,"Automatic attendance escaped valid classroom capacity.")
	var roster:=Population.new()
	Legacy.bind(roster,"user://student-population-test-%d.json"%Time.get_ticks_usec())
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(roster.path+suffix):DirAccess.remove_absolute(roster.path+suffix)
	roster.load_population()
	check(roster.people.is_empty() and roster.requested_size==Population.INITIAL_COUNT,"fresh population requests background generation without generic people")
	Legacy.seed(roster,24)
	for index in 12:
		var id:="campus_student_%02d"%index
		check(roster.profile_for(id).name==Profiles.student(index).name,"legacy student identity preserved")
	var excluded: Dictionary={}
	for person in roster.available({},6,13):excluded[person.id]=true
	var second:=roster.available(excluded,6,14)
	check(second.size()==6 and second.all(func(person):return not excluded.has(person.id)),"overlapping rooms cannot select the same student")
	for person in second:excluded[person.id]=true
	for id in roster.people:excluded[id]=true
	var expanded:=roster.available(excluded,6,15)
	check(expanded.is_empty() and roster.people.size()==24 and roster.requested_size==30,"exhausted campus queues demand without blocking or duplicating identities")
	Legacy.seed(roster,30)
	expanded=roster.available(excluded,6,15)
	check(expanded.size()==6,"ready historical reserve is immediately selectable")
	var person: Dictionary=roster.people[expanded[0].id]
	person.biography.saved_detail="I repaired my grandfather's radio last winter."
	person.traits.confidence=.91
	person.traits.shyness=.87
	roster.dirty=true
	Legacy.sync(roster)
	check(roster.save_population()==OK,"population atomic save")
	check(roster.save_population()==OK,"population backup refresh")
	var loaded:=Population.new()
	Legacy.bind(loaded,roster.path)
	check(loaded.load_population(),"population reload")
	var copy:=loaded.profile_for(person.id)
	check(copy.biography.saved_detail==person.biography.saved_detail and is_equal_approx(copy.traits.shyness,.87) and is_equal_approx(copy.traits.confidence,.91),"saved biography and unusual trait combination do not reroll")
	check(JSON.stringify(copy.appearance)==JSON.stringify(person.appearance),"saved appearance survives restart")
	copy.traits.confidence=.1
	check(is_equal_approx(loaded.profile_for(person.id).traits.confidence,.91),"callers cannot mutate the persistent roster accidentally")
	var broken:=FileAccess.open(roster.path,FileAccess.WRITE)
	broken.store_string("{truncated")
	broken.close()
	var recovered:=Population.new()
	Legacy.bind(recovered,roster.path)
	check(recovered.load_population() and recovered.recovered_backup,"corruption recovers verified backup")
	check(recovered.profile_for(person.id).biography.saved_detail==person.biography.saved_detail,"backup restores individual history")
	var isolated:=Population.new()
	check(isolated.set_host_profile("population-host-alpha")==OK,"host namespace selection")
	isolated.load_population()
	Legacy.seed(isolated,24)
	isolated.people.campus_student_00.biography.host_private_fact="Only the first host learned this story."
	isolated.dirty=true
	Legacy.sync(isolated)
	check(isolated.save_population()==OK,"first host population saves")
	check(isolated.set_host_profile("population-host-beta")==OK,"second host namespace selection")
	isolated.load_population()
	check(not isolated.profile_for("campus_student_00").get("biography",{}).has("host_private_fact"),"host profiles cannot see another host's invented biography")
	check(isolated.set_host_profile("population-host-alpha")==OK,"return to first host")
	isolated.load_population()
	check(isolated.people.campus_student_00.biography.get("host_private_fact","")=="Only the first host learned this story.","switching hosts retains the correct campus population")
	var strict:=Profiles.teacher("mr_stone")
	var tired:=Profiles.teacher("stanley")
	var evidence:={"verified":true,"perceived":true,"kind":"voice_noise","phase":"lesson","severity":.86,"event_id":"incident-0"}
	check(Discipline.consider(strict,{"verified":false,"perceived":true}).is_empty(),"no discipline from unverified claims")
	var strict_record: Dictionary={}
	var tired_record: Dictionary={}
	var strict_actions: Array=[]
	var tired_actions: Array=[]
	for index in 10:
		evidence.event_id="incident-%d"%index
		var a:=Discipline.consider(strict,evidence,strict_record,index*10000)
		var b:=Discipline.consider(tired,evidence,tired_record,index*10000)
		strict_record=a.record
		tired_record=b.record
		Discipline.acknowledge(strict_record,a,a.action=="warning",index*10000)
		strict_actions.append(a.action)
		tired_actions.append(b.action)
		check(Discipline.consider(strict,evidence,strict_record,index*10000).is_empty(),"same incident cannot apply twice")
	check(strict_actions!=tired_actions,"disciplinary escalation depends on the teacher")
	check("warning" in strict_actions and "remove" in strict_actions,"repeated evidenced disruption can lead to removal after warnings")
	evidence.phase="assignment"
	evidence.event_id="assessment-incident"
	check(Discipline.consider(strict,evidence,strict_record,120000).action=="move","assessment discipline preserves access to unfinished work")
	evidence.kind="lab_hazard"
	evidence.event_id="safety-incident"
	check(Discipline.consider(tired,evidence,{},0).action=="stop_activity","safety intervention does not depend on caring personality")
	var phone_record: Dictionary={}
	var phone_actions: Array=[]
	for index in 5:
		var phone:=Discipline.consider(strict,{"verified":true,"perceived":true,"kind":"phone_use","phase":"lesson","severity":.4,"event_id":"phone-%d"%index},phone_record,index*10000)
		phone_record=phone.record
		Discipline.acknowledge(phone_record,phone,phone.action=="put_away",index*10000)
		phone_actions.append(phone.action)
	check("put_away" in phone_actions and "confiscate" in phone_actions and phone_actions.find("confiscate")>phone_actions.find("put_away"),"phone custody requires ignored prior put-away instruction")
	var bro:=Profiles.teacher("mr_bro")
	var bro_record: Dictionary={}
	var unexecuted: Dictionary={}
	for index in 100:
		var phone_evidence:={"verified":true,"perceived":true,"kind":"phone_use","phase":"lesson","severity":.4,"event_id":"quiet-phone-%d"%index}
		var bro_decision:=Discipline.consider(bro,phone_evidence,bro_record,index*10000)
		bro_record=bro_decision.record
		check(bro_decision.action=="ignore" and not bro_decision.interrupt,"Quiet phone use escalated for Mr Bro")
		var strict_decision:=Discipline.consider(strict,phone_evidence,unexecuted,index*10000)
		unexecuted=strict_decision.record
		check(strict_decision.action!="confiscate","An unexecuted instruction established a confiscation")
	check(Discipline.consider(bro,{"verified":true,"perceived":true,"kind":"lab_hazard","phase":"lesson","severity":.8,"event_id":"bro-hazard"},bro_record,1000000).action=="stop_activity","Careless teacher ignored immediate lab hazard")
	var replies: Dictionary={}
	for index in 24:
		var profile:=roster.profile_for("campus_student_%02d"%index)
		var line:=Social.fallback_reply(profile,"What is question one's answer?",[],"assignment",{})
		check(line.is_empty(),"offline assessment recovery is intentional silence, not canned character speech")
		replies[line]=true
	check(replies.size()==1 and replies.has(""),"AI-unavailable status does not impersonate varied intelligent dialogue")
	for failure in failures:printerr("FAIL: "+failure)
	print("STUDENT_POPULATION_AND_DISCIPLINE %s (%d profiles, %d assessment reactions)"%["PASS" if failures.is_empty() else "FAIL",roster.people.size(),replies.size()])
	quit(0 if failures.is_empty() else 1)
