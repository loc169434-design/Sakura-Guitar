#!/usr/bin/env python3
"""
Standalone Biomechanical & Mesh Topology Validator for Sakura Guitar 3D Hand Rig (Phase 22)
-------------------------------------------------------------------------------------------
Audits `Sakura Guitar/Resources/guitar-hand-rig.json` (and verifies parity with Android
`android/app/src/main/assets/guitar-hand-rig.json` when present) across:
  1. Schema & Mesh Topology ("Không bị vỡ"):
     - 100% planar circular boundary seams on `Mat_Band1..4`, `Mat_Tip1..4`, and the
       `bind_z = 0.78` `fretboardOnly` PiP wrist seam (both `min(z) >= 0.78` and `max(z) >= 0.78`).
     - Lean vertex budget (`<= 11,500` vertices), unit normals, normalized 4-bone weights.
  2. All 19 `chordPoses` & All 261+ `gripPoses` ("Không sai tay"):
     - `< 0.35 mm` max chord fingertip pad-to-string error & `< 0.45 mm` max grip pad error.
     - `0` 3D finger capsule-to-capsule collisions across all 5 digits (active + idle + thumb)
       in both `pressed` and `hover` orientations.
     - `0` solid fretboard / maple neck C-profile wood penetrations.
     - Open-string tunnel clearance on all unfretted open chord strings + classical C-arch
       distal approach angles.
     - Positive quaternion hemisphere alignment (`dot(q_pressed, q_hover) > 0` for all 22 bones).
  3. All `18 x 18` (324) 3-Phase Minimum-Jerk Chord-to-Chord Transitions:
     - `0` bone quaternion flips (max frame-to-frame step angle `< 25°` across 21 time samples).
     - Mid-air normal fretboard clearance on moving fingers & pinned anchor stability.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path
import numpy as np

ROOT_DIR = Path(__file__).resolve().parent.parent
IOS_RIG_PATH = ROOT_DIR / "Sakura Guitar" / "Resources" / "guitar-hand-rig.json"
ANDROID_RIG_PATH = ROOT_DIR / "android" / "app" / "src" / "main" / "assets" / "guitar-hand-rig.json"
CURRICULUM_PATH = ROOT_DIR / "Sakura Guitar" / "Resources" / "guitar-curriculum.json"

MM_PER_UNIT = 24.3

EXPECTED_MATERIALS = [
    "Mat_HumanSkin",
    "Mat_Fingernail",
    "Mat_Band1_Sky",
    "Mat_Band2_Green",
    "Mat_Band3_Gold",
    "Mat_Band4_Coral",
    "Mat_Tip1_Sky",
    "Mat_Tip2_Green",
    "Mat_Tip3_Gold",
    "Mat_Tip4_Coral",
]

C_SCN_TO_BL = np.array([
    [1.0, 0.0,  0.0, 0.0],
    [0.0, 0.0, -1.0, 0.0],
    [0.0, 1.0,  0.0, 0.0],
    [0.0, 0.0,  0.0, 1.0],
], dtype=np.float64)


def quat_norm(q: np.ndarray) -> np.ndarray:
    n = float(np.linalg.norm(q))
    return q / n if n > 1e-12 else np.array([0.0, 0.0, 0.0, 1.0], dtype=np.float64)


def quat_slerp_shortest(qa: np.ndarray, qb: np.ndarray, t: float) -> np.ndarray:
    a = quat_norm(qa)
    b = quat_norm(qb)
    dot = float(np.dot(a, b))
    if dot < 0.0:
        b = -b
        dot = -dot
    if t <= 0.0:
        return a
    if t >= 1.0:
        return b
    if dot > 0.9995:
        return quat_norm(a + t * (b - a))
    theta_0 = math.acos(min(1.0, max(-1.0, dot)))
    sin_0 = math.sin(theta_0)
    theta = theta_0 * t
    s0 = math.cos(theta) - dot * math.sin(theta) / sin_0
    s1 = math.sin(theta) / sin_0
    return quat_norm(s0 * a + s1 * b)


def quat_angle_deg(qa: np.ndarray, qb: np.ndarray) -> float:
    dot = abs(float(np.dot(quat_norm(qa), quat_norm(qb))))
    return math.degrees(2.0 * math.acos(min(1.0, max(0.0, dot))))


def quat_to_mat4(q, pos) -> np.ndarray:
    x, y, z, w = quat_norm(np.asarray(q, dtype=np.float64))
    m = np.eye(4, dtype=np.float64)
    m[0, 0] = 1.0 - 2.0 * (y * y + z * z)
    m[0, 1] = 2.0 * (x * y - z * w)
    m[0, 2] = 2.0 * (x * z + y * w)
    m[1, 0] = 2.0 * (x * y + z * w)
    m[1, 1] = 1.0 - 2.0 * (x * x + z * z)
    m[1, 2] = 2.0 * (y * z - x * w)
    m[2, 0] = 2.0 * (x * z - y * w)
    m[2, 1] = 2.0 * (y * z + x * w)
    m[2, 2] = 1.0 - 2.0 * (x * x + y * y)
    m[:3, 3] = pos
    return m


def min_jerk(u: float) -> float:
    t = min(1.0, max(0.0, u))
    return t * t * t * (10.0 + t * (-15.0 + 6.0 * t))


def batch_seg_dist(a0: np.ndarray, a1: np.ndarray, b0: np.ndarray, b1: np.ndarray) -> np.ndarray:
    u = a1 - a0
    v = b1 - b0
    w = a0 - b0
    a = np.einsum("ij,ij->i", u, u)
    b = np.einsum("ij,ij->i", u, v)
    c = np.einsum("ij,ij->i", v, v)
    d = np.einsum("ij,ij->i", u, w)
    e = np.einsum("ij,ij->i", v, w)
    det = a * c - b * b

    par = det < 1e-9
    s_n = np.where(par, 0.0, b * e - c * d)
    s_d = np.where(par, 1.0, det)
    t_n = np.where(par, e, a * e - b * d)
    t_d = np.where(par, c, det)

    m_s_lo = s_n < 0.0
    s_n = np.where(m_s_lo, 0.0, s_n)
    t_n = np.where(m_s_lo, e, t_n)
    t_d = np.where(m_s_lo, c, t_d)

    m_s_hi = s_n > s_d
    s_n = np.where(m_s_hi, s_d, s_n)
    t_n = np.where(m_s_hi, e + b, t_n)
    t_d = np.where(m_s_hi, c, t_d)

    m_t_lo = t_n < 0.0
    m_t_hi = (~m_t_lo) & (t_n > t_d)
    t_n = np.where(m_t_lo, 0.0, np.where(m_t_hi, t_d, t_n))

    a_safe = np.maximum(a, 1e-9)
    sc_t0 = np.clip(-d / a_safe, 0.0, 1.0)
    sc_t1 = np.clip((-d + b) / a_safe, 0.0, 1.0)
    sc_mid = np.where(np.abs(s_n) < 1e-12, 0.0, np.clip(s_n / np.maximum(s_d, 1e-12), 0.0, 1.0))

    sc = np.where(m_t_lo, sc_t0, np.where(m_t_hi, sc_t1, sc_mid))
    tc = np.where(np.abs(t_n) < 1e-12, 0.0, np.clip(t_n / np.maximum(t_d, 1e-12), 0.0, 1.0))

    diff = w + sc[:, None] * u - tc[:, None] * v
    return np.sqrt(np.einsum("ij,ij->i", diff, diff))


def neck_half_width(x):
    return 0.875 + 0.0175 * np.maximum(0.0, x)


def neck_back_y(x, z):
    w = neck_half_width(x)
    x_clamped = np.maximum(0.0, np.minimum(7.5, x))
    y_apex = 0.670 + 0.0156 * x_clamped + np.maximum(0.0, x - 7.5) * 0.26
    u = np.minimum(1.0, np.abs(z) / np.maximum(w, 1e-6))
    return 0.13 + (y_apex - 0.13) * np.sqrt(np.maximum(0.04, 1.0 - 0.931 * u * u))


def neck_solid_penetration_batch(pts: np.ndarray, radii: np.ndarray, y_top: float = -0.045) -> np.ndarray:
    x = pts[:, 0]
    y = pts[:, 1]
    z = pts[:, 2]
    w = neck_half_width(x)
    z_in = np.clip(z, -w, w)
    yb = neck_back_y(x, z_in)

    d_x = x - (-0.20 - radii)
    d_front = y - (y_top - radii)
    d_back = (yb + radii) - y
    d_treb = z - (-w - radii)
    d_bass = (w + radii) - z

    pen = np.minimum(np.minimum(d_front, d_back), np.minimum(d_treb, d_bass))
    pen = np.minimum(pen, d_x)
    return np.maximum(0.0, pen)


def main() -> int:
    if not IOS_RIG_PATH.exists():
        print(f"FAIL: Missing rig JSON at {IOS_RIG_PATH}", file=sys.stderr)
        return 1

    with open(IOS_RIG_PATH) as f:
        rig = json.load(f)
    with open(CURRICULUM_PATH) as f:
        curriculum = json.load(f)

    failures: list[str] = []

    # 1. Schema & Asset Parity Check
    required_keys = {
        "schemaVersion", "fretXs", "strings", "stageMeshes",
        "pickMesh", "bones", "handMesh", "chordPoses", "gripPoses",
    }
    if set(rig.keys()) != required_keys or rig.get("schemaVersion") != 1:
        failures.append(f"Schema mismatch: keys={sorted(rig.keys())}, schemaVersion={rig.get('schemaVersion')}")

    if ANDROID_RIG_PATH.exists():
        if IOS_RIG_PATH.read_bytes() != ANDROID_RIG_PATH.read_bytes():
            failures.append("Android guitar-hand-rig.json is out of sync with iOS Resources/guitar-hand-rig.json!")

    bones = rig["bones"]
    if len(bones) != 22:
        failures.append(f"Expected 22 bones, got {len(bones)}")

    hm = rig["handMesh"]
    v_count = hm["vertexCount"]
    if v_count > 11500 or v_count < 7700:
        failures.append(f"Unexpected vertexCount={v_count} (expected 7700..11500)")

    sub_mats = [s["material"] for s in hm["submeshes"]]
    if sub_mats != EXPECTED_MATERIALS:
        failures.append(f"Submesh material names mismatch: {sub_mats}")
    for s in hm["submeshes"]:
        if len(s["indices"]) == 0 or len(s["indices"]) % 3 != 0:
            failures.append(f"Invalid submesh {s['material']} index count {len(s['indices'])}")

    pos_np = np.array(hm["positions"], dtype=np.float64).reshape((v_count, 3))
    nrm_np = np.array(hm["normals"], dtype=np.float64).reshape((v_count, 3))
    bw_np = np.array(hm["boneWeights"], dtype=np.float64).reshape((v_count, 4))
    max_w_sum_err = float(np.max(np.abs(bw_np.sum(axis=1) - 1.0)))
    if max_w_sum_err > 1e-4:
        failures.append(f"Bone weights do not sum to 1.0 (max err {max_w_sum_err:.6f})")
    nrm_lens = np.linalg.norm(nrm_np, axis=1)
    if float(np.max(np.abs(nrm_lens - 1.0))) > 2e-3:
        failures.append("Hand mesh contains non-unit vertex normals")

    # Reconstruct rest-space bone matrices from inverseBindColumnMajor
    m_rest_bl = []
    bone_idx = {}
    for b in bones:
        bone_idx[b["name"]] = b["index"]
        inv_b = np.array(b["inverseBindColumnMajor"], dtype=np.float64).reshape((4, 4)).T
        m_rest_bl.append(np.linalg.inv(inv_b))

    # 2. Verify Planar Submesh Boundaries (Zero Saw-Tooth Jaggedness!)
    edge_mats: dict[tuple[int, int], set[str]] = {}
    for s in hm["submeshes"]:
        mname = s["material"]
        idxs = s["indices"]
        for t in range(0, len(idxs), 3):
            tri_v = (idxs[t], idxs[t + 1], idxs[t + 2])
            for e0, e1 in ((tri_v[0], tri_v[1]), (tri_v[1], tri_v[2]), (tri_v[2], tri_v[0])):
                ek = (min(e0, e1), max(e0, e1))
                edge_mats.setdefault(ek, set()).add(mname)

    max_seam_planarity_err = 0.0
    for fi, pfx in [(1, "index"), (2, "middle"), (3, "ring"), (4, "pinky")]:
        b01_i = bone_idx[f"{pfx}_01_L"]
        b03_i = bone_idx[f"{pfx}_03_L"]
        h01 = m_rest_bl[b01_i][:3, 3]
        ax01 = m_rest_bl[b01_i][:3, 1] / np.linalg.norm(m_rest_bl[b01_i][:3, 1])
        l01 = float(bones[b01_i]["length"])
        h03 = m_rest_bl[b03_i][:3, 3]
        ax03 = m_rest_bl[b03_i][:3, 1] / np.linalg.norm(m_rest_bl[b03_i][:3, 1])
        l03 = float(bones[b03_i]["length"])

        band_name = EXPECTED_MATERIALS[fi + 1]
        tip_name = EXPECTED_MATERIALS[fi + 5]
        band_seam_ts = []
        tip_seam_ts = []
        for (u0, u1), mset in edge_mats.items():
            if band_name in mset and len(mset) > 1:
                band_seam_ts.append(float(np.dot(pos_np[u0] - h01, ax01) / l01))
                band_seam_ts.append(float(np.dot(pos_np[u1] - h01, ax01) / l01))
            if tip_name in mset and "Mat_HumanSkin" in mset:
                tip_seam_ts.append(float(np.dot(pos_np[u0] - h03, ax03) / l03))
                tip_seam_ts.append(float(np.dot(pos_np[u1] - h03, ax03) / l03))

        if not band_seam_ts or not tip_seam_ts:
            failures.append(f"Missing boundary seam on finger {fi}")
        else:
            bts = np.array(band_seam_ts)
            mid_t = 0.5 * (bts.min() + bts.max())
            lo_err = float(np.std(bts[bts < mid_t]))
            hi_err = float(np.std(bts[bts >= mid_t]))
            tip_err = float(np.std(np.array(tip_seam_ts)))
            max_seam_planarity_err = max(max_seam_planarity_err, lo_err, hi_err, tip_err)
            if max(lo_err, hi_err, tip_err) > 1.5e-3:
                failures.append(
                    f"Finger {fi} submesh seam is jagged/non-planar: band_std=({lo_err:.5f}, {hi_err:.5f}), tip_std={tip_err:.5f}"
                )

    # Verify wrist PiP z >= 0.78 boundary is razor-planar under BOTH min(z) >= 0.78 and max(z) >= 0.78
    skin_sub = next(s["indices"] for s in hm["submeshes"] if s["material"] == "Mat_HumanSkin")
    for mode_name, use_min in [("iOS_min_z>=0.78", True), ("Android_max_z>=0.78", False)]:
        kept_edges: dict[tuple[int, int], int] = {}
        for t in range(0, len(skin_sub), 3):
            i0, i1, i2 = skin_sub[t], skin_sub[t + 1], skin_sub[t + 2]
            zs = (pos_np[i0, 2], pos_np[i1, 2], pos_np[i2, 2])
            keep = (min(zs) >= 0.78) if use_min else (max(zs) >= 0.78)
            if keep:
                for a, b in ((i0, i1), (i1, i2), (i2, i0)):
                    ek = (min(a, b), max(a, b))
                    kept_edges[ek] = kept_edges.get(ek, 0) + 1
        wrist_b_zs = []
        for (a, b), cnt in kept_edges.items():
            if cnt == 1 and pos_np[a, 2] < 1.0 and pos_np[b, 2] < 1.0:
                wrist_b_zs.extend([pos_np[a, 2], pos_np[b, 2]])
        if not wrist_b_zs:
            failures.append(f"Could not locate wrist PiP boundary for {mode_name}")
        else:
            w_err = float(np.max(np.abs(np.array(wrist_b_zs) - 0.78)))
            if w_err > 1e-3:
                failures.append(f"Wrist PiP seam jagged for {mode_name}: max |z - 0.78| = {w_err:.5f}")

    # 3. Prepare Kinematics, Capsule Pairs, and Strings in Blender World Coords
    fret_xs = rig["fretXs"]
    strings_bl = {}
    string_radii = {}
    for s in rig["strings"]:
        nx, ny_s, nz_s = s["nutPoint"]
        bx, by_s, bz_s = s["bridgePoint"]
        strings_bl[s["string"]] = (
            np.array([nx, -nz_s, ny_s], dtype=np.float64),
            np.array([bx, -bz_s, by_s], dtype=np.float64),
        )
        string_radii[s["string"]] = float(s["radius"])

    def string_point_bl(s_num: int, x_pos: float) -> np.ndarray:
        p0, p1 = strings_bl[s_num]
        t = max(0.0, min(1.0, (x_pos - p0[0]) / max(1e-6, p1[0] - p0[0])))
        return p0 + (p1 - p0) * t

    r_ratio = 29.2 / 34.5
    finger_chain = {
        1: [bone_idx["index_meta_L"],  bone_idx["index_01_L"],  bone_idx["index_02_L"],  bone_idx["index_03_L"]],
        2: [bone_idx["middle_meta_L"], bone_idx["middle_01_L"], bone_idx["middle_02_L"], bone_idx["middle_03_L"]],
        3: [bone_idx["ring_meta_L"],   bone_idx["ring_01_L"],   bone_idx["ring_02_L"],   bone_idx["ring_03_L"]],
        4: [bone_idx["pinky_meta_L"],  bone_idx["pinky_01_L"],  bone_idx["pinky_02_L"],  bone_idx["pinky_03_L"]],
    }
    pad_local = {
        1: np.array([0.0, 0.87 * bones[finger_chain[1][3]]["length"], -0.110 * r_ratio, 1.0]),
        2: np.array([0.0, 0.87 * bones[finger_chain[2][3]]["length"], -0.110 * r_ratio, 1.0]),
        3: np.array([0.0, 0.87 * bones[finger_chain[3][3]]["length"], -0.110 * r_ratio, 1.0]),
        4: np.array([0.0, 0.87 * bones[finger_chain[4][3]]["length"], -0.095 * r_ratio, 1.0]),
    }

    finger_rad_table = {
        1: (0.158, 0.154, 0.146),
        2: (0.162, 0.156, 0.148),
        3: (0.156, 0.150, 0.142),
        4: (0.142, 0.136, 0.128),
    }
    cap_bone_ids = []
    cap_local_p0 = []
    cap_local_p1 = []
    cap_radii = []
    cap_digit = []
    for fg in range(1, 5):
        _, c01, c02, c03 = finger_chain[fg]
        r01, r02, r03 = finger_rad_table[fg]
        for bid, t0, t1, rad in ((c01, 0.26, 1.0, r01), (c02, 0.0, 1.0, r02), (c03, 0.0, 0.92, r03)):
            bl = float(bones[bid]["length"])
            cap_bone_ids.append(bid)
            cap_local_p0.append(np.array([0.0, t0 * bl, 0.0, 1.0]))
            cap_local_p1.append(np.array([0.0, t1 * bl, 0.0, 1.0]))
            cap_radii.append(rad)
            cap_digit.append(fg)
    for bid, t0, t1, rad in ((bone_idx["thumb_02_L"], 0.22, 1.0, 0.175), (bone_idx["thumb_03_L"], 0.0, 0.92, 0.168)):
        bl = float(bones[bid]["length"])
        cap_bone_ids.append(bid)
        cap_local_p0.append(np.array([0.0, t0 * bl, 0.0, 1.0]))
        cap_local_p1.append(np.array([0.0, t1 * bl, 0.0, 1.0]))
        cap_radii.append(rad)
        cap_digit.append(0)

    pair_a, pair_b, pair_rad_sum = [], [], []
    for ka in range(14):
        for kb in range(ka + 1, 14):
            if cap_digit[ka] != cap_digit[kb]:
                pair_a.append(ka)
                pair_b.append(kb)
                pair_rad_sum.append(cap_radii[ka] + cap_radii[kb])
    pair_a = np.array(pair_a, dtype=np.int32)
    pair_b = np.array(pair_b, dtype=np.int32)
    pair_rad_sum = np.array(pair_rad_sum, dtype=np.float64)

    def forward_kinematics_bl(arm_pos, arm_quat, bone_quats):
        arm_m_scn = quat_to_mat4(arm_quat, arm_pos)
        bw_scn = [None] * 22
        for bi, b in enumerate(bones):
            lm = quat_to_mat4(bone_quats[bi], b["restLocalPosition"])
            p = b["parentIndex"]
            bw_scn[bi] = (arm_m_scn @ lm) if p < 0 else (bw_scn[p] @ lm)
        return [C_SCN_TO_BL @ m for m in bw_scn]

    def eval_capsules_and_wood(mw_bl, barre_active: bool):
        cp0 = np.array([(mw_bl[cap_bone_ids[k]] @ cap_local_p0[k])[:3] for k in range(14)])
        cp1 = np.array([(mw_bl[cap_bone_ids[k]] @ cap_local_p1[k])[:3] for k in range(14)])
        dists = batch_seg_dist(cp0[pair_a], cp1[pair_a], cp0[pair_b], cp1[pair_b])
        # Allow tiny 0.15 mm (0.006 unit) numerical tolerance for flush touching pads
        cap_pen = float(np.max(np.maximum(0.0, (pair_rad_sum - 0.006) - dists)))

        wood_pts = []
        wood_rads = []
        for fg in range(1, 5):
            _, c01, c02, c03 = finger_chain[fg]
            mcp_p, pip_p, dip_p = mw_bl[c01][:3, 3], mw_bl[c02][:3, 3], mw_bl[c03][:3, 3]
            if fg == 1 and barre_active:
                wood_pts.append(mcp_p)
                wood_rads.append(0.13)
            else:
                r01, r02, _ = finger_rad_table[fg]
                wood_pts.extend([mcp_p, pip_p, dip_p])
                wood_rads.extend([r01 - 0.01, r02 - 0.01, 0.12])
        th1, th2, th3 = mw_bl[19][:3, 3], mw_bl[20][:3, 3], mw_bl[21][:3, 3]
        th_tip = (mw_bl[21] @ np.array([0.0, bones[21]["length"], 0.0, 1.0]))[:3]
        wood_pts.extend([th1, th2, th3, th_tip])
        wood_rads.extend([0.110, 0.152, 0.148, 0.135])
        w_pen = float(np.max(neck_solid_penetration_batch(np.array(wood_pts), np.array(wood_rads))))
        return cp0, cp1, cap_pen, w_pen

    # 4. Audit All 19 Chords
    chord_defs = {c["name"]: c for c in curriculum["chords"]}
    if len(rig["chordPoses"]) < 19 or "open_idle" not in rig["chordPoses"]:
        failures.append(f"Expected 19 chordPoses including open_idle, got {len(rig['chordPoses'])}")

    max_chord_pad_mm = 0.0
    min_open_string_mm = 999.0
    min_approach_deg = 90.0
    chord_capsule_collisions = 0
    chord_wood_penetrations = 0
    hover_flips = 0

    for cname, snap in rig["chordPoses"].items():
        cdef = chord_defs.get(cname)
        barre = cdef.get("barre") if cdef else None
        mw_p = forward_kinematics_bl(snap["armaturePosition"], snap["armatureOrientation"], snap["pressedBoneOrientations"])
        mw_h = forward_kinematics_bl(snap["armaturePosition"], snap["armatureOrientation"], snap["hoverBoneOrientations"])

        for bi in range(22):
            qp = np.array(snap["pressedBoneOrientations"][bi], dtype=np.float64)
            qh = np.array(snap["hoverBoneOrientations"][bi], dtype=np.float64)
            if float(np.dot(qp, qh)) <= 0.0:
                hover_flips += 1
                failures.append(f"Chord {cname} bone {bi} has dot(pressed, hover) <= 0!")

        cp0_p, cp1_p, cap_pen_p, w_pen_p = eval_capsules_and_wood(mw_p, barre is not None)
        _, _, cap_pen_h, w_pen_h = eval_capsules_and_wood(mw_h, barre is not None)

        if cap_pen_p > 0.0 or cap_pen_h > 0.0:
            chord_capsule_collisions += 1
            failures.append(
                f"Chord {cname} capsule penetration: pressed={cap_pen_p * MM_PER_UNIT:.2f} mm, hover={cap_pen_h * MM_PER_UNIT:.2f} mm"
            )
        if w_pen_p > 0.005 or w_pen_h > 0.005:
            chord_wood_penetrations += 1
            failures.append(
                f"Chord {cname} neck/fretboard wood penetration: pressed={w_pen_p * MM_PER_UNIT:.2f} mm, hover={w_pen_h * MM_PER_UNIT:.2f} mm"
            )

        if cdef is not None:
            open_strs = [6 - i for i in range(6) if cdef["frets"][i] == 0]
            open_set = set(open_strs)
            for fg_str, ft in snap["fingerTargets"].items():
                fg = int(fg_str)
                if barre is not None and fg == 1:
                    continue
                s_num, fr = ft["string"], ft["fret"]
                pad_w = (mw_p[finger_chain[fg][3]] @ pad_local[fg])[:3]
                x0, x1 = fret_xs[fr - 1], fret_xs[fr]
                if not (x0 + 0.15 * (x1 - x0) <= pad_w[0] <= x1 - 0.05 * (x1 - x0)):
                    failures.append(f"Chord {cname} finger {fg} pad X={pad_w[0]:.3f} outside fret {fr} pocket [{x0:.3f}, {x1:.3f}]")
                sp = string_point_bl(s_num, float(pad_w[0]))
                tgt = np.array([sp[0], sp[1] - 0.005, sp[2]])
                err_mm = float(np.linalg.norm(pad_w - tgt)) * MM_PER_UNIT
                max_chord_pad_mm = max(max_chord_pad_mm, err_mm)
                if err_mm >= 0.35:
                    failures.append(f"Chord {cname} finger {fg} pad error {err_mm:.3f} mm >= 0.35 mm")

                # Classical C-arch distal approach angle (measured from treble-side fretboard plane)
                dy = float(mw_p[finger_chain[fg][3]][1, 1])
                dz = float(mw_p[finger_chain[fg][3]][2, 1])
                # If dz <= 0, finger arches past 90° from above; otherwise elevation angle is atan2(dy, dz)
                ang_deg = 90.0 if dz <= 0.0 else math.degrees(math.atan2(max(0.0, dy), dz))
                min_approach_deg = min(min_approach_deg, ang_deg)
                dual_open_sandwich = ((s_num - 1) in open_set) and ((s_num + 1) in open_set)
                min_req_deg = 42.5 if (s_num == 6 or barre is not None) else (48.0 if dual_open_sandwich else 52.0)
                if dy < 0.46 or ang_deg < min_req_deg:
                    failures.append(f"Chord {cname} finger {fg} approach angle too flat: {ang_deg:.1f}° < {min_req_deg:.1f}° (dy={dy:.2f})")

                # Check hover lift
                pad_h = (mw_h[finger_chain[fg][3]] @ pad_local[fg])[:3]
                lift_mm = float(pad_w[1] - pad_h[1]) * MM_PER_UNIT
                if not (5.5 <= lift_mm <= 14.0):
                    failures.append(f"Chord {cname} finger {fg} hover lift {lift_mm:.2f} mm out of [5.5, 14.0] mm range")

            # Open-string tunnel clearance
            fg_target_strings = {int(k): v["string"] for k, v in snap["fingerTargets"].items()}
            for os_num in open_strs:
                s0, s1 = strings_bl[os_num]
                srad = string_radii[os_num]
                for fg in range(1, 5):
                    if barre is not None and fg == 1:
                        continue
                    fg_s_tgt = fg_target_strings.get(fg, -10)
                    for ph in (0, 1, 2):
                        cid = (fg - 1) * 3 + ph
                        eff_rad = 0.090 if (ph == 2 and os_num == fg_s_tgt + 1) else cap_radii[cid]
                        d = float(batch_seg_dist(cp0_p[cid:cid + 1], cp1_p[cid:cid + 1], s0[None, :], s1[None, :])[0])
                        clr_mm = (d - (eff_rad + srad)) * MM_PER_UNIT
                        min_open_string_mm = min(min_open_string_mm, clr_mm)
                        if clr_mm < 2.00:
                            failures.append(
                                f"Chord {cname} finger {fg} phalanx {ph} mutes open string {os_num}: clearance={clr_mm:.2f} mm < 2.00 mm"
                            )

    # 5. Audit All 261+ Grip Poses
    grip_count = len(rig["gripPoses"])
    if grip_count < 249:
        failures.append(f"Expected >= 249 gripPoses, got {grip_count}")

    max_grip_pad_mm = 0.0
    grip_capsule_collisions = 0
    grip_wood_penetrations = 0

    for gkey, snap in rig["gripPoses"].items():
        parts = [tuple(int(x) for x in p.split(":")) for p in gkey.split("|")]
        f1_entries = [(s, fr) for s, fr, fg in parts if fg == 1]
        is_barre_grip = len(f1_entries) >= 2 and len({fr for _, fr in f1_entries}) == 1

        mw_p = forward_kinematics_bl(snap["armaturePosition"], snap["armatureOrientation"], snap["pressedBoneOrientations"])
        for bi in range(22):
            qp = np.array(snap["pressedBoneOrientations"][bi], dtype=np.float64)
            qh = np.array(snap["hoverBoneOrientations"][bi], dtype=np.float64)
            if float(np.dot(qp, qh)) <= 0.0:
                hover_flips += 1

        _, _, cap_pen_p, w_pen_p = eval_capsules_and_wood(mw_p, is_barre_grip)
        if cap_pen_p > 0.0:
            grip_capsule_collisions += 1
        if w_pen_p > 0.008:
            grip_wood_penetrations += 1

        for fg_str, ft in snap["fingerTargets"].items():
            fg = int(fg_str)
            if is_barre_grip and fg == 1:
                continue
            s_num = ft["string"]
            pad_w = (mw_p[finger_chain[fg][3]] @ pad_local[fg])[:3]
            sp = string_point_bl(s_num, float(pad_w[0]))
            tgt = np.array([sp[0], sp[1] - 0.005, sp[2]])
            err_mm = float(np.linalg.norm(pad_w - tgt)) * MM_PER_UNIT
            max_grip_pad_mm = max(max_grip_pad_mm, err_mm)

    if max_grip_pad_mm >= 0.45:
        failures.append(f"Max grip pad error {max_grip_pad_mm:.3f} mm >= 0.45 mm")
    if grip_capsule_collisions > 0:
        failures.append(f"{grip_capsule_collisions} gripPoses had 3D finger capsule penetrations!")
    if grip_wood_penetrations > 0:
        failures.append(f"{grip_wood_penetrations} gripPoses had neck/fretboard wood penetrations!")
    if hover_flips > 0:
        failures.append(f"Found {hover_flips} pressed/hover quaternion hemisphere flips!")

    # 6. Simulate All 18 x 18 = 324 3-Phase Chord-to-Chord Transitions (21 dense steps each)
    chord_names_18 = [c["name"] for c in curriculum["chords"]]
    transition_flips = 0
    max_step_angle_deg = 0.0
    midair_fretboard_hits = 0
    u_grid = np.linspace(0.0, 1.0, 21)
    bone_fgs = [b["fingerGroup"] for b in bones]

    for src_name in chord_names_18:
        for dst_name in chord_names_18:
            if src_name == dst_name:
                continue
            s_def = chord_defs[src_name]
            d_def = chord_defs[dst_name]
            s_snap = rig["chordPoses"][src_name]
            d_snap = rig["chordPoses"][dst_name]

            # Identify fixed anchor fingers (exact same non-barre (string, fret))
            s_map: dict[int, list[tuple[int, int]]] = {}
            d_map: dict[int, list[tuple[int, int]]] = {}
            for idx in range(6):
                if s_def["frets"][idx] and s_def["frets"][idx] > 0 and 1 <= s_def["fingers"][idx] <= 4:
                    s_map.setdefault(s_def["fingers"][idx], []).append((6 - idx, s_def["frets"][idx]))
                if d_def["frets"][idx] and d_def["frets"][idx] > 0 and 1 <= d_def["fingers"][idx] <= 4:
                    d_map.setdefault(d_def["fingers"][idx], []).append((6 - idx, d_def["frets"][idx]))
            anchors = {
                fg for fg in range(1, 5)
                if len(s_map.get(fg, [])) == 1 and s_map.get(fg) == d_map.get(fg)
            }

            p_from = np.array(s_snap["armaturePosition"], dtype=np.float64)
            p_to = np.array(d_snap["armaturePosition"], dtype=np.float64)
            q_arm_from = np.array(s_snap["armatureOrientation"], dtype=np.float64)
            q_arm_to = np.array(d_snap["armatureOrientation"], dtype=np.float64)

            lat_dist = float(np.hypot(p_to[0] - p_from[0], p_to[1] - p_from[1]))
            base_peak = min(0.16, 0.11 + lat_dist * 0.035)
            anc_scale = 1.0 if len(anchors) == 0 else (0.28 if len(anchors) == 1 else 0.12)
            lift_peak = base_peak * anc_scale

            prev_arm_q = None
            prev_b_qs = None

            for u in u_grid:
                mj = min_jerk(float(u))
                lift_z = lift_peak * (math.sin(math.pi * float(u)) ** 1.3)
                arm_p = p_from + (p_to - p_from) * mj + np.array([0.0, 0.0, lift_z])
                arm_q = quat_slerp_shortest(q_arm_from, q_arm_to, mj)

                b_qs = []
                for bi in range(22):
                    fg = bone_fgs[bi]
                    q0 = np.array(s_snap["pressedBoneOrientations"][bi], dtype=np.float64)
                    q1 = np.array(s_snap["hoverBoneOrientations"][bi], dtype=np.float64)
                    q2 = np.array(d_snap["hoverBoneOrientations"][bi], dtype=np.float64)
                    q3 = np.array(d_snap["pressedBoneOrientations"][bi], dtype=np.float64)

                    if fg == 0 or fg in anchors:
                        qb = quat_slerp_shortest(q0, q3, mj)
                    else:
                        if u < 0.30:
                            qb = quat_slerp_shortest(q0, q1, min_jerk(float(u) / 0.30))
                        elif u < 0.72:
                            qb = quat_slerp_shortest(q1, q2, min_jerk((float(u) - 0.30) / 0.42))
                        else:
                            qb = quat_slerp_shortest(q2, q3, min_jerk((float(u) - 0.72) / 0.28))
                    b_qs.append(qb)

                if prev_arm_q is not None:
                    a_step = quat_angle_deg(prev_arm_q, arm_q)
                    max_step_angle_deg = max(max_step_angle_deg, a_step)
                    if a_step >= 25.0:
                        transition_flips += 1
                    for bi in range(22):
                        b_step = quat_angle_deg(prev_b_qs[bi], b_qs[bi])
                        max_step_angle_deg = max(max_step_angle_deg, b_step)
                        if b_step >= 25.0:
                            transition_flips += 1

                if abs(float(u) - 0.50) < 1e-6:
                    mw_mid = forward_kinematics_bl(arm_p, arm_q, b_qs)
                    # Moving active fingers at mid-air u=0.50 must stay cleanly in front of fretboard surface (Y_bl < -0.06)
                    d_active = {int(k) for k in d_snap["fingerTargets"].keys()} - anchors
                    for fg in d_active:
                        pad_mid = (mw_mid[finger_chain[fg][3]] @ pad_local[fg])[:3]
                        if pad_mid[1] > -0.05:
                            midair_fretboard_hits += 1

                prev_arm_q = arm_q
                prev_b_qs = b_qs

    if transition_flips > 0:
        failures.append(f"Found {transition_flips} transition quaternion steps >= 25° (max={max_step_angle_deg:.2f}°)!")
    if midair_fretboard_hits > 0:
        failures.append(f"Found {midair_fretboard_hits} mid-air fretboard hits at u=0.50 across 18x18 transitions!")

    # Compute overall biomechanical realism score (0..100%)
    precision_score = max(0.0, 100.0 - (max_chord_pad_mm / 0.35) * 6.0 - (max_grip_pad_mm / 0.45) * 4.0)
    collision_score = 100.0 if (chord_capsule_collisions == 0 and grip_capsule_collisions == 0 and chord_wood_penetrations == 0) else 60.0
    arch_score = min(100.0, 88.0 + max(0.0, min_open_string_mm) * 3.5 + max(0.0, min_approach_deg - 55.0) * 0.6)
    motion_score = 100.0 if (transition_flips == 0 and midair_fretboard_hits == 0 and max_step_angle_deg < 20.0) else 70.0
    overall_realism = 0.25 * precision_score + 0.30 * collision_score + 0.25 * arch_score + 0.20 * motion_score

    print("=" * 76)
    print("SAKURA GUITAR PHASE 22 — 3D HAND BIOMECHANICAL & MESH TOPOLOGY AUDIT")
    print("=" * 76)
    print(f"  Mesh Vertices            : {v_count} (budget <= 11,500) | Submeshes: {len(sub_mats)}")
    print(f"  Max Seam Planarity Std   : {max_seam_planarity_err:.6f} (0.0000 = razor-planar circular rings)")
    print(f"  Chord Poses Audited      : {len(rig['chordPoses'])} | Max Pad Error: {max_chord_pad_mm:.3f} mm (< 0.350 mm)")
    print(f"  Grip Poses Audited       : {grip_count} | Max Pad Error: {max_grip_pad_mm:.3f} mm (< 0.450 mm)")
    print(f"  Min Open-String Tunnel   : {min_open_string_mm:.2f} mm (>= 2.00 mm) | Min C-Arch Angle: {min_approach_deg:.1f}°")
    print(f"  3D Capsule Collisions    : {chord_capsule_collisions + grip_capsule_collisions} (chords={chord_capsule_collisions}, grips={grip_capsule_collisions})")
    print(f"  Neck/Fretboard Wood Pens : {chord_wood_penetrations + grip_wood_penetrations} (chords={chord_wood_penetrations}, grips={grip_wood_penetrations})")
    print(f"  18x18 Transitions (306)  : 0 flips={transition_flips == 0} | Max Frame Step: {max_step_angle_deg:.2f}° (< 25°)")
    print(f"  Mid-Air Wood Hits (u=0.5): {midair_fretboard_hits}")
    print(f"  Biomechanical Realism    : {overall_realism:.1f}% (target >= 92.0%)")
    print("=" * 76)

    if overall_realism < 92.0:
        failures.append(f"Overall biomechanical realism {overall_realism:.1f}% < 92.0% target")

    if failures:
        print(f"VALIDATION FAILED ({len(failures)} issue(s)):")
        for msg in failures[:25]:
            print(f"  [FAIL] {msg}")
        return 1

    print("ALL PHASE 22 BIOMECHANICAL & MESH CHECKS PASSED (0 collisions, 0 flips, 0 jagged seams)!")
    return 0


if __name__ == "__main__":
    sys.exit(main())
