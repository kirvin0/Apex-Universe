extends RefCounted
## Broad phase in XZ. A span owns its elevation instead of overwriting the
## road, river or hillside below. A tunnel has a stone lining above the car.
const CELL:=32.
const EMPTY:=-10000.
var bridges:Dictionary={}
var bores:Dictionary={}

class Span:
	var start:Vector2
	var end:Vector2
	var tangent:Vector2
	var length:float
	var low:float
	var rise:float
	var camber:Vector2
	var width:float
	func _init(a:Vector4,b:Vector4,w:float):
		start=Vector2(a.x,a.z)
		end=Vector2(b.x,b.z)
		tangent=(end-start).normalized()
		length=start.distance_to(end)
		low=a.y
		rise=b.y-a.y
		camber=Vector2(a.w,b.w)
		width=w*.5+.35

static func cell(p:Vector2)->Vector2i:
	return Vector2i((p/CELL).floor())

func add(part:Dictionary,tunnel:=false) -> void:
	var a:Array=part.guide
	var grid:=bores if tunnel else bridges
	var last:=Vector4(a[0],a[1],a[2],a[3])
	for i in range(4,a.size(),4):
		var next:=Vector4(a[i],a[i+1],a[i+2],a[i+3])
		var span:=Span.new(last,next,part.width)
		var lower:=cell(span.start.min(span.end)-Vector2.ONE*(span.width+.5))
		var upper:=cell(span.start.max(span.end)+Vector2.ONE*(span.width+.5))
		for z in range(lower.y,upper.y+1):
			for x in range(lower.x,upper.x+1):
				var tile:=Vector2i(x,z)
				if not grid.has(tile):grid[tile]=[]
				grid[tile].append(span)
		last=next

static func elevation(grid:Dictionary,p:Vector2)->float:
	var key:=cell(p)
	if not grid.has(key):return EMPTY
	var closest:=INF
	var altitude:=EMPTY
	for span:Span in grid[key]:
		var delta:=p-span.start
		var lateral:=span.tangent.cross(delta)
		if absf(lateral)>span.width:continue
		var along:=span.tangent.dot(delta)
		var s:=clampf(along,0.,span.length)
		var edge:=absf(along-s)
		if edge>.67 or edge>=closest:continue
		closest=edge
		var t:=s/span.length
		altitude=span.low+span.rise*t+lateral*lerpf(span.camber.x,span.camber.y,t)
		if edge<.0001:break
	return altitude

func overhead(p:Vector2) -> float:
	var y:=elevation(bores,p)
	return y+6.85 if y>EMPTY else INF
