extends RefCounted
## One price book for the atlas, the pumps and delivery. A slot is a UTC
## quarter-hour, not time spent driving. No RNG state, saves or host prices.
const INTERVAL := 15 * 60
const SITES := ["central", "alpine", "east"]
const DELIVERY_FACTOR := 2
# Three local demand curves, one hour apart. The offsets sum to zero
# across sites and never tie, even with the smaller supply fluctuations.
const DEMAND := [-13, -10, -3, 3, 10, 13, 12, 9, 3, -3, -9, -12]
static var _server_offset_ms := 0
static var _synced := false

static func sync_clock(stamp, round_trip_ms := 0.) -> void:
	# Only called for relay control frames. Never consume a peer's clock.
	if not (stamp is int or stamp is float) or not is_finite(stamp): return
	if stamp < 1704067200000 or stamp >= 4102444800000 or round_trip_ms > 2000.: return
	_server_offset_ms = int(stamp) + roundi(maxf(0., round_trip_ms) * .5) - Time.get_ticks_msec()
	_synced = true

static func now() -> int:
	if _synced: return floori((_server_offset_ms + Time.get_ticks_msec()) * .001)
	return floori(Time.get_unix_time_from_system())

static func slot(seconds := now()) -> int:
	return floori(float(seconds) / INTERVAL)

static func _pressure(period: int, stream: int, width: int) -> int:
	# Stable integer mixing, with independent streams for regional and local supply.
	var x := (period * 48271 + stream * 104729) % 2147483647
	x = (x ^ (x >> 13)) * 16807 % 2147483647
	return ((x ^ (x >> 9)) % (width * 2 + 1)) - width

static func _supply(tick: int, stream: int, width: int, steps: int) -> int:
	var period := floori(float(tick) / steps)
	return roundi(lerpf(_pressure(period, stream, width), _pressure(period + 1, stream, width), float(tick % steps) / steps))

static func cents(rate: int, site: String, tick: int) -> int:
	var i := SITES.find(site)
	assert(i >= 0)
	var local: int = DEMAND[(tick + i * 4) % DEMAND.size()]
	var index := 100 + local + _supply(tick, 0, 5, 4) + _supply(tick, i + 1, 2, 2)
	return rate * index

static func average_cents(rate: int, tick: int) -> int:
	var total := 0
	for site in SITES: total += cents(rate, site, tick)
	return roundi(float(total) / SITES.size())

static func cheapest(rate: int, tick: int) -> String:
	var best := ""
	var low := 2147483647
	for site in SITES:
		var price := cents(rate, site, tick)
		if price < low:
			best = site
			low = price
	return best

static func display(price: int, unit: String) -> String:
	return ("%.2f" % (price * .01)).replace(".", ",") + " CR/" + unit
