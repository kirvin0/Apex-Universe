"""Grow the branch, grass and reed sheets used by Blackstone vegetation.

These are coverage fields, generated directly from branching paths and
seeded blade shapes. Channels are reflectance, woody tissue, backlight
transmission and fractional coverage. No source artwork is required.
"""
import cv2
import numpy as np
from math import sin,cos,pi,hypot
import random as rng
from construction import DEST
from landform import emit

R=rng.uniform
TAU=2*pi
N=1024
M=N-1


def vector(a):
    return np.array([sin(a),-cos(a)])


def pixel(p):
    return tuple(np.rint(p).astype(int).tolist())


def ink(v,wood=0,light=.75):
    return (min(250,int(158*v)),int(wood*255),int(light*255),255)


def line(frame,a,b,w,pig):
    cv2.line(frame,pixel(a),pixel(b),pig,max(1,int(round(w))),cv2.LINE_AA)


def rail(frame,o,rad,slope,div,thick,wiggle,wood=1.):
    v=o
    path=[v]
    for j in range(div):
        a=slope+R(-wiggle,wiggle)
        w=thick*(1.-.77*j/div)
        p=v+vector(a)*rad/div
        line(frame,v,p,w,ink(R(.71,.91),wood,.03))
        line(frame,v,p,w*.45,ink(R(.86,1.08),wood,.09))
        v=p
        path.append(v)
    return path


def needles(image,o,angle,length,v):
    # The current year's growing tips are brighter, with shorter needles.
    a=angle+R(-.12,.12)
    tip=o+length*vector(a)
    line(image,o,tip,3,ink(.59*v,.68,.21))
    for j in range(max(int(length*1.23),18)):
        t=rng.random()
        d=angle+R(-1.32,1.32)*(1.-.54*t)
        p=o+(tip-o)*t
        h=R(8.,23.)*(1.17-.52*t)
        q=p+vector(d)*h
        value=v*(.66+.38*t)*R(.69,1.26)
        line(image,p,q,R(2.07,4.21),ink(value,0.,R(.43,.88)))
    line(image,tip,tip+vector(a)*11.8,1.8,ink(v*1.33))


def evergreen(rock=False):
    """Hierarchical branch fracture, annual growth and empty intervals.

    An image represents one *lateral* branch, not an entire little tree.
    Alternate whiskers on both sides. Leave genuine daylight around each
    group so the lower whorls do not merge into solid fans at a distance.
    """
    arr=np.zeros((N+315,N+854,4),'u1')
    start=np.array([N*.5+427,N*.986+314])
    stalk=rail(arr,start,980.,.0,33,12.2,.111)
    for k in (-1,1):
        reach=R(.75,1.05)
        for i in range(4 if rock else 2,len(stalk),2 if rock else 1):
            t=i/len(stalk)
            bud=rng.random()
            if bud<.44 and not rock:continue
            base=stalk[i]
            radius=(378. if not rock else 461.)*reach*(1.-t**1.49)**.85*R(.46,1.08)
            if bud<.22:radius*=.56
            slope=k*(1.12-.49*t+R(-.26,.168))
            seg=rail(arr,base,radius,slope,9,4.7,.193)
            value=R(.62,1.14)*(.82+.21*t)
            for j in range(1,len(seg)):
                density=(.59+.56*j/9.)*value
                if rng.random() < (.82-.53*j/9.):continue
                for l in (-1,1):
                    if rng.random()<.21:continue
                    a=slope+l*R(.35,1.19)
                    length=R(29.,79.)*(1.-.22*t)*(1.08-.32*j/9.)
                    needles(arr,seg[j],a,length,density*R(.78,1.19))
            needles(arr,seg[-1],slope,74.,R(.93,1.29))
            if rock:needles(arr,seg[7],slope*.49,79.,R(.84,1.39))
        for i in range(17,34,2):
            if rng.random()<.42:continue
            needles(arr,stalk[i],R(.43,1.25)*k,R(72.,129.),R(.68,1.17))
    needles(arr,stalk[-1],.0,91.,1.26)
    return arr


def leaf(arr,base,angle,size,wide,light):
    p=vector(angle)
    s=vector(angle+pi*.5)
    tip=base+p*size
    lr=wide*size
    blade=[base,base+p*size*.23+s*lr*.91,base+p*size*.48+s*lr,
           base+p*size*.79+s*lr*.53,tip,base+p*size*.71-s*lr*.71,
           base+p*size*.38-s*lr*1.13,base+p*size*.14-s*lr*.61]
    v=light*R(.83,1.12)
    cv2.fillConvexPoly(arr,np.rint(blade).astype('i4'),ink(v,0.,R(.63,.98)),cv2.LINE_AA)
    cv2.fillConvexPoly(arr,np.rint(blade[:5]).astype('i4'),ink(v*R(.72,.93),0.,R(.71,.86)),cv2.LINE_AA)
    line(arr,base,base+p*size*.86,1.47,ink(v*1.20,.04,.81))


def deciduous(willow=False):
    arr=np.zeros((N+340,N+640,4),'u1')
    def subdivide(p,length,angle,depth):
        stem=rail(arr,p,length,angle,10,3.45**depth*.356,.29)
        for i in range(2,11):
            a=angle+(-1 if i%2 else 1)*R(.56,1.32)
            if depth==1:
                size=R(19.,59.)*(1.-i*.028)*(1.41 if willow else 1.)
                value=(.63+.59*i/10.)*R(.81,1.19)
                leaf(arr,stem[i],a,size,R(.12,.22) if willow else R(.27,.44),value)
            elif rng.random()>.19:
                subdivide(stem[i],length*R(.36,.58)*(1.02-.39*i/10.),a,depth-1)
            if depth<=2 and i%3==0:
                leaf(arr,stem[i-2],a*.71,R(28.,53.),.25,R(.72,.91))
    subdivide(np.array([N*.5+320,N*.986+336]),715.,.0,3)
    return arr


def bunch(kind,number):
    a=np.zeros((N,N,4),'u1')
    for _ in range(number):
        x=R(-.39,.39)
        start=np.array([(x+.5)*N,R(982.,1052.)])
        length=R(212.,895.)*(1.-.68*abs(x))
        rad=R(-.57,.57)+x*.45
        if kind=="reed":length=R(510.,885.)
        if kind=="grass":length*=R(.3,1.18)
        thick=R(4.,15.)*(2.06 if kind in ("reed","shore") else 1.)
        up=R(-.53,.1)
        v=R(.42,1.21)
        col=R(.71,.88)
        a0=R(-.117,.117)
        t=start
        if kind=="grass":up=R(-.91,.54)
        for i in range(1,16):
            p=i/15.
            t1=t+vector(a0+rad*p*(1.-up*p))*length/15.
            # The last third desiccates first, preserving chlorophyll at
            # the sheath. G also separates pale seed heads from new growth.
            dry=max(.0,min(.91,(p-.64)*(.73+x)*2.1))
            line(a,t,t1,thick*(1.02-p)**.71,ink(v*(.51+.61*p),dry,col))
            if kind in ("reed","shore") and rng.random()<.07:
                leaf(a,t,rad*p+R(-.39,.39),R(103.,274.),R(.042,.083),v)
            t=t1
        if kind=="reed" and rad<.21 and abs(rad)<.31 and rng.random()<.36:
            tip=t+vector(rad)*R(70.,123.)
            line(a,t,tip,R(16.,32.),ink(R(.72,1.23),1.,.26))
            line(a,tip,tip+vector(rad)*51.,2.,ink(.94,.73,.11))
        if kind=="flowers" and rng.random()>.26:
            for j in range(5):
                axis=j*TAU/5.
                leaf(a,t,axis,15.,.41,1.31)
                line(a,t+vector(axis)*4.,t+vector(axis)*12.,13.,(248,241,26,255))
        if kind=="grass" and rng.random()>.76:
            for j in range(12):
                point=t+vector(rad)*6.*j
                blade=point+vector(rad+(.41 if j%2 else -.56))*13.7
                line(a,point,blade,6.,ink(R(.86,1.34),.42,.62))
    return a


def fern():
    image=np.zeros((N,N,4),'u1')
    branch=rail(image,np.array([510.,998.]),955.,0.,39,9.,.045,.21)
    for i in range(4,len(branch)):
        p=branch[i]
        u=i/len(branch)
        for k in (-1.,1.):
            a=(1.68-.86*u)*k
            r=(64.+387.*(1.-u)**1.11)*R(.88,1.06)
            tip=p+vector(a)*r
            line(image,p,tip,3.,ink(1.02,.16,.9))
            for j in range(max(4,int(r*.112))):
                off=min(1.,j/(r*.112))
                for l in (1.,-1.):
                    leaf(image,p+off*(tip-p),a+l*R(.58,1.12),R(13.,44.)*(1.-.43*off),.18,R(.61,1.16))
    return image


def trim(data,size):
    loc=cv2.findNonZero(data[:,:,3])
    x,y,w,h=cv2.boundingRect(loc)
    if data.shape[1]>N:
        extent=min(data.shape[1]//2,max(x+w-data.shape[1]//2,data.shape[1]//2-x))
        x=data.shape[1]//2-extent
        w=2*extent
    src=data[y:y+h,x:x+w]
    canvas=np.zeros((size,size,4),'u1')
    canvas[6:-6,6:-6]=cv2.resize(src,(size-12,size-12),interpolation=cv2.INTER_AREA)
    canvas[:5]=canvas[:,:5]=canvas[:,-5:]=0
    canvas[-5:]=0
    return canvas


def main():
    rng.seed(605113)
    data=np.zeros((2048,3072,4),'u1')
    for i,a in enumerate((evergreen(),evergreen(True),deciduous(),deciduous(True))):
        x=(i%2)*N
        y=(i//2)*N
        data[y:y+N,x:x+N]=trim(a,N)
    for i,a in enumerate((bunch('grass',176),bunch('grass',93),bunch('shore',91),
                          bunch('reed',49),bunch('flowers',119),fern(),deciduous(),evergreen())):
        x=(i%2)*512+2048
        y=(i//2)*512
        data[y:y+512,x:x+512]=trim(a,512)
    # Store premultiplied weights. Dividing by coverage after mip filtering
    # preserves hue on thin pale leaves instead of producing black outlines.
    data[:,:,:3]=np.rint(data[:,:,:3]*(data[:,:,3:4]/255.)).astype('u1')
    emit("needles",data,8)


if __name__=="__main__":main()
