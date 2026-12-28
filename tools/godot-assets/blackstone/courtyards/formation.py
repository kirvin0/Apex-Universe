"""Final grading for the Blackstone truck routes. Metres in map space.

The swept path is shared with the road tests. Only compact the working
lane, not the whole plot. The graded surface remains the native terrain.
"""
import math
from forge import roundv


def crown(bank,width,edge,points,bed=-1):
    """Points carry x, height, z and optionally the x/z crossfall in m/m."""
    assert len(points)>=3 and edge>0 and width>0
    size=len(points[0])
    assert size in (3,5) and all(len(p)==size and all(map(math.isfinite,p)) for p in points)
    assert all(.99<math.hypot(a[0]-b[0],a[2]-b[2])<20. for a,b in zip(points,points[1:]))
    bank.append([width,edge,bed,0.,[roundv(v) for v in points],'fair'])


def switchback(data,skin):
    # The upper terrace is 6.059 m above the toe. Connect the constant
    # tangent in the middle with two parabolas, staying horizontal at
    # the garage. No step to catch the splitter on a descending turn.
    run,entry,exit_length=41.421,16.,10.4
    start,base=-1.,267.371
    low=.075
    high=(273.43-base-low*(start+.5*entry))/(run-start-.5*(entry+exit_length))
    def transition(t,w):
        return (max(t,0.)**2-max(t-w,0.)**2)/(2.*w)
    def profile(z):
        d=z-1385.
        return (base+low*d+(high-low)*transition(d-start,entry)
                -high*transition(d-run+exit_length,exit_length))
    crown(data['change'],9.54,1.59,[(-709.62,profile(z),-z)
          for z in [1385,*range(1391,1423),1426.421]])

    # Blend the fork across both approaches, with
    # a crest over the cut and two existing switchback tangents. Use
    # additive height so the service road retains its camber. End the
    # feather before the separate rock faces under the loose eastern screen.
    centre=-712.,-1387.84
    angle=0.135
    def station(metres,rise):
        return roundv((centre[0]+math.sin(angle)*metres,rise,
                       centre[1]+math.cos(angle)*metres))
    skin.append([52,8.35,-1,0.,[station(36.1,0.),station(0.,1.224),
                 station(-33.1,0.)],'ridge'])


def finish(yard):
    data=yard.data
    path={k:points for k,_,points in data['paths']}
    def roll(lines,width,verge,passes,gravel,loam,**limits):
        assert min(map(len,lines))>1 and 0<passes<=20
        assert min(gravel,loam,*limits.values())>0
        data.setdefault('rolling',[]).append(dict(lines=lines,width=width,
             verge=verge,passes=passes,gravel=gravel,loam=loam,**limits))

    # Extents come from staging and turning envelopes, not plot bounds.
    # Layer caps are in the same 1/160 units as the existing soil map.
    roll([path['Portal'][2:-1],path['Spur'][2:6],path['Alpine'][4:7]],4.522,2.3,13,17,72)
    roll([path['Outlook'],path['Marina'],path['Slip'][:5],path['Trailer'][:6]],
         4.27,1.74,8,57,29,beach=29)
    roll([path['Haul'][2:7],path['Lower'][2:6],path['Haul'][9:-1],
          path['Loading'][9:-1],path['Lower'][10:]],4.12,1.48,6,52,72)
    roll([path['Foundry'][6:9],path['Foundry'][10:13]],3.63,1.12,5,94,72)
    roll([path['Layby'][24:30]],5.28,1.88,6,121,141)
    roll([path['Basin'][3:16]],3.776,1.94,10,37,40)
    roll([path['Rescue']],3.8,1.28,1,57,49,beach=49)
    # Keep both axles on the compacted line until the end of the
    # downhill crossfall. The loose apron outside it remains diggable.
    roll([path['Tipper'][:4],path['Sampling'][8:]],4.26,1.352,3,37,41,sand=8)

    skin=data['finish']=[]
    # Carry the dry gravel round the last corner by the water gauge.
    # The surrounding mud and the wet crossing keep their actual depth.
    crown(skin,4.12,1.58,[(1140.37,13.026,-1343.63),(1140.41,12.997,-1339.27),
          (1140.3,12.979,-1336.7),(1139.46,12.959,-1334.1),(1136.81,12.955,-1329.92)],3)

    # Roll out the crossfall of the shelf as it enters the sampling bay.
    crown(skin,5.7,2.4,[(-1142.,35.112,-440.828,0.,-.051),(-1151.,35.245,-440.244,0.,-.051),
          (-1158.,35.313,-439.721,0.,-.032),(-1163.,35.288,-439.31,0.,-.019),
          (-1167.,35.249,-438.96,0.,-.009),(-1173.,35.17,-438.34,0.,0.),
          (-1177.,35.146,-437.94,0.,0.),(-1182.,35.153,-437.31,0.,0.),
          (-1186.,35.181,-436.8,0.,0.),(-1194.,35.327,-435.72,0.,0.)])
    switchback(data,skin)
