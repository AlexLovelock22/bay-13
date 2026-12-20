"""How the walker leg's pieces hang together. make_leg.py builds them, make_parts.py poses them standing.

Everything is (out from the robot, up) in metres, and degrees. The leg's own origin is the middle of its first cell.
"""
from math import cos, sin, radians, degrees, atan2, hypot

YAW = (-.03, .0)        # joint 0, an upright axis just in front of the mount: swings the leg forwards and backwards
HIP = (.713, .0)        # joint 1, from joint 0: lifts the thigh
THIGH = 1.444            # joint 1 to joint 2, the knee
SHIN = 1.49             # joint 2 to joint 3, the ankle
ANKLE = .57             # joint 3's height above the sole
STRUT_BACK = (.561, .551) # where the gas strut is pinned: on the shoulder, from joint 0
STRUT_FRONT = (.0, .475) # and on the knee's horns, from joint 2, turning with the shin
STRUT_REACH = (1.00, 1.65) # the shortest and longest the strut goes

STAND = (36, 20)        # standing: how far the thigh points up, and how far the shin's foot end swings out


def turn(p, angle):
    c, s = cos(radians(angle)), sin(radians(angle))
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c)


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


def pose(thigh, shin):
    """Where each piece goes, and how far it's turned: {name: ((out, up), degrees)}. And the strut's length."""
    hip = add(YAW, HIP)
    knee = add(hip, turn((THIGH, 0), thigh))
    ankle = add(knee, turn((0, -SHIN), shin))
    back, front = add(YAW, STRUT_BACK), add(knee, turn(STRUT_FRONT, shin))
    lean = degrees(atan2(front[1] - back[1], front[0] - back[0]))
    return {"LegMount": ((0, 0), 0), "LegShoulder": (YAW, 0), "LegThigh": (hip, thigh), "LegShin": (knee, shin), "LegAnkle": (ankle, 0), "LegFoot": (ankle, 0),
            "LegStrutBody": (back, lean), "LegStrutRod": (front, lean)}, hypot(front[0] - back[0], front[1] - back[1])


if __name__ == "__main__":
    for thigh in range(-20, 66, 15):
        print(thigh, ["%d: %.2f" % (shin, pose(thigh, shin)[1]) for shin in range(-30, 71, 20)])
    at, length = pose(*STAND)
    print("standing: ankle", at["LegAnkle"][0], "sole", at["LegAnkle"][0][1] - ANKLE, "strut", length)
