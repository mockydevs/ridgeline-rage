"""Blender -b --factory-startup -P assets/vehicles/source/truck_cabin.py
Shared right-hand-drive day cab for modern_trucks.BOX_CAB. Coordinates in metres.
"""
import math
import os
import sys
import json
from types import SimpleNamespace
from pathlib import Path

import bpy

sys.path.insert(0, os.path.dirname(__file__))
sys.dont_write_bytecode = True
import cabins as c
from cabins import V, Part, slab, soft, gloss, rx, ry, rod

spec = dict(c.PICKUP, eye=(.61, 2.23, -2.31), floor=1.34, firewall=-3.32,
            rear=-1.7, seat=(.61, 1.55, -2.36), shoulders=(.195, 2.04, -2.29),
            wheel=dict(at=(.61, 1.807, -2.845), radius=.217, tilt=.91),
            stalks=dict(at=(.61, 1.807, -2.925)),
            dash=dict(front=(-3.51, 1.83), crest=(-3.28, 1.928), lip=(-3.19, 1.907),
                      knee=(-3.19, 1.66), foot=(-3.26, 1.51), half=1.12),
            cluster=dict(at=(.61, 1.986, -3.14), tilt=.29, width=.392, height=.15,
                         speed=(-.104, -.004), revs=(.104, -.004), dial=.064),
            screen=dict(at=(.105, 1.92, -3.105), size=(.275, .154), yaw=.32, tilt=.18),
            mirror=dict(at=(.178, 2.481, -3.06), size=(.26, .111), yaw=.43, tilt=.16),
            lever=(0, 1.68, -2.8), handbrake=(.08, 1.67, -2.52), console=1.67,
            speed_max=140, revs_max=3, redline=2.45)


def dash_controls(m, upholstery, selector):
    # Padded fascia above the switch bank with twin contrast seams.
    hide, thread = soft("hide"), soft("stitch")
    for a, b in [(.277,.414), (.809,.958)]:
        slab(upholstery, ((a+b)*.5, 1.865, -3.157), b-a, .067, .074, .013, hide)
        for y in (1.876,1.883):
            c.stitches(upholstery, (a+.008,y,-3.119), (b-.008,y,-3.119), thread,
                       length=.004, gap=.002)
    for side in (-1, 1):
        for y in (1.609, 1.616):
            c.stitches(upholstery, (side*.956,y,-2.86), (side*.956,y,-2.21), thread)
    # Rotary light selector with metal bezel, indexed detents and marks.
    x,y,z = .912,1.756,-3.127
    slab(m,(x,y,z-.028),.194,.123,.072,.016,soft("rubber"))
    c.ring(m,(x,y,z+.013),.041,.003,gloss("steel"),around=32)
    slab(selector,(0,0,.022),.069,.069,.035,.034,soft("wheel"),n=6)
    for i in range(24):
        a = math.tau*i/24
        r = .034
        px,py = r*math.cos(a),r*math.sin(a)
        c.tube(selector,[(px,py,.014),(px,py,.033)],.0014,soft("rubber"),4)
    for i in range(5):
        a = .34+i*.61
        c.tube(m,[(x+r*math.cos(a),y+r*math.sin(a),z+.009) for r in (.046,.052)],.0014,gloss("lit"),5)
    c.tube(selector,[(0,.013,.04),(0,.03,.04)],.002,gloss("lit"),6)
    # Switch pictograms are inlaid in the six rocker faces.
    for i in range(6):
        px = .314 + i*.039
        for j in range(3):
            yy = 1.754 + j*.004
            c.tube(m,[(px-.008,yy,-3.136),(px-.002,yy,-3.136)],.0009,gloss("lit"),4)
        c.tube(m,[(px+.001,1.751,-3.136),(px+.007,1.754,-3.136),
                  (px+.007,1.761,-3.136),(px+.001,1.764,-3.136),(px+.001,1.751,-3.136)],.001,gloss("lit"),4)


def build():
    c.kit.SHARED = True
    c.kit.TINY = 1e-10
    c.clear()
    shell = SimpleNamespace(spec=spec, half_width=lambda y, z, inset: 1.15-inset)
    trim, m, outer = Part(), Part(), Part()
    dark, seal, satin = soft("pk_dash"), soft("rubber"), gloss("steel")
    for fn in (c.dashboard, c.instruments, c.steering_column, c.screen_and_stack, c.pedals, c.console):
        fn(m, shell)
    slab(trim, (0, 1.3, -2.56), 2.3, 1.92, .08, .02, soft("carpet"), rx(-1.571))
    day, berth, bedding = Part(), Part(), Part()
    slab(day, (0, 1.99, -1.69), 2.3, 1.74, .09, .045, soft("pk_cloth"))
    slab(trim, (0, 1.57, -3.38), 2.28, .56, .16, .04, dark)
    slab(trim, (0, 2.813, -2.42), 2.37, 1.87, .09, .05, soft("pk_cloth"), rx(-1.571))
    slab(trim, (0, 2.69, -3.123), 2.28, .298, .39, .045, dark)
    slab(trim, (0, 2.543, -3.253), 2.17, .03, .15, .011, seal)
    mi = spec["mirror"]
    slab(m, (.167, 2.485, -3.083), .295, .14, .042, .019, dark, ry(mi["yaw"]) @ rx(-mi["tilt"]))
    mirrors = {}
    upholstery = Part()
    selector = Part()
    dash_controls(m, upholstery, selector)
    luxury = SimpleNamespace(spec=dict(spec, rough=False))
    # Matching stitched fascia and door pads. The shader's grain and colour
    # change with trim, while the mounting points are common to every cab.
    slab(upholstery, (-.495, 1.82, -3.151), .755, .097, .027, .018, soft("perf"))
    for y in (1.786, 1.794):
        c.stitches(upholstery, (-.855, y, -3.136), (-.135, y, -3.136), soft("stitch"))
    slab(upholstery, (-.492, 1.763, -3.149), .755, .009, .018, .004, satin)
    for side, label in [(1, "MirrorRight"), (-1, "MirrorLeft")]:
        c.seat(upholstery, luxury, side)
        slab(trim, (side*.596, 2.633, -2.91), .75, .193, .043, .022, soft("pk_cloth"), rx(-.11))
        slab(trim, (side*1.096, 2.19, -3.237), .128, .969, .195, .032, dark, rx(.224))
        rod(trim, [(side*1.022, 1.85, -3.411), (side*1.022, 2.58, -3.24)], .019, seal)
        slab(trim, (side*1.113, 2.698, -2.56), .17, .309, 1.27, .024, dark)
        slab(trim, (side*1.114, 2.167, -1.898), .178, 1.27, .462, .032, dark)
        slab(trim, (side*1.103, 1.511, -2.56), .123, .579, 1.54, .04, dark)
        slab(trim, (side*1.098, 1.805, -2.56), .11, .025, 1.54, .01, seal)
        slab(upholstery, (side*1.015, 1.635, -2.53), .115, .098, .741, .027, soft("perf"))
        c.stitches(upholstery, (side*.956, 1.659, -2.863), (side*.956, 1.659, -2.202), soft("stitch"))
        slab(upholstery, (side*1.036, 1.504, -2.575), .045, .147, .746, .034, soft("hide"))
        rod(m, [(side*1.047, 1.755, -2.93), (side*1.017, 1.72, -2.87),
                (side*1.017, 1.72, -2.711), (side*1.047, 1.755, -2.68)], .014, satin)
        rod(m, [(side*1.049, 2.41, -3.139), (side*.997, 2.37, -3.107),
                (side*.997, 2.097, -3.166), (side*1.055, 2.052, -3.202)], .017, dark)
        # Twin arms stay behind the reflecting pane, clear of the sight line.
        x = side*1.342
        for y in (1.934, 2.419):
            rod(outer, [(side*1.14, y, -3.053), (x, y, -3.096), (x, 2.17, -3.096)], .018, seal)
        at = V(x, 2.166, -3.044)
        yaw = -.45 if side == 1 else .68
        rot = ry(yaw)
        slab(outer, at + rot @ V(0, 0, -.054), .274, .458, .098, .045, dark, rot)
        slab(outer, at + rot @ V(0, 0, -.012), .262, .447, .022, .04, seal, rot)
        mirrors[label] = (at, yaw)
        # Parked windscreen wipers.
        x = side*.522
        rod(outer, [(x+.26, 1.88, -3.53), (x, 1.98, -3.503)], .008, seal)
        rod(outer, [(x-.43, 1.977, -3.507), (x+.396, 1.986, -3.507)], .007, seal)
    for i in range(6):
        x = .314 + i*.039
        slab(m, (x, 1.763, -3.155), .034, .06, .034, .006, seal)
        slab(m, (x, 1.78, -3.136), .016, .004, .003, .001, satin)
    # The exterior is culled while driving inside. Restore the cargo outline and
    # side rails behind the driver so the mirrors show the width of the truck.
    slab(day, (0, 2.24, 1.075), 2.45, 2.12, 5.05, .024, soft("white"))
    for side in (-1, 1):
        for y in (1.215, 3.252):
            slab(day, (side*1.228, y, 1.075), .016, .072, 5.05, .006, satin)
    # Full-width sleeper. Independent of the day-cab rear wall and box.
    cloth = soft("pk_cloth")
    slab(berth, (0, 2.10, -.73), 2.35, 1.71, .09, .03, dark)
    slab(berth, (0, 2.82, -1.13), 2.35, .08, 1.09, .02, cloth)
    slab(berth, (0, 1.46, -1.23), 2.26, .35, .91, .035, dark)
    slab(berth, (0, 1.685, -1.23), 2.18, .84, .14, .064, soft("head"), rx(1.571))
    for i in range(9):
        x = (i-4)*.237
        for dx in (-.088,.088):
            c.stitches(bedding, (x+dx,1.82,-.858), (x+dx,2.37,-.858), soft("stitch"),
                       length=.006, gap=.003)
        slab(bedding, (x, 2.074, -.806), .233, .68, .102, .038, soft("perf"))
    for side in [-1, 1]:
        slab(berth, (side*1.13, 2.09, -1.23), .092, 1.57, 1.0, .03, cloth)
        for i in range(5):
            slab(berth, (side*(.858+.047*i), 2.234, -1.63+.023*(i%2)), .054, 1.06, .092, .021, soft("quilt"))
        slab(bedding, (side*.95, 2.12, -1.63), .24, .065, .131, .02, soft("hide"))
    c.COLOURS.update(linen=(.89, .855, .77), denim=(.22, .35, .43), stripe=(.62, .68, .68))
    c.SURFACES.update(linen="Cloth", denim="Cloth", stripe="Cloth")
    grid = [i / 8 for i in range(-8, 9)]
    for side in [-1, 1]:
        def pillow(u, v, sign):
            puff = max(0, (1-u*u)*(1-v*v))**.53
            crease = .007*math.sin(19*u+4*v)*v**4
            return V(.726*side+.295*u*(1-.055*v*v), 1.829+sign*(.011+.08*puff+crease),
                     -1.21+.296*v*(1-.07*u*u)+u*.018*side)
        c.sculpt(berth, grid, grid, lambda u,v: pillow(u,v,1), lambda u,v: pillow(u,v,-1),
                 lambda u,v: soft("linen"), soft("linen"))
    # One continuous, channel-stitched duvet falling over the mattress edge.
    def duvet(u, v, top):
        lip = max(0, (-v-.69)/.31)
        seam = .009*math.cos(6*math.pi*u + .22*math.sin(5*v))
        folds = .012*math.sin(10*u+3*v)+.009*math.sin(4*u-6*v)
        return V(.451*u+.008*math.sin(5*v), 1.76+folds-lip**2*.175+(seam+.061 if top else 0),
                 -1.25+.467*v+.013*math.sin(9*u)-lip*(.047 if top else 0))
    def textile(u,v):
        return soft("stripe" if .68 < abs(u) < .79 or .86 < abs(u) < .91 else "denim")
    c.sculpt(berth, [i/24 for i in range(-24,25)], grid, lambda u,v: duvet(u,v,True),
             lambda u,v: duvet(u,v,False), textile, soft("denim"))
    for i in range(3):
        x = (i-1)*.702
        slab(berth, (x, 2.603, -.947), .692, .331, .36, .024, dark)
        slab(berth, (x, 2.60, -1.134), .669, .31, .03, .018, cloth)
        slab(berth, (x, 2.493, -1.16), .203, .019, .02, .008, satin)
        slab(berth, (x, 2.431, -1.072), .6, .012, .07, .005, soft("lit"))
    rear_tree = c.tree_of([berth, bedding])
    for label, part in [("Sleeper", berth), ("Bolsters", bedding)]:
        c.to_object(label, part, rear_tree, spec)
    moving = c.moving(shell, mirrors)
    moving["LightSelector"] = (selector, (.912,1.756,-3.127), (0.,0.))
    for name, (at, yaw) in mirrors.items():
        moving[name] = (c.rounded_glass(.24, .422, gloss("glass"), .028, True), tuple(at), (0., yaw))
    tree = c.tree_of([trim, m, outer, upholstery])
    c.to_object("DayBox", day, tree, spec)
    c.to_object("Upholstery", upholstery, tree, spec)
    for label, part in (("Cabin", trim), ("Fittings", m), ("Outer", outer)):
        c.to_object(label, part, tree, spec)
    for label, (part, at, rot) in moving.items():
        c.to_object(label, part, None, spec, at, rot)
    path = Path(c.OUT) / "truck_cabin.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_animations=False,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True)
    path.with_suffix(".json").write_text(json.dumps(c.cabin_info(spec), indent=1) + "\n")


if __name__ == "__main__":
    build()
