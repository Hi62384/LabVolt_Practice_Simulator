extends RefCounted
## Shared source-to-board mapping for compilation, pointer bounds, and drawing.
## Focused presentations remove the animation's duplicate header/footer while
## preserving its complete artwork region and uniform scientific geometry.
const FOCUSED_CONTENT:=Rect2(20.,104.,1560.,576.)
const FOCUSED_TITLE:=Rect2(24.,2.,1552.,82.)
const NORMAL_SOURCE:=Rect2(0.,0.,960.,520.)
const FOCUSED_SOURCE:=Rect2(0.,76.,960.,427.)

static func source(focused: bool) -> Rect2:
	return FOCUSED_SOURCE if focused else NORMAL_SOURCE

static func transform(cell: Rect2,focused: bool=false) -> Transform2D:
	var view:=source(focused)
	var zoom:=minf(cell.size.x/view.size.x,cell.size.y/view.size.y)
	return Transform2D(0.,Vector2.ONE*zoom,0.,cell.get_center()-view.get_center()*zoom)

static func object_reference(player: RefCounted,id: String,cell: Rect2,focused: bool=false) -> Rect2:
	if not player.objects.has(id):return Rect2()
	var item: Dictionary=player.objects[id]
	if item.type in ["group","camera"]:return cell
	var pose: Dictionary=player.object_pose(item)
	var mapping: Transform2D=transform(cell,focused)*player.camera_transform()*(pose.transform as Transform2D)
	return (mapping*(player.object_bounds(item) as Rect2).grow(3.)).intersection(cell)
