extends RefCounted
## Cartesian (X,Z) surface samples. The same identifiers are used in the map
## splat, physics, the sound mixer and the particle renderer. SI except where
## noted. These are game calibration values for road tyres, not soil lab data.
enum { ROAD, WET, CONCRETE, GRAVEL, DIRT, LOAM, GRASS, DEW, BEACH, SAND, MUD, BOG, WATER }
const NAME := ["Асфальт","Мокрый асфальт","Бетон","Гравий","Сухая земля","Сырой грунт",
	"Трава","Мокрая трава","Плотный песок","Рыхлый песок","Жидкая грязь","Топь","Мелководье"]
# longitudinal and transverse rubber friction, rolling coefficient, moisture,
# bulk density kg/m³, mobile layer in metres.
const SURFACE := [
	[1.000, 1.00, .000, .01, 2350, .000],
	[ .738, .705, .006, .86, 2350, .000],
	[ .938, .952, .003, .05, 2450, .000],
	[ .615, .536, .021, .11, 1890, .039],
	[ .663, .614, .014, .12, 1770, .044],
	[ .517, .455, .026, .57, 1580, .116],
	[ .483, .357, .035, .29, 1510, .056],
	[ .326, .239, .040, .73, 1420, .095],
	[ .574, .499, .026, .44, 1780, .085],
	[ .514, .426, .041, .08, 1390, .340],
	[ .369, .318, .047, .81, 1370, .190],
	[ .282, .204, .060, .96, 1220, .410],
	[ .445, .386, .032, .97, 1630, .117]
]
# Pressure law p[kPa] = (kc / width + kphi) * sinkage^n. Cohesion
# in kPa, tan(internal friction), Janosi length K in m, repose flow.
const SOIL := [
	[], [], [],
	[ 95., 7600., 1.01, 4.5, .82, .016, .15],
	[135., 5810.,  .92, 9.0, .75, .018, .10],
	[ 46., 2220., 1.04, 6.1, .53, .026, .19],
	[ 88., 4420.,  .98, 9.0, .59, .021, .08],
	[ 52., 2870., 1.01, 7.3, .36, .022, .14],
	[ 25., 3150., 1.06, 3.2, .70, .023, .34],
	[  5., 1210., 1.12,  .8, .61, .032, .94],
	[ 18.,  935., 1.05, 5.2, .31, .038, .24],
	[  9.,  410.,  .97, 2.5, .21, .051, .19],
	[ 21., 1930., 1.04, 3.7, .49, .028, .32]
]

# Survey and berm queries only consume these two scalar depths. Keep the
# heightfield blend, bridge selection and precision identical to a tyre.
class BedSample extends Patch:
	func material(a: int, b: int, w: float, _moisture: float, layer: float, water_depth: float) -> void:
		water = maxf(0,water_depth)
		depth = lerpf(SURFACE[a][5],SURFACE[b][5],w)*layer

class Patch:
	var at := Vector2.ZERO
	var height := 0.0
	var normal := Vector3.UP
	var primary := ROAD
	var secondary := ROAD
	var mix := 0.0
	var ground := ROAD
	var kind := ROAD
	var water := 0.0
	var datum := 0.0 # unloaded top of the original substrate
	var base_water := 0.0
	var saturated := 0.0
	var foundation := 0.0
	var flow := Vector2.ZERO
	var suspended := 0.0
	var coverage := 0.0
	var lateral_wet := 0.0
	var crust := 0.0
	var wet := 0.0
	var density := 0.0
	var depth := 0.0
	var grip := Vector2.ONE
	var rolling := 0.0
	var yielding := 0.0
	var sand := 0.0
	var clay := 0.0
	var kc := 0.0
	var kphi := 0.0
	var exponent := 1.0
	var cohesion := 0.0
	var friction := 0.0
	var janosi := .02
	var slump := 0.0
	# Local wheel track state, bilinearly interpolated from the deformation grid.
	var dh := 0.0
	var rut := 0.0
	var packed := 0.0
	var churn := 0.0
	var displacement := 0.0
	var pore_water := 0.0

	func material(a: int, b: int, w: float, moisture: float, layer: float, water_depth: float) -> void:
		primary = a
		secondary = b
		mix = w
		ground = a if w<.5 else b
		water = maxf(0,water_depth)
		base_water = water
		flow = Vector2.ZERO
		suspended = 0.
		coverage = smoothstep(.0005,.007,water)
		lateral_wet = 0.
		crust = 0.
		kind = WATER if water>.012 else ground
		var m: Array = SURFACE[a]
		var n: Array = SURFACE[b]
		var flooded := smoothstep(.001,.036,water)
		saturated = clampf(lerpf(m[3],n[3],w)+moisture,0,1)
		wet = minf(1.,saturated+flooded*.44)
		density = lerpf(m[4],n[4],w)
		depth = lerpf(m[5],n[5],w)*layer
		grip = Vector2(lerpf(m[0],n[0],w),lerpf(m[1],n[1],w))*(1.0-.17*flooded)
		rolling = lerpf(m[2],n[2],w)
		yielding = lerpf(float(a>=GRAVEL),float(b>=GRAVEL),w)
		sand = lerpf(float(a==SAND or a==BEACH),float(b==SAND or b==BEACH),w)
		clay = lerpf(float(a==MUD or a==BOG),float(b==MUD or b==BOG),w)
		if depth<=.0001: return
		# At the edge of a road its stone foundation reduces the available
		# deformable layer, not the strength of the adjacent loose material.
		var l: Array=SOIL[a if a>=GRAVEL else b]
		var r: Array=SOIL[b if b>=GRAVEL else a]
		kc = lerpf(l[0],r[0],w)
		kphi = lerpf(l[1],r[1],w)
		exponent = lerpf(l[2],r[2],w)
		cohesion = lerpf(l[3],r[3],w)
		friction = lerpf(l[4],r[4],w)
		janosi = lerpf(l[5],r[5],w)
		slump = lerpf(l[6],r[6],w)
		# A dry skin carries pressure until it is sheared. Water sitting
		# on the ground is not additional mass in the soft layer.
		crust = maxf(clay,float(ground==LOAM))*(1.-smoothstep(.48,.84,saturated))*(1.-flooded)
		kphi *= 1.+.32*crust
		slump = clampf(slump*(1.-.44*sand*saturated+.44*clay*flooded),.04,1.)
