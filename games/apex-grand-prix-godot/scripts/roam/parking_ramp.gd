extends RefCounted
## Section through both vehicle ramps at P2. Distances are in metres in
## Blackstone world space. Keep the two aprons, the slab, barriers, rails
## and the height used for the two challenge gates on the same datum.
const START := 1194.
const END := 1256.
const STREET := 24.
const DECK := 30.8
const LOWER_GRADE := .102
# The lower landing runs from 1194 to 1209, the second vertical curve
# from 1218 to 1236, the crest from 1249 to 1256. A linear change of
# gradient integrates to the same rise as a step at the midpoint.
const UPPER_GRADE := (DECK-STREET-LOWER_GRADE*(1227.-1201.5))/(1252.5-1227.)

static func run(z:float,a:float,b:float)->float:
	if z<=a:return 0.
	if z>=b:return z-(a+b)*.5
	return .5*(z-a)*(z-a)/(b-a)

static func height(x:float,z:float)->float:
	# The east apron sits 31 mm higher on the old access road.
	var landing:float=(.033 if x==-1358. else .002)*(1.-smoothstep(START,1224.,z))
	return STREET+landing+LOWER_GRADE*run(z,START,1209.) \
		+(UPPER_GRADE-LOWER_GRADE)*run(z,1218.,1236.)-UPPER_GRADE*run(z,1249.,END)
