extends RefCounted
## Small-strain 3D isotropic linear elasticity on a conforming tetrahedral grid.
## Assemble the normalized stiffness once and factor the unconstrained DOFs.
## Modulus is applied to the physical RHS, so identical geometry can be reused.
## This is a coarse engineering model, not a material-grade certification.
const CELLS:=2
const SIDE:=CELLS+1
const NODES:=SIDE*SIDE*SIDE
const DOFS:=NODES*3
const TETS=[[0,1,3,7],[0,3,2,7],[0,2,6,7],[0,6,4,7],[0,4,5,7],[0,5,1,7]]
var size:=Vector3.ONE
var poisson:=.3
var nodes:=PackedVector3Array()
var elements: Array=[]
var dof_map:=PackedInt32Array()
var free_count:=0
var factor:=PackedFloat64Array()
var lumped_mass:=PackedFloat64Array()
var valid:=false

static func index(x: int,y: int,z: int) -> int:
	return x+SIDE*(y+SIDE*z)

static func grid_points(dimensions: Vector3) -> PackedVector3Array:
	var points:=PackedVector3Array()
	for z in SIDE:
		for y in SIDE:
			for x in SIDE:points.append((Vector3(x,y,z)/float(CELLS)-Vector3.ONE*.5)*dimensions)
	return points

static func cell_indices(x: int,y: int,z: int) -> Array[int]:
	var corners: Array[int]=[]
	for bit in 8:corners.append(index(x+(bit&1),y+((bit>>1)&1),z+((bit>>2)&1)))
	return corners

## Select boundary nodes on the actual mounting patch. A coarse grid cannot
## resolve a sub-cell clamp: use the whole supported face if fewer than
## three non-collinear samples exist, rather than a singular point restraint.
func configure(dimensions: Vector3,nu: float,supports: Array) -> bool:
	size=dimensions;poisson=clampf(nu,0.0,.45)
	nodes=grid_points(size);elements.clear();valid=false
	var fixed: Dictionary={}
	for support in supports:
		var face:=int(support.face)
		var axis:=int(face/2)
		var sign_axis:=1.0 if face%2==1 else -1.0
		var all: Array[int]=[]
		var patch: Array[int]=[]
		var low: Vector3=support.get("low",-size*.5)
		var high: Vector3=support.get("high",size*.5)
		for i in nodes.size():
			if absf(nodes[i][axis]-sign_axis*size[axis]*.5)>1e-7*size[axis]+1e-10:continue
			all.append(i)
			var inside:=true
			for tangent in 3:
				if tangent!=axis and (nodes[i][tangent]<low[tangent]-1e-8 or nodes[i][tangent]>high[tangent]+1e-8):inside=false
			if inside:patch.append(i)
		var spans:=Vector3.ZERO
		if not patch.is_empty():
			for i in patch:spans=spans.max((nodes[i]-nodes[patch[0]]).abs())
		if patch.size()<3 or spans[(axis+1)%3]<=1e-10 or spans[(axis+2)%3]<=1e-10:patch=all
		for i in patch:fixed[i]=true
	dof_map.resize(DOFS);dof_map.fill(-1)
	free_count=0
	for i in NODES:
		if fixed.has(i):continue
		for j in 3:dof_map[i*3+j]=free_count;free_count+=1
	if fixed.is_empty():return false
	lumped_mass.resize(NODES);lumped_mass.fill(0.0)
	var stiffness:=PackedFloat64Array()
	stiffness.resize(free_count*free_count);stiffness.fill(0.0)
	var lambda:=poisson/((1.0+poisson)*(1.0-2.0*poisson))
	var mu:=1.0/(2.0*(1.0+poisson))
	for z in CELLS:
		for y in CELLS:
			for x in CELLS:
				var corners:=cell_indices(x,y,z)
				for pattern in TETS:
					var ids: Array[int]=[]
					for vertex in pattern:ids.append(corners[vertex])
					var a:=nodes[ids[0]]
					var map:=Basis(nodes[ids[1]]-a,nodes[ids[2]]-a,nodes[ids[3]]-a)
					var volume:=absf(map.determinant())/6.0
					if volume<=1e-25:return false
					var gradients:=map.inverse().transposed()
					var g: Array[Vector3]=[-gradients.x-gradients.y-gradients.z,gradients.x,gradients.y,gradients.z]
					elements.append({"ids":ids,"g":g})
					for i in 4:
						lumped_mass[ids[i]]+=volume*.25
						for alpha in 3:
							var row:=dof_map[ids[i]*3+alpha]
							if row<0:continue
							for j in 4:
								for beta in 3:
									var col:=dof_map[ids[j]*3+beta]
									if col<0:continue
									var k:=lambda*g[i][alpha]*g[j][beta]+mu*g[i][beta]*g[j][alpha]
									if alpha==beta:k+=mu*g[i].dot(g[j])
									stiffness[row*free_count+col]+=volume*k
	# Cholesky of the free symmetric positive definite stiffness. Keeping the
	# factor means subsequent load changes require only two triangular solves.
	factor.resize(free_count*free_count);factor.fill(0.0)
	for i in free_count:
		for j in range(i+1):
			var entry:=stiffness[i*free_count+j]
			for k in j:entry-=factor[i*free_count+k]*factor[j*free_count+k]
			if i==j:
				if not is_finite(entry) or entry<=1e-18:return false
				factor[i*free_count+j]=sqrt(entry)
			else:factor[i*free_count+j]=entry/factor[j*free_count+j]
	valid=true
	return true

func _add_point(rhs: PackedFloat64Array,point: Vector3,force: Vector3) -> void:
	var normalized: Vector3=((point/size+Vector3.ONE*.5)*float(CELLS)).clamp(Vector3.ZERO,Vector3.ONE*float(CELLS))
	var cell:=Vector3i(mini(CELLS-1,floori(normalized.x)),mini(CELLS-1,floori(normalized.y)),mini(CELLS-1,floori(normalized.z)))
	var t:=normalized-Vector3(cell)
	for bit in 8:
		var weight:= (t.x if bit&1 else 1.0-t.x)*(t.y if bit&2 else 1.0-t.y)*(t.z if bit&4 else 1.0-t.z)
		var id:=index(cell.x+(bit&1),cell.y+((bit>>1)&1),cell.z+((bit>>2)&1))
		for a in 3:rhs[id*3+a]+=force[a]*weight

func solve(modulus: float,body_force_density: Vector3,loads: Array) -> Dictionary:
	if not valid or modulus<=0.0:return {}
	var rhs:=PackedFloat64Array()
	rhs.resize(DOFS);rhs.fill(0.0)
	for i in NODES:
		for a in 3:rhs[i*3+a]=body_force_density[a]*lumped_mass[i]
	for load in loads:
		var point: Vector3=load.point
		var force: Vector3=load.force
		_add_point(rhs,point,force)
		var torque: Vector3=load.get("torque",Vector3.ZERO)
		# Apply a pure couple as two opposing point forces, not net thrust.
		for a in 3:
			if absf(torque[a])<1e-12:continue
			var u:=(a+1)%3;var v:=(a+2)%3
			var positive:=point;var negative:=point
			positive[u]=size[u]*.5;negative[u]=-size[u]*.5
			var couple:=Vector3.ZERO;couple[v]=torque[a]/size[u]
			_add_point(rhs,positive,couple);_add_point(rhs,negative,-couple)
	var solution:=PackedFloat64Array()
	solution.resize(free_count);solution.fill(0.0)
	for i in DOFS:
		if dof_map[i]>=0:solution[dof_map[i]]=rhs[i]/modulus
	for i in free_count:
		var value:=solution[i]
		for j in i:value-=factor[i*free_count+j]*solution[j]
		solution[i]=value/factor[i*free_count+i]
	for i in range(free_count-1,-1,-1):
		var value:=solution[i]
		for j in range(i+1,free_count):value-=factor[j*free_count+i]*solution[j]
		solution[i]=value/factor[i*free_count+i]
	var displacement:=PackedVector3Array()
	var peak:=0.0
	for i in NODES:
		var value:=Vector3.ZERO
		for a in 3:
			var j:=dof_map[i*3+a]
			if j>=0:value[a]=solution[j]
		if not value.is_finite():return {}
		peak=maxf(peak,value.length());displacement.append(value)
	var lambda:=modulus*poisson/((1.0+poisson)*(1.0-2.0*poisson))
	var mu:=modulus/(2.0*(1.0+poisson))
	var equivalent:=0.0;var tension:=0.0;var compression:=0.0;var shear:=0.0
	var strain:=0.0
	for element in elements:
		var gradient:=Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
		for i in 4:
			var u: Vector3=displacement[element.ids[i]]
			var g: Vector3=element.g[i]
			gradient.x+=u*g.x;gradient.y+=u*g.y;gradient.z+=u*g.z
		var transposed:=gradient.transposed()
		var eps:=Basis((gradient.x+transposed.x)*.5,(gradient.y+transposed.y)*.5,(gradient.z+transposed.z)*.5)
		var trace:=eps.x.x+eps.y.y+eps.z.z
		var stress:=Basis(eps.x*(2.0*mu)+Vector3.RIGHT*(lambda*trace),eps.y*(2.0*mu)+Vector3.UP*(lambda*trace),eps.z*(2.0*mu)+Vector3.BACK*(lambda*trace))
		var principal:=_principal(stress)
		tension=maxf(tension,maxf(0.0,principal.z));compression=maxf(compression,maxf(0.0,-principal.x))
		shear=maxf(shear,(principal.z-principal.x)*.5)
		equivalent=maxf(equivalent,sqrt(maxf(0.0,(pow(principal.x-principal.y,2.0)+pow(principal.y-principal.z,2.0)+pow(principal.z-principal.x,2.0))*.5)))
		var strains:=_principal(eps)
		strain=maxf(strain,maxf(absf(strains.x),absf(strains.z)))
	return {"displacements":displacement,"deflection":peak,"equivalent":equivalent,"tension":tension,"compression":compression,"shear":shear,"strain":strain}

## Eigenvalues of a symmetric 3x3 tensor; ordered smallest to largest.
static func _principal(a: Basis) -> Vector3:
	var q:=(a.x.x+a.y.y+a.z.z)/3.0
	var d:=Basis(a.x-Vector3.RIGHT*q,a.y-Vector3.UP*q,a.z-Vector3.BACK*q)
	var p:=sqrt(maxf(0.0,(d.x.length_squared()+d.y.length_squared()+d.z.length_squared())/6.0))
	if p<1e-20:return Vector3.ONE*q
	var angle:=acos(clampf((d*(1.0/p)).determinant()*.5,-1.0,1.0))/3.0
	var high:=q+2.0*p*cos(angle)
	var low:=q+2.0*p*cos(angle+TAU/3.0)
	return Vector3(low,3.0*q-low-high,high)
