"""Blackstone wayfinding, boundary details and utility corridors.

Direction panels are authored against road chainage, not a random scatter.
The glyph atlas is typeset from the same OFL typeface as the game.
"""
import argparse
import json
from PIL import Image,ImageFont,ImageDraw
from construction import (np,Path,DEST,xz,xyz,xz2,unit,uv,left,UP,altitude,bed,roads,sites,
    Bounds,paint,Blocks,lay,beams,cuboids,band,RoadZone,contact_pack,write_blob,RAIL,PIER,cKDTree)
from roadbook import GAME

# Road, approach to junction (in survey units), travel direction, panels
# top to bottom. + right, - left, | continue, x a location title.
MARKERS=[
    ("airway",841,739,1,["|Шоссе","-Аэродром","+Промзона"]),
    ("airway",841,739,-1,["|Озеро","+Аэродром","-Промзона"]),
    ("airway",826,527,-1,["-Перевал","+Озеро"]),
    ("airway",873,838,1,["|Шоссе","-ВПП  33"]),
    ("airway",841,653,-1,["|Озеро","+ВПП  15"]),
    ("lakeside",826,527,1,["|Озеро","+Аэродром"]),
    ("lakeside",826,527,-1,["|Перевал","-Аэродром"]),
    ("lakeside",682,503,-1,["+Перевал","|Карьер","-Промзона"]),
    ("lakeside",1349,505,1,["-Болото","+Шоссе"]),
    ("lakeside",915,505,1,["xОзёрный мост"]),
    ("depots",545,742,1,["|Аэродром","-Завод № 2","+Дрифт-парк"]),
    ("depots",761,739,-1,["|Промзона","+АЗС","-Дрифт-парк"]),
    ("depots",364,737,-1,["|Карьер","-Шоссе"]),
    ("depots",761,739,1,["|Аэродром","-АЗС"]),
    ("depots",841,739,1,["|Аэродром","+Шоссе","-Озеро"]),
    ("depots",260,707,-1,["+Карьер","-Стройка"]),
    ("works",241,721,-1,["|Карьер","+Промзона"]),
    ("works",222,789,1,["|Дрифт-парк","+Стройка"]),
    ("switch",342,992,1,["-Шоссе","+Стройка"]),
    ("switch",364,737,-1,["|Склады","+АЗС","-Карьер"]),
    ("pass",664,490,-1,["+Карьер","|Промзона","-Озеро"]),
    ("pass",650,454,1,["xПеревал"]),
    ("pass",209,310,1,["|Вершина","-Карьер"]),
    ("pass",209,310,-1,["|Озеро","+Карьер"]),
    ("pass",476,90,1,["|Смотровая"]),
    ("pass",596,260,1,["|Вершина","+Лес"]),
    ("moraine",209,310,1,["-Вершина","+Долина"]),
    ("moraine",222,707,-1,["|Промзона","+Стройка"]),
    ("quarry-road",416,537,-1,["|Перевал","+Промзона"]),
    ("quarry-road",416,537,1,["|Карьер","-Промзона"]),
    ("quarry-road",647,503,-1,["-Перевал","|Озеро","+Промзона"]),
    ("quarry-road",241,693,1,["-Промзона","|Стройка"]),
    ("quarry-road",351,548,1,["xКарьер"]),
    ("central",664,516,-1,["|Перевал","-Карьер","+Озеро"]),
    ("central",700,683,1,["|Дрифт-парк","-АЗС"]),
    ("central",682,739,1,["|Дрифт-парк","-Аэродром"]),
    ("central",700,683,-1,["|Перевал","+АЗС"]),
    ("central",672,555,1,["xПромзона"]),
    ("haul",465,742,1,["|Дрифт-парк","-Аэродром","+Карьер"]),
    ("haul",416,537,-1,["-Карьер","+Перевал"]),
    ("jump",254,904,1,["xСтройка"]),
    ("pines",748,416,1,["xЧёрный лес"]),
    ("pine-marsh",1142,205,1,["xТорфяники"]),
    ("reed-gate",1119,253,1,["xТопь"]),
    ("shelf",349,337,1,["xВерхний уступ"]),
    ("sand-chute",300,451,1,["xРыхлый песок"]),
    ("bypass",861,989,1,["|Озеро","-Аэродром"]),
    ("bypass",861,989,-1,["|Дрифт-парк","+Аэродром"]),
    ("bypass",1181,925,1,["|Озеро","+Развязка"]),
    ("bypass",1349,505,1,["|Болото","-Озеро"]),
    ("bypass",1349,505,-1,["|Развязка","+Озеро"]),
    ("bypass",348,1001,-1,["|Стройка","+Промзона"]),
    ("bypass",1337,847,-1,["|Аэродром","-Развязка"]),
    ("outfall",861,989,1,["|Аэродром","-Шоссе"]),
    ("return-west",318,1001,-1,["|Шоссе","-Дрифт-парк"]),
]
BANNERS=["MOTERRAIN","BLACKSTONE","DRIFT  PARK","1 5   /   3 3","VALLEY   /   01","CLEAR  AIR","MOTERRAIN  TYRES",
         "MOTERRAIN   //   STAGE","BLACKSTONE   RALLY","MOTERRAIN    ENERGY"]
STEEL=paint("8c9798",12)
COLD=paint("616a6f",12)
SUN=paint("edf4f3",13)
ORANGE=paint("d8611e",8)
STONE=paint("827e75",11)
DARK=paint("313233",12)
RED=paint("ae3025",12)
SNOW=paint("dfddd4",11)
BLUE=paint("286587",12)
BLACK=paint("3f3933",14)
TAR=paint("2c2d2e",14)
DIRECTIONS=[("x","215477"),("|","256043"),("-","275c86"),("+","275c86")]


def signs():
    # 2048² registration sheet. mm offsets of the sign geometry are independent
    # of typography. Clamp the outer edge pixels to limit bleed in distant mips.
    atlas=Image.new("RGBA",(2048,2048),(62,73,71,255))
    canvas=ImageDraw.Draw(atlas)
    labels=list(dict.fromkeys(t for road,x,z,k,p in MARKERS for t in p))+BANNERS
    font=ImageFont.truetype(str(GAME/"assets/fonts/GolosText.ttf"),56)
    font.set_variation_by_name("SemiBold")
    boxes={}
    def glyph(pos,value,w,h,size,col,weight="SemiBold"):
        face=font.font_variant(size=size)
        face.set_variation_by_name(weight)
        width=face.getlength(value)
        if width>w:
            face=font.font_variant(size=int(size*w/width))
            face.set_variation_by_name(weight)
        left,top,right,bottom=canvas.textbbox((0,0),value,font=face)
        x,y=pos
        canvas.text((x-(left+right)*.5,y-(top+bottom)*.5),value,fill=col,font=face)
    for i,lab in enumerate(labels):
        x,y=(i%4)*512,(i//4)*128
        boxes[lab]=(x+3,y+3,x+508,y+124)
        key=lab[0]
        if lab in BANNERS:
            bg=['#092539','#ba2f25','#d58129','#2d3335'][i%4]
            canvas.rectangle((x,y,x+511,y+127),fill=bg)
            canvas.polygon([(x+5,y+5),(x+34,y+5),(x+7,y+76)],fill="#efc68b")
            glyph((x+256,y+64),lab,447,76,83,"#fff9e6","ExtraBold")
            continue
        colour="#"+dict(DIRECTIONS)[key]
        canvas.rectangle((x,y,x+511,y+127),fill=colour)
        canvas.rounded_rectangle((x+8,y+7,x+504,y+121),12,fill=colour,outline="#e7efe6",width=4)
        glyph((x+(256 if key=="x" else 299 if key=="-" else 213),y+64),lab[1:].upper(),450 if key=="x" else 349,77,57,"#ffffff")
        if key=="x":continue
        side=-1 if key=="-" else 1
        cx=x+256+side*185
        point=np.array([[39,0],[1,-35],[1,-12],[-33,-12],[-33,12],[1,12],[1,35]])
        if key=="|":point=point[:,::-1]*[1,-1]
        point=point*[side,1]+[cx,y+64]
        canvas.polygon(list(map(tuple,point)),fill="white")
    assert len(labels)<=60
    for i,v in enumerate(["40","60","90","130","30","50","!","<",">","<<",">>","///","P","S","||","X"]):
        x,y=i*128,1920
        boxes[v]=(x+4,y+4,x+124,y+124)
        canvas.rectangle((x,y,x+127,y+127),fill="#de4824")
        if v.isnumeric():
            canvas.ellipse((x+6,y+6,x+122,y+122),fill="#fbfbef",outline="#d62c1e",width=10)
            glyph((x+64,y+65),v,82,74,60,"#202633","Bold")
        elif v in ("<",">","<<",">>"):
            side=-1 if v[0]=="<" else 1
            if len(v)==2:canvas.rectangle((x,y,x+127,y+127),fill="#efa62d")
            for dx in (-76,0,76):
                points=np.array([[44,0],[-13,-58],[-51,-58],[4,0],[-51,58],[-13,58]])*[side,1]+[x+64,y+64]+[dx,0]
                points[:,0]=np.clip(points[:,0],x,x+127)
                canvas.polygon(list(map(tuple,points)),fill="#fff6e2" if len(v)==1 else "#222626")
        elif v=="!":
            canvas.polygon([(x+13,y+114),(x+115,y+114),(x+64,y+14)],fill="#f7e6a3")
            glyph((x+64,y+85),"!",42,63,69,"#1e2b2c","ExtraBold")
        else:
            canvas.rectangle((x+5,y+5,x+123,y+123),fill="#264e71",outline="#ffffff",width=5)
            glyph((x+64,y+64),v,101,80,74,"#ffffff","Bold")
    write_blob(DEST/"glyphs.bsv",atlas.tobytes())
    return boxes



class Clearances:
    """Narrow test against tilted road structures and existing property."""
    def __init__(self,shapes):
        self.data=shapes
        self.tree=cKDTree(shapes[:,:2])

    def distance(self,p,ignore_rails=False):
        pts=np.asarray(p)
        n=pts.reshape(-1,2)
        ix=self.tree.query_ball_point(n,52.)
        sizes=np.fromiter(map(len,ix),int,len(n))
        safe=np.full(len(n),51.)
        if sizes.sum()>0:
            samples=np.concatenate(ix).astype(int)
            row=np.repeat(np.arange(len(n)),sizes)
            shapes=self.data[samples]
            d=n[row]-shapes[:,:2]
            u=shapes[:,6:8]
            depth=np.abs(np.stack([np.sum(d*u,1),np.sum(d*left(u),1)],-1))-shapes[:,2:4]
            dist=np.linalg.norm(np.maximum(0.,depth),axis=1)
            if ignore_rails:dist[shapes[:,8]==RAIL]=50.
            np.minimum.at(safe,row,dist)
        return safe.reshape(pts.shape[:-1])


class PublicWorks:
    def __init__(self,cache):
        self.cache=cache
        self.layout=RoadZone()
        self.freedom=Clearances(np.concatenate([np.load(cache/p) for p in ["road.npy","buildings.npy"]]))
        self.prev=[]
        self.lettering=signs()
        self.steel=Blocks(295)
        self.faces=Blocks(244)
        self.fences=Blocks(238)
        self.small=Blocks(176)
        self.lines=Blocks(382)
        self.solid=Bounds()
        self.random=np.random.default_rng(31241)
        self.skipped=[]
        self.written=[]
        self.gantry=0
        self.sight=[]

    def sign(self,origin,f,name,width,height):
        p=origin
        x=xyz(left(f),0.)
        z=xyz(f,0.)
        a=x*width*.5
        b=UP*height*.5
        u,v,w,h=np.array(self.lettering[name])/2048.
        uv=np.array([[u,h],[w,h],[w,v],[u,v]])
        pts=np.stack([p-a-b,p+a-b,p+a+b,p-a+b])
        self.faces.quads(pts,paint("faf8f3",1 if name.isnumeric() else 0),uv)
        # Reverse is galvanised with two stiffeners fixed on the outboard side.
        if not name.isnumeric():
            q=pts+z*.04
            self.steel.quads(q,STEEL,reverse=True)
            for s in (-.31,.31):
                c=p+UP*(height*s)+z*.059
                beams(self.steel,c-a*.96,c+a*.96,.05,.058,COLD,False)

    def approach(self,r,x,z,k,panel):
        elevated=r.kind=="dual"
        d=r.s[r.closest(x,z)]
        if panel[0][0]=="x":
            seek=13. if r.kind=="trail" else 21.
        else:seek=119. if elevated else 45.
        for shift in (0,-5,9,-11,16,24,-18,33,45,-28):
            s=d-(seek+shift)*k
            if s<6. or s>r.length-9. or seek+shift<5.:continue
            i=np.searchsorted(r.s,s)
            if r.hole[i] or r.arch[i]:continue
            f=r.fwd[i]*k
            axis=left(f)
            w=8.6 if elevated else 4.12 if r.kind=='trail' else 5.84
            p=r.p[i]
            offset=r.width*.5
            feet=p+(np.array([-offset-1.42,offset+1.42]) if elevated else
                    np.array([offset+2.42,offset+w-.41]))[:,None]*axis
            if self.freedom.distance(feet).min()<.38 or self.layout.margin(feet).min()<.87:continue
            if self.prev and cKDTree(self.prev).query(feet)[0].min()<2.1:continue
            y=altitude(feet)
            grade=r.y[i]
            if abs(y-grade).max()>2.7:continue
            if bed(feet)[:,2].max()>20:continue
            h=w*.25
            low=max(y.max(),grade)+1.86 if not elevated else grade+6.6
            count=len(panel)
            if elevated:
                self.gantry+=1
                top=low+count*h*.56
                base=xyz(feet,np.minimum(grade,y)-.25)
                beams(self.steel,base,xyz(feet,top+.87),.38,.38,STEEL)
                cuboids(self.steel,feet,0.,np.minimum(grade,y)-.613,.93,.91,1.31,STONE)
                self.solid.cylinder(feet,.47,np.minimum(grade,y)-.613,top-np.minimum(grade,y)+1.5)
                for off in (-.5,.5):
                    a,b=xyz(feet,top+off)
                    beams(self.steel,a,b,.352,.35,STEEL)
                for j in range(24):
                    q=xyz(feet[0]+(feet[1]-feet[0])*j/24,top+.5*(-1)**j)
                    b=q+xyz((feet[1]-feet[0])/24,-1.*(-1)**j)
                    beams(self.steel,q,b,.128,.131,COLD,False)
                centre=p+.5*offset*axis
            else:
                top=low+count*h-.27
                beams(self.steel,xyz(feet,y-.28),xyz(feet,top),.144,.128,COLD)
                cuboids(self.steel,feet,0.,y-.227,.371,.352,.49,STONE)
                self.solid.cylinder(feet,.17,y-.32,top-y+.32)
                centre=np.mean(feet,axis=0)
            for j,label in enumerate(panel[::-1]):
                self.sign(xyz(centre-f*(.21 if elevated else .139),low+h*(.5+j)+j*.036),f,label,w,h)
            self.written.append((r.key,round(s,1),*panel))
            self.prev.extend(feet)
            # Reserve the tapered viewing corridor from the approach lane.
            for pull in np.arange(0.,51.,3.):
                look=centre*(1.-pull/60.)+(p+axis*offset*.56)*(pull/60.)-f*pull
                self.sight.extend(look+axis*off for off in (-.43*w,0.,.43*w))
            return
        self.skipped.append((r.key,x,z,panel))

    def markers(self):
        for key,x,z,k,label in MARKERS:
            self.approach(roads[key],x,z,k,label)
        for r in roads.values():
            if r.kind not in ('alpine','dual','link','country','drift','circle'):continue
            interval=21. if r.kind in ('alpine','drift') else 57. if r.kind=='dual' else 47.
            idx=np.searchsorted(r.s,np.arange(29.,r.length-14.,interval))
            if not len(idx):continue
            curvature=np.sum(left(r.fwd[idx])*(r.fwd[np.minimum(idx+6,len(r.s)-1)]-r.fwd[np.maximum(idx-6,0)]),1)
            for k in (-1,1):
                f=r.fwd[idx]*k
                p=r.p[idx]+left(f)*(r.width*.5+(1.45 if r.kind!='drift' else 6.14))
                floor=altitude(p)
                keep=~(r.arch[idx]|r.hole[idx])&(abs(floor-r.y[idx])<1.6)
                keep&=(self.layout.margin(p)>1.)&(self.freedom.distance(p)>.46)
                keep&=cKDTree(self.prev).query(p)[0]>2.5
                bend=k*curvature
                warning=np.logical_and(keep,bend<(-.17 if r.kind!="dual" else -.083))
                limits=keep&~warning&(np.arange(len(idx))%13==(1 if k==1 else 6))
                for j in np.flatnonzero(warning|limits):
                    speed={"alpine":"40","dual":"130","country":"90","link":"60"}.get(r.kind,"30")
                    name=("<" if r.kind in ("drift","circle") else "<<") if warning[j] else speed
                    if r.kind=="drift" and limits[j]:continue
                    y=max(r.y[idx[j]],floor[j])
                    beams(self.steel,xyz(p[j],floor[j]-.21),xyz(p[j],y+2.133),.09,.09,COLD)
                    self.sign(xyz(p[j]-.063*f[j],y+1.86),f[j],name,1.14,1.14)
                    self.solid.cylinder(p[j],.074,floor[j]-.21,2.54)
                    self.prev.append(p[j])
                # Flexible plastic guide posts don't stop a car.
                keep&=~(warning|limits)
                if r.kind not in ('drift','circle'):
                    q,t=p[keep],floor[keep]
                    ang=np.arctan2(f[keep,1],f[keep,0])
                    cuboids(self.small,q,ang,t-.16,.112,.186,1.03,SNOW)
                    cuboids(self.small,q,ang,t+.688,.122,.199,.23,TAR)
                    cuboids(self.small,q-.052*f[keep],ang,t+.754,.031,.11,.08,paint('e4932f',13))
                    cuboids(self.small,q,ang,t+.9,.113,.191,.155,SNOW)
        print('Wayfinding',len(self.written),'(overhead',self.gantry,') missing',self.skipped)

    def lighting(self):
        sight=cKDTree(self.sight)
        lamps=[]
        lights=[]
        angles=[]
        for r in roads.values():
            if r.kind not in ("country","dual","factory","drift","circle","link","taxi"):continue
            apron=r.kind=="taxi"
            stadium=r.kind in ("drift","taxi")
            both=r.kind=="dual"
            spacing=107. if apron else 67. if r.kind=="drift" else 44. if both else 39.
            s=np.arange(21.,r.length-14.,spacing)
            indices=np.searchsorted(r.s,s)
            for k in (-1,1):
                f=r.fwd[indices]*k
                q=r.p[indices]+left(f)*(r.width*.5+(10.1 if stadium else 2.26))
                y=altitude(q)
                fit=(self.layout.margin(q)>1.3)&(self.freedom.distance(q)>1.33)&(abs(y-r.y[indices])<1.6)
                fit&=cKDTree(self.prev).query(q)[0]>4.85
                fit&=sight.query(q)[0]>2.5
                fit&=(~(r.arch[indices]|r.hole[indices]))&(bed(q)[:,2]<1.)
                if not both:fit&=(np.arange(len(indices))%2==int(k>0))
                if r.kind=='country' and r.key not in ('depots','airway','central','haul'):fit&=y<26.
                if apron:fit&=(bed(q)[:,0]%16==2)&(self.layout.margin(q,level=y)>7.8)
                if stadium:fit&=(bed(q)[:,0]%16!=0)
                if not fit.any():continue
                lamps.append(q[fit])
                angles.append(-left(f[fit]))
                lights.extend([2 if stadium else 1 if both else 0]*fit.sum())
                self.prev.extend(q[fit])
        p=xyz(np.concatenate(lamps),.0)
        q=p[:,[0,2]]
        p[:,1]=altitude(q)
        d=xyz(np.concatenate(angles),.0)
        a=xyz(left(np.concatenate(angles)),.0)
        kind=np.array(lights)
        tall=np.choose(kind,[9.36,12.41,16.75])
        w=np.choose(kind,[.158,.213,.27])
        ledge=p+UP*tall[:,None]
        self.solid.cylinder(q,w*1.41,p[:,1]-.46,tall+.54)
        beams(self.steel,p-.47*UP,ledge,w,w,COLD,False,n=6)
        beams(self.small,p-.3*UP,p+.816*UP,w*3.26,w*3.26,STONE)
        beams(self.small,p+.81*UP,p+2.318*UP,w*1.5,w*1.5,STEEL,False)
        beams(self.small,p+1.23*UP,p+1.56*UP,w*1.572,w*1.572,paint("d48f33",7),False)
        here=kind!=2
        a1=ledge[here]
        b=a1+d[here]*.86+UP*.608
        c=b+d[here]*2.59+UP*.27
        beams(self.steel,a1-.042*UP,b,.123,.123,COLD,False)
        beams(self.steel,b,c,.133,.13,COLD,False)
        beams(self.small,a1-1.11*UP,b+d[here]*.61,.083,.086,COLD,False)
        beams(self.steel,c-.11*d[here],c+1.19*d[here],.5,.201,DARK)
        beams(self.steel,c-.124*UP,c-.124*UP+1.096*d[here],.421,.089,SUN)
        here=kind==2
        s=ledge[here]
        cross=a[here]
        u=d[here]
        for k in (0.,1.):
            m=s+k*UP
            beams(self.steel,m-2.37*cross,m+2.37*cross,.193,.19,STEEL)
            for off in (-1.71,-.56,.56,1.71):
                b=m+.37*u+cross*off
                beams(self.steel,b-.39*u+.171*UP,b,.95,.716,DARK)
                beams(self.steel,b,b+.093*u-.047*UP,.849,.628,SUN)
        beams(self.steel,s-.094*UP,s+1.27*UP,.218,.221,STEEL)
        beams(self.small,s+.91*UP,s+1.44*UP,.242,.253,RED)
        print('Lighting',len(p),'masts')

    def gridlines(self):
        # Main transmission corridor from substation to pit, with a final branch
        # running behind the air club. No cables across the active runway.
        for shape in [[(90,656),(159,633),(222,594),(287,529),(379,506),(481,482),(599,464),(705,462),(805,504)],
                      [(66,768),(115,758),(195,728),(227,698),(254,577),(311,536),(379,506)],
                      [(66,768),(64,881),(134,966),(217,991),(306,973),(404,945),(547,949),(601,976),(697,972),(783,984),(812,930),(827,854),(874,815)],
                      [(805,504),(821,550),(819,644),(813,740),(827,854)]]:
            x=xz(shape)
            chain=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(x,axis=0),axis=-1))]
            s=np.linspace(0.,chain[-1],1+round(chain[-1]/109.))
            centres=xz2(*[np.interp(s,chain,x[:,j]) for j in range(2)])
            e=unit(np.gradient(centres,axis=0))
            try_at=np.stack([centres+left(e)*n+e*off for n,off in [(0,0),(-8,0),(8,0),(0,14),(0,-14),(-15,14),(15,14),(-19,-18),(19,-18),(-28,0),(28,0)]],axis=1)
            y=altitude(try_at)
            good=(self.layout.margin(try_at)>6.2)&(self.freedom.distance(try_at)>7.3)
            good&=bed(try_at)[:,:,2]==0
            good&=(bed(try_at)[:,:,0]%16>2)
            good&=cKDTree(self.prev).query(try_at)[0]>18.
            good&=(abs(altitude(try_at+[2.94,1.66])-y)<2.78)
            points=try_at[np.arange(len(centres)),np.argmax(good,1)][np.any(good,1)]
            if len(points)<2:continue
            self.prev.extend(points)
            base=lay(points)
            f=unit(np.gradient(points,axis=0))
            axis=xyz(left(f),0.)
            cross=xyz(f,0.)
            self.solid.add(points,2.4,2.4,base[:,1]-2.,26.5,np.arctan2(f[:,1],f[:,0]),PIER)
            # Angle steel lattice on four battered concrete feet.
            for k in (-1.,1.):
                for h in (-1.,1.):
                    p=k*axis+h*cross
                    root=base+2.04*p
                    beams(self.steel,root-UP*2.7,root+UP*1.22,.81,.81,STONE)
                    def pos(j,p):return base+UP*(1.+j*3.8)+p*(2.03-j*.24)
                    beams(self.steel,pos(0,p),pos(6,p),.293,.284,COLD)
                    for j in range(6):
                        other=k*axis-h*cross if k*h>0 else h*cross-k*axis
                        beams(self.lines,pos(j,p),pos(j+1,other),.141,.14,STEEL,False)
                        beams(self.lines,pos(j,other),pos(j+1,p),.14,.141,COLD,False)
                        beams(self.lines,pos(j,other),pos(j,p),.143,.136,COLD,False)
            for tier,y in enumerate([18.1,22.07]):
                d=5.61-.85*tier
                top=base+UP*y
                beams(self.steel,top-axis*d,top+axis*d,.42,.409,STEEL)
                for k in (-1,1):
                    end=top+k*d*axis
                    beams(self.steel,top-2.41*UP,end,.236,.234,COLD)
                    beams(self.steel,end,end-1.21*UP,.279,.269,BLACK)
                    for i in range(4):
                        beams(self.lines,end-UP*(.27+i*.24),end-UP*(.36+i*.24),.447,.421,paint("314442",12),False)
                    a=(end-1.19*UP)[:-1]
                    b=(end-1.19*UP)[1:]
                    dist=np.linalg.norm(a-b,axis=1)
                    hang=dist*.036
                    # Catenary from chain tension, checked against relief.
                    t=np.linspace(0.,1.,15)[None,:,None]
                    q=(1.-t)*a[:,None]+t*b[:,None]-hang[:,None,None]*UP*(1.-((t-.5)*2.)**2)
                    keep=(dist<201.)&np.all(q[:,:,1]>altitude(q[:,:,[0,2]])+8.9,axis=1)
                    keep&=(self.freedom.distance(q[:,::2,:][:,:,[0,2]],True).min(1)>.96)
                    beams(self.lines,q[keep,:-1],q[keep,1:],.048,.052,DARK,False)

    def fences_and_crash(self):
        # Backside of the airfield, spectator bank, retaining boundaries
        # and loading areas. Each opening follows real roads and driveways.
        pieces={}
        for name,edge,offset,start,stop in [
                ('s-ribbon',1,8,.01,.16),('s-ribbon',-1,12,.21,.34),('s-ribbon',1,9,.43,.70),
                ('clover',-1,7,.13,.31),('clover',1,10,.73,.89),('hairpin',1,12,.25,.58),
                ('airway',-1,8,.16,.53),('airway',-1,12,.62,.85),('lakeside',1,11,.33,.79),
                ('depots',-1,7,.34,.61),('depots',1,7,.14,.29),('depots',1,12,.67,.85),
                ('quarry-road',1,8,.27,.68),('quarry-road',-1,6,.41,.69),
                ('mill',1,9,.09,.26),('mill',-1,7,.45,.82),('trucks',-1,8,.18,.89),
                ('freight',1,8,.46,.88),('freight',-1,7,.05,.19),('eastmill',1,6,.46,.87),
                ('silos',-1,7,.22,.52),('storage',1,9,.11,.73),('pumps',-1,6,.17,.51),
                ('machine-shop',1,6,.44,.77),('commute',1,7,.19,.83),('stack',-1,7,.34,.48),
                ('stack',1,8,.49,.79),('central',-1,7,.23,.49),('works',1,9,.19,.44),
                ('bypass',-1,19,.315,.511),('bypass',1,11,.453,.59),('switch',1,9,.12,.43)]:
            r=roads[name]
            s=np.arange(start*r.length,stop*r.length,4.14)
            ii=np.minimum(len(r.s)-1,np.searchsorted(r.s,s))
            pts=r.at(s)+r.side[ii]*(r.width*.5+offset)*edge
            h=altitude(pts)
            ok=(abs(h-r.y[ii])<2.1)&(~(r.arch[ii]|r.hole[ii]))
            ok&=(self.layout.margin(pts)>4.4)&(self.freedom.distance(pts)>1.72)
            ok&=(bed(pts)[:,2]<2)&(cKDTree(self.prev).query(pts)[0]>2.5)
            if r.kind=='drift':ok&=(bed(pts)[:,0]%16>2)
            sel=ok[:-1]&ok[1:]&(np.abs(np.diff(h))<1.346)
            sel&=np.r_[False,sel[:-1]]|np.r_[sel[1:],False]
            if not sel.any():continue
            show=np.r_[sel,False]|np.r_[False,sel]
            self.prev.extend(pts[show])
            stone=xyz(pts,h)
            tall=2.51 if r.kind in ('drift','factory') else 2.26
            base=stone[show]
            beams(self.steel,base-.29*UP,base+UP*tall,.117,.123,STEEL)
            beams(self.small,base-.168*UP,base+UP*.386,.325,.318,STONE)
            first,last=stone[:-1][sel],stone[1:][sel]
            self.solid.span(first[:,[0,2]],last[:,[0,2]],.165,np.minimum(first[:,1],last[:,1])-.12,np.maximum(first[:,1],last[:,1])+tall)
            beams(self.steel,first+UP*(tall-.12),last+UP*(tall-.12),.074,.095,COLD,False)
            beams(self.small,first+UP*.178,last+UP*.178,.067,.067,COLD,False)
            band(self.fences,stone+UP*.14,stone+UP*(tall-.087),paint('415052',5),sel,st=s,reverse=edge>0)
            if r.kind=='drift' or r.key=='quarry-road':
                q=stone-xyz(r.side[ii],0.)*.29*edge
                idx=0
                for i in np.flatnonzero(sel):
                    if i%7 not in (0,1,2):continue
                    mid=(q[i]+q[i+1])*.5+UP*.796
                    f=unit(r.side[ii[i]]+r.side[ii[i+1]])*edge
                    self.sign(mid,f,BANNERS[(i//7)%len(BANNERS)],3.91,.982)
                    idx+=1
                pieces[name]=pieces.get(name,0)+idx

    def links(self):
        # Prefabricated precast barriers around runs of broken ground.
        for key in ("jump","shuttering","dig","scaffold","pit-entry","mine-neck",
                    "viaduct","shelf","spill","crushers","paddock-entry","pit-link","airside"):
            r=roads[key]
            for k in (-1,1):
                s=np.arange(4.,r.length-3.,3.55)
                i=np.searchsorted(r.s,s)
                pts=r.at(s)+r.side[i]*k*(r.width*.5+2.6)
                h=altitude(pts)
                keep=(np.cos(s*.046+k*3.377)>.54)&(abs(h-r.y[i])<.56)
                keep&=(self.layout.margin(pts)>1.8)&(self.freedom.distance(pts)>.66)
                keep&=(bed(pts)[:,2]==0)&(cKDTree(self.prev).query(pts)[0]>2.3)
                ok=keep[:-1]&keep[1:]&(abs(np.diff(h))<.38)
                if not ok.any():continue
                base=xyz(pts,h)
                dx=np.diff(base,axis=0)[ok]
                a=base[:-1][ok]+dx*.026
                b=base[1:][ok]-dx*.026
                beams(self.steel,a+UP*.024,b+UP*.024,.686,.511,STONE)
                beams(self.steel,a+UP*.467,b+UP*.467,.396,.669,STONE)
                beams(self.steel,a+UP*.749,b+UP*.749,.411,.245,paint('de912e',8))
                for t in (.15,.79):
                    where=a+dx*t
                    beams(self.small,where+UP*.824,where+UP*.91,.184,.131,SUN,True)
                self.solid.span(a[:,[0,2]],b[:,[0,2]],.68,np.minimum(a[:,1],b[:,1])-.18,np.maximum(a[:,1],b[:,1])+.87)
                self.prev.extend(a[:,[0,2]])

    def build(self):
        self.markers()
        self.lighting()
        self.gridlines()
        self.fences_and_crash()
        self.links()
        self.solid.save(self.cache/'furniture.npy')
        for label,group in [("framework",self.steel),("fittings",self.small),
                            ("cables",self.lines),("posters",self.faces),("fences",self.fences)]:
            group.save(label)
        contact_pack([self.cache/x for x in ('road.npy','buildings.npy','furniture.npy','flora.npy') if (self.cache/x).is_file()])
        (self.cache/'directions.json').write_text(json.dumps(self.written,ensure_ascii=False),encoding='utf-8')


if __name__=="__main__":
    cli=argparse.ArgumentParser()
    cli.add_argument('cache',type=Path)
    PublicWorks(cli.parse_args().cache).build()
