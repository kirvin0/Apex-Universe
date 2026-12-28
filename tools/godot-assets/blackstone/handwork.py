"""Small fittings positioned on the actual hosts and civil survey lines.

Fixtures within the volume of a wall or kerb share its collision envelope.
The registration sheet uses the game's redistributable typeface. Shapes
are authored in metres; the label data is not used for navigation.
"""
import json
import math
from PIL import Image, ImageFont, ImageDraw
from construction import (
    np, UP, DEST, left, unit, roads, altitude, xyz, frame,
    paint, band, beams, cuboids, Blocks, write_blob,
)

from roadbook import GAME as GAME_PATH

STEEL=paint("9a9fa1",12)
TIN=paint("69757b",12)
IRON=paint("35414a",12)
BLACK=paint("131a1f",12)
RED=paint("af3424",12)
BLUE=paint("145584",12)
OCHRE=paint("e58a29",12)
SIGN=paint("273235",12)
MINT=paint("43ccaa",13)
WARM=paint("fed49a",13)
MILK=paint("f3f5e1",13)
WHITE=paint('e1ded1',1)
CREAM=paint('e2a840',1)


class Decals:
    W,H=2048,1024

    def __init__(self):
        self.sheet=Image.new("RGBA",(self.W,self.H),"#293232")
        self.labels={}
        self.font=ImageFont.truetype(str(GAME_PATH/"assets/fonts/GolosText.ttf"),56)
        self.draw=ImageDraw.Draw(self.sheet)
        self.printed=Blocks(135)
        self.hardware=Blocks(148)
        self.lining=Blocks(240)
        self.lanes=Blocks(184)

    def cut(self,key,x,y,width,height,base):
        assert 0<=x<x+width<=self.W and 0<=y<y+height<=self.H
        assert key not in self.labels
        for rect in self.labels.values():
            a,b,c,d=rect
            assert not (x<c and x+width>a and y<d and y+height>b)
        self.draw.rectangle((x,y,x+width-1,y+height-1),fill=base)
        self.labels[key]=(x+3,y+3,x+width-4,y+height-4)

    def ink(self,s,x,y,width,px,col='#f4f4e7',weight="Bold",*,facade=False):
        def at_size(size):
            if facade:
                return ImageFont.truetype(str(GAME_PATH/"assets/fonts/Exo2-ExtraBold.ttf"),size)
            f=self.font.font_variant(size=size)
            f.set_variation_by_name(weight)
            return f
        face=at_size(px)
        length=face.getlength(s)
        if length>width:
            face=at_size(max(5,int(px*width/length)))
        l,t,r,b=self.draw.textbbox((0,0),s,font=face)
        self.draw.text((x-(l+r)*.5,y-(t+b)*.5),s,font=face,fill=col)

    def plate(self,key,o,into,width,height,slot=3):
        # "into" is the direction from a reader into the painted face.
        right=xyz(left(np.asarray(into)),0.)*(width*.5)
        top=UP*(height*.5)
        u,v,w,h=np.array(self.labels[key])/[self.W,self.H,self.W,self.H]
        uv=np.array([[u,h],[w,h],[w,v],[u,v]])
        q=np.stack([o-right-top,o+right-top,o+right+top,o-right+top])
        self.printed.quads(q,paint("fffef3",slot),uv)

    def lettering(self):
        for i,k in enumerate(["БАСТИОН","ВЕРХОВЬЕ"]):
            x=i*512
            self.cut('gate'+str(i),x,0,512,128,'#163238')
            self.draw.rounded_rectangle((x+10,9,x+501,118),radius=8,outline='#c6d6d3',width=3)
            self.draw.rectangle((x+15,14,x+100,113),fill='#b06931' if i==0 else '#277b9f')
            self.ink("T"+str(i+1),x+58,62,69,55)
            self.ink(k,x+292,48,326,52)
            self.ink('197 м    /    ПЕРЕВАЛ' if i==0 else '122 м    /    ЛЕС',x+293,94,334,24,'#c7e4dc',"Medium")
        for i in range(2):
            x=1024+256*i
            self.cut('out'+str(i),x,0,256,128,'#036652')
            self.draw.rectangle((x+8,8,x+247,119),outline='#a0efce',width=3)
            self.ink("ВЫХОД",x+161 if i==0 else x+95,64,139,48)
            sign=1 if i else -1
            q=x+128+sign*74
            ivory='#fbfef8'
            self.draw.line((q-24*sign,64,q+20*sign,64),ivory,width=9)
            self.draw.polygon([(q+30*sign,64),(q+2*sign,41),(q+2*sign,87)],fill=ivory)
        self.cut("sos",1536,0,128,128,"#b21e11")
        self.draw.rectangle((1545,8,1654,119),outline="#faf4df",width=4)
        self.ink("SOS",1600,66,89,52)
        self.cut("vent",1664,0,128,128,"#191f21")
        for i in range(9):
            y=12+i*13
            self.draw.line((1668,y,1786,y),fill="#8d918b",width=5)
            self.draw.line((1668,y+5,1786,y+5),fill="#58595d",width=2)
        for i in range(2):
            x=1792+i*128
            self.cut('lane'+str(i),x,0,128,128,'#192325')
            self.draw.rectangle((x+9,9,x+118,118),outline="#636967",width=3)
            for h in range(25,107,6):
                for w in range(25,107,6):
                    lit=(abs(w-64)<8 and h<75 or abs(abs(w-64)+h-98)<12 and h>54)
                    if i==1:lit=abs((w-64)**2+(h-64)**2-1390)<250
                    col=('#a2ffb5' if i==0 else '#ff5c32') if lit else '#354145'
                    self.draw.ellipse((x+w-2,h-2,x+w+2,h+2),fill=col)
            if i==1:self.ink("50",x+64,65,56,40)
        self.service_board()
        self.freight()

    def tunnel(self,r,n):
        data=self.hardware
        idx=np.flatnonzero(r.hole)
        t=r.s[idx]
        mid=xyz(r.p[idx],r.y[idx])
        sides=xyz(r.side[idx],0.)
        vertical=np.gradient(r.y[idx],t)
        axis=unit(xyz(r.fwd[idx],vertical))
        width=r.width*.5+.68
        # The parallel lamps of each pair hang from an attached cable
        # tray, set just below the concrete crown.
        for sign in (-1,1):
            hanger=mid+sign*sides*2.83
            for i in [6.628,6.682]:
                foot=hanger+UP*i
                beams(data,foot[:-1],foot[1:],.28 if i>6.67 else .19,.056,IRON,False)
            a=hanger[::2]+UP*6.66
            offset=3.1+3.99*math.sqrt(1.-(2.83/width)**2)-6.66
            beams(data,a,a+UP*(offset+.064),.087,.153,TIN,False)
            # Cornice, cable conduit, water main, stainless saddles.
            wall=mid+sides*(width-.16)*sign
            for h,rad,col in [(2.95,.162,RED),(3.161,.105,STEEL),(3.337,.081,SIGN)]:
                conduit=wall+UP*h
                beams(data,conduit[:-1],conduit[1:],rad,rad,col,False,n=7)
            beams(data,wall[1::2]+UP*2.8,wall[1::2]+UP*3.47,.316,.144,IRON)
            beads=wall[1::2]-sides[1::2]*sign*.158
            for h in (2.84,3.396):
                heads=beads+UP*h
                beams(data,heads,heads-sides[1::2]*sign*.041,.053,.056,STEEL,n=6)
            # Drain covers along the kerb on the inner road edge.
            for sideshift in (.47,.761):
                line=mid+sides*sign*(width-sideshift)
                line[:,1]=altitude(line[:,[0,2]])+.018
                beams(data,line[:-1],line[1:],.036,.014,TIN,False)
            for i in range(1,len(t)-1,3):
                base=wall[i]-sides[i]*sign*.444
                delta=np.linspace(-.71,.71,14)
                cross=base+delta[:,None]*axis[i]
                cross[:,1]=altitude(cross[:,[0,2]])+.02
                beams(data,cross-sides[i]*.125,cross+sides[i]*.125,.066,.028,BLACK)
            # A recessed fire cabinet, a call point and a backlit escape
            # arrow at alternate bays. Keep the whole frame above the kerb.
            for i in range(6 if sign>0 else 13,len(t)-5,16):
                p=wall[i]-sides[i]*sign*.072
                f=axis[i]
                eye=r.side[idx[i]]*sign
                out=xyz(-eye,0.)
                # Reuse the road tangent for the width (even on the bend).
                # Bottom of the housing is flush with the toe board.
                e=p-out*.099
                beams(data,e-f*.79+UP*1.268,e+f*.79+UP*1.268,.213,2.117,RED)
                fg=e+out*.124
                beams(data,fg-f*.70+UP*1.223,fg+f*.70+UP*1.223,.059,1.84,IRON)
                for side in (-1.,1.):
                    front=fg+out*.041+f*side*.339
                    beams(data,front-f*.323+UP*1.224,front+f*.323+UP*1.224,.037,1.781,RED)
                    self.plate('vent',front+out*.021+UP*.696,eye,.431,.259)
                    handle=front-f*.226*side+out*.039
                    beams(data,handle+UP*1.09,handle+UP*1.285,.047,.048,STEEL)
                self.plate("sos",fg+out*.073+UP*1.684,eye,.53,.53)
                head=fg+out*.047+UP*2.509
                beams(data,head-f*.53,head+f*.53,.068,.51,BLACK)
                out_dir=r.fwd[idx[i]]*(-1 if i*2<len(t) else 1)
                k=int(left(eye)@out_dir>0.)
                self.plate("out"+str(k),head+out*.047,eye,.979,.466,4)
        # Expansion joints in the vault, bundled tubes near the shoulder.
        for i in range(2,len(t)-1,4):
            q=np.linspace(0.,np.pi,15)
            arch=mid[i]+(3.1+3.954*np.sin(q))[:,None]*UP+((width-.041)*np.cos(q))[:,None]*sides[i]
            beams(data,arch[:-1],arch[1:],.106,.094,TIN,False)
        # Short paired axial fans in the headroom over the centre marking.
        for i in range(13,len(t)-10,25):
            for side in (-1,1):
                f=axis[i]
                side_vec=sides[i]
                fan=mid[i]+side_vec*.87*side+UP*5.938
                cap=unit(np.cross(side_vec,f))
                if cap[1]<0:cap=-cap
                for shift in (-1.35,1.35):
                    post=fan+f*shift
                    beams(data,post+UP*.448,post+UP*1.34,.31,.324,IRON)
                beams(data,fan-f*1.823,fan+f*1.823,.956,.956,STEEL,True,18)
                for direction in [-1,1]:
                    face=fan+f*direction*1.841
                    along=f*direction
                    beams(data,face-along*.092,face+along*.028,1.037,1.037,TIN,True,18)
                    beams(data,face+along*.027,face+along*.069,.923,.923,BLACK,True,18)
                    beams(data,face+along*.05,face+along*.13,.258,.258,STEEL,True,10)
                    root=face+along*.085
                    for a in np.arange(8)*math.pi*.25:
                        arm=np.cos(a)*cap+np.sin(a)*side_vec
                        cross=-np.sin(a)*cap+np.cos(a)*side_vec
                        beams(data,root+arm*.088,root+arm*.418+cross*.078,.069,.032,TIN)
        # Signs face the actual incoming lane on both portals.
        for i,sign in [(0,1),(-1,-1)]:
            p=mid[i]
            f=r.fwd[idx[i]]*sign
            h=xyz(f,0.)
            across=sides[i]
            centre=p+UP*8.404-h*.163
            beams(self.lining,centre-across*3.009,centre+across*3.009,.24,1.45,STEEL)
            self.plate('gate'+str(n),centre-h*.143,f,5.87,1.354)
            for k in (-1,1):
                q=centre+across*k*4.93
                beams(data,q-across*.688,q+across*.688,.382,1.36,BLACK)
                self.plate('lane'+str(0 if k==sign else 1),q-h*.196,f,1.24,1.24,4)
                upper=q+UP*.866
                beams(data,upper-across*1.475,upper+across*1.475,.393,.165,IRON)
                beams(data,upper-across*1.284-h*.201,upper+across*1.284-h*.201,.045,.099,MILK)

    def service_board(self):
        canvas=self.draw
        # Readouts, industrial labelling and service island number plates.
        for i,k in enumerate(['95','98','ЭНЕРГИЯ','DC']):
            x=i*256
            col=["#edb036","#d83f32","#72d4ae","#88ded3"][i]
            self.cut('power'+str(i),x,128,256,128,'#1c2933')
            self.draw.rectangle((x+5,134,x+250,148),col)
            self.ink(k,x+129,189,208,76)
            self.ink("ТОПЛИВО" if i<2 else "MOTERRAIN   //   EV",x+129,235,216,21,col,'ExtraBold')
        for i,k in enumerate(['БЕНЗИН','ЗАРЯДКА']):
            x=1024+512*i
            self.cut('lcd'+str(i),x,128,512,128,'#142223')
            colour='#f4bf57' if i==0 else '#85efd0'
            self.ink(k,x+89,169,134,30,colour)
            self.ink("ГОТОВО",x+87,218,122,22,"#dde3dd")
            self.ink("0.00",x+320,192,226,107,colour,"Medium")
            self.ink("л" if i==0 else "кВт⋅ч",x+463,219,66,33,colour)
            self.draw.line((x+179,145,x+179,236),'#5f7c7c',3)
        for i in range(8):
            x=i*128
            base='#ab2234' if i<6 else '#12887a'
            self.cut("isle"+str(i),x,256,128,128,base)
            self.draw.rounded_rectangle((x+7,263,x+120,376),radius=6,outline="#eeede8",width=3)
            self.ink("%02d"%(i+1),x+64,320,99,82)
        self.cut("dial",1024,256,256,128,'#1b282e')
        for i in range(16):
            y=264+28*(i//4)
            x=1031+43*(i%4)
            self.draw.rounded_rectangle((x,y,x+41,y+24),radius=3,fill='#536471' if i%4!=3 else '#385749')
            self.ink('123+456-7890X00E'[i],x+21,y+12,26,19)
        self.draw.rectangle((1215,273,1269,371),'#a6aaac')
        self.draw.rectangle((1226,305,1258,331),'#222428')
        for i,col in enumerate(["#298679","#ce3426","#fbad21"]):
            self.draw.ellipse((1221+16*i,345,1233+16*i,357),fill=col)
        for i,k in enumerate(["EV","95","98"]):
            x=1280+i*256
            self.cut("hint"+str(i),x,256,256,128,'#192024')
            self.ink(k,x+68,320,107,82,"#81ead1" if i==0 else "#fdc555")
            self.ink("MOTERRAIN",x+187,302,100,36)
            self.ink("ENERGY",x+187,345,103,23)

    def pumps(self,sites):
        # The pumps use the same metre pivot as station() in foundry.py.
        for x,y,z,yaw,_ in sites['Charge']:
            u,v=frame(yaw)
            def p(a,b,c):
                return xyz([x,z]+a*u+c*v,y+b)
            for i,a in enumerate((-15.,-5.,5.,15.)):
                for s in (-1,1):
                    end=3.952*s
                    num=i*2+int(s>0)
                    self.plate('isle'+str(num),p(a,4.056,s*1.89),-v*s,.918,.918)
                    self.plate('power'+str((2 if i==3 else 0)+int(s>0)),p(a,1.867,s*4.527),-v*s,1.181,.588)
                    self.plate('vent',p(a,.79,s*4.532),-v*s,.85,.306)
                    for side in (-1.,1.):
                        self.plate('lcd'+str(int(i==3)),p(a+.782*side,1.88,end),-u*side,.59,.19,4)
                        self.plate('dial',p(a+.769*side,1.677,end),-u*side,.477,.134)
                        self.plate('hint'+str(0 if i==3 else (1 if s<0 else 2)),p(a+.722*side,.948,end),-u*side,.95,.416)
                        # Curved hose with a snap at the terminal and a
                        # return to the nozzle dock. U-bend clears the plinth.
                        out=a+side*.822
                        path=[]
                        for t in np.linspace(0,1,26):
                            angle=math.pi*t
                            path.append(p(out+side*.117*math.sin(angle),1.69-1.014*math.sin(angle)-.302*t,
                                          end-s*(.47+.442*math.sin(1.26*angle))-.069*s*t))
                        hose=np.array(path)
                        beams(self.hardware,p(a+side*.675,1.69,end-s*.47),hose[0],.088,.096,TIN,n=8)
                        # Compression couplings overlap the round hose ends.
                        tangent=unit(hose[1:]-hose[:-1])
                        beams(self.hardware,hose[:-1]-.005*tangent,hose[1:]+.005*tangent,.042,.042,BLACK,False,9)
                        for j in (0,-1):
                            v1=tangent[j]*(1 if j==0 else -1)
                            beams(self.hardware,hose[j],hose[j]+v1*.061,.065,.065,TIN,n=9)
                            beams(self.hardware,hose[j]+v1*.032,hose[j]+v1*.047,.071,.071,STEEL,n=9)
                        shell=RED if s>0 else OCHRE
                        if i==3:shell=paint('38a693',12)
                        q=p(out,1.534,end-s*.321)
                        heel=p(out,1.407,end-s*.183)
                        beams(self.hardware,hose[-1],heel,.054,.053,IRON,n=9)
                        beams(self.hardware,heel,q,.089,.073,shell,n=8)
                        beams(self.hardware,q,p(a+.669*side,1.492,end-s*.331),.062,.062,STEEL,n=9)
                        guard=p(out,1.39,end-s*.327)
                        beams(self.hardware,guard,q,.028,.029,IRON)
                        beams(self.hardware,heel,guard,.027,.029,IRON)
                        beams(self.hardware,p(out,1.441,end-s*.232),q,.014,.028,STEEL)
                    # Wheel-stop rails and shelters attached to each end.
                    for k in (-1,1):
                        post=p(a+k*.83,.253,s*5.79)
                        beams(self.hardware,post,post+UP*.649,.131,.131,IRON,n=9)
                    q=p(a,.897,s*5.79)
                    beams(self.hardware,q-xyz(.83*u,0.),q+xyz(.83*u,0.),.13,.13,STEEL,n=10)
                # Recessed strip lights run down each lane of the canopy.
                for k in (-1,1):
                    beams(self.hardware,p(a+2.35*k,5.576,-9.41),p(a+2.35*k,5.576,9.41),.163,.095,IRON)
                    for off in (-8.,-3.,2.,7.):
                        beams(self.hardware,p(a+2.35*k,5.496,off-1.),p(a+2.35*k,5.496,off+1.),.105,.073,MILK)
                # Yellow hatch and edge lines follow the real forecourt surface.
                for s in (-1.,1.):
                    for d in (-1.,1.):
                        self.line(p(a+1.23*d,0.,s*7.61),p(a+1.23*d,0.,s*.25),.11,CREAM)
                        self.line(p(a+1.23*d,0.,s*7.61),p(a,0.,s*9.336),.11,CREAM)
                    for j in range(6):
                        b=7.6+j*.264
                        width=1.145-.18*j
                        self.line(p(a-width,0.,s*b),p(a+.28*width,0.,s*(b+.282)),.068,CREAM)
        for x,y,z,yaw,_ in sites['Pylon']:
            u,v=frame(yaw)
            for s in (-1.,1.):
                for i in range(3):
                    self.plate('hint'+str((i+1)%3),xyz([x,z]+u*(s*.87)+v*s*.72,y+8.094-i*.776),-v*s,1.279,.551)

    def line(self,a,b,width,col):
        line=np.linspace(a[[0,2]],b[[0,2]],max(2,math.ceil(np.linalg.norm(b-a)/.71)))
        edge=unit(left(line[-1]-line[0]))*width*.5
        band(self.lanes,xyz(line-edge,altitude(line-edge)+.004),xyz(line+edge,altitude(line+edge)+.004),col)

    def freight(self):
        for i,k in enumerate(["BSL","NORTHERN","ЭКСПОРТ","MINERAL"]):
            x=i*512
            bg=['#e6e2d4','#1f444f','#631f16','#d7d1bd'][i]
            fg=['#262d36','#e6efe5','#ffefcc','#2b353d'][i]
            self.cut('logo'+str(i),x,384,512,128,bg)
            self.ink(k,x+238,434,384,78,fg,'ExtraBold')
            self.ink(["BLACKSTONE   /   LOGISTICS","CARGO   •   SINCE   1971","ТЕРМИНАЛ   05","ВАЛУН   //   ПЕСОК"][i],x+244,488,392,25,fg)
            for dx in (438,458):
                self.draw.polygon([(x+dx,486),(x+dx+21,407),(x+dx+34,407),(x+dx+12,486)],fill=fg)
        for i in range(16):
            x=256*(i%8)
            y=512+i//8*128
            self.cut('code'+str(i),x,y,256,128,'#dddbc9')
            self.ink('BSVU  '+str(473192+i*2497),x+129,y+25,218,32,'#1d2527','ExtraBold')
            self.ink("MAX   30 480 kg",x+129,y+56,198,23,'#353733')
            self.ink("NET   26 720 kg",x+129,y+84,198,23,'#353733')
            for j in range(49):
                seed=1+int(abs(math.cos(j*11.978+2*i))*290)%3
                self.draw.rectangle((x+30+4*j,y+102,x+30+4*j+seed-1,y+117),'#1c2829')
        self.facades()

    def facades(self):
        for i in range(8):
            x=i*256
            self.cut("dock"+str(i),x,768,256,128,'#22343d')
            self.draw.rectangle((x+9,777,x+246,886),outline="#d9e3ea",width=4)
            self.draw.rectangle((x+14,782,x+114,881),fill='#bd5a2a' if i<4 else '#156477')
            self.ink("B" if i<4 else "A",x+64,832,87,78,facade=True)
            self.ink("%02d"%(i%4+1),x+176,831,102,83,facade=True)
        for i,k in enumerate(["КАРЬЕР","ТОПЛИВО","АЭРОКЛУБ","ПРОКАТ"]):
            x=i*512
            self.cut('notice'+str(i),x,896,512,128,['#d48d1f','#9f2438','#225370','#202e33'][i])
            self.ink(k,x+253,945,417,64,facade=True)
            self.ink(["РАБОТАЕТ  ТЕХНИКА","ЗАПРАВКА     •     ЗАРЯДКА","BLACKSTONE   AVIATION","ЛОДКИ     /     РЫБАЛКА"][i],x+251,994,427,25,facade=True)

    def yards(self,sites):
        for k,key in enumerate(['FreightRed','FreightIvory','FreightTeal','FreightBlue']):
            for i,(x,y,z,yaw,_) in enumerate(sites[key]):
                u,v=frame(yaw)
                for side in (-1,1):
                    self.plate('logo'+str(k),xyz([x,z]+u*1.204*side+v*1.94,y+1.285),-u*side,3.719,.952)
                    # Flush with the two ID plates attached to the locking bars.
                    for sign in (-1.,1.):
                        pos=xyz([x,z]+side*6.168*v+.58*sign*u,y+2.12)
                        self.plate('code'+str((k*3+i*7)%16),pos,-v*side,.47,.248)
        for label,width,depth,opening in [
                ('BlueHall',31.,54.,9.6),('Northlight',27.,47.,0.),
                ('ColdStore',19.,38.,0.),('JetBay',59.,55.,9.6),('Strip',36.,29.,0.)]:
            for i,(x,y,z,yaw,_) in enumerate(sites[label]):
                u,v=frame(yaw)
                # Number the warehouse bays over the actual roller doors.
                for side in (-1,1):
                    for direction in (-1,1):
                        a=direction*(width+opening)*.25
                        o=xyz([x,z]+u*a+side*v*(depth*.5+.177),y+6.46)
                        beams(self.hardware,o-xyz(1.34*u,0.),o+xyz(1.34*u,0.),.303,1.237,TIN)
                        dock=(4 if label in ('Strip','JetBay') else 0)+((i*2+int(direction>0))%4)
                        self.plate("dock"+str(dock),o+xyz(v*side*.17,0.),-side*v,2.52,1.123)

    def build(self):
        self.lettering()
        for i,key in enumerate(('pass','timberline')):
            self.tunnel(roads[key],i)
        sites=json.loads((GAME_PATH/'data/blackstone_sites.json').read_text('utf-8'))
        self.pumps(sites)
        self.yards(sites)
        write_blob(DEST/'enamel.bsv',self.sheet.tobytes())
        self.printed.save("decals")
        self.hardware.save("fasteners")
        self.lining.save("tunnel_masonry")
        self.lanes.save("aprons")


if __name__=="__main__":
    Decals().build()
