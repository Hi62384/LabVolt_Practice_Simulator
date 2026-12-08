extends RefCounted
## Structural materials. Density is kg/m³; price is fictional workshop credits/m³.
## Mechanical strength, magnetic field and electrical conductivity are NOT
## simulated by structural blocks. Do not present these as electrical devices.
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
