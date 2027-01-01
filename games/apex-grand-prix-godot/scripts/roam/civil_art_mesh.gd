extends RefCounted
## Small indexed mesh writer for the civilian body shop. Units are metres,
## +X driver's right, -Z forward. All bodywork, rims, decals and lenses share
## one opaque surface. Only the close model has a second surface for glazing.

enum { TRIM, PAINT, METAL, RUBBER, ALLOY, HEAD, STOP, TURN, REVERSE, MARKER,
	PLATE, BADGE, RACK, SCREEN, GLASS, SHADE, CLOTH, POSITION, HIGH_STOP, BELT }

var verts:=PackedVector3Array()
var normals:=PackedVector3Array()
var uv:=PackedVector2Array()
var detail:=PackedVector2Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
var pivot:=Vector3.ZERO

func flush(mesh:ArrayMesh,material:Material)->void:
	if verts.is_empty():return
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_TEX_UV]=uv
	data[Mesh.ARRAY_TEX_UV2]=detail
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_INDEX]=indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(mesh.get_surface_count()-1,material)
	verts.clear()
	normals.clear()
	uv.clear()
	detail.clear()
	colors.clear()
	indices.clear()

# UV.y > 0 marks a rigid wheel and carries the rolling radius. The other
# three coordinates needed for wheel motion are encoded in UV2 and its sign.
func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3,mat:int,tone:=Color.WHITE)->void:
	var cross:=(b-a).cross(d-a)
	if cross.length_squared()<1.e-15:return
	var flip:=cross.dot(out)>0.
	var n:=cross.normalized()*(1. if flip else -1.)
	var base:=verts.size()
	verts.append(a)
	verts.append(b)
	verts.append(c)
	verts.append(d)
	for j in 4:
		normals.append(n)
		colors.append(tone)
		uv.append(Vector2(mat,pivot.y))
	if pivot.y>0.:
		for j in 4:detail.append(Vector2(pivot.x,pivot.z))
	else:
		detail.append(Vector2(0,1))
		detail.append(Vector2(1,1))
		detail.append(Vector2(1,0))
		detail.append(Vector2(0,0))
	indices.append(base)
	indices.append(base+(2 if flip else 1))
	indices.append(base+(1 if flip else 2))
	indices.append(base)
	indices.append(base+(3 if flip else 2))
	indices.append(base+(2 if flip else 3))

func block(at:Vector3,size:Vector3,mat:int,tone:=Color.WHITE,rot:=Basis.IDENTITY)->void:
	var r:=rot.x*size.x*.5
	var u:=rot.y*size.y*.5
	var v:=rot.z*size.z*.5
	for s:float in [-1.,1.]:
		var f:=at+v*s
		quad(f-r-u,f+r-u,f+r+u,f-r+u,v*s,mat,tone)
		f=at+r*s
		quad(f-v-u,f+v-u,f+v+u,f-v+u,r*s,mat,tone)
		f=at+u*s
		quad(f-r-v,f+r-v,f+r+v,f-r+v,u*s,mat,tone)

func link(a:Vector3,b:Vector3,diameter:float,mat:int,tone:=Color.WHITE,depth:=0.)->void:
	var d:=b-a
	if d.length_squared()<.000001:return
	var axis:=d.normalized()
	var x:=axis.cross(Vector3.UP if absf(axis.y)<.98 else Vector3.FORWARD).normalized()
	block((a+b)*.5,Vector3(diameter,depth if depth>0. else diameter,d.length()+.002),
		mat,tone,Basis(x,axis.cross(x),axis))

func oval(at:Vector3,r:Vector3,mat:int,tone:Color,segments:=10)->void:
	for i in segments:
		var a:=TAU*i/segments
		var b:=TAU*(i+1)/segments
		var v:=Vector3(cos(a),0,sin(a))
		var w:=Vector3(cos(b),0,sin(b))
		for j in 5:
			var u:=(j/5.-.5)*3.
			var t:=u+.6
			var p:=at+Vector3.UP*r.y*sin(u)
			var q:=at+Vector3.UP*r.y*sin(t)
			quad(p+v*r*cos(u),p+w*r*cos(u),q+w*r*cos(t),q+v*r*cos(t),
				v+w+Vector3.UP*2.*sin(u+.3),mat,tone)
