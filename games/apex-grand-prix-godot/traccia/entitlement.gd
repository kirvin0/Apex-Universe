extends Node
## Session-only access. No pilot secret, grant or ownership flag is saved in a car or career.
signal changed
const ENDPOINT="https://moterrain.ru/pilot/v1/account"
var app
var seat:=0
var nonce:=""
var ticket:=""
var _identity:=""
var _expires:=0
var _refresh:=0
var _http:HTTPRequest
var _wait:=0.

func setup(owner):
	app=owner
	switch_pilot()

func _credential()->String:
	var id:String=app.accounts.state.active
	if app.pilot_cloud.expired.has(id):return ""
	return app.pilot_cloud.links.get(id,{}).get("key","")

func _current()->String:
	var token:=_credential()
	return "" if token.is_empty() else (str(app.accounts.state.active)+"#"+token).sha256_text()

func available()->bool:
	return seat in [1,2] and not ticket.is_empty() and Time.get_ticks_msec()<_expires and _identity==_current()

func _clear():
	var active=seat!=0
	seat=0
	ticket=""
	_expires=0
	if active:changed.emit()

func switch_pilot():
	if _http:
		_http.cancel_request()
		_http.queue_free()
		_http=null
	_clear()
	_identity=_current()
	nonce=Crypto.new().generate_random_bytes(24).hex_encode()
	_refresh=0
	_wait=0.

func _process(dt):
	_wait-=dt
	if _wait>0 or not app:return
	_wait=.6
	if _current()!=_identity:switch_pilot()
	var now:=Time.get_ticks_msec()
	if seat and now>=_expires:_clear()
	if _identity.is_empty() or _http or now<_refresh:return
	_refresh=now+20000
	_http=HTTPRequest.new()
	add_child(_http)
	_http.use_threads=true
	_http.timeout=10
	_http.max_redirects=0
	_http.body_size_limit=2048
	_http.request_completed.connect(_reply.bind(_identity,_http))
	var headers=PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+_credential()])
	if _http.request(ENDPOINT,headers,HTTPClient.METHOD_POST,JSON.stringify({"action":"traccia","nonce":nonce}))!=OK:
		_http.queue_free()
		_http=null

func _reply(result,status,_headers,bytes,identity,request):
	if _http!=request:return
	_http.queue_free()
	_http=null
	if identity!=_current():switch_pilot();return
	if status in [401,403,409]:_clear();return
	if result!=HTTPRequest.RESULT_SUCCESS or status!=200:return
	var data=JSON.parse_string(bytes.get_string_from_utf8())
	var now:=Time.get_ticks_msec()
	if not data is Dictionary or data.get("vehicle")!="traccia" or not (data.get("test_seat")==1 or data.get("test_seat")==2) or not data.get("pass") is String or data["pass"].length()!=77:
		_refresh=now+120000
		_clear()
		return
	var before:=seat
	seat=int(data.test_seat)
	ticket=data["pass"]
	_refresh=now+75000
	_expires=now+155000
	if seat!=before:changed.emit()
