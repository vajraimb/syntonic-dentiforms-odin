#!/usr/bin/env python3
"""Generate the robot meshes, spotlight cookie, and 2D title/subtitle textures.

The .dmesh format is the one used by the Syntonic Dentiforms port:
    "dmsh", u32 nverts, u32 ntris,
    nverts * (3 f32 position + u32 octahedral normal),
    ntris * 3 u16 indices.

All meshes are authored in metres-ish units; the robot is 6.6 units tall and
stands on y = 0 (the room floor is at y = -10).
"""
import math
import os
import struct
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MESH_DIR = os.path.join(ROOT, "data", "mesh")
TEX_DIR = os.path.join(ROOT, "data", "tex")
os.makedirs(MESH_DIR, exist_ok=True)
os.makedirs(TEX_DIR, exist_ok=True)


# ----------------------------------------------------------------------------
# small vector helpers

def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def norm(a):
    l = math.sqrt(dot(a, a))
    if l == 0:
        return (0.0, 0.0, 0.0)
    return (a[0] / l, a[1] / l, a[2] / l)


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


# ----------------------------------------------------------------------------
# mesh container

class Mesh:
    def __init__(self):
        self.verts = []   # (x,y,z)
        self.norms = []   # (x,y,z)
        self.tris = []    # (i0,i1,i2)

    def add_vertex(self, p, n):
        self.verts.append(p)
        self.norms.append(n)
        return len(self.verts) - 1

    def add_tri(self, a, b, c):
        self.tris.append((a, b, c))

    def merge(self, other, translate=(0, 0, 0), rotate_z=0.0, rotate_x=0.0):
        base = len(self.verts)
        cz, sz = math.cos(rotate_z), math.sin(rotate_z)
        cx, sx = math.cos(rotate_x), math.sin(rotate_x)
        for p, n in zip(other.verts, other.norms):
            x, y, z = p
            # rotate around Z, then X, then translate
            x, y = x * cz - y * sz, x * sz + y * cz
            y, z = y * cx - z * sx, y * sx + z * cx
            x, y, z = x + translate[0], y + translate[1], z + translate[2]
            nx, ny, nz = n
            nx, ny = nx * cz - ny * sz, nx * sz + ny * cz
            ny, nz = ny * cx - nz * sx, ny * sx + nz * cx
            self.add_vertex((x, y, z), norm((nx, ny, nz)))
        for a, b, c in other.tris:
            self.add_tri(a + base, b + base, c + base)
        return self

    def finish(self):
        # weld is not attempted: the generators already share vertices where
        # smooth shading is wanted and duplicate them where it is not.
        return self


def rebuild_normals(verts, tris, crease_deg=35.0):
    """Return (verts, normals, tris) with outward normals and inward winding.

    The generated lofts have inconsistent cap normals, and some of the stored
    normals point the wrong way.  Rebuild them from the triangles instead:
    make the winding inward (the renderer culls FRONT), then use the negative
    of the winding normal as the outward normal.  Vertices are split at sharp
    edges so boxes and gear teeth keep their facets.
    """
    vol = 0.0
    for a, b, c in tris:
        vol += dot(verts[a], cross(verts[b], verts[c]))
    if vol > 0.0:
        tris = [(a, c, b) for a, b, c in tris]

    fn = []
    fa = []
    for a, b, c in tris:
        n = cross(sub(verts[b], verts[a]), sub(verts[c], verts[a]))
        area = math.sqrt(dot(n, n)) * 0.5
        n = norm(n)
        fn.append((-n[0], -n[1], -n[2]))
        fa.append(max(area, 1e-6))

    inc = [[] for _ in verts]
    for fi, (a, b, c) in enumerate(tris):
        inc[a].append(fi)
        inc[b].append(fi)
        inc[c].append(fi)

    cos_thr = math.cos(math.radians(crease_deg))
    corner = {}
    nv = []
    nn = []
    for vi, faces in enumerate(inc):
        clusters = []
        for fi in faces:
            f = fn[fi]
            placed = False
            for cl in clusters:
                s = cl[0]
                l = math.sqrt(dot(s, s))
                if l > 0.0 and dot(f, (s[0] / l, s[1] / l, s[2] / l)) >= cos_thr:
                    cl[0] = add(s, mul(f, fa[fi]))
                    cl[1].append(fi)
                    placed = True
                    break
            if not placed:
                clusters.append([mul(f, fa[fi]), [fi]])
        for s, fl in clusters:
            n = norm(s)
            idx = len(nv)
            nv.append(verts[vi])
            nn.append(n)
            for fi in fl:
                for k in range(3):
                    if tris[fi][k] == vi:
                        corner[(fi, k)] = idx
    nt = [(corner[(fi, 0)], corner[(fi, 1)], corner[(fi, 2)]) for fi in range(len(tris))]
    return nv, nn, nt


def write_dmesh(name, mesh, flip=False):
    path = os.path.join(MESH_DIR, name + ".dmesh")
    verts, norms, tris = rebuild_normals(mesh.verts, mesh.tris)
    if flip:
        tris = [(a, c, b) for a, b, c in tris]
    if len(verts) > 65535:
        raise ValueError(f"{name}: too many vertices ({len(verts)})")
    with open(path, "wb") as f:
        f.write(b"dmsh")
        f.write(struct.pack("<II", len(verts), len(tris)))
        for p, n in zip(verts, norms):
            n = norm(n)
            denom = abs(n[0]) + abs(n[1]) + abs(n[2])
            if denom == 0:
                ox = oy = 0.0
            else:
                ox, oy = n[0] / denom, n[1] / denom
            ix = max(-32767, min(32767, int(round(ox * 32767.0))))
            iy = max(-32767, min(32767, int(round(oy * 32767.0))))
            packed = (iy & 0xFFFF) << 16 | (ix & 0xFFFF)
            f.write(struct.pack("<fffI", p[0], p[1], p[2], packed))
        for a, b, c in tris:
            f.write(struct.pack("<HHH", a, b, c))
    print(f"  {name:18s} {len(verts):5d} verts {len(tris):5d} tris")


# ----------------------------------------------------------------------------
# rounded rectangle perimeter

def rounded_rect(hx, hz, r, seg_per_part=6):
    """CCW-ish loop of (x,z) around a rounded rectangle centred at origin."""
    r = max(0.0, min(r, min(hx, hz)))
    pts = []

    def arc(cx, cz, a0, a1, n):
        for i in range(n):
            a = a0 + (a1 - a0) * (i / n)
            pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))

    def line(x0, z0, x1, z1, n):
        for i in range(n):
            t = i / n
            pts.append((x0 + (x1 - x0) * t, z0 + (z1 - z0) * t))

    n = seg_per_part
    # right side, going from +z to -z
    line(hx, hz - r, hx, -(hz - r), n)
    # bottom-right corner
    arc(hx - r, -(hz - r), 0.0, -math.pi / 2, n)
    # bottom side
    line(hx - r, -hz, -(hx - r), -hz, n)
    # bottom-left corner
    arc(-(hx - r), -(hz - r), -math.pi / 2, -math.pi, n)
    # left side
    line(-hx, -(hz - r), -hx, hz - r, n)
    # top-left corner
    arc(-(hx - r), hz - r, math.pi, math.pi / 2, n)
    # top side
    line(-(hx - r), hz, hx - r, hz, n)
    # top-right corner
    arc(hx - r, hz - r, math.pi / 2, 0.0, n)
    return pts


# ----------------------------------------------------------------------------
# loft: a stack of rounded-rect rings

def loft(levels, seg_per_part=6, cap_bottom=True, cap_top=True):
    """levels: list of (y, hx, hz, r).  Origin is wherever y=0 is.

    Side vertices are smooth-shaded; cap vertices are duplicated so the caps
    keep a hard edge.
    """
    rings = []
    n = None
    for (y, hx, hz, r) in levels:
        pts = rounded_rect(hx, hz, r, seg_per_part)
        if n is None:
            n = len(pts)
        rings.append((y, pts))

    m = Mesh()
    # side vertices
    idx = []
    for y, pts in rings:
        row = []
        for (x, z) in pts:
            row.append(m.add_vertex((x, y, z), (0, 0, 0)))
        idx.append(row)

    # side quads
    for i in range(len(rings) - 1):
        y0, _ = rings[i]
        y1, _ = rings[i + 1]
        for j in range(n):
            j2 = (j + 1) % n
            a = idx[i][j]
            b = idx[i][j2]
            c = idx[i + 1][j2]
            d = idx[i + 1][j]
            pa, pb, pc, pd = m.verts[a], m.verts[b], m.verts[c], m.verts[d]
            # choose winding so the normal points away from the vertical axis
            fn = norm(cross(sub(pb, pa), sub(pc, pa)))
            mid = ((pa[0] + pb[0] + pc[0] + pd[0]) / 4,
                   (pa[1] + pb[1] + pc[1] + pd[1]) / 4,
                   (pa[2] + pb[2] + pc[2] + pd[2]) / 4)
            radial = norm((mid[0], 0.0, mid[2]))
            if dot(fn, radial) < 0:
                m.add_tri(a, c, b)
                m.add_tri(a, d, c)
            else:
                m.add_tri(a, b, c)
                m.add_tri(a, c, d)

    # smooth normals for side vertices
    accum = [(0.0, 0.0, 0.0)] * len(m.verts)
    for (a, b, c) in m.tris:
        pa, pb, pc = m.verts[a], m.verts[b], m.verts[c]
        fn = cross(sub(pb, pa), sub(pc, pa))
        for k in (a, b, c):
            accum[k] = add(accum[k], fn)
    for i in range(len(m.verts)):
        m.norms[i] = norm(accum[i])

    # caps (duplicated ring + centre, flat normal)
    def cap(y, pts, up):
        normal = (0.0, 1.0 if up else -1.0, 0.0)
        base = len(m.verts)
        for (x, z) in pts:
            m.add_vertex((x, y, z), normal)
        centre = m.add_vertex((0.0, y, 0.0), normal)
        for j in range(n):
            j2 = (j + 1) % n
            a, b = base + j, base + j2
            pa, pb = m.verts[a], m.verts[b]
            fn = norm(cross(sub(pb, pa), sub(m.verts[centre], pa)))
            if (fn[1] > 0) != up:
                m.add_tri(centre, b, a)
            else:
                m.add_tri(centre, a, b)

    if cap_bottom:
        cap(rings[0][0], rings[0][1], False)
    if cap_top:
        cap(rings[-1][0], rings[-1][1], True)
    return m


def rounded_box(w, h, d, r, seg=6, y=0.0):
    hx, hz = w * 0.5, d * 0.5
    return loft([
        (y - h * 0.5, hx, hz, r),
        (y - h * 0.5 + r * 0.5, hx, hz, r),
        (y + h * 0.5 - r * 0.5, hx, hz, r),
        (y + h * 0.5, hx, hz, r),
    ], seg)


# ----------------------------------------------------------------------------
# cylinder along Y, origin at the base

def cylinder(radius, height, seg=24, rings=1, cap_bottom=True, cap_top=True):
    levels = []
    for i in range(rings + 1):
        t = i / rings
        levels.append((height * t, radius, radius, radius))
    # rounded-rect with r=radius is a circle; use many segments
    m = Mesh()
    n = seg * 4
    idx = []
    for (y, hx, hz, r) in levels:
        pts = []
        for j in range(n):
            a = 2 * math.pi * j / n
            pts.append((radius * math.cos(a), radius * math.sin(a)))
        row = []
        for (x, z) in pts:
            row.append(m.add_vertex((x, y, z), (x / radius, 0, z / radius)))
        idx.append(row)
    for i in range(rings):
        for j in range(n):
            j2 = (j + 1) % n
            a, b = idx[i][j], idx[i][j2]
            c, d = idx[i + 1][j2], idx[i + 1][j]
            m.add_tri(a, c, b)
            m.add_tri(a, d, c)
    # caps
    def cap(y, up):
        normal = (0, 1 if up else -1, 0)
        base = len(m.verts)
        for j in range(n):
            a = 2 * math.pi * j / n
            m.add_vertex((radius * math.cos(a), y, radius * math.sin(a)), normal)
        c = m.add_vertex((0, y, 0), normal)
        for j in range(n):
            j2 = (j + 1) % n
            if up:
                m.add_tri(c, base + j2, base + j)
            else:
                m.add_tri(c, base + j, base + j2)
    if cap_bottom:
        cap(0.0, False)
    if cap_top:
        cap(height, True)
    return m


def disc_z(radius, thickness, seg=40):
    """A flat disc lying in XY, thickness along Z, centred at origin."""
    m = Mesh()
    n = seg
    z0, z1 = -thickness * 0.5, thickness * 0.5
    # side
    for j in range(n):
        a0 = 2 * math.pi * j / n
        a1 = 2 * math.pi * (j + 1) / n
        p0 = (radius * math.cos(a0), radius * math.sin(a0), z0)
        p1 = (radius * math.cos(a1), radius * math.sin(a1), z0)
        p2 = (radius * math.cos(a1), radius * math.sin(a1), z1)
        p3 = (radius * math.cos(a0), radius * math.sin(a0), z1)
        i0 = m.add_vertex(p0, (math.cos(a0), math.sin(a0), 0))
        i1 = m.add_vertex(p1, (math.cos(a1), math.sin(a1), 0))
        i2 = m.add_vertex(p2, (math.cos(a1), math.sin(a1), 0))
        i3 = m.add_vertex(p3, (math.cos(a0), math.sin(a0), 0))
        m.add_tri(i0, i1, i2)
        m.add_tri(i0, i2, i3)
    # faces
    for z, nz in ((z0, -1.0), (z1, 1.0)):
        c = m.add_vertex((0, 0, z), (0, 0, nz))
        base = len(m.verts)
        for j in range(n):
            a = 2 * math.pi * j / n
            m.add_vertex((radius * math.cos(a), radius * math.sin(a), z), (0, 0, nz))
        for j in range(n):
            j2 = (j + 1) % n
            if nz > 0:
                m.add_tri(c, base + j, base + j2)
            else:
                m.add_tri(c, base + j2, base + j)
    return m


def sphere(radius, seg=24, rings=16):
    m = Mesh()
    top = m.add_vertex((0, radius, 0), (0, 1, 0))
    bottom = m.add_vertex((0, -radius, 0), (0, -1, 0))
    rows = []
    for i in range(1, rings):
        phi = math.pi * i / rings
        y = radius * math.cos(phi)
        r = radius * math.sin(phi)
        row = []
        for j in range(seg):
            a = 2 * math.pi * j / seg
            x, z = r * math.cos(a), r * math.sin(a)
            row.append(m.add_vertex((x, y, z), norm((x, y, z))))
        rows.append(row)
    for j in range(seg):
        j2 = (j + 1) % seg
        m.add_tri(top, rows[0][j], rows[0][j2])
    for i in range(len(rows) - 1):
        for j in range(seg):
            j2 = (j + 1) % seg
            a, b = rows[i][j], rows[i][j2]
            c, d = rows[i + 1][j2], rows[i + 1][j]
            m.add_tri(a, b, c)
            m.add_tri(a, c, d)
    for j in range(seg):
        j2 = (j + 1) % seg
        m.add_tri(bottom, rows[-1][j2], rows[-1][j])
    return m


def torus(major, minor, seg_major=48, seg_minor=16):
    m = Mesh()
    rows = []
    for i in range(seg_major):
        a = 2 * math.pi * i / seg_major
        ca, sa = math.cos(a), math.sin(a)
        row = []
        for j in range(seg_minor):
            b = 2 * math.pi * j / seg_minor
            cb, sb = math.cos(b), math.sin(b)
            x = (major + minor * cb) * ca
            y = (major + minor * cb) * sa
            z = minor * sb
            n = (cb * ca, cb * sa, sb)
            row.append(m.add_vertex((x, y, z), n))
        rows.append(row)
    for i in range(seg_major):
        i2 = (i + 1) % seg_major
        for j in range(seg_minor):
            j2 = (j + 1) % seg_minor
            a, b = rows[i][j], rows[i][j2]
            c, d = rows[i2][j2], rows[i2][j]
            m.add_tri(a, b, c)
            m.add_tri(a, c, d)
    return m


def gear(radius, thickness, teeth, tooth_depth, hub_radius, hub_height, seg=8):
    """Gear in the XY plane, thickness along Z, centred at origin."""
    m = Mesh()
    r0 = radius - tooth_depth
    r1 = radius
    profile = []
    step = 2 * math.pi / teeth
    for i in range(teeth):
        base = i * step
        # four points: root, rising flank, tip, falling flank
        for frac, rr in ((0.0, r0), (0.18, r1), (0.55, r1), (0.73, r0)):
            a = base + frac * step
            profile.append((rr * math.cos(a), rr * math.sin(a)))

    n = len(profile)
    z0, z1 = -thickness * 0.5, thickness * 0.5
    # front and back faces (flat, normal +/-Z)
    for z, nz in ((z0, -1.0), (z1, 1.0)):
        c = m.add_vertex((0, 0, z), (0, 0, nz))
        base = len(m.verts)
        for (x, y) in profile:
            m.add_vertex((x, y, z), (0, 0, nz))
        for j in range(n):
            j2 = (j + 1) % n
            if nz > 0:
                m.add_tri(c, base + j, base + j2)
            else:
                m.add_tri(c, base + j2, base + j)
    # side wall
    for j in range(n):
        j2 = (j + 1) % n
        x0, y0 = profile[j]
        x1, y1 = profile[j2]
        nn = norm((x0 + x1, y0 + y1, 0))
        nx, ny = nn[0], nn[1]
        a = m.add_vertex((x0, y0, z0), (nx, ny, 0))
        b = m.add_vertex((x1, y1, z0), (nx, ny, 0))
        c = m.add_vertex((x1, y1, z1), (nx, ny, 0))
        d = m.add_vertex((x0, y0, z1), (nx, ny, 0))
        m.add_tri(a, b, c)
        m.add_tri(a, c, d)
    # hub
    hub = disc_z(hub_radius, hub_height, seg=32)
    m.merge(hub)
    return m


# ----------------------------------------------------------------------------
# the robot

def build_robot():
    print("robot meshes:")

    # pelvis: a compact hip block
    write_dmesh("Pelvis", loft([
        (0.0, 0.52, 0.30, 0.10),
        (0.08, 0.58, 0.34, 0.12),
        (0.45, 0.55, 0.32, 0.12),
        (0.55, 0.46, 0.28, 0.10),
    ]))

    # abdomen: three ribs
    write_dmesh("Abdomen", loft([
        (0.00, 0.40, 0.28, 0.09),
        (0.10, 0.47, 0.33, 0.11),
        (0.22, 0.38, 0.26, 0.09),
        (0.34, 0.47, 0.33, 0.11),
        (0.46, 0.38, 0.26, 0.09),
        (0.58, 0.47, 0.33, 0.11),
        (0.75, 0.38, 0.26, 0.09),
    ]))

    # torso: narrow waist flaring into broad shoulders
    write_dmesh("Torso", loft([
        (0.00, 0.40, 0.27, 0.10),
        (0.18, 0.48, 0.30, 0.12),
        (0.45, 0.62, 0.34, 0.16),
        (0.75, 0.82, 0.38, 0.18),
        (0.98, 0.94, 0.40, 0.18),
        (1.12, 0.90, 0.37, 0.16),
        (1.25, 0.74, 0.32, 0.14),
    ]))

    # head: helmet with a slight brow
    write_dmesh("Head", loft([
        (0.00, 0.26, 0.24, 0.08),
        (0.06, 0.34, 0.32, 0.10),
        (0.18, 0.41, 0.36, 0.12),
        (0.55, 0.43, 0.37, 0.13),
        (0.75, 0.40, 0.34, 0.12),
        (0.85, 0.30, 0.26, 0.09),
    ]))

    write_dmesh("FacePlate", rounded_box(0.74, 0.58, 0.10, 0.05, y=0.0))
    write_dmesh("EyeRing", torus(0.205, 0.035))
    write_dmesh("Eye", disc_z(0.16, 0.02), flip=True)
    write_dmesh("Core", sphere(0.16, seg=32, rings=20))

    # antenna: a stem and a bead
    ant = cylinder(0.018, 0.34, seg=16)
    ant.merge(sphere(0.038, seg=16, rings=10), translate=(0, 0.36, 0))
    write_dmesh("Antenna", ant)

    # arms
    write_dmesh("UpperArm", loft([
        (0.00, 0.22, 0.22, 0.07),
        (-0.35, 0.20, 0.20, 0.06),
        (-0.75, 0.17, 0.17, 0.05),
        (-1.10, 0.15, 0.15, 0.05),
    ]))
    write_dmesh("Forearm", loft([
        (0.00, 0.16, 0.16, 0.05),
        (-0.22, 0.20, 0.20, 0.06),
        (-0.55, 0.17, 0.17, 0.05),
        (-0.85, 0.14, 0.14, 0.04),
        (-1.00, 0.11, 0.11, 0.03),
    ]))

    # claw hand: palm + four fingers
    hand = rounded_box(0.24, 0.26, 0.14, 0.04, y=-0.15)
    for i, x in enumerate((-0.09, -0.03, 0.03, 0.09)):
        finger = rounded_box(0.042, 0.22, 0.055, 0.015, y=-0.33)
        hand.merge(finger, translate=(x, 0, 0.01), rotate_x=0.08)
    write_dmesh("Hand", hand)

    # legs
    write_dmesh("Thigh", loft([
        (0.00, 0.25, 0.25, 0.08),
        (-0.30, 0.28, 0.28, 0.09),
        (-0.85, 0.22, 0.22, 0.07),
        (-1.45, 0.18, 0.18, 0.06),
    ]))
    write_dmesh("Shin", loft([
        (0.00, 0.19, 0.19, 0.06),
        (-0.20, 0.23, 0.23, 0.07),
        (-0.55, 0.19, 0.19, 0.06),
        (-1.15, 0.15, 0.15, 0.05),
        (-1.40, 0.13, 0.13, 0.04),
    ]))
    write_dmesh("Foot", rounded_box(0.44, 0.24, 0.86, 0.07, y=-0.12).merge(
        rounded_box(0.36, 0.12, 0.20, 0.04, y=-0.18),
        translate=(0, 0, 0.52)))

    # joints and mechanical bits
    write_dmesh("Joint", sphere(1.0, seg=24, rings=16))
    write_dmesh("Cylinder", cylinder(1.0, 1.0, seg=32, rings=1))

    # chest plate
    write_dmesh("ChestPlate", rounded_box(0.62, 0.96, 0.14, 0.06))

    # gears
    write_dmesh("GearLarge", gear(0.34, 0.10, 18, 0.07, 0.10, 0.16, seg=8))
    write_dmesh("GearSmall", gear(0.20, 0.07, 14, 0.05, 0.06, 0.11, seg=8))

    # spine: a ribbed column at the back
    write_dmesh("Spine", loft([
        (0.00, 0.10, 0.10, 0.04),
        (0.12, 0.13, 0.13, 0.05),
        (0.24, 0.09, 0.09, 0.04),
        (0.36, 0.13, 0.13, 0.05),
        (0.48, 0.09, 0.09, 0.04),
        (0.60, 0.12, 0.12, 0.04),
        (0.72, 0.09, 0.09, 0.04),
    ]))


# ----------------------------------------------------------------------------
# textures

def spot_light():
    W = 512
    img = Image.new("RGBA", (W, W), (0, 0, 0, 255))
    px = img.load()
    for y in range(W):
        for x in range(W):
            nx = (x + 0.5) / W * 2.0 - 1.0
            ny = (y + 0.5) / W * 2.0 - 1.0
            # an elliptical pool, a bit wider than tall
            r = math.sqrt((nx / 0.92) ** 2 + (ny / 0.80) ** 2)
            if r < 0.62:
                v = 0.55
            elif r < 1.0:
                t = (r - 0.62) / 0.38
                v = 0.55 * (1.0 - t * t * (3 - 2 * t))
            else:
                v = 0.0
            # a very low ambient so the room is not pitch black
            v = max(v, 0.02)
            # faint concentric rings, like a fresnel lens
            ring = 1.0 - 0.035 * (0.5 + 0.5 * math.cos(r * 38.0))
            v *= ring
            # slight vertical falloff
            v *= 1.0 - 0.10 * max(0.0, ny)
            c = int(max(0, min(255, v * 255)))
            px[x, y] = (c, c, c, 255)
    img.save(os.path.join(TEX_DIR, "SpotLight.png"))
    print("  SpotLight.png 512x512")


def solid(name, rgba):
    img = Image.new("RGBA", (1, 1), rgba)
    img.save(os.path.join(TEX_DIR, name))
    print(f"  {name} 1x1")


CJK = "/System/Library/Fonts/Hiragino Sans GB.ttc"
LATIN = "/System/Library/Fonts/HelveticaNeue.ttc"


def load_font(path, size, index=0):
    return ImageFont.truetype(path, size, index=index)


def draw_tracked(draw, xy, text, font, fill, tracking=0.0):
    x, y = xy
    for ch in text:
        draw.text((x, y), ch, font=font, fill=fill)
        w = draw.textlength(ch, font=font)
        x += w + tracking
    return x


def subtitle_atlas():
    lines = [
        ("在齿轮停转之前，它已经醒了。", "BEFORE THE GEARS STOP, IT IS ALREADY AWAKE."),
        ("光落在它身上，像一次迟到的问候。", "LIGHT FALLS ON IT LIKE A LATE GREETING."),
        ("胸腔里，有什么东西开始转动。", "INSIDE ITS CHEST, SOMETHING BEGINS TO TURN."),
        ("它抬起手，向没有人的房间致意。", "IT RAISES A HAND TO AN EMPTY ROOM."),
        ("记忆是金属的，因此不会腐烂。", "MEMORY IS METAL, AND THEREFORE DOES NOT ROT."),
        ("每一次眨眼，都是一次校准。", "EVERY BLINK IS A CALIBRATION."),
        ("最后，它学会了等待。", "AT LAST, IT LEARNS TO WAIT."),
    ]
    W, H = 2048, 2048
    row_h = 200
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    f_cn = load_font(CJK, 46)
    f_en = load_font(LATIN, 20)
    f_idx = load_font(LATIN, 13)
    for i, (cn, en) in enumerate(lines):
        y = i * row_h
        # hairline rule
        d.line([(0, y + 8), (1380, y + 8)], fill=(255, 250, 240, 110), width=1)
        # index, right aligned on the rule
        idx = f"{i + 1:02d} / 07"
        tw = d.textlength(idx, font=f_idx)
        d.text((1380 - tw, y - 4), idx, font=f_idx, fill=(190, 186, 176, 190))
        # Chinese
        d.text((0, y + 26), cn, font=f_cn, fill=(250, 247, 238, 255))
        # English, letterspaced
        draw_tracked(d, (2, y + 104), en, f_en, (196, 192, 184, 255), tracking=3.2)
    img.save(os.path.join(TEX_DIR, "Subtitles.png"))
    print("  Subtitles.png 2048x2048")


def title_cards():
    W, H = 1600, 900
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    f_small = load_font(LATIN, 22)
    f_big = load_font(LATIN, 108)
    f_sub = load_font(LATIN, 20)

    draw_tracked(d, (80, 330), "S Y N T O N I C", f_small, (235, 232, 224, 255), tracking=2.0)
    d.text((78, 372), "AUTOMATON", font=f_big, fill=(250, 247, 238, 255))
    d.line([(80, 510), (1520, 510)], fill=(240, 236, 228, 120), width=1)
    draw_tracked(d, (80, 532), "A STUDY IN ONE COLOUR", f_sub, (190, 186, 178, 255), tracking=5.0)
    draw_tracked(d, (80, 566), "ODIN + SOKOL  /  30 SECONDS", f_sub, (150, 147, 140, 255), tracking=3.0)
    img.save(os.path.join(TEX_DIR, "Title.png"))
    print("  Title.png 1600x900")

    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_tracked(d, (80, 330), "S Y N T O N I C", f_small, (235, 232, 224, 255), tracking=2.0)
    d.text((78, 372), "AUTOMATON", font=f_big, fill=(250, 247, 238, 255))
    d.line([(80, 510), (1520, 510)], fill=(240, 236, 228, 120), width=1)
    draw_tracked(d, (80, 532), "A FILM IN ONE COLOUR", f_sub, (190, 186, 178, 255), tracking=5.0)
    draw_tracked(d, (80, 566), "WRITTEN IN ODIN, RENDERED WITH SOKOL", f_sub, (150, 147, 140, 255), tracking=3.0)
    draw_tracked(d, (80, 600), "MMXXVI", f_sub, (150, 147, 140, 255), tracking=6.0)
    img.save(os.path.join(TEX_DIR, "EndCard.png"))
    print("  EndCard.png 1600x900")


def main():
    build_robot()
    print("textures:")
    spot_light()
    solid("White.png", (255, 255, 255, 255))
    solid("Black.png", (0, 0, 0, 255))
    subtitle_atlas()
    title_cards()


if __name__ == "__main__":
    main()
