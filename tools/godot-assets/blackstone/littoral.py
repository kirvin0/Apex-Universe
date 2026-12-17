"""Two periodic, directionally spread wind-wave spectra (normal slopes in RG, BA)."""
import numpy as np
from landform import emit


def spectrum(size, peak, seed):
    rng=np.random.default_rng(seed)
    fft=np.fft.fft2
    freq=np.fft.fftfreq(size)*size
    y,x=np.meshgrid(freq,freq,indexing='ij')
    q=x*x+y*y+.1
    fetch=peak*peak
    gust=fft(rng.standard_normal(q.shape))
    density=np.exp(-fetch/q-q/(size**2*.144))/(q*q)
    direction=((x*.77+y*.638)**2/q)**1.96
    phase=gust*np.sqrt(density*(.118+.88*direction))
    dy,dx=(np.fft.ifft2(phase*1j*i).real for i in [x,y])
    return np.stack([dx,dy],-1)/np.std(dx)


if __name__=="__main__":
    data=np.concatenate((spectrum(1024,23,3187),spectrum(1024,52,47)),axis=-1)
    emit('breeze',np.rint(np.clip(128.+data*38.,0.,255.)).astype('u1'))
