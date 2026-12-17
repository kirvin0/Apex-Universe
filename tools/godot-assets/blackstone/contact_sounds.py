"""Print an original, phase-continuous tyre-on-terrain Foley library.

Differentiate rolling texture from grains shearing and projectiles hitting a
wheel liner. Variable-rate grain clouds, swept resonators, water bubble modes,
bending vegetation and a measured gravel bed already shipped with the game
are combined at runtime. No recordings are imported by this builder.
"""
from functools import partial
from pathlib import Path
import math
import numpy as np
from scipy import signal
from landform import emit

SR=22050
LENGTH=4*SR
PAD=SR//4
N=LENGTH+PAD
R=np.random.default_rng(952107)
pi=np.pi

def unit(x):
    return x/max(1e-8,np.mean(x*x)**.5)


def band(src,a,b):
    return signal.sosfilt(signal.butter(2,[a,b],fs=SR,btype='bandpass',output='sos'),src)


def air(a,b,amp=1.,n=N):
    return unit(band(R.standard_normal(n),a,b))*amp


def breeze(rate,n=N):
    points=int(np.ceil(n*rate/SR))+2
    return np.interp(np.arange(n)*rate/SR,np.arange(points),R.uniform(.11,1.1,points))


def grains(freq,span,range_hz,k='fragment',density=0.,n=N):
    # Each grain has its own onset, life and damping. Keep enough dry space
    # between contacts for the large, interactive individual stones.
    length=int(SR*span*2)
    src=np.zeros(n+length)
    t=np.arange(length)/SR
    def shake():
        return np.cumsum(R.standard_normal(length))*.015
    pulse=breeze(8,n)
    for at in R.integers(0,n,int(freq*n/SR)):
        f=np.exp(R.uniform(*np.log(range_hz)))
        d=span*R.uniform(.22,1.)
        w=2*pi*f
        if k=='fragment':
            phase=t*w+shake()
            grain=R.standard_normal(length)*.65+np.cos(phase)+.46*np.cos(1.63*phase)
            out=grain*np.exp(-t*5/d)
        elif k=='air':
            wave=w*t*(1+.35*t/d)
            grain=np.sin(wave)+R.standard_normal(length)*.18
            out=grain*(1.-np.exp(-2800*t))*np.exp(-t*4/d)
        elif k=='suck':
            phase=w*t*(1.7-.85*t/d)+shake()*3
            grain=np.sin(phase)+.18*R.standard_normal(length)
            out=grain*(1.-np.exp(-390*t))*np.exp(-t*2.9/d)
        elif k=='reed':
            grain=R.standard_normal(length)
            out=grain*(1.-np.exp(-260*t))*np.exp(-t*4./d)
        else:
            raise ValueError(k)
        envelope=1.0+density*(pulse[at]-.5)
        src[at:at+length]+=out*envelope*R.uniform(.22,1.)**1.5
    return unit(src[:n])


def foley():
    for idx in range(13):
        # The order is Ground.ROAD to Ground.WATER inclusive.
        if idx==0:
            s=air(85,310,.87)+air(490,1000,.43)+air(1600,4400,.15)
        if idx==1:
            s=air(225,650,.56)+air(1800,7200,.74)*(.48+breeze(14))+air(840,2700,.54)
        if idx==2:
            # Fine parallel tining, with a lightly frequency-modulated comb.
            hum=2*pi*np.cumsum(410.+breeze(8)*18)/SR
            s=air(132,244,.82)+air(360,550,.68)+air(1350,3750,.22)+.27*np.cos(hum)*breeze(35)
        if idx==3:
            gravel=grains(340,.013,(1200,4800),density=1.)
            s=air(140,650,.61)+air(910,3600,.32)+unit(band(gravel,420,6510))*.78
        if idx==4:
            grit=grains(176,.025,(520,2600),density=1.)
            s=air(60,225,.85)*(.5+breeze(8))+air(380,1200,.55)+unit(band(grit,88,3100))*.48
        if idx==5:
            s=air(60,290,.84)+air(420,1350,.26)+unit(band(grains(90,.036,(440,1200),'suck'),180,3300))*.64
        if idx==6:
            swish=grains(38,.14,(300,1900),'reed',1.25)
            s=air(48,170,.82)+unit(band(swish,500,6300))*.42+air(210,850,.55)*breeze(11)
        if idx==7:
            swish=grains(74,.085,(500,2400),'reed')
            s=air(75,220,.61)+unit(band(swish,670,3600))*.49+air(1850,6400,.27)+grains(98,.024,(500,1800),'air')*.30
        if idx==8:
            s=air(132,560,.77)+air(952,3020,.51)*(.5+breeze(30))+.27*grains(448,.014,(1480,3600),'air')
        if idx==9:
            s=air(74,303,.69)+air(475,1400,.42)+air(1100,7200,.55)*(.42+breeze(17))
            s+=unit(band(grains(1400,.0034,(2300,5100)),880,7600))*.2
        if idx==10:
            s=air(102,390,.54)+air(960,3450,.29)*breeze(15)+grains(137,.039,(300,2300),'air',1.44)*.67
            s+=unit(band(grains(53,.13,(90,590),'suck',1.),110,1600))*.48
        if idx==11:
            s=air(57,205,.43)+grains(69,.046,(200,1670),'air',1.1)*.43
            s+=unit(band(grains(29,.114,(58,412),'suck',1.3),67,1770))*.92
        if idx==12:
            s=air(92,522,.66)+air(960,6330,.5)*(.31+breeze(14))+grains(520,.046,(480,3400),'air',1.1)*.42
            s+=air(675,2230,.43)*breeze(31)
        yield s*(.68+.54*breeze(2.4))
    # Extra layers, isolated from the chassis speed. Spinning, wet debris
    # stranded in the tread, wind in foliage, low machine drone, lake waves.
    yield unit(band(grains(750,.019,(220,2800),density=1.22),125,4200))*.65+air(50,450)*breeze(19)
    yield air(1340,7100,.66)*(.39+breeze(22))+air(260,1770,.46)+grains(1410,.016,(640,5510),'air')*.26
    yield air(170,680,.29)+grains(122,.07,(200,1580),'air',1.3)*.51+grains(55,.083,(90,298),'suck',1.2)*.73
    yield air(680,3600,.38)*breeze(14)+unit(band(grains(165,.009,(430,2700),density=1),250,6200))
    yield air(60,870,.64)*breeze(3.2)+air(920,6300,.37)*breeze(8)+air(160,450,.49)
    s=air(70,200,.29)+air(380,1330,.14)*breeze(4)+air(1000,4100,.1)
    for f in (49.9,82.52,162.3,211.,799.7):
        s+=(13./f)*np.sin(2*pi*f*np.arange(N)/SR+R.uniform(-pi,pi))*(.62+breeze(2.1))
    yield s
    yield air(90,550)*(.4+breeze(2.5))+air(920,4200,.51)*breeze(4)+grains(220,.15,(250,1460),'air')*.4


def impact(which,version):
    # The tap and secondary ricochet share a decaying cavity. Mud barely
    # excites high modes but adds a sticky breakup on the trailing edge.
    n=SR//4
    t=np.arange(n)/SR
    grit=which=='pebble'
    pitch=R.uniform(.84,1.21)
    transients=air(140,6500 if grit else 1180,n=n)*np.exp(-t*(560 if grit else 147))
    cavity=np.zeros_like(t)
    for hz,level,decay in [(129,.48,40),(310,.56,55),(892,.42,72),(2150,.32,84),(3500,.25,145)]:
        excite=1. if grit else (1.3 if hz<600 else .055)
        cavity+=np.sin(2*pi*t*hz*pitch)*level*excite*np.exp(-decay*t)
    hit=transients*1.11+cavity
    if grit:
        ricochet=int(SR*R.uniform(.012,.049))
        hit[ricochet:]+=hit[:-ricochet]*R.uniform(.16,.42)
    else:
        hit+=.29*grains(330,.043,(98,760),'suck',n=n)*np.exp(-26*t)*np.minimum(120*t,1.)
    return (hit/np.max(abs(hit)))*.89*(1.-np.exp(-5400*t))*np.minimum((n-1-np.arange(n))/160.,1.)


def loop(row):
    # Equal power splice. At the final sample all layers cross their own
    # previous tail in the same direction with an exact one-sample step.
    y=band(row,27,8410)
    angle=np.linspace(0.,pi/2,PAD)
    y[LENGTH:LENGTH+PAD]=y[LENGTH:LENGTH+PAD]*np.cos(angle)+y[:PAD]*np.sin(angle)
    y=unit(y[PAD:])*.18
    return np.tanh(y*1.14)*.876


if __name__=="__main__":
    loops=[loop(r) for r in foley()]
    hits=[impact(k,i) for k in ['pebble','clod'] for i in range(6)]
    assert len(loops)==20 and len(hits)==12
    raw=np.rint(np.concatenate(loops+hits)*32767.).astype('<i2')
    print("contact sounds: %d samples, %d looped layers" % (len(raw),len(loops)))
    emit('undertray',raw)
