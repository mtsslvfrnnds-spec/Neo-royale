#!/usr/bin/env python3
"""
Builds a smooth, stylized 3D Sci-Fi Battle Royale Drop Ship (.glb, glTF 2.0 binary)
inspired by Neo Royale's official lobby drop ship (sleek white & light-slate fuselage,
dark tinted cockpit glass, swept high wings, twin glowing cyan thrusters, rear drop ramp).

Coordinate convention (glTF / Godot):
  +X = right, +Y = up, -Z = forward (nose points toward -Z, rear ramp toward +Z)
Length ~24 m, wingspan ~22 m, height ~6.2 m.
"""

import json
import math
import os
import struct
import numpy as np


def make_loft(stations, rings=24, cap_start=True, cap_end=True):
    """
    stations: list of (z, cx, cy, rx, ry, power) tuples.
    Creates a smooth superellipse loft with outward vertex normals.
    """
    verts = []
    norms = []
    indices = []

    n_st = len(stations)
    ring_pts = []
    for z, cx, cy, rx, ry, pw in stations:
        pts = []
        for i in range(rings):
            ang = 2.0 * math.pi * i / rings
            ca, sa = math.cos(ang), math.sin(ang)
            sx = math.copysign(abs(ca) ** pw, ca)
            sy = math.copysign(abs(sa) ** pw, sa)
            x = cx + rx * sx
            y = cy + ry * sy
            pts.append(np.array([x, y, z], dtype=np.float32))
        ring_pts.append(pts)

    # Vertices
    for s in range(n_st):
        for i in range(rings):
            verts.append(ring_pts[s][i])

    # Quads -> triangles (CCW outward)
    for s in range(n_st - 1):
        for i in range(rings):
            ni = (i + 1) % rings
            a = s * rings + i
            b = s * rings + ni
            c = (s + 1) * rings + ni
            d = (s + 1) * rings + i
            indices.extend([a, d, c, a, c, b])

    if cap_start:
        z0, cx0, cy0 = stations[0][0], stations[0][1], stations[0][2]
        c_idx = len(verts)
        verts.append(np.array([cx0, cy0, z0], dtype=np.float32))
        for i in range(rings):
            ni = (i + 1) % rings
            indices.extend([c_idx, i, ni])

    if cap_end:
        zn, cxn, cyn = stations[-1][0], stations[-1][1], stations[-1][2]
        c_idx = len(verts)
        verts.append(np.array([cxn, cyn, zn], dtype=np.float32))
        base = (n_st - 1) * rings
        for i in range(rings):
            ni = (i + 1) % rings
            indices.extend([c_idx, base + ni, base + i])

    v_arr = np.array(verts, dtype=np.float32)
    i_arr = np.array(indices, dtype=np.uint32)
    n_arr = compute_smooth_normals(v_arr, i_arr)
    return v_arr, n_arr, i_arr


def make_wing(root_pts, tip_pts):
    """
    Swept airfoil wing between root_pts and tip_pts (each is list of 3D points forming closed airfoil loop).
    """
    m = len(root_pts)
    verts = [np.array(p, dtype=np.float32) for p in root_pts] + [np.array(p, dtype=np.float32) for p in tip_pts]
    indices = []
    for i in range(m):
        ni = (i + 1) % m
        a = i
        b = ni
        c = m + ni
        d = m + i
        indices.extend([a, b, c, a, c, d])
    # Cap tip
    tip_center = np.mean([np.array(p, dtype=np.float32) for p in tip_pts], axis=0)
    tc_idx = len(verts)
    verts.append(tip_center)
    for i in range(m):
        ni = (i + 1) % m
        indices.extend([tc_idx, m + i, m + ni])
    # Cap root
    root_center = np.mean([np.array(p, dtype=np.float32) for p in root_pts], axis=0)
    rc_idx = len(verts)
    verts.append(root_center)
    for i in range(m):
        ni = (i + 1) % m
        indices.extend([rc_idx, ni, i])

    v_arr = np.array(verts, dtype=np.float32)
    i_arr = np.array(indices, dtype=np.uint32)
    n_arr = compute_smooth_normals(v_arr, i_arr)
    return v_arr, n_arr, i_arr


def airfoil_section(x, y_center, z_le, chord, thickness, flip_x=False):
    """Returns 12-point smooth airfoil loop at x."""
    pts = []
    # Top surface from leading edge to trailing edge, then bottom back
    n_half = 6
    for k in range(n_half):
        t = k / (n_half - 1)
        z = z_le + t * chord
        yt = 5.0 * thickness * (0.2969 * math.sqrt(max(t, 1e-6)) - 0.1260 * t - 0.3516 * t**2 + 0.2843 * t**3 - 0.1015 * t**4)
        pts.append([x, y_center + yt, z])
    for k in range(n_half - 2, 0, -1):
        t = k / (n_half - 1)
        z = z_le + t * chord
        yt = 5.0 * thickness * (0.2969 * math.sqrt(max(t, 1e-6)) - 0.1260 * t - 0.3516 * t**2 + 0.2843 * t**3 - 0.1015 * t**4)
        pts.append([x, y_center - yt * 0.65, z])
    if flip_x:
        pts.reverse()
    return pts


def make_box(cx, cy, cz, sx, sy, sz, rot_x=0.0, rot_z=0.0):
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    corners = np.array([
        [-hx, -hy, -hz], [hx, -hy, -hz], [hx, hy, -hz], [-hx, hy, -hz],
        [-hx, -hy,  hz], [hx, -hy,  hz], [hx, hy,  hz], [-hx, hy,  hz],
    ], dtype=np.float32)
    if rot_x != 0.0:
        c, s = math.cos(rot_x), math.sin(rot_x)
        rx = np.array([[1, 0, 0], [0, c, -s], [0, s, c]], dtype=np.float32)
        corners = corners @ rx.T
    if rot_z != 0.0:
        c, s = math.cos(rot_z), math.sin(rot_z)
        rz = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], dtype=np.float32)
        corners = corners @ rz.T
    corners += np.array([cx, cy, cz], dtype=np.float32)
    faces = [
        (0, 3, 2, 1), (4, 5, 6, 7),
        (0, 1, 5, 4), (2, 3, 7, 6),
        (0, 4, 7, 3), (1, 2, 6, 5),
    ]
    verts, norms, indices = [], [], []
    for f in faces:
        base = len(verts)
        p0, p1, p2, p3 = [corners[idx] for idx in f]
        n = np.cross(p1 - p0, p2 - p0)
        ln = np.linalg.norm(n)
        n = n / ln if ln > 1e-6 else np.array([0, 1, 0], dtype=np.float32)
        for p in (p0, p1, p2, p3):
            verts.append(p)
            norms.append(n)
        indices.extend([base, base + 1, base + 2, base, base + 2, base + 3])
    return np.array(verts, dtype=np.float32), np.array(norms, dtype=np.float32), np.array(indices, dtype=np.uint32)


def compute_smooth_normals(verts, indices):
    norms = np.zeros_like(verts, dtype=np.float32)
    tris = indices.reshape(-1, 3)
    v0 = verts[tris[:, 0]]
    v1 = verts[tris[:, 1]]
    v2 = verts[tris[:, 2]]
    fn = np.cross(v1 - v0, v2 - v0)
    for k in range(3):
        np.add.at(norms, tris[:, k], fn)
    lens = np.linalg.norm(norms, axis=1, keepdims=True)
    lens = np.maximum(lens, 1e-6)
    return (norms / lens).astype(np.float32)


def merge_meshes(mesh_list):
    v_all, n_all, i_all = [], [], []
    offset = 0
    for v, n, idx in mesh_list:
        v_all.append(v)
        n_all.append(n)
        i_all.append(idx + offset)
        offset += len(v)
    return np.vstack(v_all), np.vstack(n_all), np.concatenate(i_all)


def build_dropship():
    white_parts = []
    slate_parts = []
    glass_parts = []
    cyan_glow_parts = []

    # 1. Main sculpted aerodynamic fuselage (nose at z=-11.8, tail at z=+11.2)
    fuselage_stations = [
        (-11.8, 0.0, -0.35, 0.18, 0.14, 0.90),
        (-11.1, 0.0, -0.25, 0.95, 0.62, 0.85),
        (-9.8,  0.0, -0.05, 1.85, 1.15, 0.80),
        (-7.8,  0.0,  0.22, 2.55, 1.65, 0.78),
        (-5.0,  0.0,  0.42, 2.95, 2.02, 0.76),
        (-1.5,  0.0,  0.50, 3.05, 2.15, 0.76),
        ( 2.5,  0.0,  0.48, 2.90, 2.05, 0.78),
        ( 6.2,  0.0,  0.55, 2.40, 1.68, 0.80),
        ( 9.2,  0.0,  0.78, 1.65, 1.12, 0.85),
        (11.2,  0.0,  0.98, 0.85, 0.55, 0.90),
    ]
    white_parts.append(make_loft(fuselage_stations, rings=28))

    # 2. Dorsal spine fairing (white top ridge)
    spine_stations = [
        (-5.5, 0.0, 2.18, 0.45, 0.25, 0.85),
        (-2.0, 0.0, 2.52, 1.15, 0.58, 0.78),
        ( 3.0, 0.0, 2.42, 1.05, 0.52, 0.78),
        ( 7.5, 0.0, 2.02, 0.62, 0.34, 0.85),
        ( 9.8, 0.0, 1.62, 0.22, 0.16, 0.90),
    ]
    white_parts.append(make_loft(spine_stations, rings=18))

    # 3. Sleek dark tinted cockpit canopy (curved glass on nose)
    cockpit_stations = [
        (-10.1, 0.0, 0.48, 0.55, 0.30, 0.88),
        (-8.9,  0.0, 0.98, 1.48, 0.68, 0.82),
        (-7.2,  0.0, 1.48, 1.85, 0.82, 0.80),
        (-5.4,  0.0, 1.66, 1.55, 0.66, 0.82),
        (-4.2,  0.0, 1.58, 0.72, 0.32, 0.88),
    ]
    glass_parts.append(make_loft(cockpit_stations, rings=20))

    # 4. Swept high wings (left & right) + upturned winglets
    for side in (-1.0, 1.0):
        flip = side < 0.0
        root = airfoil_section(side * 2.55, 1.38, -2.6, 5.8, 0.68, flip_x=flip)
        mid  = airfoil_section(side * 7.80, 1.75, -0.4, 3.8, 0.42, flip_x=flip)
        tip  = airfoil_section(side * 11.4, 2.05,  1.2, 2.1, 0.24, flip_x=flip)
        white_parts.append(make_wing(root, mid))
        white_parts.append(make_wing(mid, tip))

        # Upturned winglet (dark slate)
        wl_root = airfoil_section(side * 11.2, 2.05, 1.25, 2.0, 0.22, flip_x=flip)
        wl_tip  = airfoil_section(side * 12.1, 3.45, 2.10, 1.15, 0.14, flip_x=flip)
        slate_parts.append(make_wing(wl_root, wl_tip))

        # Wingtip cyan nav glow strip
        cyan_glow_parts.append(make_box(side * 11.65, 2.75, 1.95, 0.18, 1.1, 0.35, rot_z=side * -0.45))

        # Twin V-tail stabilizers
        t_root = airfoil_section(side * 1.15, 1.45, 6.8, 3.6, 0.36, flip_x=flip)
        t_tip  = airfoil_section(side * 4.40, 3.95, 8.8, 1.85, 0.20, flip_x=flip)
        slate_parts.append(make_wing(t_root, t_tip))

    # 5. Twin sculpted engine nacelles (under-wing pods) + glowing cyan thruster cores
    for side in (-1.0, 1.0):
        ex = side * 4.85
        ey = 0.55
        nacelle = [
            (-3.4, ex, ey, 0.65, 0.58, 0.88),
            (-2.4, ex, ey, 1.12, 1.02, 0.85),
            ( 0.5, ex, ey, 1.18, 1.08, 0.85),
            ( 3.2, ex, ey, 1.06, 0.96, 0.88),
            ( 4.6, ex, ey, 0.82, 0.75, 0.92),
        ]
        slate_parts.append(make_loft(nacelle, rings=22))

        # Outer white cowling ring
        cowl = [
            (-2.2, ex, ey, 1.24, 1.14, 0.85),
            ( 1.2, ex, ey, 1.24, 1.14, 0.85),
        ]
        white_parts.append(make_loft(cowl, rings=22, cap_start=False, cap_end=False))

        # Glowing cyan intake ring + rear thruster nozzle core
        intake_glow = [
            (-3.48, ex, ey, 0.56, 0.50, 0.92),
            (-3.20, ex, ey, 0.68, 0.60, 0.92),
        ]
        cyan_glow_parts.append(make_loft(intake_glow, rings=20))

        nozzle_glow = [
            (4.35, ex, ey, 0.72, 0.66, 0.95),
            (4.85, ex, ey, 0.64, 0.58, 0.95),
        ]
        cyan_glow_parts.append(make_loft(nozzle_glow, rings=20))

        # Pylon connecting nacelle to wing
        slate_parts.append(make_box(side * 4.45, 1.25, 0.35, 0.55, 0.95, 3.6, rot_z=side * 0.25))

        # Fuselage cyan accent stripe along left & right flanks
        cyan_glow_parts.append(make_box(side * 2.98, 0.32, -1.2, 0.14, 0.22, 10.2))

    # 6. Belly armor keel & rear drop ramp (angled open slightly for Battle Royale jump!)
    slate_parts.append(make_box(0.0, -1.42, -0.5, 2.8, 0.45, 12.2))
    # Rear drop ramp door (angled downward at +Z)
    slate_parts.append(make_box(0.0, -0.95, 8.2, 2.4, 0.26, 4.4, rot_x=0.34))
    # Glowing cyan drop bay beacon lights along ramp edges
    cyan_glow_parts.append(make_box(-1.18, -0.85, 8.3, 0.12, 0.16, 4.1, rot_x=0.34))
    cyan_glow_parts.append(make_box( 1.18, -0.85, 8.3, 0.12, 0.16, 4.1, rot_x=0.34))

    return [
        ("FuselageWhite", merge_meshes(white_parts), 0),
        ("TrimSlate",     merge_meshes(slate_parts), 1),
        ("CockpitGlass",  merge_meshes(glass_parts), 2),
        ("CyanThrusters", merge_meshes(cyan_glow_parts), 3),
    ]


def write_glb(path, primitives):
    materials = [
        # 0: Sleek bright white sci-fi hull
        {
            "name": "HullWhite",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.94, 0.97, 1.0, 1.0],
                "metallicFactor": 0.18,
                "roughnessFactor": 0.32,
            },
        },
        # 1: Cool slate-blue armor trim
        {
            "name": "TrimSlate",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.16, 0.24, 0.34, 1.0],
                "metallicFactor": 0.45,
                "roughnessFactor": 0.38,
            },
        },
        # 2: Dark glossy cockpit glass
        {
            "name": "CockpitGlass",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.05, 0.13, 0.22, 1.0],
                "metallicFactor": 0.72,
                "roughnessFactor": 0.12,
            },
            "emissiveFactor": [0.03, 0.14, 0.22],
        },
        # 3: Bright emissive cyan thrusters & trim
        {
            "name": "CyanGlow",
            "pbrMetallicRoughness": {
                "baseColorFactor": [0.22, 0.95, 1.0, 1.0],
                "metallicFactor": 0.0,
                "roughnessFactor": 0.2,
            },
            "emissiveFactor": [0.25, 0.96, 1.0],
        },
    ]

    bin_chunks = bytearray()
    buffer_views = []
    accessors = []
    gltf_primitives = []

    def add_chunk(raw_bytes, target=None):
        while len(bin_chunks) % 4 != 0:
            bin_chunks.append(0)
        offset = len(bin_chunks)
        bin_chunks.extend(raw_bytes)
        bv = {"buffer": 0, "byteOffset": offset, "byteLength": len(raw_bytes)}
        if target is not None:
            bv["target"] = target
        idx = len(buffer_views)
        buffer_views.append(bv)
        return idx

    for name, (v, n, ind), mat_idx in primitives:
        v = np.ascontiguousarray(v, dtype=np.float32)
        n = np.ascontiguousarray(n, dtype=np.float32)
        ind = np.ascontiguousarray(ind, dtype=np.uint32)

        bv_v = add_chunk(v.tobytes(), 34962)
        bv_n = add_chunk(n.tobytes(), 34962)
        bv_i = add_chunk(ind.tobytes(), 34963)

        acc_v = len(accessors)
        accessors.append({
            "bufferView": bv_v,
            "componentType": 5126,
            "count": len(v),
            "type": "VEC3",
            "min": [float(x) for x in v.min(axis=0)],
            "max": [float(x) for x in v.max(axis=0)],
        })
        acc_n = len(accessors)
        accessors.append({
            "bufferView": bv_n,
            "componentType": 5126,
            "count": len(n),
            "type": "VEC3",
        })
        acc_i = len(accessors)
        accessors.append({
            "bufferView": bv_i,
            "componentType": 5125,
            "count": len(ind),
            "type": "SCALAR",
        })

        gltf_primitives.append({
            "attributes": {"POSITION": acc_v, "NORMAL": acc_n},
            "indices": acc_i,
            "material": mat_idx,
        })

    while len(bin_chunks) % 4 != 0:
        bin_chunks.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "NeoRoyale DropShip Builder"},
        "scene": 0,
        "scenes": [{"name": "DropShipScene", "nodes": [0]}],
        "nodes": [{"name": "NeoDropShip", "mesh": 0}],
        "meshes": [{"name": "NeoDropShipMesh", "primitives": gltf_primitives}],
        "materials": materials,
        "buffers": [{"byteLength": len(bin_chunks)}],
        "bufferViews": buffer_views,
        "accessors": accessors,
    }

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_chunks)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_chunks), 0x004E4942))
        f.write(bin_chunks)

    print(f"Built {path}: {total_len} bytes ({len(primitives)} submeshes)")


if __name__ == "__main__":
    out_path = "/workspace/neo-royale-godot/assets/vehicles/dropship.glb"
    write_glb(out_path, build_dropship())
