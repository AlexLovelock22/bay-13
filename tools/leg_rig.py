"""How the walker legs' pieces hang together. make_leg.py builds them and make_parts.py poses them standing. RCLegSize in the game has the
same numbers (build/leg_size.gd).

Everything is (out from the robot, up) in metres, and degrees. A leg's own origin is the middle of its first cell.
"""
from math import cos, sin, radians, degrees, atan2, hypot

YAW = (-.03, .0)        # joint 0, an upright axis just in front of the mount: swings the leg forwards and backwards


def turn(p, angle):
    c, s = cos(radians(angle)), sin(radians(angle))
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c)


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


class Leg:
    def __init__(self, girth, thigh, shin, stand, wide=1.0, apart=0.0):
        self.GIRTH, self.WIDE = girth, wide                              # how many times as thick as it's drawn in make_leg.py, and as wide besides
        self.HIP = (.2 + .27 * girth, .0)                                # joint 1, from joint 0: lifts the thigh
        self.THIGH = thigh                                               # joint 1 to joint 2, the knee
        self.SHIN = shin                                                 # joint 2 to joint 3, the ankle
        self.ANKLE = .30 * girth                                         # joint 3's height above the sole
        self.STRUT_BACK = (self.HIP[0] - .08 * girth, .29 * girth)       # where the gas strut is pinned: on the shoulder, from joint 0
        self.STRUT_FRONT = (.0, .25 * girth)                             # and on the knee's horns, from joint 2, turning with the shin
        self.STRUTS = (apart, -apart) if apart else (0.0,)               # how far to the side each strut is
        self.STAND = stand                                               # standing: how far the thigh points up, and how far the shin's foot end swings out

    def pose(self, thigh, shin):
        """Where each piece goes, and how far it's turned: {name: ((out, up), degrees)}. And the strut's length."""
        hip = add(YAW, self.HIP)
        knee = add(hip, turn((self.THIGH, 0), thigh))
        ankle = add(knee, turn((0, -self.SHIN), shin))
        back, front = add(YAW, self.STRUT_BACK), add(knee, turn(self.STRUT_FRONT, shin))
        lean = degrees(atan2(front[1] - back[1], front[0] - back[0]))
        return {"Mount": ((0, 0), 0), "Shoulder": (YAW, 0), "Thigh": (hip, thigh), "Shin": (knee, shin), "Ankle": (ankle, 0), "Foot": (ankle, 0),
                "StrutBody": (back, lean), "StrutRod": (front, lean)}, hypot(front[0] - back[0], front[1] - back[1])


TIERS = {3: Leg(1.5, 1.17, 1.30, (36, 20), .88), 4: Leg(1.9, 1.444, 1.49, (36, 20)), 5: Leg(2.2, 1.80, 1.84, (35, 16), apart=.115)}  # tier 4's was there first


if __name__ == "__main__":
    for tier, leg in TIERS.items():
        at, length = leg.pose(*leg.STAND)
        print("tier", tier, "standing:", {n: (round(p[0], 4), round(p[1], 4)) for n, (p, _) in at.items()}, "sole %.4f strut %.2f, of the %.2f its two parts reach" % (at["Ankle"][0][1] - leg.ANKLE, length, (1.006 if tier == 5 else .916) * leg.GIRTH))
