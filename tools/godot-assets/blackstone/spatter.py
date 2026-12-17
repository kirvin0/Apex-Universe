"""Directional impact fans, fracturing residue, gravity runnels, caustic beads.

A repeatable 82 cm sample field. The surface shader bends and redistributes
it independently around the driven corner, body tangents and lee side.
"""
import numpy as np
from scipy import ndimage
from detail import N, X, Y, noise, RNG, save


def stamp(field, at, radius, heading, stretch, pigment):
    # A teardrop footprint with an abrupt leading edge and an elongated wake.
    length = max(3, int(radius*(1.4+stretch)))
    y, x = np.mgrid[-length:length+1, -length:length+1]
    dx = (x*np.cos(heading)+y*np.sin(heading))/radius
    dy = (y*np.cos(heading)-x*np.sin(heading))/radius
    dn = dx / (1. + stretch*(dx < 0))
    dn = dn*dn + (dy * (1.-.55*np.minimum(dx, 0)))**2
    new = np.sqrt(np.clip(1.-dn, 0., 1.))
    target = (y+round(at[1])) % N, (x+round(at[0])) % N
    field[target] = np.maximum(field[target], new*pigment)


def spray():
    field = np.zeros_like(X)
    for _ in range(7400):
        pos = RNG.random(2)*N
        width = min(18., .93+RNG.pareto(1.63)*1.66)
        impact = RNG.normal(.0, .24)
        length = min(RNG.exponential(.82), 4.)
        pigment = RNG.uniform(.58, 1.06)
        stamp(field, pos, width, impact, length, pigment)
        if width < 4.6:
            continue
        for _ in range(3+int(width*.38)):
            angle = impact + RNG.normal(0., .52)
            reach = RNG.uniform(.59, 2.98)*(1.+length*.34)*width
            tail = pos - reach*np.array([np.cos(angle), np.sin(angle)])
            stamp(field, tail, width*RNG.uniform(.08, .37), angle, length*.6, pigment)
    return field


def drops():
    field = np.zeros_like(X)
    streak = np.zeros_like(X)
    for _ in range(7700):
        pos = RNG.random(2)*N
        size = min(6., .83 + RNG.pareto(1.49)*1.24)
        stamp(field, pos, size, -1.57, RNG.random()*.38, 1.)
        if size > 4.35:
            # Thin dark sediment lines below a cluster. Positive V faces up.
            length = min(122, round(7.+RNG.exponential(32.)))
            j = np.arange(0, length)
            u = j/length
            q = np.round(pos[0]+np.sin(u*6.4)*.69+u*RNG.normal(0., 2.6)).astype(int)
            r = (round(pos[1])-j) % N
            streak[r, q % N] = 1.-u*.65
            stamp(streak, (q[-1], r[-1]), RNG.uniform(1.2, 3.8), -1.57, .43, .9)
    goo = ndimage.gaussian_filter(streak, sigma=.95, mode='wrap')
    return field, np.maximum(goo*2.,streak*.67)


def warp(field, offset):
    return ndimage.map_coordinates(field, offset, mode="grid-wrap", order=1)


if __name__ == "__main__":
    clay = spray()
    beads, runs = drops()
    fine = noise(117)*.6+noise(246)*.33+noise(456)*.21
    drops_warp = ((Y+fine*.00066)*N, (X+noise(43)*.00155)*N)
    peel = .47+noise(6)*.102+noise(16)*.096+noise(34)*.055+noise(81)*.074
    grain = .43+fine*.177+RNG.normal(size=X.shape)*.072
    save("spray", warp(clay, drops_warp), peel+fine*.053, grain+np.clip(runs, 0., 1.)*.53,
         np.maximum(beads, runs*.24))
