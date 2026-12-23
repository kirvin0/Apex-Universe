extends RefCounted

const TORQUE = [[1000.,101.],[1500.,113.],[3000.,152.],[4500.,187.],[5500.,223.],[6800.,265.],[7500.,261.],[8250.,253.5],[8800.,229.],[9000.,211.]]
static func torque(rpm:float)->float:
	for i in range(1,TORQUE.size()):
		var low=TORQUE[i-1]
		var high=TORQUE[i]
		if rpm<=high[0]:
			return lerpf(low[1],high[1],clampf(inverse_lerp(low[0],high[0],rpm),0.,1.))
	return 211.

static func rack(front:float,prev:float,kph:float,phase:float,dt:float)->float:
	var goal=clampf(front*.1*clampf(phase,-2.,2.)/(1.+pow(kph/105.,2.)),-deg_to_rad(2.5),deg_to_rad(2.5))
	return move_toward(prev,lerpf(prev,goal,1.-exp(-dt/.10)),deg_to_rad(12.)*dt)

static func build()->Dictionary:
	var ratios=[3.85,2.37,1.77,1.40,1.19,1.03]
	var m={"drive":"RWD","gears":6,"rotors":3,"redline":9000.,"idle":1000.,"ratios":ratios,"radius":.356,"finalDrive":4.86,"final":4.86,"electric":false,"turbo":false,"wing":false,"mass":1260.,"classId":"club","efficiency":.9,"peakTorque":265.,"ecu":1.,"shiftRpm":8520.,"drag":.82,"rolling":149.,"effects":{"power":1.,"efficiency":1.,"mass":1.,"drag":1.,"cooling":1.,"fanCooling":1.,"gearCooling":1.,"clutchCooling":1.,"damperCooling":1.,"brakeCooling":1.,"shiftTime":.16,"damperSupport":1.,"heat":1.04}}
	var v={"ecu":1.,"tc":.75,"coolingDuct":64.,"fanDuty":70.,"powerLock":32.,"coastLock":17.,"frontSplit":0.,"brakeBias":54.,"brakeForce":100.,"wing":0.,"wingTravel":0.,"aeroBalance":43.,"regen":0.,"pedalMap":100.,"rearPhase":0.,"shiftRpm":8520.,"finalDrive":m.final,
		"rideF":101.,"rideR":109.,"springF":66.,"springR":78.,"arbF":26.,"arbR":21.,"bumpF":3.9,"bumpR":4.2,"reboundF":5.7,"reboundR":6.2,"camberF":-1.6,"camberR":-1.4,"toeF":0.,"toeR":.1,"pressureF":28.,"pressureR":28.}
	for i in 6:v["gear%d"%(i+1)]=ratios[i]
	return {"id":"traccia","name":"Traccia","klass":"Club","color":0x093c32,"accent":0xcc834b,
		"cockpit":{"eye":{"x":.293,"y":1.005,"z":-.442}},"body":{"L":4.02,"W":1.85,"H":.54,"wheelR":m.radius,"track":1.584,"tyreWidth":.235,"roof":"coupe","spoiler":false},
		"phys":{"top":61.1111,"base":11.8,"grip":6.05,"down":.000068,"brake":12.8,"steer":41.,"wb":2.56,"mass":1260./1180.,"drift":.57,"offroad":.38},
		"powertrain":m,"forecast":{"mass":1260.,"powerKw":219.,"topKmh":220.},"engineering":{"thermal":{"heatFactor":1.08}},
		"schema":[],"setup":{"version":1,"installed":{},"carId":"traccia","compound":"sport","values":v,"components":{}}}
