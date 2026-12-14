extends RefCounted
## Structural materials. Density is kg/m³; price is fictional workshop credits/m³.
## Representative bulk properties feed structural, thermal, magnetic and electrical models.
## These are generic engineering estimates, not certified material specifications.
const Units=preload("res://scripts/campus/facilities/circuit_studio/precision_units.gd")
const DATA={
	"softwood":["Softwood","Wood","ad8359",480,300],
	"hardwood":["Hardwood","Wood","8d6243",750,600],
	"plywood":["Plywood","Wood","c2a47a",600,450],
	"mdf":["MDF","Wood","b39870",720,350],
	"particleboard":["Particleboard","Wood","aa947b",680,260],
	"bamboo":["Bamboo","Wood","c5ad71",700,500],
	"steel":["Steel","Metals","87949e",7850,2200],
	"stainless_steel":["Stainless steel","Metals","bec8cc",8000,3500],
	"aluminum":["Aluminum","Metals","aabec7",2700,1600],
	"iron":["Iron","Metals","757e84",7870,1800],
	"cast_iron":["Cast iron","Metals","535e63",7200,1700],
	"copper":["Copper","Metals","b87349",8960,4500],
	"brass":["Brass","Metals","c6a253",8500,3400],
	"bronze":["Bronze","Metals","a9814e",8800,3600],
	"titanium":["Titanium","Metals","9b9fae",4500,10000],
	"zinc":["Zinc","Metals","b0b7b7",7140,2300],
	"tin":["Tin","Metals","c4cdce",7300,2800],
	"nickel":["Nickel","Metals","a7ada5",8900,4600],
	"lead":["Lead","Metals","777e90",11340,2400],
	"abs":["ABS","Plastics","4b8d9f",1050,280],
	"pvc":["PVC","Plastics","d1d5cd",1400,300],
	"acrylic":["Acrylic","Plastics","76b6c3",1180,500],
	"polycarbonate":["Polycarbonate","Plastics","94a9bd",1200,550],
	"nylon":["Nylon","Plastics","d8c6a2",1150,500],
	"polyethylene":["Polyethylene","Plastics","98ad9b",950,240],
	"polypropylene":["Polypropylene","Plastics","a6c2c3",900,240],
	"ptfe":["PTFE","Plastics","e6e8e2",2200,800],
	"silicone":["Silicone","Rubber & polymers","e1b9a4",1150,600],
	"rubber":["Rubber","Rubber & polymers","354049",1100,400],
	"glass":["Glass","Glass & ceramics","8db9c8",2500,450],
	"ceramic":["Ceramic","Glass & ceramics","ddd2b8",2400,500],
	"concrete":["Concrete","Other","8d9292",2400,120],
	"carbon_fiber":["Carbon fiber","Composites","354451",1600,18000],
	"fiberglass":["Fiberglass","Composites","98a7a5",1900,1800],
	"foam":["Foam","Other","d1b8a2",35,100],
	"cork":["Cork","Other","b48b5c",240,240],
	"ferrite":["Ferrite","Magnetic materials","55566b",4900,1400],
	"permanent_magnet":["Permanent magnet","Magnetic materials","847d89",7500,5000],
}

static func info(id: String) -> Dictionary:
	if not DATA.has(id):return {}
	var row: Array=DATA[id]
	return {"name":row[0],"category":row[1],"color":row[2],"density":row[3],"cost_per_m3":row[4]}

static func mass(id: String,dimensions: Vector3) -> float:
	return float(DATA[id][3])*dimensions.x*dimensions.y*dimensions.z

static func price(id: String,dimensions: Vector3) -> int:
	return maxi(1,ceili(float(DATA[id][4])*dimensions.x*dimensions.y*dimensions.z))


## Illustrative room-temperature ranges for generic, unspecified grades.
## Rounded educational approximations, not material certificates or solver
## grade certification. The bulk electrical/thermal solver uses representative values. Wood and composites
## are directional; elastomers, moisture, grades and resin vary widely.
const REFERENCE={
	"softwood":["6–14","25–100 along grain","25–55 along grain","—","10⁻¹¹–10⁻⁷ dry","0.09–0.17","1400–2000","Degrades ~150–250"],
	"hardwood":["9–20","50–150 along grain","35–80 along grain","—","10⁻¹¹–10⁻⁷ dry","0.12–0.25","1400–2200","Degrades ~150–250"],
	"plywood":["4–12","15–70","20–50","—","10⁻¹¹–10⁻⁷ dry","0.10–0.18","1400–1900","Adhesive dependent"],
	"mdf":["2–4","15–40","15–35","—","10⁻¹¹–10⁻⁷ dry","0.10–0.16","1400–1800","Adhesive dependent"],
	"particleboard":["1.5–3.5","8–25","10–25","—","10⁻¹¹–10⁻⁷ dry","0.10–0.18","1300–1800","Adhesive dependent"],
	"bamboo":["8–20","80–250 along fibre","35–80 along fibre","—","10⁻¹¹–10⁻⁷ dry","0.12–0.25","1400–2000","Degrades ~150–250"],
	"steel":["190–210","350–800","Yield governs","200–550","4–7 × 10⁶","35–60","450–500","1370–1530 melting"],
	"stainless_steel":["185–205","480–850","Yield governs","170–450","1.2–1.5 × 10⁶","14–22","450–530","1370–1450 melting"],
	"aluminum":["65–73","70–400","Yield governs","25–350","2.3–3.8 × 10⁷","120–235","850–950","570–660 melting"],
	"iron":["195–215","180–350","Yield governs","70–200","~1 × 10⁷","60–82","440–470","1538 pure melting"],
	"cast_iron":["90–170","100–400","500–1200","—","0.8–2 × 10⁶","35–60","450–550","1150–1300 melting"],
	"copper":["110–130","200–400","Yield governs","50–300","5.5–5.9 × 10⁷","350–400","375–400","1085 pure melting"],
	"brass":["90–115","250–600","Yield governs","90–400","1.3–2.8 × 10⁷","80–160","350–400","880–950 melting"],
	"bronze":["95–125","200–650","Yield governs","80–450","3–15 × 10⁶","30–90","350–400","850–1050 melting"],
	"titanium":["100–120","240–1000","Yield governs","170–900","0.6–2.5 × 10⁶","6–22","500–570","1668 pure melting"],
	"zinc":["75–110","100–200","Yield governs","70–150","~1.7 × 10⁷","95–120","370–410","420 melting"],
	"tin":["40–55","10–40","Yield governs","5–20","~9 × 10⁶","60–70","210–240","232 melting"],
	"nickel":["190–220","350–700","Yield governs","100–500","~1.4 × 10⁷","60–90","430–470","1455 melting"],
	"lead":["14–18","10–20","Yield governs","4–15","~4.6 × 10⁶","30–36","120–140","327 melting"],
	"abs":["1.5–2.5","30–50","40–70","25–45","<10⁻¹¹","0.15–0.25","1200–1600","85–105 softening"],
	"pvc":["2–4 rigid","35–60","50–90","35–55","<10⁻¹⁰","0.14–0.22","850–1200","65–85 softening"],
	"acrylic":["2.5–3.5","50–80","70–120","—","<10⁻¹¹","0.17–0.22","1300–1600","90–110 softening"],
	"polycarbonate":["2–2.6","55–75","65–100","55–70","<10⁻¹¹","0.18–0.23","1100–1350","130–150 softening"],
	"nylon":["1–3.5","45–90","50–100","40–85","<10⁻⁸ dry","0.2–0.35","1500–2000","175–265 melting"],
	"polyethylene":["0.2–1.5","10–35","15–35","10–30","<10⁻¹³","0.3–0.5","1800–2400","105–135 melting"],
	"polypropylene":["1–2","25–40","30–60","25–40","<10⁻¹³","0.15–0.25","1700–2000","155–170 melting"],
	"ptfe":["0.4–0.8","15–35","Creep dependent","10–25","<10⁻¹⁶","0.2–0.3","900–1100","327 melting"],
	"silicone":["0.001–0.02","3–12","Strain dependent","—","<10⁻¹¹","0.15–0.30","1300–1700","150–250 service"],
	"rubber":["0.001–0.1","5–30","Strain dependent","—","<10⁻⁸ unfilled","0.1–0.3","1500–2200","60–150 service"],
	"glass":["65–75","20–90 flaw dependent","500–1000","—","<10⁻¹⁰","0.8–1.4","750–900","500–700 softening"],
	"ceramic":["70–300","20–300","200–2000","—","<10⁻⁸ insulating grade","1–30","700–1000","Composition dependent"],
	"concrete":["20–40","2–5","20–60","—","Moisture dependent","0.7–2.5","800–1100","Degrades with heat"],
	"carbon_fiber":["50–150 laminate","300–1500 along fibre","200–900 along fibre","—","10³–10⁵ along fibre","1–30 directional","700–1100","Resin dependent"],
	"fiberglass":["15–50 laminate","150–800 along fibre","100–400 along fibre","—","<10⁻¹⁰","0.2–0.5","800–1300","Resin dependent"],
	"foam":["0.0005–0.05","0.05–1","0.03–0.5","—","<10⁻¹⁰","0.025–0.05","1000–1700","60–100 service"],
	"cork":["0.01–0.05","0.5–2","0.2–1","—","<10⁻⁸ dry","0.035–0.06","1500–2100","Degrades ~150–250"],
	"ferrite":["100–200","20–80","200–1000","—","0.001–10 grade dependent","2–6","600–900","100–450 Curie"],
	"permanent_magnet":["100–170","50–100","500–1000","—","0.5–1 × 10⁶ NdFeB assumption","6–12","400–600","80–200 service"],
}
static var _textures: Dictionary={}
static var _swatches: Dictionary={}
static var _surfaces: Dictionary={}
static var _normals: Dictionary={}
static var _properties: Dictionary={}

static func friction(id: String) -> float:
	match id:
		"rubber","silicone":return 0.85
		"softwood","hardwood","plywood","bamboo","cork":return 0.55
		"ptfe":return 0.08
		"glass","ceramic":return 0.25
		_:return 0.4

## Approximate coefficients for the material impacting a hard workshop floor.
## Small impacts settle instead of bouncing forever.
static func restitution(id: String) -> float:
	match id:
		"rubber":return .68
		"silicone":return .52
		"foam","lead","cork":return .05
		"glass","ceramic":return .28
		"steel","stainless_steel","iron","titanium":return .17
		"softwood","hardwood","plywood","bamboo":return .12
		_:return .10

## Generic isotropic magnetic materials. Low-field permeability is bounded
## by demagnetization and saturation in the external magnetic solver.
static func magnetic_profile(id: String) -> Dictionary:
	match id:
		"steel":return {"permeability":200.0,"saturation":1.6,"remanence":0.0}
		"iron":return {"permeability":1000.0,"saturation":2.1,"remanence":0.0}
		"cast_iron":return {"permeability":60.0,"saturation":1.2,"remanence":0.0}
		"nickel":return {"permeability":100.0,"saturation":.6,"remanence":0.0}
		"ferrite":return {"permeability":500.0,"saturation":.4,"remanence":0.0}
		"permanent_magnet":return {"permeability":1.05,"saturation":1.3,"remanence":1.2}
		"aluminum":return {"permeability":1.000022,"saturation":0.0,"remanence":0.0}
		"copper":return {"permeability":.9999904,"saturation":0.0,"remanence":0.0}
		"lead":return {"permeability":.999982,"saturation":0.0,"remanence":0.0}
		_:return {"permeability":1.0,"saturation":0.0,"remanence":0.0}

## Approximate isotropic Poisson ratio used by the tetrahedral solid solver.
static func poisson_ratio(id: String) -> float:
	match id:
		"rubber","silicone":return .45
		"foam","cork":return .15
		"glass","concrete","ceramic","ferrite":return .22
		"softwood","hardwood","plywood","mdf","particleboard","bamboo":return .3
		"abs","pvc","acrylic","polycarbonate","nylon","polyethylene","polypropylene","ptfe":return .37
		_:return .3

static func engineering_reference(id: String) -> Dictionary:
	var row: Array=REFERENCE.get(id,[])
	if row.is_empty():return {}
	var magnetic:="No ferromagnetic behavior assumed"
	if id in ["steel","iron","cast_iron","nickel"]:magnetic="Ferromagnetic; grade and field dependent"
	elif id=="stainless_steel":magnetic="Grade dependent"
	elif id=="ferrite":magnetic="Ferrimagnetic; grade dependent permeability"
	elif id=="permanent_magnet":magnetic="Hard magnetic; typical NdFeB remanence ~1–1.4 T"
	return {"Young's modulus (GPa)":row[0],"Tensile strength (MPa)":row[1],"Compressive strength (MPa)":row[2],"Yield strength (MPa)":row[3],"Electrical conductivity (S/m)":row[4],"Electrical resistivity (Ω·m)":_resistivity(str(row[4])),"Thermal conductivity (W/m·K)":row[5],"Specific heat (J/kg·K)":row[6],"Temperature limit (°C)":row[7],"Magnetic properties":magnetic,"Restitution":String.num(restitution(id),2)+" · approximate floor rebound"}

static func _conductivity_number(raw: String) -> float:
	var exponent:=""
	for character in raw:
		var digit: int="⁰¹²³⁴⁵⁶⁷⁸⁹".find(character)
		if digit>=0:exponent+=str(digit)
		elif character=="⁻":exponent+="-"
	if not exponent.is_empty():return pow(10.0,float(exponent))
	return float(raw) if raw.is_valid_float() else 0.0

static func _reference_number(value: float) -> String:
	return Units.quantity(value)

static func _resistivity(conductivity: String) -> String:
	var compact:=conductivity.replace(" × ","×").split(" ")[0]
	var less:=compact.begins_with("<")
	var approx:=compact.begins_with("~")
	compact=compact.trim_prefix("<").trim_prefix("~")
	var factors:=compact.split("×")
	var scale:=_conductivity_number(factors[1]) if factors.size()==2 else 1.0
	var endpoints:=factors[0].split("–")
	var lower:=_conductivity_number(endpoints[0])*scale
	var upper:=_conductivity_number(endpoints[-1])*scale
	if lower<=0.0 or upper<=0.0:return "—"
	var result:=_reference_number(1.0/upper)
	if lower!=upper:result+="–"+_reference_number(1.0/lower)
	return (">" if less else "~" if approx else "")+result

## Representative values for the simplified inspector. Retain the original
## grade/condition text for the hover help, never pass it off as measured data.
static func representative(raw: String,conductivity: bool=false) -> float:
	var compact:=raw.replace(" × ","×").trim_prefix("<").trim_prefix("~")
	var regex:=RegEx.new()
	regex.compile("[0-9]+(?:\\.[0-9]+)?(?:[⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+)?(?:–[0-9]+(?:\\.[0-9]+)?(?:[⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+)?)?(?:×10[⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+)?")
	var found:=regex.search(compact)
	if found==null:return NAN
	var parts:=found.get_string().split("×")
	var scale:=_conductivity_number(parts[1]) if parts.size()==2 else 1.0
	var endpoints:=parts[0].split("–")
	var lo:=_conductivity_number(endpoints[0])*scale
	var hi:=_conductivity_number(endpoints[-1])*scale
	if conductivity and lo>0.0 and hi>0.0:return sqrt(lo*hi)*(.5 if raw.begins_with("<") else 1.0)
	return (lo+hi)*.5

static func representative_properties(id: String) -> Dictionary:
	if _properties.has(id):return _properties[id].duplicate(true)
	var row: Array=REFERENCE.get(id,[])
	if row.is_empty():return {}
	var out: Dictionary={}
	var spec: Array=[["Stiffness","Pa",1e9,"mechanical"],["Tensile strength","Pa",1e6,"mechanical"],["Crushing strength","Pa",1e6,"mechanical"],["Yield strength","Pa",1e6,"mechanical"],["Conductivity","S/m",1.0,"electrical"],["Heat conduction","W/m·K",1.0,"thermal"],["Specific heat","J/kg·K",1.0,"thermal"],["Temperature limit","°C",1.0,"thermal"]]
	for i in spec.size():
		var value:=representative(str(row[i]),i==4)
		if not is_finite(value):continue
		var entry: Array=spec[i]
		out[entry[0]]={"value":value*float(entry[2]),"unit":entry[1],"category":entry[3],"source":str(row[i])}
	if out.has("Conductivity") and float(out.Conductivity.value)>0.0:
		out.Resistivity={"value":1.0/float(out.Conductivity.value),"unit":"Ω·m","category":"electrical","source":"Reciprocal of representative conductivity; "+str(row[4])}
	_properties[id]=out.duplicate(true)
	return out

## Access a single cached physical property without copying the inspector table.
static func property_value(id: String,name: String,fallback: float=0.0) -> float:
	if not _properties.has(id):representative_properties(id)
	return float(_properties.get(id,{}).get(name,{}).get("value",fallback))

## Wood uses its original authored SVG. Other materials use offline stochastic tiles.
static func _texture_path(id: String) -> String:
	var base: String="res://scripts/campus/facilities/circuit_studio/material_textures/"+id
	var raster: String=base+".png"
	if FileAccess.file_exists(raster) or ResourceLoader.exists(raster):return raster
	return base+".svg"

## Cached, material-specific seamless texture assets; no runtime noise generation.
static func source_image(id: String) -> Image:
	var path: String=_texture_path(id)
	# Use imported resources first: packed exports need not contain raw
	# PNG/SVG files. Decompress a private image before CPU-side processing.
	if ResourceLoader.exists(path):
		var imported:=load(path) as Texture2D
		if imported!=null:
			var pixels:=imported.get_image()
			if pixels!=null and not pixels.is_empty():
				if not pixels.is_compressed() or pixels.decompress()==OK:return pixels
	var image:=Image.new()
	if FileAccess.file_exists(path):
		if path.ends_with(".png"):
			if image.load(path)==OK:return image
		elif image.load_svg_from_string(FileAccess.get_file_as_string(path))==OK:return image
	return null

static func swatch(id: String) -> Texture2D:
	if _swatches.has(id):return _swatches[id]
	if not DATA.has(id):return null
	var image:=source_image(id)
	if image==null or image.is_empty():return null
	image.resize(26,26,Image.INTERPOLATE_LANCZOS)
	var result:=ImageTexture.create_from_image(image)
	_swatches[id]=result
	return result

static func texture(id: String) -> Texture2D:
	if _textures.has(id):return _textures[id]
	var data:=info(id)
	if data.is_empty():return null
	var path: String=_texture_path(id)
	var result: Texture2D
	if ResourceLoader.exists(path):result=load(path) as Texture2D
	if result==null:
		var image:=source_image(id)
		if image!=null and not image.is_empty():
			image.generate_mipmaps()
		else:
			image=Image.create(4,4,false,Image.FORMAT_RGBA8)
			image.fill(Color(str(data.color)))
		result=ImageTexture.create_from_image(image)
	_textures[id]=result
	return result

static func normal_texture(id: String) -> Texture2D:
	if _normals.has(id):return _normals[id]
	var image:=source_image(id)
	if image==null or image.is_empty():return null
	image.convert(Image.FORMAT_RGBA8)
	image.bump_map_to_normal_map(1.2)
	image.generate_mipmaps()
	var result:=ImageTexture.create_from_image(image)
	_normals[id]=result
	return result

static func surface(id: String) -> StandardMaterial3D:
	if _surfaces.has(id):return _surfaces[id]
	var data:=info(id)
	var result:=StandardMaterial3D.new()
	if data.is_empty():return result
	result.albedo_texture=texture(id)
	result.uv1_triplanar=true
	var repetitions: float=6.0 if str(data.category)=="Wood" else 3.2
	if id in ["carbon_fiber","fiberglass"]:repetitions=8.0
	if id in ["concrete","cork","foam"]:repetitions=2.4
	result.uv1_scale=Vector3.ONE*repetitions
	result.roughness=0.82
	match str(data.category):
		"Metals":result.metallic=0.74;result.roughness=0.42 if id!="cast_iron" else 0.68
		"Plastics":result.roughness=0.54
		"Rubber & polymers":result.roughness=0.91
		"Glass & ceramics":result.roughness=0.34 if id=="ceramic" else 0.15
		"Composites":result.roughness=0.61
		"Magnetic materials":result.metallic=0.26;result.roughness=0.68
	var finishes: Dictionary={"steel":[.88,.36],"stainless_steel":[.92,.2],"aluminum":[.86,.48],"iron":[.68,.69],"cast_iron":[.42,.88],"copper":[.82,.32],"brass":[.77,.27],"bronze":[.65,.55],"titanium":[.85,.38],"zinc":[.63,.67],"tin":[.83,.25],"nickel":[.93,.18],"lead":[.5,.76],"abs":[0.0,.67],"pvc":[0.0,.48],"acrylic":[0.0,.18],"polycarbonate":[0.0,.3],"nylon":[0.0,.78],"polyethylene":[0.0,.52],"polypropylene":[0.0,.42],"ptfe":[0.0,.65],"silicone":[0.0,.79],"rubber":[0.0,.96]}
	if finishes.has(id):
		result.metallic=float(finishes[id][0]);result.roughness=float(finishes[id][1])
	if id not in ["glass","acrylic","polycarbonate","ptfe","nickel","tin"]:
		result.normal_texture=normal_texture(id)
		result.normal_enabled=result.normal_texture!=null
		result.normal_scale=.18 if str(data.category)=="Metals" else .38
		if str(data.category)!="Wood":
			result.normal_scale=.08 if id in ["steel","stainless_steel","aluminum","copper","brass","titanium"] else .24
			if id in ["cast_iron","concrete","foam","cork"]:result.normal_scale=.38
	if id=="glass":
		result.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		result.albedo_color=Color(1,1,1,0.36)
	_surfaces[id]=result
	return result
