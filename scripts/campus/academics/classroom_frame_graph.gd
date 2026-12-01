extends Control
var samples: Array=[]
func set_samples(values: Array) -> void:
	samples=values.duplicate()
	queue_redraw()

func _draw() -> void:
	var area:=Rect2(Vector2.ZERO,size)
	draw_rect(area,Color("#17212b"))
	if samples.size()<2:return
	var limit:=50.0
	for value in samples:limit=maxf(limit,float(value))
	for threshold in [16.67,33.33,50.0]:
		var y:=size.y*(1.0-float(threshold)/limit)
		draw_line(Vector2(0,y),Vector2(size.x,y),Color("#5c7080"),1.)
	var points:=PackedVector2Array()
	for index in samples.size():
		points.append(Vector2(float(index)*size.x/float(samples.size()-1),size.y*(1.0-float(samples[index])/limit)))
	draw_polyline(points,Color("#e6b461"),1.5,true)
