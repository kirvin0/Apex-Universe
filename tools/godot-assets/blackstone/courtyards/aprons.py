"""Airfield service yards.

The east passage reuses the clear span of JetBay 5. On the other side
of the strip, follow the gap between the two preserved trees below the
approach and the road trailer at the corner of the propeller shop.
Do not place a vehicle, a race trigger or a barrier on either link.
"""
from parts import *
import hangarettes

# Both lists are road survey coordinates, never a set of forced car poses.
WEST = [(630.,809.75), (630.,824.), (630.15,847.1), (628.2,866.), (622.24,881.56),
        (610.47,898.87), (601.24,910.88), (597.11,922.67), (597.05,935.12), (596.42,946.06),
        (596.81,957.11), (600.81,966.81), (604.12,976.81), (607.82,982.08), (614.14,985.86),
        (621.27,986.71), (638.41,983.22), (661.32,974.11), (687.86,963.17), (703.61,955.13),
        (715.36,945.76), (723.16,936.1), (739.63,911.24), (750.,894.65), (759.58,882.1),
        (772.29,874.89), (782.8,875.45), (797.53,889.13)]
EAST = [(1283.72,459.66), (1301.,466.37), (1322.47,478.39), (1346.62,492.29),
        (1362.57,498.49), (1377.89,499.46), (1390.74,496.65), (1422.6519,489.8711),
        (1443.76,485.4), (1449.336,484.45), (1452.36,485.29), (1453.71,487.79), (1454.36,492.95),
        (1455.41,500.14), (1456.33,506.39), (1457.15,509.23), (1459.81,513.28), (1463.58,517.98),
        (1465.29,522.22), (1464.81,526.93), (1462.47,530.37), (1456.62,532.27), (1443.03,533.84),
        (1421.03,536.86), (1400.74,538.48), (1386.57,538.43), (1372.22,533.18), (1360.48,525.96),
        (1334.94,513.28), (1315.44,507.36), (1299.85,504.43), (1290.18,499.47), (1280.45,486.36),
        (1277.27,474.54), (1275.27,460.54)]
# Width at the doors and at the street, by function. All of these doors
# already belong to Blackstone; a building retains its own bay and id.
THROAT={
    "AirRescue":(29.6,28.2), "Aero":(39.2,21.5),
    "Flight":(21.,8.2), "Pipeworks":(23.8,11.3), "Compressor":(10.2,6.1),
    "Radar":(13.6,6.1), "Transit":(49.,17.65), "Depot":(31.,14.65),
}

def seal(yard,f,x,z,w,d):
    # Backfill meadow on the native metre grid, using normal concrete
    # joints and wear at all ranges. No decal floor under the wheels.
    f.clear(x,z,w+.45,d+.45)
    yard.data['pave'].append(f.rect(x,z,w,d)+[2,None,0.,'infill'])

def run(yard,f,line,width):
    for start,end in zip(line,line[1:]):
        x,z=(np.array(start)+end)*.5
        dx,dz=np.subtract(end,start)
        q=f.at(x,0.,z,math.atan2(-dx,dz))
        seal(yard,q,0,0,width,math.hypot(dx,dz)+1.4)

def walkouts(yard):
    for site in PLOTS['sites']:
        if not site['id'].startswith('air-'):continue
        kind=site['type']
        apron,lane=THROAT[kind]
        a=site['yaw']
        pos=np.array([site['x'],site['y'],site['z']])
        _,depth,_=PLOTS['models'][kind]
        forecourt=pos[[0,2]]+np.array([-sin(a),cos(a)])*(.5*depth)
        edge=ROADS[site['street']]
        v=np.diff(edge,axis=0)
        t=np.clip(np.sum((forecourt-edge[:-1])*v,axis=1)/np.maximum(.001,np.sum(v*v,axis=1)),0.,1.)
        delta=edge[:-1]+v*t[:,None]-forecourt
        off=delta[np.argmin(np.sum(delta*delta,axis=1))]
        along=float(np.linalg.norm(off))
        # A future revision moving a building behind another plot must
        # re-author its exit instead of blindly extending the driveway.
        assert 15.<along<34. and off@np.array([-sin(a),cos(a)])>.998*along,site['id']
        q=Form("link",pos,yaw(a)).at(0,0,depth*.5)
        reach=min(.48*along,15.2) if kind in ('Transit','Aero','AirRescue') else 8.45
        seal(yard,q,0,.5*reach-1.,apron,reach+2.6)
        seal(yard,q,0,along*.5,lane,along+.75)

def west(yard):
    f=yard.open('aeroWest',630.,22.,872.)
    road=np.asarray(WEST)-f.o[[0,2]]
    # Avoid the existing parked aircraft and forest verge. The branch
    # outside the cargo checkpoint is also a way back onto the taxi link.
    run(yard,f,road[3:11],7.28)
    run(yard,f,road[10:16],6.98)
    run(yard,f,road[15:-1],8.12)
    # The short access to the glider room and the loading lane ahead of
    # the propeller shop meet at the trees, outside the cargo staging bay.
    run(yard,f,[(-32.8,73.2),(-49.6,77.2),(-62.,82.83),(-65.16,89.12)],7.25)
    run(yard,f,[(-13.1,14.54),(5.,24.472),(31.,25.31),(60.,21.11),(87.,26.84),(113.,43.3)],9.56)
    run(yard,f,[(5.,24.472),(-1.3,46.),(-5.41,58.8)],12.8)
    run(yard,f,[(60.,21.11),(48.1,33.81),(45.,48.42)],13.42)
    # No front slab or new spur on the unrelated road through the forest.
    # Preserve the level of the three older sheds and their stored aircraft.
    yard.fair([(628.,22.,866.),(622.24,22.,881.56),(610.47,22.052,898.87),
               (601.24,22.278,910.88),(597.11,22.543,922.67),(597.05,22.602,935.12),
               (596.42,22.564,946.06),(596.81,22.471,957.11),(600.81,22.359,966.81),
               (604.12,22.277,976.81),(607.82,22.248,982.08),(614.14,22.221,985.86),
               (621.27,22.199,986.71),(638.41,22.166,983.22)],6.97,3.98,True)
    yard.fair([(638.41,22.166,983.22),(661.32,22.078,974.11),(687.86,22.025,963.17),
               (703.61,22.048,955.13),(715.36,22.072,945.76),(723.16,22.078,936.1),
               (739.63,22.166,911.24),(750.,22.224,894.65),(759.58,22.206,882.1),
               (772.29,22.151,874.89),(782.8,22.124,875.45),(797.53,22.105,889.13)],7.89,3.4,True)
    for i,hand in [(1,-1),(2,-1),(2,1),(3,-1),(3,1)]:
        q=Form(f.zone,np.array(SITES['Strip'][i][:3]),yaw(SITES['Strip'][i][3]))
        seal(yard,q,0.,hand*18.724,36.64,11.36)
    # The tow tractor and the old trainer stand on one rectangular bay.
    seal(yard,f.at(26.77,0.,110.267,-.395),0.,0.,27.34,22.711)
    yard.path('Wings',WEST,6.9)

def east(yard):
    f=yard.open('courier',1400.,22.,494.)
    road=np.asarray(EAST)-f.o[[0,2]]
    run(yard,f,road[:10],12.31)
    run(yard,f,road[21:-1],11.611)
    run(yard,f,[(-38.3,40.86),(-53.64,64.14),(-41.13,77.14)],10.12)
    run(yard,f,[(4.71,42.57),(15.61,59.18),(36.62,65.53)],14.12)
    seal(yard,f,31.12,65.17,44.94,15.65)
    seal(yard,f,85.79,90.23,21.663,18.835)
    q=Form(f.zone,np.array(SITES['ColdStore'][21][:3]),yaw(SITES['ColdStore'][21][3]))
    seal(yard,q,.0,-19.142,24.61,13.4)
    q=Form(f.zone,np.array(SITES['JetBay'][5][:3]),yaw(SITES['JetBay'][5][3]))
    seal(yard,q,.0,1.02,62.12,67.1)
    yard.fair([(1301.,22.008,466.37),(1322.47,22.025,478.39),(1346.62,22.028,492.29),
               (1362.57,21.984,498.49),(1377.89,21.879,499.46),(1390.74,21.844,496.65),
               (1422.6519,21.844,489.8711),(1443.76,21.985,485.4),(1449.336,22.,484.45),
               (1452.36,22.,485.29)],8.25,4.76,True)
    yard.fair([(1462.47,22.,530.37),(1456.62,22.,532.27),(1443.03,21.963,533.84),
               (1421.03,21.851,536.86),(1400.74,21.859,538.48),(1386.57,21.862,538.43),
               (1372.22,21.889,533.18),(1360.48,21.962,525.96),(1334.94,22.01,513.28),
               (1315.44,21.919,507.36),(1299.85,21.869,504.43),(1290.18,21.891,499.47),
               (1280.45,21.986,486.36),(1277.27,22.,474.54),(1275.27,22.,460.54)],8.28,3.48,True)
    yard.path('Relay',EAST,6.47)

def build(yard):
    walkouts(yard)
    west(yard)
    east(yard)
    hangarettes.sheds(yard)
    hangarettes.split_road(WEST,EAST)
    hangarettes.courier(yard)
