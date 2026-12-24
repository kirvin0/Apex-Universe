extends RefCounted
## Common per-driver budget for the cockpit and coachbuilt glass.
## Never accumulate a backlog of frames while a mirror is out of sight.
const HORIZONTAL_CENTER := 40.0
const HORIZONTAL_SIDE := 48.0
var average := 1./60.
var spare := false
var warm := 0.
var cursor := 0

static func dimensions(level:String, center:bool, aspect:float) -> Vector2i:
	var width:=384 if center else 256
	match level:
		"low":width=256 if center else 192
		"high":width=576 if center else 384
		"cinematic":width=768 if center else 512
	return Vector2i(width,maxi(8,roundi(width/maxf(aspect,.1))))

static func in_view(face:MeshInstance3D, planes:Array) -> bool:
	if not is_instance_valid(face) or not face.mesh or not face.is_visible_in_tree():return false
	var bounds:=face.mesh.get_aabb()
	var pose:=face.global_transform
	var center:=pose*bounds.get_center()
	var half:=bounds.size*.5
	for plane:Plane in planes:
		var extent:=absf(plane.normal.dot(pose.basis.x))*half.x+absf(plane.normal.dot(pose.basis.y))*half.y+absf(plane.normal.dot(pose.basis.z))*half.z
		if plane.distance_to(center)>extent+.002:return false
	return true

func reset() -> void:
	average=1./60.
	warm=0.
	spare=false
	cursor=0

func schedule(entries:Array, eye:Camera3D, dt:float, tier:String, mode:String) -> void:
	if entries.is_empty():return
	# Don't react to one late frame or the first shader compilation. Hysteresis
	# avoids toggling the second pass at each crossing of the frame budget.
	var step:=clampf(dt,0.,.1)
	if step>0.:
		average=lerpf(average,step,1.-exp(-step*3.))
		if average>.021:
			spare=false
			warm=0.
		elif average<.0178:
			warm+=step
			if warm>.35:spare=true
	var fast:=tier in ["high","cinematic"]
	var limit:=2 if fast and spare and step<.032 else 1
	var hz:=60. if fast else (24. if tier=="low" else 30.)
	var period:=1./hz
	var planes:Array=eye.get_frustum() if is_instance_valid(eye) and eye.is_inside_tree() else []
	for e:Dictionary in entries:
		e.due=false
		if e.viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED:
			e.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		if mode=="off" or not in_view(e.face,planes):
			e.visible=false
			e.clock=0.
			continue
		e.age=float(e.get("age",0.))+step if e.visible else period*3.
		e.clock=minf(e.clock+step,period*2.) if e.visible else period
		e.visible=true
	# Oldest eligible view first. Centre priority affects ties and cadence,
	# but an overdue side still wins. Never draw the same texture twice.
	for pass_id in limit:
		var best:=-1
		var score:=-1.
		for i in entries.size():
			var idx:=(cursor+i)%entries.size()
			var e:Dictionary=entries[idx]
			if not e.visible or e.due or e.clock+.000001<period:continue
			var weight:=2.05 if mode=="focus" and e.role=="mirror_center" else 1.
			var priority:float=e.age*weight
			if priority>score:
				best=idx
				score=priority
		if best<0:break
		var selected:Dictionary=entries[best]
		selected.due=true
		selected.clock=clampf(selected.clock-period,0.,period)
		selected.age=0.
		cursor=(best+1)%entries.size()
		if selected.viewport.size!=selected.target_size:break

static func submit(e:Dictionary) -> void:
	if e.viewport.size!=e.target_size:e.viewport.size=e.target_size
	e.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	e.render_requests+=1
