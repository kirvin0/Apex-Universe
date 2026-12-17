"""Directional occlusion for off-screen water reflections.

Each 64 m tile stores far skyline and nearer wooded bank elevation for
256 azimuths. Local bodies, piers and vegetation refine that field in the
screen pass. No static photograph or camera-oriented sky rectangle.
"""
from construction import *
from landform import emit


def build():
    raw=zstd.ZstdDecompressor().decompress((DEST/"massif.bsv").read_bytes())
    far=np.frombuffer(raw,'u1').reshape(2048,2048,4)
    land=field("altitude","<f")
    tint=field("ground","u1",4)
    latent=field("survey","u1",4)
    sky_height=far[:,:,0].astype('f')*.04+far[:,:,1].astype('f')*(256./25.)
    # Twenty-metre max filters hold on to the crests and canopy tips.
    crown=land+82.*np.square(latent[:,:,3].astype('f')/255.)
    crowns=ndi.maximum_filter(crown[::2,::2],size=7)
    high=ndi.maximum_filter(sky_height,size=6)
    row,col,theta=np.mgrid[:64,:64,:256].astype('f')
    px=col*64.-2016.
    pz=row*64.-2016.
    dx=np.sin(theta*(2.*np.pi/256.))
    dz=np.cos(theta*(2.*np.pi/256.))
    y=np.maximum(10.,land[32::64,32::64])[:,:,None]
    skyline=np.zeros_like(px)
    bank=np.zeros_like(px)
    glint=np.zeros_like(px)
    leaves=np.zeros_like(px)
    for r in np.r_[np.arange(50,720,25),np.geomspace(746.,8850.,63)]:
        x=px+dx*r
        z=pz+dz*r
        ix=np.rint(x*.1+1024.).astype('i4').clip(0,2047)
        iz=np.rint(z*.1+1024.).astype('i4').clip(0,2047)
        level=(high[iz,ix]-y)/r
        sun=far[iz,ix,2].astype('f')*.61+far[iz,ix,3].astype('f')*.4
        if r<6010.:
            near=(abs(x)<2024.) & (abs(z)<2024.)
            ix=np.rint(x*.5+1024.).astype('i4').clip(0,2047)
            iz=np.rint(z*.5+1024.).astype('i4').clip(0,2047)
            grade=(crowns[iz,ix]-y)/r
            bark=tint[2*iz,2*ix,1].astype('f')
            if r<835.:
                add=near&(grade>bank)
                leaves[add]=bark[add]
                bank[add]=grade[add]
            level[near]=grade[near]
            sun[near]=bark[near]
        add=level>skyline
        glint[add]=sun[add]
        skyline[add]=level[add]
    data=np.stack([np.arctan(skyline)*255.,glint,np.arctan(bank)*255.,leaves],axis=-1)
    emit('watershed',np.clip(data,0.,255.).astype('u1'))


if __name__=="__main__":build()
