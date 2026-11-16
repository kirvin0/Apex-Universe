class_name NativeAudioBed
extends RefCounted

const RATE := 22050.0
var output := PackedVector2Array()
var gains := PackedFloat32Array([0,0,0,0,0,0])
var frequencies := PackedFloat32Array([200,400,800,1200,2200,80])
var phases := PackedFloat64Array([0,1731,5732,8723,11991,0])
var filtered := PackedFloat64Array([0,0,0,0,0,0])
var noise := PackedFloat32Array()
var kind := "road"
var scrub := PackedFloat32Array()
var slide := PackedFloat32Array()
var scrub_rate := 48000.0
var slide_rate := 48000.0
var tyre_phases := PackedFloat64Array([0,0])
var tyre_rates := PackedFloat32Array([1,1])
var tyre_gains := PackedFloat32Array([0,0])
var mono := false
var coefficients := PackedFloat64Array([0,0,0,0,0,0])
var tyre_smooth := PackedFloat64Array([0,0])

func _init(bed_kind: String = "road",shared_noise: PackedFloat32Array = PackedFloat32Array()) -> void:
	kind=bed_kind
	noise=shared_noise
	output.resize(256)

func render_block() -> PackedVector2Array:
	for c in range(6): coefficients[c]=1.0-exp(-TAU*minf(9000.0,frequencies[c])/RATE)
	for i in range(256):
		var value := 0.0
		for c in range(6):
			if gains[c]<=0.00001: continue
			var sample := 0.0
			if kind=="gearbox":
				sample=sin(phases[c])
				phases[c]=fmod(phases[c]+TAU*frequencies[c]/RATE,TAU)
			else:
				sample=noise[int(phases[c])%noise.size()]
				phases[c]=fmod(phases[c]+1.0,noise.size())
			filtered[c]+=(sample-filtered[c])*coefficients[c]
			value+=filtered[c]*gains[c]
		var front := 0.0
		var rear := 0.0
		for axle in range(2): tyre_smooth[axle]+=(tyre_gains[axle]-tyre_smooth[axle])*(0.001295 if tyre_gains[axle]>tyre_smooth[axle] else 0.000432)
		if tyre_smooth[0]>0.00001 and not scrub.is_empty():
			front=scrub[int(tyre_phases[0])]*tyre_smooth[0]
			tyre_phases[0]+=tyre_rates[0]*scrub_rate/RATE
			if tyre_phases[0]>=scrub.size(): tyre_phases[0]=int(scrub_rate*0.075)+fmod(tyre_phases[0]-int(scrub_rate*0.075),scrub.size()-int(scrub_rate*0.075))
		if tyre_smooth[1]>0.00001 and not slide.is_empty():
			rear=slide[int(tyre_phases[1])]*tyre_smooth[1]
			tyre_phases[1]+=tyre_rates[1]*slide_rate/RATE
			if tyre_phases[1]>=slide.size(): tyre_phases[1]=int(slide_rate*0.075)+fmod(tyre_phases[1]-int(slide_rate*0.075),slide.size()-int(slide_rate*0.075))
		var left := clampf(value+front*0.75+rear*0.66,-0.95,0.95)
		var right := clampf(value+front*0.66+rear*0.75,-0.95,0.95)
		if mono: left=(left+right)*0.5; right=left
		output[i]=Vector2(left,right)
	return output
