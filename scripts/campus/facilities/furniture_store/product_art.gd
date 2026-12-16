extends RefCounted
## Compact cached color-faithful icons. No SubViewport per catalog card.
const Catalog = preload("res://scripts/campus/facilities/furniture_store/catalog.gd")
static var cache := {}

static func texture(sku: String) -> Texture2D:
	if cache.has(sku): return cache[sku]
	var row := Catalog.product(sku)
	if row.is_empty(): return null
	var wood := "#"+str(row.base)
	var fabric := "#"+str(row.accent)
	var drawing := ""
	match str(row.kind):
		"bed":
			drawing='<rect x="13" y="15" width="10" height="44" rx="3" fill="WOOD"/><rect x="21" y="32" width="62" height="24" rx="4" fill="#eee8db"/><rect x="43" y="34" width="40" height="21" rx="4" fill="FABRIC"/><path d="M20 56v8m61-8v8" stroke="WOOD" stroke-width="5"/>'
		"bedside","storage_cabinet","wardrobe":
			drawing='<rect x="23" y="13" width="50" height="52" rx="4" fill="WOOD"/><rect x="28" y="18" width="19" height="40" rx="2" fill="FABRIC"/><rect x="49" y="18" width="19" height="40" rx="2" fill="FABRIC"/><path d="M43 34v9m10-9v9" stroke="#8c775b" stroke-width="3"/><path d="M29 64v4m38-4v4" stroke="WOOD" stroke-width="4"/>'
		"study_desk","coffee_table":
			drawing='<path d="M18 34h60v8H18zM21 42h5v24h-5zM70 42h5v24h-5z" fill="WOOD"/><rect x="52" y="42" width="18" height="12" rx="2" fill="FABRIC"/><rect x="16" y="32" width="64" height="5" rx="2" fill="WOOD"/>'
		"study_chair":
			drawing='<rect x="35" y="12" width="28" height="30" rx="6" fill="FABRIC"/><rect x="31" y="40" width="36" height="10" rx="4" fill="FABRIC"/><path d="M35 49v17m28-17v17" stroke="WOOD" stroke-width="5"/>'
		"bookcase":
			drawing='<rect x="25" y="9" width="46" height="58" rx="3" fill="WOOD"/><path d="M30 15h36v12H30zm0 16h36v12H30zm0 16h36v13H30z" fill="FABRIC"/><path d="M36 16v10m8-10v10m9 7v10m7-10v10m-22 6v10" stroke="WOOD" stroke-width="4"/>'
		"sofa":
			drawing='<rect x="18" y="23" width="60" height="31" rx="8" fill="FABRIC"/><rect x="14" y="37" width="13" height="23" rx="5" fill="FABRIC"/><rect x="69" y="37" width="13" height="23" rx="5" fill="FABRIC"/><rect x="26" y="44" width="43" height="13" rx="4" fill="FABRIC" stroke="WOOD" stroke-width="1.5"/><path d="M22 60v5m52-5v5" stroke="WOOD" stroke-width="5"/>'
		"rug":
			drawing='<rect x="15" y="17" width="66" height="46" rx="3" fill="WOOD"/><rect x="21" y="23" width="54" height="34" rx="2" fill="FABRIC"/><rect x="26" y="28" width="44" height="24" rx="2" fill="WOOD"/>'
		"plant":
			drawing='<path d="M48 48V18m0 22L29 24m19 14 18-17" fill="none" stroke="FABRIC" stroke-width="4"/><ellipse cx="29" cy="23" rx="12" ry="7" transform="rotate(40 29 23)" fill="FABRIC"/><ellipse cx="66" cy="20" rx="12" ry="7" transform="rotate(-40 66 20)" fill="FABRIC"/><ellipse cx="48" cy="16" rx="8" ry="11" fill="FABRIC"/><path d="M31 45h34l-5 22H36z" fill="WOOD"/>'
		"floor_lamp":
			drawing='<path d="M48 25v39" stroke="WOOD" stroke-width="4"/><ellipse cx="48" cy="65" rx="19" ry="4" fill="WOOD"/><path d="M35 11h26l10 25H25z" fill="FABRIC"/>'
		"armchair":
			drawing='<rect x="24" y="18" width="48" height="42" rx="8" fill="FABRIC"/><path d="M23 59v8m49-8v8" stroke="WOOD" stroke-width="6"/><rect x="19" y="39" width="12" height="19" rx="4" fill="FABRIC" stroke="WOOD"/><rect x="65" y="39" width="12" height="19" rx="4" fill="FABRIC" stroke="WOOD"/><path d="M29 50h38" stroke="WOOD"/>'
		"ottoman":
			drawing='<ellipse cx="48" cy="60" rx="24" ry="6" fill="WOOD"/><path d="M22 39h52v17c-3 12-49 12-52 0z" fill="FABRIC"/><ellipse cx="48" cy="38" rx="26" ry="10" fill="FABRIC" stroke="WOOD"/>'
		"bench":
			drawing='<path d="M19 38h58v8H19zM23 46h5v19h-5zm45 0h5v19h-5z" fill="WOOD"/><path d="M18 37h60M20 41h56" stroke="FABRIC" stroke-width="3"/>'
		"dresser":
			drawing='<rect x="26" y="12" width="44" height="53" rx="4" fill="WOOD"/><path d="M29 18h38v9H29zm0 11h38v9H29zm0 11h38v9H29zm0 11h38v9H29z" fill="FABRIC"/><path d="M44 22h8m-8 11h8m-8 11h8m-8 11h8" stroke="#8c775b" stroke-width="2"/>'
		"standing_mirror":
			drawing='<rect x="32" y="8" width="32" height="56" rx="4" fill="WOOD"/><rect x="36" y="12" width="24" height="48" rx="2" fill="FABRIC"/><path d="M41 20v18" stroke="#eff6ed" stroke-width="3"/><path d="M27 65h42" stroke="WOOD" stroke-width="5"/>'
		"arc_lamp":
			drawing='<path d="M29 65V34c0-14 10-19 24-19h13v7" fill="none" stroke="WOOD" stroke-width="4"/><ellipse cx="29" cy="65" rx="14" ry="3.5" fill="WOOD"/><path d="M56 22h20l4 12H52z" fill="FABRIC"/>'
		"rolling_chair":
			drawing='<rect x="34" y="10" width="28" height="28" rx="6" fill="FABRIC"/><rect x="30" y="39" width="36" height="10" rx="4" fill="FABRIC"/><path d="M48 49v12m0 0-14 5m14-5 14 5" stroke="WOOD" stroke-width="4"/><circle cx="34" cy="67" r="3" fill="WOOD"/><circle cx="62" cy="67" r="3" fill="WOOD"/>'
	drawing=drawing.replace("WOOD",wood).replace("FABRIC",fabric)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="80" viewBox="0 0 96 80"><rect width="96" height="80" rx="8" fill="#e6e3da"/><ellipse cx="48" cy="69" rx="35" ry="4" fill="#cec9bc"/>'+drawing+'</svg>'
	var image := Image.new()
	if image.load_svg_from_string(svg)!=OK: return null
	var result := ImageTexture.create_from_image(image)
	cache[sku]=result
	return result
