"""Curve tools for the V12 composite shell and the hand-trimmed cockpit, in mm."""



def through(points, steps):
    """Cubic interpolation through master sections. Duplicate the end tangent, not the end point."""
    guide = [tuple(p) for p in points]
    out = []
    for i, (a, b) in enumerate(zip(guide, guide[1:])):
        prev = guide[i-1] if i else [2*v - w for v,w in zip(a,b)]
        nxt = guide[i+2] if i+2 < len(guide) else [2*w - v for v,w in zip(a,b)]
        for k in range(steps):
            t = k / steps
            out.append(tuple(x+(y-x)*t*t*(3-2*t)+.5*t*(1-t)*((y-u)*(1-t)-(v-x)*t)
                             for u,x,y,v in zip(prev,a,b,nxt)))
    return out+[guide[-1]]


def fair(points, steps):
    """Uniform cubic B-spline, extrapolate once to interpolate the two boundary rails."""
    pts = [tuple(p) for p in points]
    pts.insert(0, tuple(2*a-b for a,b in zip(*pts[:2])))
    pts.append(tuple(2*a-b for a,b in zip(pts[-1],pts[-2])))
    out = []
    for i in range(len(pts)-3):
        for j in range(steps):
            t = j/steps
            u = 1-t
            blend = (u**3, 4-6*t*t+3*t**3, 4-6*u*u+3*u**3, t**3)
            out.append(tuple(sum(k*v for k,v in zip(blend,values))/6 for values in zip(*pts[i:i+4])))
    return out+[pts[-2]]


def smoothstep(t):
    t = min(1.,max(0.,t))
    return t*t*(3-2*t)


def envelope(a, b, d):
    return max(a,b) + max(0,d-abs(a-b))**2/(4*d)


def section_values(stations, z):
    """Slope limited cubic, preserving the extrema at both crowns."""
    i = next((i for i in range(len(stations) - 1) if z <= stations[i + 1][0]), len(stations) - 2)
    a, b = stations[i : i + 2]
    dz = b[0] - a[0]
    t = min(1.0, max(0.0, (z - a[0]) / dz))

    def slope(k, j):
        if k == 0 or k == len(stations) - 1:
            return (b[j] - a[j]) / dz
        l, m, r = stations[k - 1 : k + 2]
        u = (m[j] - l[j]) / (m[0] - l[0])
        v = (r[j] - m[j]) / (r[0] - m[0])
        return 2 * u * v / (u + v) if u * v > 0 else 0

    return [
        a[j]
        + (b[j] - a[j]) * t * t * (3 - 2 * t)
        + dz * t * (1 - t) * ((1 - t) * slope(i, j) - t * slope(i + 1, j))
        for j in range(1, 7)
    ]
