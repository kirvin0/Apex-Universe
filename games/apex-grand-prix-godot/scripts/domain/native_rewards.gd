class_name NativeRewards
extends RefCounted

const Tuning = preload("native_tuning.gd")
const MAX_RECEIPTS = 256
var store
var career

func _init(profile_store, career_domain) -> void:
	store = profile_store
	career = career_domain

func complete(result: Dictionary, session_kind: String = "", service = null) -> Dictionary:
	var before = capture_progress()
	if session_kind in ["practice","qualifying"] or result.get("sessionKind","") in ["practice","qualifying"]:
		return _outcome(false,{},before,before,"engineering-session")
	var identity = result.get("session_id")
	if not (identity is String or identity is int or identity is float): return _outcome(false,{},before,before,"missing-session-id")
	if identity is float and not is_finite(identity): return _outcome(false,{},before,before,"invalid-session-id")
	var id = str(identity).strip_edges()
	if id.is_empty() or id.length() > 128: return _outcome(false,{},before,before,"invalid-session-id")
	var receipts = store.data.get("native",{}).get("receipts",[])
	if id in receipts: return _outcome(false,{},before,before,"already-recorded")
	if career.normalize_result(result).is_empty(): return _outcome(false,{},before,before,"invalid-result")
	var reward = {}
	var accepted = store.transact(func():
		var paid: Dictionary = career.record_race(result)
		if paid.is_empty(): return false
		if service and service.committed and service.tank and service.knocks==0:
			service.tank.settle(store.data,result,paid)
		reward.merge(paid,true)
		if not store.data.has("native"): store.data.native = {"receipts":[]}
		if not store.data.native.has("receipts"): store.data.native.receipts = []
		store.data.native.receipts.append(id)
		if store.data.native.receipts.size() > MAX_RECEIPTS: store.data.native.receipts.pop_front()
		return true)
	if not accepted:
		if service and service.tank:
			service.tank.bonus=0
			service.tank.qualified=false
		return _outcome(false,{},before,capture_progress(),"save-failed")
	return _outcome(true,reward,before,capture_progress(),"")

func capture_progress() -> Dictionary:
	var profile = store.data
	var leagues = {}
	for league in career.catalog.career.LEAGUES:
		var progress: Dictionary = career.promotion_progress(league.id)
		var objectives := {}
		for goal: Dictionary in progress.objectives:
			objectives[goal.key] = goal.current
		leagues[league.id] = {"objectives":objectives,"id":league.id,"name":league.name,"points":progress.points,"goal":progress.league.promotionPoints,"podiums":progress.podiums,"podiumGoal":progress.league.promotionPodiums,"trialWon":progress.trialWon,"seasonComplete":progress.seasonComplete}
	return {"xp":int(profile.xp),"credits":int(profile.credits),"leagueId":profile.leagueProgress.unlockedLeague,"leagues":leagues}

static func _outcome(okay: bool, reward: Dictionary, before: Dictionary, after: Dictionary, reason: String) -> Dictionary:
	return {"ok":okay,"reward":reward,"before":before,"after":after,"reason":reason}
