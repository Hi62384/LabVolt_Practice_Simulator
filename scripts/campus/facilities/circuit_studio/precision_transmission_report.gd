extends RefCounted
## Observe the same lumped generalized-coordinate balance used by both
## solvers. Mesh forces are inferred on the compiled spanning tree, not
## from a fictitious per-tooth contact solver. Redundant loops have no
## unique load sharing; report the tree estimate explicitly.
static func observe(groups: Array,states: Dictionary,parts: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for group in groups:
		var ids: Array=group.ids
		if ids.is_empty():continue
		var root: String=ids[0]
		var root_state: Dictionary=states[root]
		var root_speed: float=float(root_state.velocity) if parts[root].type=="rack" else float(root_state.omega)
		var drive:=0.0;var dry:=float(group.friction)
		var drive_power:=0.0;var useful:=0.0;var friction_power:=0.0
		var locked: bool=bool(root_state.locked) or bool(group.locked)
		for id in ids:
			var st: Dictionary=states[id]
			var r:=float(group.ratios[id]);var eta:=maxf(.01,float(group.efficiencies[id]))
			var speed:=root_speed*r
			drive+=float(st.torque)*r*eta
			dry+=float(st.load)*absf(r)/eta
			drive_power+=maxf(0.0,float(st.torque)*speed)
			useful+=float(st.load)*absf(speed)+maxf(0.0,-float(st.torque)*speed)
			friction_power+=float(group.member_damping[id])*speed*speed+float(group.member_friction[id])*absf(speed)
		var dry_fraction:=signf(root_speed)
		if absf(root_speed)<1e-8:dry_fraction=clampf(drive/maxf(dry,1e-20),-1.0,1.0)
		var acceleration: float=(drive-dry*dry_fraction-float(group.damping)*root_speed)/float(group.inertia) if not locked else 0.0
		var stalled: bool=absf(root_speed)<1e-5 and absf(drive)>1e-8 and (locked or absf(drive)<=dry+1e-8)
		var subtree: Dictionary={}
		for id in ids:
			var st: Dictionary=states[id];var r:=float(group.ratios[id]);var eta:=maxf(.01,float(group.efficiencies[id]))
			var speed:=root_speed*r
			var local:=float(st.torque)*speed
			var load_power:=float(st.load)*absf(speed)
			subtree[id]=float(group.member_inertia[id])*r*r*acceleration+float(group.member_damping[id])*r*r*root_speed+(float(group.member_friction[id])+float(st.load)/eta)*absf(r)*dry_fraction-float(st.torque)*r*eta
			result[id]={"transmitted_torque":0.0,"mechanical_input_power":maxf(0.0,local),"mechanical_output_power":load_power+maxf(0.0,-local),"mechanical_drive_power":local,"useful_load_power":load_power,"mesh_loss_power":0.0,"friction_loss_power":float(group.member_damping[id])*speed*speed+float(group.member_friction[id])*absf(speed),"kinetic_power":float(group.member_inertia[id])*r*r*root_speed*acceleration,"path_efficiency":eta,"stalled":stalled,"transmission_estimated":true}
		var loss:=0.0
		for i in range(ids.size()-1,0,-1):
			var child: String=ids[i]
			var parent: String=group.parents[child]
			var q:=float(subtree[child])
			subtree[parent]=float(subtree[parent])+q
			var eta_child:=maxf(.01,float(group.efficiencies[child]))
			var eta_parent:=maxf(.01,float(group.efficiencies[parent]))
			var mesh_eta:=clampf(eta_child/eta_parent,.01,1.0)
			var forward: bool=q*(root_speed if absf(root_speed)>1e-8 else drive)>=0.0
			var upstream: String=parent if forward else child
			var downstream: String=child if forward else parent
			var factor:=eta_parent if forward else eta_child
			var input:=absf(q*root_speed)*factor
			var output:=input*mesh_eta
			var lost:=maxf(0.0,input-output)
			result[upstream].mechanical_output_power+=input
			result[downstream].mechanical_input_power+=output
			result[child].mesh_loss_power+=lost;loss+=lost
			# Torque is meaningful even when a loaded output is stalled.
			var child_effort:=absf(q)*factor*(mesh_eta if forward else 1.0)/maxf(1e-12,absf(float(group.ratios[child])))
			var parent_effort:=absf(q)*factor*(1.0 if forward else mesh_eta)/maxf(1e-12,absf(float(group.ratios[parent])))
			result[child].transmitted_torque=child_effort
			if parent==root:result[root].transmitted_torque+=parent_effort
			result[child].mesh_input_power=input
			result[child].mesh_output_power=output
			result[child].mesh_efficiency=mesh_eta
			result[child].mesh_parent=parent
		for id in ids:
			result[id].train_drive_power=drive_power
			result[id].train_useful_power=useful
			result[id].train_loss_power=loss+friction_power
			# A transient may release energy stored in inertia. Do not claim
			# a >100% efficiency in that case or invent a zero-speed ratio.
			if drive_power>1e-9 and useful<=drive_power+1e-9:result[id].useful_efficiency=clampf(useful/drive_power,0.0,1.0)
	return result
