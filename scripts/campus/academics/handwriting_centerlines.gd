extends RefCounted
## Original single-line pen forms. Quadratics approximate round letterforms
## with a bounded number of samples; straight strokes retain sharp corners.
const FORMS:={
	"0":"M2,.1 Q.2,-.1 .2,3 Q.2,6 2,6 Q3.8,6 3.8,3 Q3.8,0 2,.1 M1.1,4.8 L2.9,1.3",
	"2":"M.4,1.2 Q1.3,-.5 3.1,.3 Q4.4,1.3 2.9,2.9 L.4,6 L3.9,6",
	"3":"M.4,.5 Q3.8,-.8 3.7,1.5 Q3.6,2.7 2,2.9 Q4.2,3 3.7,4.7 Q3.2,6.6 .3,5.6",
	"5":"M3.8,.2 L.7,.2 L.5,2.8 Q3.9,2 3.7,4.2 Q3.4,6.9 .4,5.6",
	"6":"M3.5,.4 Q.3,-.3 .3,3.6 Q.2,6.3 2.2,6 Q4.2,5.9 3.7,4 Q3.2,2.4 .4,3.5",
	"8":"M2,3 Q-.3,1.9 .9,.5 Q2,-.6 3.2,.6 Q4.5,1.9 2,3 Q-.3,4.2 .7,5.5 Q2,6.6 3.3,5.5 Q4.4,4.2 2,3",
	"9":"M3.6,2.8 Q1.2,4.1 .5,2.1 Q-.2,.1 1.9,.1 Q4,.1 3.7,2.9 Q3.6,6.1 .7,5.9",
	"a":"M3.6,3 Q1,2.2 .5,4.5 Q.1,6 2,6 Q3.7,5.8 3.6,3 M3.6,3 L3.6,6",
	"b":"M.5,0 L.5,6 M.5,4 Q2,2.1 3.4,3.4 Q4.5,5 3,5.8 Q1.5,6.5 .5,5.5",
	"c":"M3.7,3.3 Q1.6,2.1 .7,3.6 Q-.1,5.4 1.6,6 Q2.8,6.4 3.8,5.6",
	"d":"M3.6,0 L3.6,6 M3.6,3.4 Q1.8,2 .7,3.7 Q-.2,5.6 1.6,6 Q2.9,6.2 3.6,5.3",
	"e":"M.6,4.5 L3.7,4.5 Q3.9,2.5 2,2.7 Q.1,2.9 .5,4.9 Q.8,6.5 3.7,5.7",
	"f":"M3.3,.5 Q1.4,-.4 1.4,2 L1.4,6 M.2,3 L3,3",
	"g":"M3.7,3.1 Q1.8,2 .6,3.7 Q-.1,5.7 1.8,6 Q3,6 3.7,4.9 M3.7,3 L3.7,6.8 Q3.6,8.6 .8,7.7",
	"h":"M.5,0 L.5,6 M.5,4.2 Q2,1.8 3.1,3.2 Q3.6,3.7 3.6,4.8 L3.6,6",
	"i":"M1.8,1.2 L1.9,1.35 M1.8,3 L1.8,6",
	"j":"M2.9,1.2 L3,1.35 M2.9,3 L2.9,6.8 Q2.7,8.8 .8,7.6",
	"k":"M.5,0 L.5,6 M3.8,2.9 L.5,4.6 L3.9,6",
	"l":"M1.2,0 L1.2,4.8 Q1.2,6.3 2.7,5.8",
	"m":"M.3,6 L.3,3 Q1.7,2 2,3.8 L2,6 M2,3.9 Q3.7,1.9 3.8,4 L3.8,6",
	"n":"M.5,6 L.5,3 M.5,4 Q2,1.8 3.1,3.2 Q3.6,3.7 3.6,4.8 L3.6,6",
	"o":"M2,2.7 Q-.2,2.7 .5,4.8 Q.9,6.5 2.7,5.9 Q4.4,5.4 3.7,3.6 Q3.2,2.6 2,2.7",
	"p":"M.5,3 L.5,8 M.5,3.9 Q2.2,2 3.5,3.4 Q4.4,5 2.9,5.8 Q1.5,6.2 .5,5.4",
	"q":"M3.6,3.2 Q1.8,2 .6,3.7 Q-.1,5.7 1.8,6 Q3.1,6.1 3.6,5.2 M3.6,3 L3.6,8",
	"r":"M.6,6 L.6,3 M.6,4.3 Q1.7,2.2 3.5,3.2",
	"s":"M3.6,3.1 Q.7,2 .6,3.8 Q.6,4.4 2.2,4.6 Q4.2,5 3,5.9 Q1.8,6.5 .5,5.7",
	"t":"M1.7,1 L1.7,4.8 Q1.7,6.4 3.5,5.8 M.3,3 L3.5,3",
	"u":"M.5,3 L.5,4.8 Q.5,6.8 2.4,5.8 Q3.3,5.4 3.6,4.6 M3.6,3 L3.6,6",
	"v":"M.4,3 Q1.2,4.8 2,6 Q3.2,4.4 3.8,3",
	"w":"M.2,3 Q.7,4.8 1.2,6 L2,3.6 L2.9,6 Q3.6,4.5 4,3",
	"x":"M.5,3 L3.6,6 M3.6,3 L.5,6",
	"y":"M.4,3 Q1.2,4.8 2,5.9 M3.7,3 L1.1,8",
	"z":"M.5,3 L3.7,3 L.5,6 L3.8,6",
	"B":"M.5,6 L.5,.2 L2,.2 Q4,-.1 3.6,1.8 Q3.4,2.6 .5,3 M.5,3 Q4,2.5 3.8,4.6 Q3.8,6.1 .5,6",
	"C":"M3.8,.6 Q1.9,-.6 .7,1.3 Q-.5,3.6 .9,5.4 Q2,6.7 3.8,5.5",
	"D":"M.5,6 L.5,.2 Q4,-.3 4,3 Q4,6.2 .5,6",
	"G":"M3.8,.7 Q1.8,-.6 .7,1.2 Q-.4,3.2 .8,5.2 Q2,6.8 3.8,5.3 L3.8,3.3 L2.3,3.3",
	"J":"M3.3,0 L3.3,4.3 Q3.3,6.9 .6,5.6 M.8,0 L3.8,0",
	"O":"M2,.1 Q.1,-.2 .1,3 Q.1,6 2,6 Q3.9,6.2 3.9,3 Q3.9,0 2,.1",
	"P":"M.5,6 L.5,.2 L2,.2 Q4,.1 3.8,1.9 Q3.7,3.3 .5,3.1",
	"Q":"M2,.1 Q.1,-.2 .1,3 Q.1,6 2,6 Q3.9,6.2 3.9,3 Q3.9,0 2,.1 M2.4,4.5 L4.1,6.6",
	"R":"M.5,6 L.5,.2 L2,.2 Q4,.1 3.8,1.9 Q3.7,3.3 .5,3.1 M2,3.1 L3.9,6",
	"S":"M3.8,.7 Q1.7,-.5 .6,.9 Q-.2,2.2 2.1,3 Q4.5,3.9 3.4,5.4 Q2.2,6.7 .3,5.5",
	"U":"M.4,0 L.4,3.8 Q.3,6.1 2,6 Q3.8,6.1 3.8,3.8 L3.8,0",
	"(":"M3.3,0 Q.5,2.8 3.3,6.5",
	")":"M.7,0 Q3.5,2.8 .7,6.5",
	"Ω":"M.2,6 L1.4,6 Q-.2,3.6 .7,1.3 Q2,-.4 3.4,1.3 Q4.3,3.6 2.6,6 L3.8,6",
	"θ":"M2,.1 Q.1,0 .3,3 Q.3,6 2,6 Q3.8,6 3.8,3 Q3.8,0 2,.1 M.4,3 L3.7,3"
}

static func advance(character: String) -> float:
	if character==" ":return 3.0
	if character in ["i","l","I","1","!","'","|",".",",",":",";"]:return 3.2
	if character in ["m","w","M","W"]:return 5.6
	return 5.0

static func _point(token: String) -> Vector2:
	var parts:=token.split(",")
	return Vector2(float(parts[0]),float(parts[1]))

static func paths(character: String,legacy: String) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array]=[]
	if not FORMS.has(character):
		for part in legacy.split("|",false):
			var points:=PackedVector2Array()
			var coordinates:=part.replace(" ","")
			for pair in range(0,coordinates.length()-1,2):points.append(Vector2(int(coordinates[pair]),int(coordinates[pair+1])))
			if points.size()>1:result.append(points)
		return result
	var tokens:=str(FORMS[character]).split(" ",false)
	var cursor:=0
	var stroke:=PackedVector2Array()
	while cursor<tokens.size():
		var token:=tokens[cursor]
		var command:=token.left(1)
		var point:=_point(token.substr(1))
		if command=="M":
			if stroke.size()>1:result.append(stroke)
			stroke=PackedVector2Array([point])
		elif command=="L":stroke.append(point)
		elif command=="Q" and cursor+1<tokens.size() and not stroke.is_empty():
			var start:=stroke[-1]
			cursor+=1
			var finish:=_point(tokens[cursor])
			for step in range(1,6):
				var ratio:=float(step)/5.
				stroke.append(start.lerp(point,ratio).lerp(point.lerp(finish,ratio),ratio))
		cursor+=1
	if stroke.size()>1:result.append(stroke)
	return result
