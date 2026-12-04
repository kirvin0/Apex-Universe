extends SceneTree
const Assets = preload("res://assets/native_assets.gd")
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("_run")
func check(ok: bool,msg:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var a:=Node3D.new()
	var b:=Node3D.new()
	root.add_child(a)
	root.add_child(b)
	Assets.static_venue_cache.clear()
	var start:=Time.get_ticks_usec()
	var original:=Assets.attach_track_instances(a,"port-aurora")
	var cold:=(Time.get_ticks_usec()-start)/1000.0
	start=Time.get_ticks_usec()
	var repeated:=Assets.attach_track_instances(b,"port-aurora")
	var warm:=(Time.get_ticks_usec()-start)/1000.0
	check(original.get_child_count()>20 and original.get_child_count()==repeated.get_child_count(),"Recreated venue retains every static render batch")
	check(Assets.static_venue_cache.size()==1,"Repeated runs reuse a bounded cache record")
	var matching:=true
	for i in original.get_child_count():
		var one:=original.get_child(i) as MultiMeshInstance3D
		var two:=repeated.get_child(i) as MultiMeshInstance3D
		matching=matching and one!=two and one.name==two.name and one.multimesh==two.multimesh and two.cast_shadow==one.cast_shadow and one.visibility_range_end==two.visibility_range_end
	check(matching,"Geometry buffers match exactly, with independent scene nodes and render state")
	var first:=original.get_child(0) as MultiMeshInstance3D
	var second:=repeated.get_child(0) as MultiMeshInstance3D
	if first and second:
		first.material_override=StandardMaterial3D.new()
		first.hide()
		check(second.visible and not second.material_override,"A per-race material or visibility edit does not touch the next instance")
	var custom:=Assets.attach_track_instances(b,"port-aurora",null,{"batches":[]})
	check(custom.get_child_count()==0 and Assets.static_venue_cache.size()==1,"Custom data bypasses the static stock cache")
	a.free()
	b.free()
	Assets.static_venue_cache.clear()
	print("STATIC VENUE CACHE: ",checks," checks, ",failures," failures. Port stock batches cold/warm ms: ",cold," / ",warm)
	quit(1 if failures>0 else 0)
