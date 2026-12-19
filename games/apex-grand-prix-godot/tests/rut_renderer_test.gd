extends SceneTree
## Run under the Forward+ Vulkan and D3D12 drivers. This test is intentionally
## excluded from the shipping game. It reads back both images between passes.
const Tile=preload("res://scripts/roam/rut_atlas_rd.gd")
const Ruts=preload("res://scripts/roam/ruts.gd")

func _initialize():
	call_deferred("_start")

func stop(reason):
	push_error("RD atlas check failed: "+str(reason))
	quit(4)

func _start():
	if not RenderingServer.get_rendering_device() or RenderingServer.get_current_rendering_method()!="forward_plus":
		print("SKIPPED. Run under a graphical Forward+ driver.")
		quit(0)
		return
	var label=RenderingServer.get_current_rendering_driver_name()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--expect=") and arg.trim_prefix("--expect=")!=label:
			stop("Driver changed unexpectedly to "+label)
			return
	var pre=Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	for cycle in 3:
		var device=Tile.new()
		device.prepare(true)
		for frame in 100:
			if not device.failure.is_empty() or device.ready:break
			await process_frame
		if not device.ready:
			device.close()
			stop("No device "+device.failure)
			return
		var rng=RandomNumberGenerator.new()
		rng.seed=210384
		var errors=0
		var maxheight=0.
		var maxink=0.
		for phase in [1,5,21,128,256,2]:
			var pages=[]
			var now=4321.125
			for ii in phase:
				var p=Ruts.Page.new()
				p.a.resize(Ruts.FIELDS*1024)
				for m in range(0,1024,23):
					var base=Ruts.FIELDS*m
					p.a[base+Ruts.STAMP]=now-rng.randf()*3.
					p.a[base]=rng.randf_range(-.216,.054)
					p.a[base+Ruts.FLOW]=rng.randf_range(-.036,.084)
					for offset in [2,3,4,5,8,9,10,11]:p.a[base+offset]=rng.randf()
				var xy=Vector2i((ii%16)*32,(ii/16)*32)
				# Removal, rebind and a second publication before drawing.
				device.put(xy)
				device.put(xy,p)
				device.put(xy,p)
				pages.append(p)
			if device.pending.size()!=phase:errors+=1
			var written=device.publish(now)
			if written!=Tile.HEAD+phase*Tile.PAGE or device.publish(now)!=0:errors+=1
			await RenderingServer.frame_post_draw
			# Test-only readback. Never called by the game.
			var output=device.relief.get_image()
			var ink=device.tread.get_image()
			if not output or not ink:
				device.close()
				stop("empty texture")
				return
			for j in phase:
				var a=pages[j].a
				for m in range(0,1024,23):
					var x=(j%16)*32+m%32
					var y=(j/16)*32+m/32
					var off=m*Ruts.FIELDS
					var bed=output.get_pixel(x,y)
					var press=ink.get_pixel(x,y)
					var want=Color(Ruts.relief(a,off,now),a[off+2],a[off+3],minf(1.,a[off+4]+a[off+5]*.35))
					var expected=Color(a[off+8],a[off+9],a[off+10],a[off+11])
					for comp in 4:
						if comp==0:maxheight=maxf(maxheight,absf(want[comp]-bed[comp]))
						maxink=maxf(maxink,absf(expected[comp]-press[comp]))
						if absf(want[comp]-bed[comp])>.0006 or absf(expected[comp]-press[comp])>.0021:errors+=1
			device.put(Vector2i.ZERO)
			device.publish(now)
			await RenderingServer.frame_post_draw
			if device.relief.get_image().get_pixel(0,0)!=Color(0,0,0,0) or device.tread.get_image().get_pixel(0,0)!=Color(0,0,0,0):errors+=1
		device.close()
		device.close()
		for fr in 6:await process_frame
		print("CHECK atlas cycle ",cycle," errors ",errors," height ",maxheight," print ",maxink," bytes ",device.bytes_sent," memdiff ",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)-pre)
		if errors>0:
			stop("values")
			return
	print("DONE ",label)
	quit()
