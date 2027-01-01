extends RefCounted
## Absolute centimetre poses. A dropped update never corrupts subsequent ones.
## Every key carries the whole population and enough driver state for an election.
## Never deserialize a Variant or accept object/resource paths from a room.
const LIMIT:=180
const Driver=preload("res://scripts/roam/civil_driver.gd")
const MOTION:=37
const STATIC:=15
const SKID:=12
const MAX_BYTES:=LIMIT*(MOTION+STATIC+SKID)

static func encode(rows:Array,key:bool)->String:
	var b:=PackedByteArray()
	b.resize(rows.size()*(MOTION+SKID+(STATIC if key else 0)))
	var i:=0
	for car:Dictionary in rows:
		var pos:Vector3=car.pos
		var forward:Vector2=car.dir
		var kick:Vector2=car.get("kick",Vector2.ZERO)
		var drift:Vector2=car.get("drift",Vector2.ZERO)
		var spin:float=car.get("spin",0.)
		var omega:float=car.get("omega",0.)
		var skid:=kick.length_squared()+drift.length_squared()+spin*spin+omega*omega>.000001
		b.encode_u16(i,car.id)
		b.encode_s32(i+2,roundi(pos.x*100.))
		b.encode_s32(i+6,roundi(pos.z*100.))
		b.encode_s16(i+10,roundi(pos.y*25.))
		b.encode_s16(i+12,roundi(forward.angle()*10000.))
		b.encode_s16(i+14,roundi(car.speed*100.))
		b.encode_s8(i+16,clampi(roundi(car.accel*8.),-127,127))
		b.encode_s8(i+17,clampi(roundi(car.roll*100.),-127,127))
		b.encode_s8(i+18,clampi(roundi(car.pitch*100.),-127,127))
		b.encode_s8(i+19,clampi(roundi(car.steer*100.),-127,127))
		b[i+20]=car.lamps
		b[i+21]=roundi(clampf(car.damage,0.,1.)*255.)
		b.encode_s16(i+22,car.route)
		b.encode_s32(i+24,roundi(car.s*100.))
		b.encode_s16(i+28,clampi(roundi(car.phase*1000.),-32767,32767))
		b[i+30]=roundi(clampf(car.lateral,0.,1.)*255.)
		b[i+31]=int(car.lane)|((int(car.target)+1)<<1)|(8 if skid else 0)|(16 if car.get("abort",false) else 0)|(32 if car.get("merge",false) else 0)
		b[i+32]=clampi(ceili(car.parked*5.),0,255)
		b[i+33]=clampi(ceili(car.get("recover",0.)*20.),0,255)
		b[i+34]=clampi(ceili((car.get("cool",0.)-car.age)*10.),0,255)
		b[i+35]=clampi(ceili((car.get("wait_until",0.)-car.age)*10.),0,255)
		b[i+36]=clampi(ceili((car.get("brake_until",0.)-car.age)*20.),0,255)
		i+=MOTION
		if key:
			b[i]=car.kind
			b.encode_s32(i+1,car.seed)
			b.encode_u16(i+5,roundi(car.length*100.))
			b.encode_u16(i+7,roundi(car.width*100.))
			b.encode_u16(i+9,roundi(car.height*100.))
			b.encode_u32(i+11,roundi(car.age*1000.))
			i+=STATIC
		if skid:
			b.encode_s16(i,roundi(kick.x*100.))
			b.encode_s16(i+2,roundi(kick.y*100.))
			b.encode_s16(i+4,roundi(drift.x*100.))
			b.encode_s16(i+6,roundi(drift.y*100.))
			b.encode_s16(i+8,clampi(roundi(spin*1000.),-32767,32767))
			b.encode_s16(i+10,clampi(roundi(omega*1000.),-32767,32767))
			i+=SKID
	b.resize(i)
	# Sparse near-field updates need no compression. For larger updates
	# the high length bit distinguishes a bounded DEFLATE block from an ID.
	if i>320:
		var packed:=b.compress(FileAccess.COMPRESSION_DEFLATE)
		if not packed.is_empty() and packed.size()+2<i:
			b.resize(2)
			b.encode_u16(0,i|0x8000)
			b.append_array(packed)
	return Marshalls.raw_to_base64(b) if i else ""

static func decode(payload,key:bool,known:Dictionary,stamp:float,lengths:=PackedFloat64Array())->Dictionary:
	if not payload is String or payload.length()>MAX_BYTES*4/3 or payload.length()%4!=0:return {}
	if payload.is_empty():return {"cars":{}} if key else {}
	var b:=Marshalls.base64_to_raw(payload)
	if b.size()<2:return {}
	var head:=b.decode_u16(0)
	if head&0x8000:
		var length:=head&0x7fff
		if length<=b.size() or length>MAX_BYTES:return {}
		b=b.slice(2).decompress(length,FileAccess.COMPRESSION_DEFLATE)
		if b.size()!=length:return {}
	var rows:={}
	var i:=0
	while i<b.size():
		if i+MOTION>b.size() or rows.size()>=LIMIT:return {}
		var id:=b.decode_u16(i)
		var flags:=b[i+31]
		if id<1001 or id>1999 or rows.has(id) or flags>63 or (flags&6)==6:return {}
		var pos:=Vector3(b.decode_s32(i+2)*.01,b.decode_s16(i+10)*.04,b.decode_s32(i+6)*.01)
		if absf(pos.x)>2400. or absf(pos.z)>2400. or absf(pos.y)>1200.:return {}
		if absi(b.decode_s16(i+12))>31416 or absi(b.decode_s16(i+14))>18000 or b[i+20]>63:return {}
		var car:Dictionary
		if key:
			var j:=i+MOTION
			if j+STATIC>b.size() or b[j]>7:return {}
			car={"id":id,"kind":b[j],"seed":b.decode_s32(j+1),"length":b.decode_u16(j+5)*.01,
				"width":b.decode_u16(j+7)*.01,"height":b.decode_u16(j+9)*.01,"age":b.decode_u32(j+11)*.001}
			if car.seed<1:return {}
			var body:Array=Driver.CARS[car.kind]
			if absf(car.length-body[0])>.01 or absf(car.width-body[1])>.01 or absf(car.height-body[2])>.01:return {}
		else:
			if not known.has(id):return {}
			car=known[id].duplicate()
			car.age+=maxf(0.,stamp-car._at)
		car._at=stamp
		car.pos=pos
		car.dir=Vector2.from_angle(b.decode_s16(i+12)*.0001)
		car.speed=b.decode_s16(i+14)*.01
		car.accel=b.decode_s8(i+16)*.125
		car.roll=b.decode_s8(i+17)*.01
		car.pitch=b.decode_s8(i+18)*.01
		car.steer=b.decode_s8(i+19)*.01
		car.lamps=b[i+20]&63
		car.damage=b[i+21]/255.
		car.route=b.decode_s16(i+22)
		car.s=b.decode_s32(i+24)*.01
		car.phase=b.decode_s16(i+28)*.001
		if car.route<0 or car.route>=64 or car.s<0. or car.s>40000. or car.phase< -4. or car.phase>1.:return {}
		if not lengths.is_empty() and (car.route>=lengths.size() or car.s>lengths[car.route]+.01):return {}
		car.lateral=b[i+30]/255.
		car.lane=flags&1
		car.target=((flags>>1)&3)-1
		car.abort=bool(flags&16)
		car.merge=bool(flags&32)
		car.parked=b[i+32]*.2
		car.recover=b[i+33]*.05
		car.cool=car.age+b[i+34]*.1
		car.wait_until=car.age+b[i+35]*.1
		car.brake_until=car.age+b[i+36]*.05
		i+=MOTION+(STATIC if key else 0)
		if flags&8:
			if i+SKID>b.size():return {}
			car.kick=Vector2(b.decode_s16(i),b.decode_s16(i+2))*.01
			car.drift=Vector2(b.decode_s16(i+4),b.decode_s16(i+6))*.01
			car.spin=b.decode_s16(i+8)*.001
			car.omega=b.decode_s16(i+10)*.001
			if car.kick.length()>36.02 or car.drift.length()>6. or absf(car.spin)>1.16 or absf(car.omega)>3.61:return {}
			i+=SKID
		else:
			car.kick=Vector2.ZERO
			car.drift=Vector2.ZERO
			car.spin=0.
			car.omega=0.
		rows[id]=car
	return {"cars":rows}
