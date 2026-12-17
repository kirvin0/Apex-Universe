extends RefCounted

static func gain(env:Environment)->Vector2:
	if not env or env.tonemap_mode!=Environment.TONE_MAPPER_FILMIC:return Vector2(1.,0.)
	var w:=maxf(.01,env.tonemap_white)
	var white:=(w*(.88*w+.06)+.002)/(w*(.88*w+.6)+.06)-1./30.
	return Vector2(maxf(.01,env.tonemap_exposure),white)
