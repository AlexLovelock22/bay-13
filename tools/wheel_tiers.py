"""The sizes of the wheels that make_wheels.py makes, for it and wheels_markings.py. The tier 4 one, WH-04, has its own (make_wheel.py).

All in metres, from the middle of the tyre: out is away from the robot, and side is towards it. Radii of the rim and its blades are
the WH-04's, times `rim` / 0.548.
"""
import math


class Wheel:
    def __init__(self, **sizes):
        self.__dict__.update(sizes)
        self.k = self.rim / .548
        # Where the suspension hinges at rest (side, up), as build/wheel_size.gd works them out. RCTiers.OWN has the same sizes as SIZES
        self.upper_hinge, self.lower_hinge = (self.face - .105, .15), (self.face - .105, -self.low)
        self.upper_joint, self.lower_joint = (self.knuckle, self.joint), (self.knuckle, -self.joint)
        self.shock_top = (self.face - .1475, .185)
        self.shaft = (self.face - .1345, self.knuckle + .0475)                # from the plate to the knuckle, at SHAFT
        self.foot = tuple(a + (b - a) * ALONG for a, b in zip(self.lower_hinge, self.lower_joint))
        self.shock = math.dist(self.foot, self.shock_top)
        self.spring = self.shock - .087 - .036

    def dish(self, r):
        """How far out the blades are, at a radius."""
        t = min(max((r / self.k / .75 - .15) / .46, 0), 1)
        return self.deep + (self.edge - self.deep) * t ** 1.5

    def swept(self, r):
        """How far round a blade has curved by then."""
        return -self.sweep * max((r / self.k - .165) / .29, 0) ** 1.35


ALONG, SHAFT = .58, -.030                                                     # how far down the lower arm the shock stands; how far forward the drive shaft is, to miss the shock
# radius, half its width; the tread's height, slant and half length; the rim; its blades from deep (hub) to edge, and how much they sweep;
# where the wall behind them is; the block's face, and the middle, joints and lower hinge of the knuckle
SIZES = {
    1: Wheel(radius=.485, half=.300, tread=.026, slant=.0, long=.36, rim=.292, deep=.235, edge=.262, sweep=.0, back=.160, face=.82, knuckle=.330, joint=.120, low=.130),
    2: Wheel(radius=.490, half=.360, tread=.032, slant=.30, long=.36, rim=.312, deep=.265, edge=.312, sweep=.28, back=.180, face=.885, knuckle=.375, joint=.155, low=.160),
    3: Wheel(radius=.750, half=.400, tread=.046, slant=.46, long=.37, rim=.520, deep=.265, edge=.345, sweep=.46, back=.130, face=1.04, knuckle=.555, joint=.200, low=.1725),
    5: Wheel(radius=.750, half=.530, tread=.0525, slant=.85, long=.37, rim=.552, deep=.375, edge=.500, sweep=.80, back=.200, face=1.3125, knuckle=.7125, joint=.2175, low=.1725),
}
MAIN = math.radians(52)                                                       # the first blade's angle from the top
