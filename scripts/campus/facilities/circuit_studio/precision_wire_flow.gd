extends RefCounted
## Ideal wires remain exact zero-voltage links in MNA. Reconstruct their
## branch currents from the committed primitive currents and Kirchhoff's
## current law. Cycle corrections choose the minimum I²R distribution.
var _links: Array=[]
var _ids: Dictionary={}
var _edges: Array=[]
var _adjacent: Array=[]
var _parent: Array[int]=[]
var _parent_edge: Array[int]=[]
var _depth: Array[int]=[]
var _root: Array[int]=[]
var _order: Array[int]=[]
var _cycles: Array=[]
var _external: Dictionary={}
var terminal_current: Dictionary={}

static func key(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a

func _node(id: String) -> int:
	if _ids.has(id):return int(_ids[id])
	var i:=_ids.size()
	_ids[id]=i;_adjacent.append([])
	_parent.append(-1);_parent_edge.append(-1);_depth.append(0);_root.append(-1)
	return i

func configure(links: Array,external: Dictionary) -> void:
	if links==_links and external==_external:return
	_links=links.duplicate(true);_external=external.duplicate(true)
	_ids.clear();_edges.clear();_adjacent.clear();_parent.clear();_parent_edge.clear();_depth.clear();_root.clear();_order.clear();_cycles.clear()
	var seen: Dictionary={}
	for link in links:
		if link.size()!=2:continue
		var a:=str(link[0]);var b:=str(link[1])
		if a==b:continue
		var signature:=key(a,b)
		if seen.has(signature):continue
		seen[signature]=true
		var x:=_node(a);var y:=_node(b)
		var data: Dictionary=external.get(signature,{})
		var index:=_edges.size()
		_edges.append({"a":x,"b":y,"pin_a":a,"pin_b":b,"id":str(data.get("id","")),"r":maxf(1e-9,float(data.get("resistance",.00001)))})
		_adjacent[x].append(index);_adjacent[y].append(index)
	for start in _ids.size():
		if _root[start]>=0:continue
		_root[start]=start
		var begin:=_order.size()
		_order.append(start)
		var cursor:=begin
		while cursor<_order.size():
			var at:=_order[cursor];cursor+=1
			for index in _adjacent[at]:
				var edge: Dictionary=_edges[index]
				var next: int=edge.b if edge.a==at else edge.a
				if _root[next]>=0:continue
				_root[next]=start;_parent[next]=at;_parent_edge[next]=index;_depth[next]=_depth[at]+1
				_order.append(next)
	var terms:=0
	for index in _edges.size():
		var edge: Dictionary=_edges[index]
		var left: int=edge.a;var right: int=edge.b
		if _parent_edge[left]==index or _parent_edge[right]==index:continue
		var indices: Array[int]=[index]
		var signs: Array[float]=[1.0]
		var resistance:=float(edge.r)
		while left!=right:
			if _depth[right]>=_depth[left]:
				var i:=_parent_edge[right]
				if i<0:break
				indices.append(i);signs.append(1.0 if _edges[i].a==right else -1.0)
				resistance+=float(_edges[i].r);right=_parent[right]
			else:
				var i:=_parent_edge[left]
				if i<0:break
				indices.append(i);signs.append(-1.0 if _edges[i].a==left else 1.0)
				resistance+=float(_edges[i].r);left=_parent[left]
		if left!=right:continue
		terms+=indices.size()
		# Large dense meshes remain bounded; results in loops are estimates.
		if terms>16384:break
		_cycles.append({"indices":indices,"signs":signs,"r":resistance})

func _inject(balance: PackedFloat64Array,a: String,b: String,amps: float) -> void:
	if not is_finite(amps):return
	if _ids.has(a):balance[int(_ids[a])]-=amps
	if _ids.has(b):balance[int(_ids[b])]+=amps

func measure(parts: Array,result: Dictionary) -> Dictionary:
	terminal_current.clear()
	var balance:=PackedFloat64Array();balance.resize(_ids.size())
	var currents: Dictionary=result.get("i",{})
	var winding: Dictionary=result.get("winding_currents",{})
	var peak:=0.0
	for primitive in parts:
		var id:=str(primitive.get("id",""))
		if not primitive.has("a") or not primitive.has("b"):continue
		var amps:=float(currents.get(id,0.0))
		peak=maxf(peak,absf(amps))
		_inject(balance,str(primitive.a),str(primitive.b),amps)
		if primitive.get("kind","")=="T":_inject(balance,str(primitive.cp),str(primitive.cn),float(winding.get(id,{}).get("primary",-float(primitive.ratio)*amps)))
	var values:=PackedFloat64Array();values.resize(_edges.size())
	for n in range(_order.size()-1,-1,-1):
		var child:=_order[n]
		var parent:=_parent[child]
		if parent<0:continue
		var index:=_parent_edge[child]
		values[index]=balance[child] if _edges[index].a==child else -balance[child]
		balance[parent]+=balance[child]
	for _pass in 6:
		for cycle in _cycles:
			var weighted:=0.0
			var indices: Array=cycle.indices
			var signs: Array=cycle.signs
			for j in indices.size():weighted+=float(_edges[indices[j]].r)*values[indices[j]]*float(signs[j])
			var correction: float=-weighted/float(cycle.r)
			for j in indices.size():values[indices[j]]+=correction*float(signs[j])
	var readings: Dictionary={}
	for i in _edges.size():
		var edge: Dictionary=_edges[i]
		if str(edge.id).is_empty():continue
		var valid:=absf(balance[_root[edge.a]])<=maxf(1e-7,peak*1e-6)
		var amps:=values[i] if valid else 0.0
		readings[edge.id]={"current":amps,"valid":valid}
		if valid:
			terminal_current[edge.pin_a]=float(terminal_current.get(edge.pin_a,0.0))-amps
			terminal_current[edge.pin_b]=float(terminal_current.get(edge.pin_b,0.0))+amps
	return readings
