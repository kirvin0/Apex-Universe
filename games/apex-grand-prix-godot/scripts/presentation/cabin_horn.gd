extends RefCounted

static func horn_sample() -> AudioStreamWAV:
	var rate:=22050
	var frames:=int(rate*.41)
	var pcm:=PackedByteArray()
	pcm.resize(frames*2)
	for i in frames:
		var t:=float(i)/rate
		var sample:=0.0
		for pitch in [398.0,503.0]:
			var phase: float=TAU*pitch*(t-.0007*(1.0-exp(-45.0*t)))
			sample+=sin(phase)+.42*sin(2*phase)+.25*sin(3*phase)+.11*sin(5*phase)
		var envelope:=minf(t/.012,1)*exp(-maxf(t-.29,0)*45)
		pcm.encode_s16(i*2,roundi(8100*sample*envelope))
	var clip:=AudioStreamWAV.new()
	clip.mix_rate=rate
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.data=pcm
	return clip
