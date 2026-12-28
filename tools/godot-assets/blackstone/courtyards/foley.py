"""Short non-musical mechanical sounds for equipment. Deterministic loops.
All sustained modes use an integer number of cycles. Impacts wrap through
the seam instead of fading the motor at the end of each revolution.
"""
import numpy as np
from forge import write_new, ASSETS
import struct
RATE=24000

def bank():
    data=bytearray(b'BVS1')
    rng=np.random.default_rng(952671)
    for name,length,drum in [('read',.52,0),('screen',4.,31),('motor',5.,24),('start',.267,0),('winch',3.,15)]:
        n=int(length*RATE)
        t=np.arange(n)/RATE
        def wave(f,phase=0.):
            return np.sin(2*np.pi*(t*f+phase))
        if not drum:
            a=.68*wave(1724 if name=='read' else 968)+.22*wave(3280 if name=='read' else 1894,.1)
            y=np.zeros_like(t)
            for x in ([.022,.177] if name=='read' else [.001]):
                u=t-x
                y+=np.where(u>0,a*np.exp(-22*u)*(1-np.exp(-420*u)),0)
            y+=rng.normal(0,.15,n)*np.exp(-244*t)
        else:
            u=t*drum
            beat=wave(drum,.19+.016*wave(1.))
            y=(.164*beat+.34*wave(2*drum,.03*beat)+.123*wave(3*drum)+.07*wave(4*drum,.29)+.026*wave(20*drum,.088*beat))*(.924+wave(1.)*.081)
            g=rng.normal(0,.15,n)
            ff=np.fft.rfftfreq(n,1/RATE)
            y+=np.fft.irfft(np.fft.rfft(g)/np.sqrt(1+(ff/(1160 if name=='screen' else 590))**4))
            k=152 if name=='screen' else 24 if name=='winch' else 5
            for i in range(k):
                j=(i*round(n/k)+rng.integers(61,456 if name!='screen' else 3953))%n
                f=rng.uniform(186,515)
                p=t[:4864]
                impact=np.sin(2*np.pi*p*f)+.34*np.sin(2*np.pi*p*f*2.35)+rng.normal(0,.532,len(p))
                impulse=impact*np.exp(-rng.uniform(34,112)*p)*np.minimum(1,p*1626)*rng.uniform(.037,.278)
                y[(j+np.arange(len(p)))%n]+=impulse
        result=(np.tanh(y)*27000).astype('<i2').tobytes()
        data.extend(struct.pack('<I',len(result)))
        data.extend(result)
    write_new(ASSETS/'works_sfx.bsv',data)
