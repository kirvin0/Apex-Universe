import math
import sys

# [x, y, z] control points of the closed racing line (metres)
PTS = [
    # ---- start / finish: long main straight, heading +X
    [-60,   0,  260],
    [ 90,   0,  260],
    [230,   1,  258],
    # ---- T1: fast right onto the hill
    [330,   3,  240],
    [410,   6,  195],
    # ---- T2-T3: long descending right sweeper down the east side
    [462,   8,  120],
    [452,   6,   35],
    [400,   2,  -35],
    # ---- T4: left kink into the hairpin complex
    [325,  -2,  -60],
    [258,  -4,  -40],
    # ---- T5 the hairpin: 180 deg left, tight
    [200,  -4,  -70],
    [196,  -3, -140],
    # ---- T6 up the hill, blind crest
    [228,   3, -205],
    [196,   8, -272],
    # ---- T7 downhill 180 right at the south end
    [128,   9, -318],
    [ 52,   6, -300],
    # ---- T8-T9: the esses (quick left-right-left)
    [  8,   2, -250],
    [ -46,  -1, -244],
    [ -86,  -2, -282],
    [-142,  -1, -288],
    # ---- T10: medium left onto the back straight, heading -X
    [-196,  1, -252],
    [-286,  1, -246],
    # ---- T11: 90 right climbing into the north-west loop
    [-356,  3, -278],
    [-398,  5, -214],
    # ---- T12: sweeping left back north
    [-362,  4, -140],
    [-372,  0,  -56],
    # ---- T13: left-handed kink, then long fast right
    [-430,  -2,  18],
    [-406,  -1, 108],
    # ---- T14: fast right onto the pit straight
    [-330,   1, 158],
    [-232,   2, 158],
    [-158,   2, 208],
]

N = len(PTS)


def chord(a, b):
    return max(1e-3, math.dist(a, b) ** 0.5)


def catmull(p0, p1, p2, p3, t):
    t0 = 0.0
    t1 = t0 + chord(p0, p1)
    t2 = t1 + chord(p1, p2)
    t3 = t2 + chord(p2, p3)
    tt = t1 + t * (t2 - t1)

    def A(a, b, ta, tb, u):
        w = (tb - u) / (tb - ta)
        return tuple(a[k] * w + b[k] * (1 - w) for k in range(3))

    A1 = A(p0, p1, t0, t1, tt)
    A2 = A(p1, p2, t1, t2, tt)
    A3 = A(p2, p3, t2, t3, tt)
    B1 = A(A1, A2, t0, t2, tt)
    B2 = A(A2, A3, t1, t3, tt)
    return A(B1, B2, t1, t2, tt)


def sample(steps_per_seg=30):
    out = []
    for i in range(N):
        p0, p1 = PTS[(i - 1) % N], PTS[i]
        p2, p3 = PTS[(i + 1) % N], PTS[(i + 2) % N]
        for s in range(steps_per_seg):
            out.append(catmull(p0, p1, p2, p3, s / steps_per_seg))
    return out


P = sample()
M = len(P)
length = sum(math.dist(P[i], P[(i + 1) % M]) for i in range(M))
planar = sum(math.hypot(P[i][0] - P[(i + 1) % M][0], P[i][2] - P[(i + 1) % M][2]) for i in range(M))
print(f"samples={M}  3D length={length:.1f} m  planar={planar:.1f} m")

gap = int(M * 55 / planar)  # skip samples closer than ~55 m of arc
best = (1e9, None)
for i in range(M):
    for j in range(i + 1, M):
        d_arc = min(abs(i - j), M - abs(i - j))
        if d_arc < gap:
            continue
        d = math.hypot(P[i][0] - P[j][0], P[i][2] - P[j][2])
        if d < best[0]:
            best = (d, (round(P[i][0]), round(P[i][2]), round(P[j][0]), round(P[j][2])))
print(f"min neck clearance: {best[0]:.1f} m  between {best[1]}")

# curvature via circumscribed circle over a +-ws sample window
ws = max(3, int(M * 9 / planar))
radii = []
for i in range(M):
    a, b, c = P[(i - ws) % M], P[i], P[(i + ws) % M]
    d1 = math.hypot(a[0] - b[0], a[2] - b[2])
    d2 = math.hypot(b[0] - c[0], b[2] - c[2])
    d3 = math.hypot(a[0] - c[0], a[2] - c[2])
    s = (d1 + d2 + d3) / 2
    ar = s * (s - d1) * (s - d2) * (s - d3)
    if ar <= 0 or min(d1, d2, d3) < 1e-3:
        radii.append((i, 1e9))
        continue
    k = 4 * math.sqrt(ar) / (d1 * d2 * d3)
    radii.append((i, 1 / k if k > 1e-7 else 1e9))

corners = []
for i in range(len(radii)):
    r = radii[i][1]
    win = [radii[j][1] for j in range(max(0, i - 10), min(len(radii), i + 10))]
    if r <= min(win) + 1e-9 and r < 220:
        if corners and radii[i][0] - corners[-1][0] < 25:
            if r < corners[-1][1]:
                corners[-1] = (radii[i][0], r)
        else:
            corners.append((radii[i][0], r))

# heading change per corner region
def yaw_at(i):
    a, b = P[(i - 3) % M], P[(i + 3) % M]
    return math.atan2(b[0] - a[0], b[2] - a[2])

cum = [0.0]
for i in range(M):
    cum.append(cum[-1] + math.hypot(P[i][0]-P[(i+1)%M][0], P[i][2]-P[(i+1)%M][2]))
print(f"\n{len(corners)} corners:")
for n, (idx, r) in enumerate(corners, 1):
    k = ws * 2
    a, b = P[(idx - k) % M], P[(idx + k) % M]
    dyaw = math.degrees(math.atan2(b[0]-a[0], b[2]-a[2]) - math.atan2(
        P[(idx - k) % M][0]-P[(idx - k*2) % M][0], P[(idx-k)%M][2]-P[(idx-k*2)%M][2]))
    dyaw = (dyaw + 180) % 360 - 180
    turn = "L" if dyaw > 0 else "R"
    print(f"  T{n:<2d} s={cum[idx]:6.0f} m  R={r:6.1f} m  {turn}{abs(dyaw):3.0f}deg  "
          f"at ({P[idx][0]:6.0f},{P[idx][2]:6.0f})  y={P[idx][1]:5.1f}  "
          f"vmax(12 m/s^2)={min(math.sqrt(12*r)*3.6,320):5.0f} km/h")
tight = min(r for _, r in corners)
print(f"tightest corner R={tight:.1f} m   top speed section straight len est")
ys = [p[1] for p in P]
print("elevation:", f"min={min(ys):.1f} max={max(ys):.1f} range={max(ys)-min(ys):.1f}")
