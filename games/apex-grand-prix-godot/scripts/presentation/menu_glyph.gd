extends Control
## Thin, scalable line icons in the same 24-unit space as the menu text.
var symbol: String
var ink: Color

func _path(points: Array) -> void:
	var line := PackedVector2Array()
	for i in range(0,points.size(),2):
		line.append(Vector2(points[i],points[i+1]))
	draw_polyline(line,ink,1.8,true)

func _ring(x: float, y: float, radius: float) -> void:
	draw_arc(Vector2(x,y),radius,0,TAU,32,ink,1.8,true)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0.0,size/24.0)
	match symbol:
		"search":
			draw_arc(Vector2(10,10),7,0,TAU,32,ink,1.8,true)
			_path([15,15,21,21])
		"valley":
			_path([2,19,10,5,14,12,17,8,23,19,2,19])
			_path([7,10,10,12,12,10])
		"map":
			_path([2,5,9,2,15,5,22,2,22,19,15,22,9,19,2,22,2,5])
			_path([9,2,9,19])
			_path([15,5,15,22])
		"locator":
			_ring(12,12,8)
			_ring(12,12,2)
			for i in 4:
				var n:=Vector2.UP.rotated(i*PI*.5)
				draw_line(Vector2(12,12)+n*7.,Vector2(12,12)+n*12.,ink,1.8,true)
		"drop":
			_path([4.9,10.6,12,1,19.1,10.6])
			draw_arc(Vector2(12,14),7.9,-.47,PI+.47,24,ink,1.8,true)
			draw_arc(Vector2(12,14),4.4,.15,1.3,12,ink,1.8,true)
		"tank":
			_path([2,22,15,22])
			_path([4,22,4,3,13,3,13,22])
			_path([5,10,13,10])
			_path([13,13,17,13,17,19,21,19,21,7,17,3])
			_path([18,5,18,9,21,9])
		"chevron_left": _path([15,5,8,12,15,19])
		"chevron_right": _path([9,5,16,12,9,19])
		"minus": _path([3,12,21,12])
		"menu":
			for y in [5,12,19]: _path([2,y,22,y])
		"save":
			_path([3,3,16,3,21,8,21,21,3,21,3,3])
			_path([7,3,7,9,16,9,16,3])
			_path([7,21,7,14,17,14,17,21])
		"power":
			draw_arc(Vector2(12,13),9,-.96,PI+.96,30,ink,1.9,true)
			_path([12,1,12,12])
		"refresh":
			draw_arc(Vector2(12,12),8.4,-2.7,-.28,20,ink,1.9,true)
			draw_arc(Vector2(12,12),8.4,.44,PI-.28,20,ink,1.9,true)
			_path([15,10,21,10,21,4])
			_path([9,14,3,14,3,20])
		"plus":
			_path([3,12,21,12])
			_path([12,3,12,21])
		"home":
			_path([2,10,12,2,22,10,22,21,15,21,15,14,9,14,9,21,2,21,2,10])
		"garage":
			_path([2,21,2,7,12,2,22,7,22,21])
			_path([6,21,6,10,18,10,18,21])
			for y in [14,18]: _path([6,y,18,y])
		"service":
			_path([15,3,11,4,9,8,10,11,2,19,5,22,13,14,16,15,20,13,21,9,17,11,13,7,15,3])
		"workshop","controls":
			for i in 3:
				var x := 8 if i!=1 else 16
				var y := 5+i*7
				_path([2,y,x-2,y])
				_ring(x,y,2.1)
				_path([x+2,y,22,y])
		"races":
			_path([2,22,6,3,22,3,20,15,4,15])
			for i in 3:
				for j in 4:
					if (i+j)%2==0:
						var p := Vector2(6+4*j-i*.67,3+4*i)
						draw_colored_polygon(PackedVector2Array([p,p+Vector2(4,0),p+Vector2(3.33,4),p+Vector2(-.67,4)]),ink)
		"career":
			_path([6,3,18,3,17,11,15,14,12,15,9,14,7,11,6,3])
			_path([6,5,2,5,3,10,7,12])
			_path([18,5,22,5,21,10,17,12])
			_path([12,15,12,21])
			_path([6,21,18,21])
		"champion":
			var gold := Color("e9c47d")
			var lime := Color("c6fa48")
			var gem := PackedVector2Array([Vector2(12,2),Vector2(18,9),Vector2(12,22),Vector2(6,9),Vector2(12,2)])
			draw_colored_polygon(PackedVector2Array([Vector2(12,2),Vector2(18,9),Vector2(12,22),Vector2(6,9)]),Color("27323f"))
			draw_polyline(gem,gold,1.4,true)
			draw_line(Vector2(12,3),Vector2(12,21),gold,1.0,true)
			draw_line(Vector2(6.8,9),Vector2(12,13.2),gold,1.0,true)
			draw_line(Vector2(17.2,9),Vector2(12,13.2),gold,1.0,true)
			draw_colored_polygon(PackedVector2Array([Vector2(6.5,8),Vector2(2.4,6.6),Vector2(1,9.7),Vector2(6.8,12),Vector2(8.7,10.8)]),gold)
			draw_colored_polygon(PackedVector2Array([Vector2(17.5,8),Vector2(21.6,6.6),Vector2(23,9.7),Vector2(17.2,12),Vector2(15.3,10.8)]),gold)
			draw_colored_polygon(PackedVector2Array([Vector2(2.3,13),Vector2(7.5,12),Vector2(9,14.4),Vector2(4.2,17)]),lime)
			draw_colored_polygon(PackedVector2Array([Vector2(21.7,13),Vector2(16.5,12),Vector2(15,14.4),Vector2(19.8,17)]),lime)
		"settings":
			_ring(12,12,3.3)
			var line := PackedVector2Array()
			for i in 8:
				for point in [Vector2(8,-2.5),Vector2(10.7,-1.7),Vector2(10.7,1.7),Vector2(8,2.5)]:
					line.append(Vector2(12,12)+point.rotated(i*TAU/8))
			line.append(line[0])
			draw_polyline(line,ink,1.55,true)
		"induction":
			_ring(10,12,8)
			_ring(10,12,3.5)
			_path([9,4,22,4,22,10,18,10])
		"internals":
			_path([2,8,7,2,15,9,10,15,2,8])
			_path([5,10,10,5])
			_path([12,12,17,17])
			_ring(19,19,3)
		"cooling":
			_ring(12,12,2.4)
			for i in 4:
				draw_arc(Vector2(12,12)+Vector2(4,0).rotated(i*PI*.5),5,i*PI*.5-PI*.5,i*PI*.5+PI*.5,12,ink,2,true)
		"transmission":
			_ring(8,16,5.5)
			_ring(16,8,5.5)
			_ring(8,16,1.5)
			_ring(16,8,1.5)
		"clutch","tyres":
			_ring(12,12,10)
			_ring(12,12,6)
			for i in 6:
				var p := Vector2(9,0).rotated(i*TAU/6)
				draw_line(Vector2(12,12)+p,Vector2(12,12)+p*.65,ink,2,true)
		"aero":
			_path([2,13,9,6,22,6,20,10,2,13])
			_path([11,12,9,19,16,19,17,11])
		"engine":
			_path([4,8,7,8,9,5,16,5,18,9,21,9,21,18,12,18,9,15,4,15,4,8])
			_path([1,7,1,16])
			_path([8,2,16,2])
			_path([12,2,12,5])
		"gearing":
			for x in [4,12,20]:
				_ring(x,5,2.15)
				_path([x,7,x,12,x,17])
				_ring(x,19,2.15)
			_path([4,12,20,12])
		"suspension":
			_path([12,1,12,5,5,7,19,10,5,13,19,16,12,19,12,23])
			_path([5,4,19,4])
			_path([5,20,19,20])
		"chassis":
			for x in [5,19]:
				for y in [6,18]: _path([x-2,y-3,x+2,y-3,x+2,y+3,x-2,y+3,x-2,y-3])
			for y in [6,18]: _path([7,y,17,y])
			_path([12,6,12,18])
		"brakes":
			_ring(12,12,9.5)
			_ring(12,12,3.5)
			draw_arc(Vector2(12,12),9.2,-1.32,.26,16,ink,4.6,true)
			for i in 6: draw_circle(Vector2(12,12)+Vector2(6.7,0).rotated(i*.64+.56),1,ink)
		"vehicle":
			_path([2,16,2,11,5,10,9,6,16,6,20,11,22,12,22,16,19,16])
			_path([8,16,14,16])
			_path([5,10,19,10])
			_ring(5.5,16,2.5)
			_ring(16.7,16,2.5)
		"graphics":
			_path([2,3,22,3,22,17,2,17,2,3])
			_path([12,17,12,21])
			_path([7,21,17,21])
		"audio":
			_path([2,9,6,9,12,4,12,20,6,15,2,15,2,9])
			for r in [5,9]: draw_arc(Vector2(12,12),r,-.95,.95,18,ink,1.8,true)
		"hud":
			draw_arc(Vector2(12,14),10,-PI,0,24,ink,2,true)
			_ring(12,14,2)
			_path([13,13,17,8])
			_path([3,18,21,18])
		"check": _path([3,12,9,18,21,5])
		"arrow":
			_path([2,12,21,12])
			_path([13,4,21,12,13,20])
		"friends":
			_ring(9,8,4)
			draw_arc(Vector2(9,21),7,-PI,0,24,ink,1.8,true)
			draw_arc(Vector2(15,8),4,-1.45,1.38,14,ink,1.8,true)
			draw_arc(Vector2(15,21),7,-1.3,0,14,ink,1.8,true)
