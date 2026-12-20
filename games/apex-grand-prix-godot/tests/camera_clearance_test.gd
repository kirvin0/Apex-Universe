extends SceneTree
# Contact against the actual Lens, obstacles and layered bridge machinery.
# Small synthetic pieces exercise cases which are difficult to repeat by hand.
const Grid=preload("res://scripts/roam/blackstone.gd")
const Lens=preload("res://scripts/roam/lens.gd")
var checks:=0
var bad:=0

func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		push_error(msg)
		bad+=1

func _initialize():
	var grid:=Grid.new()
	grid.size=2
	grid.heights=PackedFloat32Array([0.,0.,0.,0.])
	var driver:={"pos":Vector3(8,0,9),"ride_y":0.,"forward":Vector3.FORWARD,"spec":{"body":{"H":.50}},"track":grid}
	var solids=grid.obstacles
	solids.spans.resize(65537)
	var key:int=solids.cell(Vector2(8.,9.))
	for k in range(key+1,solids.spans.size()):solids.spans[k]=1
	solids.offsets=PackedInt32Array([0])
	# 2.85 m under a raised deck. An upper lane must still see its floor.
	grid.structures.add({"width":12.,"guide":[8.,4.45,0.,0.,8.,4.45,18.,0.]})
	var shadow:=Lens._ceiling(grid,Vector2(8.,12.),0.)
	check(is_equal_approx(shadow,2.85),"underside of bridge")
	check(is_equal_approx(Lens._floor(grid,Vector2(8.,12.),4.45),4.45),"road above bridge")
	for radius in [.43,.56,.81]:
		for mode in [solids.RAIL,solids.PIER,solids.TREE,solids.MASONRY,solids.BOX]:
			var lens:=Lens.new()
			solids.shapes=PackedFloat32Array([8.,11.91,.24,.13,0.,4.2,1.,0.,mode])
			var desired:={"radius":radius,"position":Vector3(8.,2.64,15.4),"target":Vector3(8.,1.,6.)}
			var frame:=desired.duplicate()
			lens.adjust(frame,"chase",driver,1./60.,true)
			var pos:Vector3=frame.position
			check(pos.z<11.91-radius and pos.y+radius<=shadow+.0001,"clear wall and cover "+str([mode,radius,pos]))
			check(solids.correction(Vector2(pos.x,pos.z),Vector2.ZERO,0.,radius,pos.y-radius,pos.y+radius)==Vector2.ZERO,"clear near plane")
			var arm:=lens.shoulder
			grid.structures.bridges.clear()
			solids.shapes[0]=14.
			var smooth:=true
			for i in 120:
				frame=desired.duplicate()
				lens.adjust(frame,"chase",driver,1./60.,false)
				if lens.shoulder<arm-.00001 or lens.shoulder-arm>.07:smooth=false
				arm=lens.shoulder
			check(smooth and arm>.99,"gradual extension")
			grid.structures.add({"width":12.,"guide":[8.,4.45,0.,0.,8.,4.45,18.,0.]})
	print("COVER ",checks," checks, ",bad," failures")
	quit(1 if bad>0 else 0)
