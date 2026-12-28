"""Draws the lettering and panel lines of the thrusters, VT-01 to VT-05 -> art/thruster1_marks.png, thruster1_dents.png and so on.

    python tools/thrusters_markings.py      (needs Pillow; then run tools/bake_part.py -- thruster1, and the rest)

They're the same shape at different sizes, so everything here is in the units make_thrusters.py draws them in: forward from the middle of
the thruster, and up from the middle of its band, which is 0.5 above its floor. FLAT in bake_part.py has the same bands in metres.
"""
from rails_markings import make

LONG = (-.60, .90)
for tier, size, ahead, mm in ((1, .50, .35, 4), (2, .70, 0, 3), (3, .88, 0, 2.5), (4, 1.05, .13, 2), (5, 1.27, 0, 1.8)):
    def put(what):
        if isinstance(what[0], str):
            return what[0], what[1] * 1000 * size, (what[2] - ahead) * size, what[3] * size
        return [((f - ahead) * size, u * size) for f, u in what]
    name, bold = "VT-0%d" % tier, (.105, .086, .084, .084, .084)[tier - 1]
    side = [(name, bold, .335, .115 if tier == 1 else .043), [(.53, .40), (.53, -.05), (.50, -.10), (.50, -.30)]]                    # where its nose starts to narrow
    if tier == 1:
        side += [("MICRO-THRUST", .034, .335, .030), ("CAUTION", .034, -.210, .100), ("!", .070, -.340, .105), [(-.09, .40), (-.09, -.30)], [(.50, -.035), (.16, -.035)], [(-.09, .03), (-.42, .03)]]
    else:
        side += [(("", "", "TWIN-THRUST", "ROAD-THRUST", "WEDGE-THRUST", "HEAVY-THRUST")[tier], .029, .335, .190), ("CAUTION: HIGH DISCHARGE", .020, .355, -.035), ("!", .038, .190, -.029),
                 [(.50, -.075), (.22, -.075), (.18, -.115), (.18, -.30)], [(.50, .235), (.15, .235)]]
    if tier > 3:
        side += [("SEC-13", .026, .440, -.105)]
    make("thruster%d" % tier, (LONG[0] - ahead) * size, (LONG[1] - ahead) * size, size, [put(w) for w in side], mm=mm)
