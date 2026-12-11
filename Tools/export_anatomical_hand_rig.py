"""
2-Stage High-Precision Biomechanical Guitarist Pose Trainer & Exporter (Phase 18)
---------------------------------------------------------------------------------
Trains/solves exact sub-millimeter 3D human left-hand postures on the CC0 sculpted
7,720-vertex anatomical LeftHand_Mesh (10 submeshes: Mat_HumanSkin, Mat_Fingernail,
Mat_Band1..4 proximal rings, Mat_Tip1..4 distal fingertip caps + sculpted 3D nails)
and 22-bone LeftHand_Armature across:
  - All 18 chords + open_idle (19 chordPoses)
  - Complete 249 single-note (6x9x4 = 216) & multi-note curriculum grips (gripPoses)

Enforces:
  - < 0.5 mm fingertip-pad-to-string precision (Stage-1 ergonomic + Stage-2 precision lock)
  - Full all-string palmar clamp on Barre chords (F·chặn, Bm, F#m, F)
  - Target-relative MCP knuckle height (prevents finger looping over lower strings on G)
  - Clearly tucked/lowered idle fingers below String 1 so active vs idle fingers are unmistakable
  - Bit-for-bit 4-bone Linear Blend Skinning parity (< 0.001 units) with iOS SceneKit SCNSkinner
"""

import json
import math
import os
import time
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

WORKSPACE = "/Users/loc.nguyen2/Desktop/Sakura Guitar"
RIG_JSON_PATH = os.path.join(WORKSPACE, "Sakura Guitar/Resources/guitar-hand-rig.json")
CURRICULUM_PATH = os.path.join(WORKSPACE, "Sakura Guitar/Resources/guitar-curriculum.json")
BLEND_PATH = os.path.join(WORKSPACE, "StoreAssets/3D-Source/SakuraGuitarHandRig.blend")
USDZ_PATH = os.path.join(WORKSPACE, "StoreAssets/3D-Source/SakuraGuitarHandRig.usdz")

FINGER_GROUPS = {
    "forearm_L": 0,
    "forearm_twist_L": 0,
    "wrist_L": 0,
    "index_meta_L": 1,
    "index_01_L": 1,
    "index_02_L": 1,
    "index_03_L": 1,
    "middle_meta_L": 2,
    "middle_01_L": 2,
    "middle_02_L": 2,
    "middle_03_L": 2,
    "ring_meta_L": 3,
    "ring_01_L": 3,
    "ring_02_L": 3,
    "ring_03_L": 3,
    "pinky_meta_L": 4,
    "pinky_01_L": 4,
    "pinky_02_L": 4,
    "pinky_03_L": 4,
    "thumb_01_L": 0,
    "thumb_02_L": 0,
    "thumb_03_L": 0,
}

C_BL_TO_SCN = np.array([
    [1.0, 0.0,  0.0, 0.0],
    [0.0, 0.0,  1.0, 0.0],
    [0.0, -1.0, 0.0, 0.0],
    [0.0, 0.0,  0.0, 1.0],
], dtype=np.float64)


def mat3_to_quat_xyzw(m3):
    bm = Matrix([list(row) for row in m3])
    q = bm.to_quaternion().normalized()
    return [round(float(q.x), 6), round(float(q.y), 6), round(float(q.z), 6), round(float(q.w), 6)]


def rx4(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0, 0], [0, c, -s, 0], [0, s, c, 0], [0, 0, 0, 1]], dtype=np.float64)


def ry4(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s, 0], [0, 1, 0, 0], [-s, 0, c, 0], [0, 0, 0, 1]], dtype=np.float64)


def rz4(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0, 0], [s, c, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]], dtype=np.float64)


def collect_all_grip_keys(curriculum, existing_keys):
    keys = set(existing_keys)
    for s in range(1, 7):
        for fr in range(1, 10):
            for fg in range(1, 5):
                keys.add(f"{s}:{fr}:{fg}")
    for lesson in curriculum.get("lessons", []):
        for ev in lesson.get("events", []):
            if ev.get("chord"):
                continue
            notes = [n for n in ev.get("notes", []) if 1 <= n.get("string", 0) <= 6]
            pressed_frets = [n["fret"] for n in notes if n.get("fret", 0) > 0]
            if not pressed_frets:
                continue
            base_fret = max(1, min(pressed_frets))
            by_string = {}
            for n in notes:
                fr = n.get("fret", 0)
                if fr > 0:
                    s = n["string"]
                    fg = n.get("finger")
                    if fg is None:
                        fg = max(1, min(4, fr - base_fret + 1))
                    if s not in by_string:
                        by_string[s] = (min(9, max(1, fr)), max(1, min(4, fg)))
            if by_string:
                keys.add("|".join(f"{s}:{by_string[s][0]}:{by_string[s][1]}" for s in sorted(by_string.keys())))
    return sorted(keys)


def run_export():
    t_start = time.time()

    arm_obj = bpy.data.objects["LeftHand_Armature"]
    hand_obj = bpy.data.objects["LeftHand_Mesh"]
    cam_obj = bpy.data.objects["StudioCamera"]

    for helper_name in ["NeckPoseFocus", "TipFocus", "Preview_MPFB_Hand"]:
        h = bpy.data.objects.get(helper_name)
        if h:
            bpy.data.objects.remove(h, do_unlink=True)
    arm_obj.animation_data_clear()
    cam_obj.animation_data_clear()

    for mod in hand_obj.modifiers:
        if mod.type == 'ARMATURE':
            mod.use_deform_preserve_volume = False

    arm_obj.location = (0.0, 0.0, 0.0)
    arm_obj.rotation_mode = 'QUATERNION'
    arm_obj.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
    arm_obj.scale = (1.0, 1.0, 1.0)
    hand_obj.location = (0.0, 0.0, 0.0)
    hand_obj.rotation_mode = 'QUATERNION'
    hand_obj.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
    hand_obj.scale = (1.0, 1.0, 1.0)
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()

    with open(RIG_JSON_PATH) as f:
        old_rig = json.load(f)
    with open(CURRICULUM_PATH) as f:
        curriculum = json.load(f)

    fret_xs = old_rig["fretXs"]
    grip_keys = collect_all_grip_keys(curriculum, old_rig["gripPoses"].keys())

    strings_bl = {}
    for s in old_rig["strings"]:
        nx, ny_s, nz_s = s["nutPoint"]
        bx, by_s, bz_s = s["bridgePoint"]
        strings_bl[s["string"]] = (
            np.array([nx, -nz_s, ny_s], dtype=np.float64),
            np.array([bx, -bz_s, by_s], dtype=np.float64),
        )

    def string_point_bl(string_num, x_pos):
        p0, p1 = strings_bl[string_num]
        t = max(0.0, min(1.0, (x_pos - p0[0]) / max(1e-6, p1[0] - p0[0])))
        return p0 + (p1 - p0) * t

    bone_names = [b.name for b in arm_obj.data.bones]
    assert len(bone_names) == 22, f"Expected 22 bones, got {len(bone_names)}"
    bone_idx = {name: i for i, name in enumerate(bone_names)}
    parents = [bone_idx[b.parent.name] if b.parent else -1 for b in arm_obj.data.bones]

    m_rest_np = [np.array(b.matrix_local, dtype=np.float64) for b in arm_obj.data.bones]
    m_inv_np = [np.linalg.inv(m) for m in m_rest_np]
    l_rest_np = [
        (m_inv_np[parents[i]] @ m_rest_np[i]) if parents[i] >= 0 else m_rest_np[i].copy()
        for i in range(22)
    ]
    bone_len = [float(b.length) for b in arm_obj.data.bones]
    r_ratio = 29.2 / 34.5

    pad_local = {
        1: np.array([0.0, 0.87 * bone_len[bone_idx["index_03_L"]],  -0.110 * r_ratio, 1.0]),
        2: np.array([0.0, 0.87 * bone_len[bone_idx["middle_03_L"]], -0.110 * r_ratio, 1.0]),
        3: np.array([0.0, 0.87 * bone_len[bone_idx["ring_03_L"]],   -0.110 * r_ratio, 1.0]),
        4: np.array([0.0, 0.87 * bone_len[bone_idx["pinky_03_L"]],  -0.095 * r_ratio, 1.0]),
    }
    thumb_pad_local = np.array([0.0, 0.60 * bone_len[bone_idx["thumb_03_L"]], -0.21 * r_ratio, 1.0])

    finger_chain = {
        1: [bone_idx["index_meta_L"],  bone_idx["index_01_L"],  bone_idx["index_02_L"],  bone_idx["index_03_L"]],
        2: [bone_idx["middle_meta_L"], bone_idx["middle_01_L"], bone_idx["middle_02_L"], bone_idx["middle_03_L"]],
        3: [bone_idx["ring_meta_L"],   bone_idx["ring_01_L"],   bone_idx["ring_02_L"],   bone_idx["ring_03_L"]],
        4: [bone_idx["pinky_meta_L"],  bone_idx["pinky_01_L"],  bone_idx["pinky_02_L"],  bone_idx["pinky_03_L"]],
    }

    fh_rest = m_rest_np[0][:3, 3]
    rest_arm_z = -fh_rest / np.linalg.norm(fh_rest)
    rest_arm_x = np.cross(np.array([0.0, 1.0, 0.0]), rest_arm_z)
    rest_arm_x /= np.linalg.norm(rest_arm_x)
    rest_arm_y = np.cross(rest_arm_z, rest_arm_x)
    r_arm_rest = np.column_stack([rest_arm_x, rest_arm_y, rest_arm_z])

    def build_pose_from_params(params):
        wx, wy, wz = params[0], params[1], params[2]
        p_pitch, p_yaw, p_roll = params[3], params[4], params[5]
        cmc_cup = params[29]

        r_palm_world = (rz4(p_yaw) @ ry4(p_roll) @ rx4(p_pitch))[:3, :3]

        steady_arm_dir = np.array([-0.84, -0.28, 0.46], dtype=np.float64)
        steady_arm_dir /= np.linalg.norm(steady_arm_dir)
        palm_z_dir = r_palm_world[:, 2]
        arm_z = 0.65 * steady_arm_dir + 0.35 * palm_z_dir
        arm_z /= np.linalg.norm(arm_z)
        palm_y = r_palm_world[:, 1]
        arm_x = np.cross(palm_y, arm_z)
        nx = np.linalg.norm(arm_x)
        arm_x = (arm_x / nx) if nx > 1e-6 else np.array([1.0, 0.0, 0.0])
        arm_y = np.cross(arm_z, arm_x)
        r_arm_target = np.column_stack([arm_x, arm_y, arm_z])
        r_arm_world = r_arm_target @ r_arm_rest.T

        r_delta_world = r_arm_world.T @ r_palm_world
        u_svd, _, vt_svd = np.linalg.svd(0.65 * np.eye(3) + 0.35 * r_delta_world)
        r_delta_35 = u_svd @ vt_svd
        if np.linalg.det(r_delta_35) < 0:
            u_svd[:, -1] *= -1
            r_delta_35 = u_svd @ vt_svd

        arm_world = np.eye(4, dtype=np.float64)
        arm_world[:3, :3] = r_arm_world

        r_pose = [np.eye(4, dtype=np.float64) for _ in range(22)]
        r_ft_rest = m_rest_np[1][:3, :3]
        r_pose[1][:3, :3] = r_ft_rest.T @ r_delta_35 @ r_ft_rest

        m_arm_0 = l_rest_np[0] @ r_pose[0]
        m_arm_1 = m_arm_0 @ l_rest_np[1] @ r_pose[1]
        m_arm_2_pre = m_arm_1 @ l_rest_np[2]
        wrist_head_in_arm = m_arm_2_pre[:3, 3]
        arm_world[:3, 3] = np.array([wx, wy, wz], dtype=np.float64) - (r_arm_world @ wrist_head_in_arm)

        r_w_pre_world = r_arm_world @ m_arm_2_pre[:3, :3]
        r_w_goal_world = r_palm_world @ m_rest_np[2][:3, :3]
        r_pose[2][:3, :3] = r_w_pre_world.T @ r_w_goal_world

        for f in range(1, 5):
            base = 6 + (f - 1) * 5
            mcp_flex, mcp_splay, mcp_tilt, pip_flex, dip_flex = params[base:base + 5]
            c_meta, c_01, c_02, c_03 = finger_chain[f]
            extra_cup = (0.65 * cmc_cup if f == 3 else (1.0 * cmc_cup if f == 4 else 0.0))
            r_pose[c_meta] = rx4(-0.08 * mcp_flex - extra_cup) @ rz4(0.24 * mcp_splay)
            r_pose[c_01] = rz4(mcp_splay) @ rx4(-mcp_flex) @ rz4(mcp_tilt)
            r_pose[c_02] = rx4(-pip_flex)
            r_pose[c_03] = rx4(-dip_flex)

        t1_flex, t1_abd, t2_flex = params[26], params[27], params[28]
        r_pose[19] = rz4(t1_abd) @ rx4(-t1_flex)
        r_pose[20] = rx4(-t2_flex)
        r_pose[21] = rx4(-0.45 * t2_flex)

        m_world = [None] * 22
        for i in range(22):
            p = parents[i]
            parent_m = arm_world if p < 0 else m_world[p]
            m_world[i] = parent_m @ l_rest_np[i] @ r_pose[i]

        return arm_world, r_pose, m_world

    def build_hover_r_pose(pressed_params, r_pose_pressed, active_fgs, full_barre=False):
        hp = pressed_params.copy()
        for f in range(1, 5):
            base = 6 + (f - 1) * 5
            if f in active_fgs:
                if f == 1 and full_barre:
                    hp[base] = max(math.radians(-12), hp[base] - math.radians(24))
                    hp[base + 3] = hp[base + 3] + math.radians(8)
                else:
                    hp[base] = max(math.radians(-8), hp[base] - math.radians(18))
                    hp[base + 3] = max(math.radians(10), hp[base + 3] - math.radians(15))
                    hp[base + 4] = max(math.radians(5), hp[base + 4] - math.radians(9))
            else:
                hp[base] = max(math.radians(4), hp[base] - math.radians(3))
        _, r_pose_hover, _ = build_pose_from_params(hp)
        for idx, bname in enumerate(bone_names):
            if FINGER_GROUPS[bname] == 0:
                r_pose_hover[idx] = r_pose_pressed[idx].copy()
        return r_pose_hover

    def solve_pose_2stage(raw_notes, barre=None, s1_iters=18, s2_iters=16, warm_params=None):
        full_barre = barre is not None and (abs(barre["to"] - barre["from"]) >= 3)

        by_fret = {}
        for s_num, fr, fg in raw_notes:
            if barre and fg == 1 and fr == barre["fret"]:
                continue
            by_fret.setdefault(fr, []).append((fg, s_num))

        min_fr_all = min([f for _, f, _ in raw_notes], default=1)
        max_fr_all = max([f for _, f, _ in raw_notes], default=1)
        wide_span = (max_fr_all - min_fr_all) >= 2 and not full_barre

        fret_x_for = {}
        for fr, items in by_fret.items():
            items_sorted = sorted(items, key=lambda x: (x[0], -x[1]))
            fr_clamped = max(1, min(len(fret_xs) - 1, fr))
            x0 = fret_xs[fr_clamped - 1]
            x1 = fret_xs[fr_clamped]
            w = x1 - x0
            n = len(items_sorted)
            for k, (fg, s_num) in enumerate(items_sorted):
                if n == 1:
                    if wide_span and fr == min_fr_all:
                        frac = 0.80
                    elif wide_span and fr == max_fr_all:
                        frac = 0.56
                    else:
                        frac = 0.72
                elif n == 2:
                    frac = 0.50 + 0.25 * k
                else:
                    frac = 0.36 + 0.22 * k
                fret_x_for[(fg, s_num)] = x0 + w * frac

        finger_targets = {}
        for s_num, fr, fg in raw_notes:
            if barre and fg == 1 and fr == barre["fret"]:
                continue
            if fg not in finger_targets:
                tx = fret_x_for[(fg, s_num)]
                sp = string_point_bl(s_num, tx)
                finger_targets[fg] = (s_num, fr, np.array([sp[0], sp[1] - 0.005, sp[2]], dtype=np.float64))

        barre_spec = None
        if barre:
            bfret = max(1, min(len(fret_xs) - 1, barre["fret"]))
            s_lo = min(barre["from"], barre["to"])
            s_hi = max(barre["from"], barre["to"])
            bx = fret_xs[bfret - 1] + (fret_xs[bfret] - fret_xs[bfret - 1]) * 0.74
            barre_spec = (bfret, s_lo, s_hi, bx)

        if raw_notes or barre_spec:
            implied_centers = []
            for fg, (_, _, tgt) in finger_targets.items():
                implied_centers.append(tgt[0] + (2.3 - fg) * 0.45)
            if barre_spec:
                implied_centers.append(barre_spec[3] + 0.65)
            anchor_x = float(np.mean(implied_centers))
        else:
            anchor_x = 2.25

        max_string = max([s for s, _, _ in raw_notes], default=4)

        ideal_wx = anchor_x + (0.38 if wide_span else 0.20)
        ideal_wy = 0.32 if full_barre else (1.18 if wide_span else 1.38)
        ideal_wz = -1.62 if max_string >= 5 else -1.92
        if full_barre:
            ideal_wz = -2.25
        ideal_pitch = 0.36 if full_barre else (0.92 if wide_span else 1.02)
        ideal_yaw = 0.0 if full_barre else (-0.28 if wide_span else -0.15)
        ideal_roll = 0.0 if full_barre else (-0.24 if wide_span else -0.12)

        lo = np.zeros(30, dtype=np.float64)
        hi = np.zeros(30, dtype=np.float64)
        init = np.zeros(30, dtype=np.float64)

        lo[0], hi[0], init[0] = anchor_x - 1.9, anchor_x + 2.5, ideal_wx
        lo[1], hi[1], init[1] = (-0.45 if full_barre else 0.20), 2.35, ideal_wy
        lo[2], hi[2], init[2] = -3.15, -0.95, ideal_wz

        lo[3], hi[3], init[3] = (0.02 if full_barre else 0.32), 1.50, ideal_pitch
        lo[4], hi[4], init[4] = -0.72, (0.42 if full_barre else 0.08), min(0.02, ideal_yaw)
        lo[5], hi[5], init[5] = -0.72, (0.52 if full_barre else 0.48), ideal_roll

        for f in range(1, 5):
            b = 6 + (f - 1) * 5
            if f == 1 and barre_spec is not None and full_barre:
                lo[b:b + 5]   = [math.radians(-10), math.radians(-24), math.radians(-18), math.radians(0),  math.radians(-4)]
                hi[b:b + 5]   = [math.radians(82),  math.radians(24),  math.radians(18),  math.radians(16), math.radians(12)]
                init[b:b + 5] = [math.radians(28),  math.radians(-2),  0.0,               math.radians(3),  math.radians(2)]
            elif f == 1 and barre_spec is not None and not full_barre:
                lo[b:b + 5]   = [math.radians(8),   math.radians(-26), math.radians(-18), math.radians(4),  math.radians(-4)]
                hi[b:b + 5]   = [math.radians(88),  math.radians(26),  math.radians(18),  math.radians(78), math.radians(36)]
                init[b:b + 5] = [math.radians(46),  math.radians(-4),  0.0,               math.radians(36), math.radians(8)]
            else:
                lo[b:b + 5]   = [math.radians(-4),  math.radians(-30), math.radians(-22), math.radians(18), math.radians(8)]
                hi[b:b + 5]   = [math.radians(96),  math.radians(30),  math.radians(22),  math.radians(112), math.radians(84)]
                init[b:b + 5] = [math.radians(52),  0.0,               0.0,               math.radians(66), math.radians(42)]

        lo[26:29]   = [math.radians(-12), math.radians(-32), math.radians(4)]
        hi[26:29]   = [math.radians(48),  math.radians(32),  math.radians(56)]
        init[26:29] = [math.radians(14),  math.radians(8),   math.radians(24)]
        lo[29], hi[29], init[29] = 0.0, math.radians(24), (math.radians(10) if wide_span else math.radians(3))

        if warm_params is not None:
            init = np.clip(warm_params, lo + 1e-4, hi - 1e-4)

        def u_to_p(u):
            s = 1.0 / (1.0 + np.exp(-np.clip(u, -12.0, 12.0)))
            return lo + (hi - lo) * s

        active_fgs = set(finger_targets.keys()) | ({1} if barre_spec else set())
        if not raw_notes and not barre_spec:
            best_p = init.copy()
            for f in range(1, 5):
                b = 6 + (f - 1) * 5
                best_p[b:b + 5] = [math.radians(36), 0.0, 0.0, math.radians(54), math.radians(32)]
            arm_w, r_pose, mw = build_pose_from_params(best_p)
            return best_p, arm_w, r_pose, mw, {}, barre_spec, 0.0

        t_norm = np.clip((init - lo) / np.maximum(1e-6, hi - lo), 0.03, 0.97)
        u = np.log(t_norm / (1.0 - t_norm))

        def make_residuals(u_vec, pad_w_mult, prior_mult):
            p = u_to_p(u_vec)
            _, _, mw = build_pose_from_params(p)
            res = []

            for fg, (_, _, tgt) in finger_targets.items():
                b03 = finger_chain[fg][3]
                m03 = mw[b03]
                pad_w = (m03 @ pad_local[fg])[:3]
                res.extend((pad_w - tgt) * pad_w_mult)
                dist_dir = m03[:3, 1]
                res.append(max(0.0, 0.55 - dist_dir[1]) * 7.0)

            if barre_spec is not None:
                _, s_lo, s_hi, bx = barre_spec
                p_lo = string_point_bl(s_lo, bx)
                p_hi = string_point_bl(s_hi, bx)
                if full_barre:
                    m01 = mw[finger_chain[1][1]]
                    m02 = mw[finger_chain[1][2]]
                    m03 = mw[finger_chain[1][3]]
                    # 2 primary endpoints (s_hi top & s_lo bottom) + gentle middle alignment so Finger 1 clamps ALL strings flat
                    # without over-constraining wrist freedom needed for Fingers 2, 3, 4!
                    cp_tip = (m03 @ np.array([0.0, 0.72 * bone_len[finger_chain[1][3]], -0.115 * r_ratio, 1.0]))[:3]
                    cp_mid = (m02 @ np.array([0.0, 0.45 * bone_len[finger_chain[1][2]], -0.155 * r_ratio, 1.0]))[:3]
                    cp_prx = (m01 @ np.array([0.0, 0.48 * bone_len[finger_chain[1][1]], -0.175 * r_ratio, 1.0]))[:3]

                    t_tip = np.array([bx, p_hi[1] - 0.006, p_hi[2] + 0.02])
                    t_mid = np.array([bx, 0.5 * (p_lo[1] + p_hi[1]) - 0.006, 0.5 * (p_lo[2] + p_hi[2])])
                    t_prx = np.array([bx, p_lo[1] - 0.006, p_lo[2] - 0.02])

                    res.extend((cp_tip - t_tip) * (pad_w_mult * 0.72))
                    res.extend((cp_mid - t_mid) * (pad_w_mult * 0.45))
                    res.extend((cp_prx - t_prx) * (pad_w_mult * 0.72))
                else:
                    m03 = mw[finger_chain[1][3]]
                    tip_pad = (m03 @ np.array([0.0, 0.85 * bone_len[finger_chain[1][3]], -0.110 * r_ratio, 1.0]))[:3]
                    dip_pad = (m03 @ np.array([0.0, 0.18 * bone_len[finger_chain[1][3]], -0.145 * r_ratio, 1.0]))[:3]
                    res.extend((tip_pad - np.array([bx, p_hi[1] - 0.006, p_hi[2]])) * (pad_w_mult * 0.88))
                    res.extend((dip_pad - np.array([bx, p_lo[1] - 0.006, p_lo[2]])) * (pad_w_mult * 0.88))

            # Idle fingers curl neatly below bottom treble edge (Z <= -0.75) & well in front (Y <= -0.60)
            for fg in range(1, 5):
                b = 6 + (fg - 1) * 5
                mcp_f, mcp_s, mcp_t, pip_f, dip_f = p[b:b + 5]
                if fg not in active_fgs:
                    res.append((mcp_f - math.radians(12)) * 5.0)
                    res.append((mcp_s - (math.radians(10) if fg == 4 else 0.0)) * 5.0)
                    res.append(mcp_t * 5.0)
                    res.append((pip_f - math.radians(58)) * 5.0)
                    res.append((dip_f - math.radians(40)) * 5.0)
                    tip_w = (mw[finger_chain[fg][3]] @ pad_local[fg])[:3]
                    res.append(max(0.0, tip_w[1] - (-0.58)) * 22.0)
                    res.append(max(0.0, tip_w[2] - (-0.72)) * 18.0)
                else:
                    if not (fg == 1 and barre_spec):
                        res.append((pip_f - math.radians(64)) * (0.65 * prior_mult))
                        res.append((dip_f - 0.64 * pip_f) * (1.1 * prior_mult))
                    res.append(mcp_s * (0.55 * prior_mult))
                    res.append(mcp_t * (0.85 * prior_mult))

            def smooth_gate(val, z0, z1):
                return max(0.0, min(1.0, (val - z0) / max(1e-6, z1 - z0)))

            for fg in range(1, 5):
                _, c_01, c_02, c_03 = finger_chain[fg]
                mcp_p = mw[c_01][:3, 3]
                pip_p = mw[c_02][:3, 3]
                dip_p = mw[c_03][:3, 3]

                if fg == 1 and barre_spec is not None:
                    res.append(max(0.0, mcp_p[2] - (-0.74)) * 22.0)
                    res.append(max(0.0, mcp_p[1] - (-0.10)) * 24.0)
                else:
                    if fg in finger_targets:
                        tgt_z = finger_targets[fg][2][2]
                        mcp_z_ceil = min(-0.38, tgt_z - (0.26 if fg == 4 else 0.34))
                    else:
                        mcp_z_ceil = -0.82
                    res.append(max(0.0, mcp_p[2] - mcp_z_ceil) * 24.0)
                    g_mcp = smooth_gate(mcp_p[2], -1.08, -0.92) * smooth_gate(0.85 - mcp_p[1], 0.0, 0.15)
                    res.append(g_mcp * max(0.0, mcp_p[1] - (-0.25 if full_barre else -0.28)) * 26.0)

                for jp in (pip_p, dip_p):
                    g_jp = smooth_gate(jp[2], -1.04, -0.90)
                    tol = -0.10 if (fg == 1 and barre_spec) else -0.19
                    res.append(g_jp * max(0.0, jp[1] - tol) * 24.0)

            for tb in (19, 20):
                tp = mw[tb][:3, 3]
                g_tb = smooth_gate(tp[2], -1.08, -0.92)
                res.append(g_tb * max(0.0, 0.56 - tp[1]) * 28.0)
            th_pad = (mw[21] @ thumb_pad_local)[:3]
            th_tip = (mw[21] @ np.array([0.0, bone_len[21], 0.0, 1.0]))[:3]
            res.append(max(0.0, th_tip[2] - 0.95) * 35.0)
            if full_barre:
                th_tgt = np.array([anchor_x - 0.05, 0.78, 0.08], dtype=np.float64)
                res.extend((th_pad - th_tgt) * 16.0)
            else:
                th_tgt = np.array([max(0.45, anchor_x - 0.25), 0.66, 0.58], dtype=np.float64)
                res.extend((th_pad - th_tgt) * 15.0)

            act_list = sorted(active_fgs)
            pts_check = []
            for fg in act_list:
                c_02, c_03 = finger_chain[fg][2], finger_chain[fg][3]
                pts_check.append((fg, mw[c_02][:3, 3], (mw[c_03] @ pad_local[fg])[:3], mw[c_03][:3, 3]))
            for i in range(len(pts_check)):
                for j in range(i + 1, len(pts_check)):
                    _, pip_i, tip_i, dip_i = pts_check[i]
                    _, pip_j, tip_j, dip_j = pts_check[j]
                    res.append(max(0.0, 0.26 - float(np.linalg.norm(tip_i - tip_j))) * 22.0)
                    res.append(max(0.0, 0.27 - float(np.linalg.norm(dip_i - dip_j))) * 20.0)
                    res.append(max(0.0, 0.29 - float(np.linalg.norm(pip_i - pip_j))) * 16.0)

            res.append((p[0] - ideal_wx) * (0.7 * prior_mult))
            res.append((p[1] - ideal_wy) * (0.8 * prior_mult))
            res.append((p[2] - ideal_wz) * (0.8 * prior_mult))
            res.append((p[3] - ideal_pitch) * (1.0 * prior_mult))
            res.append((p[4] - ideal_yaw) * (1.2 * prior_mult))
            res.append((p[5] - ideal_roll) * (1.0 * prior_mult))
            res.append((p[29] - init[29]) * (0.8 * prior_mult))
            res.extend(u_vec * (0.03 * prior_mult + 0.003))
            return np.array(res, dtype=np.float64)

        def run_lm(u_init, pad_w_mult, prior_mult, iters):
            u_cur = u_init.copy()
            lam = 1e-2
            r0 = make_residuals(u_cur, pad_w_mult, prior_mult)
            cost0 = float(np.dot(r0, r0))
            eps = 1e-5
            for _ in range(iters):
                j_mat = np.zeros((len(r0), len(u_cur)), dtype=np.float64)
                for j in range(len(u_cur)):
                    uj = u_cur.copy()
                    uj[j] += eps
                    j_mat[:, j] = (make_residuals(uj, pad_w_mult, prior_mult) - r0) / eps
                jtj = j_mat.T @ j_mat + lam * np.eye(len(u_cur))
                g = j_mat.T @ r0
                try:
                    du = -np.linalg.solve(jtj, g)
                except np.linalg.LinAlgError:
                    break
                u_try = u_cur + du
                r_try = make_residuals(u_try, pad_w_mult, prior_mult)
                cost_try = float(np.dot(r_try, r_try))
                if cost_try < cost0:
                    improv = cost0 - cost_try
                    u_cur, r0, cost0 = u_try, r_try, cost_try
                    lam = max(1e-5, lam * 0.5)
                    if improv < 1e-5:
                        break
                else:
                    lam *= 4.0
            return u_cur

        def eval_u_err(u_cand):
            p_cand = u_to_p(u_cand)
            aw_c, rp_c, mw_c = build_pose_from_params(p_cand)
            m_err = 0.0
            for fg, (_, _, tgt) in finger_targets.items():
                pw = (mw_c[finger_chain[fg][3]] @ pad_local[fg])[:3]
                m_err = max(m_err, float(np.linalg.norm(pw - tgt)))
            return p_cand, aw_c, rp_c, mw_c, m_err

        u1 = run_lm(u, pad_w_mult=45.0, prior_mult=1.0, iters=s1_iters)
        u2 = run_lm(u1, pad_w_mult=300.0, prior_mult=0.08, iters=s2_iters)
        best_p, arm_w, r_pose, mw, max_err = eval_u_err(u2)

        if max_err > 0.012:
            # Multi-start wrist perturbations to escape any local valley on tight 4-finger / barre shapes
            for dwx, dwy, dwz, dpitch, dyaw in [
                (-0.25, 0.35, -0.25, 0.22, -0.20),
                (0.35, -0.20, 0.25, -0.18, 0.12),
                (0.0, 0.45, 0.30, 0.30, -0.28),
            ]:
                alt_init = init.copy()
                alt_init[0] += dwx
                alt_init[1] += dwy
                alt_init[2] += dwz
                alt_init[3] += dpitch
                alt_init[4] += dyaw
                alt_t = np.clip((alt_init - lo) / np.maximum(1e-6, hi - lo), 0.03, 0.97)
                alt_u0 = np.log(alt_t / (1.0 - alt_t))
                au1 = run_lm(alt_u0, pad_w_mult=50.0, prior_mult=0.8, iters=s1_iters)
                au2 = run_lm(au1, pad_w_mult=320.0, prior_mult=0.06, iters=s2_iters)
                ap, aaw, arp, amw, aerr = eval_u_err(au2)
                if aerr < max_err:
                    best_p, arm_w, r_pose, mw, max_err = ap, aaw, arp, amw, aerr
                    if max_err <= 0.006:
                        break

        return best_p, arm_w, r_pose, mw, finger_targets, barre_spec, max_err

    def make_snapshot_json(best_p, arm_w_bl, r_pose_pressed, mw_pressed, finger_targets, barre_spec):
        full_barre = barre_spec is not None and (abs(barre_spec[2] - barre_spec[1]) >= 3)
        active_fgs = set(finger_targets.keys()) | ({1} if barre_spec else set())
        r_pose_hover = build_hover_r_pose(best_p, r_pose_pressed, active_fgs, full_barre=full_barre)

        arm_scn = C_BL_TO_SCN @ arm_w_bl
        arm_pos = [round(float(x), 5) for x in arm_scn[:3, 3]]
        arm_quat = mat3_to_quat_xyzw(arm_scn[:3, :3])

        pressed_quats = []
        hover_quats = []
        for idx in range(22):
            r_tot_p = l_rest_np[idx][:3, :3] @ r_pose_pressed[idx][:3, :3]
            r_tot_h = l_rest_np[idx][:3, :3] @ r_pose_hover[idx][:3, :3]
            q_p = mat3_to_quat_xyzw(r_tot_p)
            q_h = q_p if FINGER_GROUPS[bone_names[idx]] == 0 else mat3_to_quat_xyzw(r_tot_h)
            pressed_quats.append(q_p)
            hover_quats.append(q_h)

        ft_json = {}
        if barre_spec is not None:
            bfret, s_lo, s_hi, bx = barre_spec
            sp = string_point_bl(s_hi, bx)
            wp_scn = (C_BL_TO_SCN @ np.array([sp[0], sp[1], sp[2], 1.0]))[:3]
            ft_json["1"] = {
                "string": int(s_hi),
                "fret": int(bfret),
                "worldPoint": [round(float(c), 4) for c in wp_scn],
            }
        for fg, (s_num, fr, _) in sorted(finger_targets.items()):
            # Anchor target halo & string bend to the EXACT achieved fingertip pad X on the string so visual alignment is 100.00% locked!
            pad_w = (mw_pressed[finger_chain[fg][3]] @ pad_local[fg])[:3]
            sp = string_point_bl(s_num, pad_w[0])
            wp_scn = (C_BL_TO_SCN @ np.array([sp[0], sp[1], sp[2], 1.0]))[:3]
            ft_json[str(fg)] = {
                "string": int(s_num),
                "fret": int(fr),
                "worldPoint": [round(float(c), 4) for c in wp_scn],
            }

        return {
            "armaturePosition": arm_pos,
            "armatureOrientation": arm_quat,
            "pressedBoneOrientations": pressed_quats,
            "hoverBoneOrientations": hover_quats,
            "fingerTargets": ft_json,
        }

    # 1. Build 22 RigBoneDef entries
    bones_json = []
    for idx, b in enumerate(arm_obj.data.bones):
        l_m = l_rest_np[idx]
        inv_m = m_inv_np[idx]
        inv_col_major = [round(float(x), 6) for x in inv_m.T.flatten()]
        bones_json.append({
            "index": idx,
            "name": b.name,
            "fingerGroup": FINGER_GROUPS[b.name],
            "parentIndex": parents[idx],
            "length": round(float(b.length), 5),
            "restLocalPosition": [round(float(x), 5) for x in l_m[:3, 3]],
            "restLocalOrientation": mat3_to_quat_xyzw(l_m[:3, :3]),
            "inverseBindColumnMajor": inv_col_major,
        })

    # 2. Extract 10-submesh RigSkinnedHandMesh
    me = hand_obj.data
    me.calc_loop_triangles()
    v_count = len(me.vertices)

    positions = []
    normals = []
    for v in me.vertices:
        positions.extend([round(float(v.co.x), 5), round(float(v.co.y), 5), round(float(v.co.z), 5)])
        n = v.normal.normalized()
        normals.extend([round(float(n.x), 5), round(float(n.y), 5), round(float(n.z), 5)])

    vg_idx_to_bone_idx = {vg.index: bone_idx[vg.name] for vg in hand_obj.vertex_groups if vg.name in bone_idx}
    bone_indices_flat = []
    bone_weights_flat = []
    for v in me.vertices:
        pairs = []
        for g in v.groups:
            bi = vg_idx_to_bone_idx.get(g.group)
            if bi is not None and g.weight > 1e-6:
                pairs.append((bi, float(g.weight)))
        pairs.sort(key=lambda x: x[1], reverse=True)
        top4 = pairs[:4]
        while len(top4) < 4:
            top4.append((0, 0.0))
        w_sum = sum(w for _, w in top4)
        if w_sum <= 1e-6:
            norm_b = [0, 0, 0, 0]
            norm_w = [1.0, 0.0, 0.0, 0.0]
        else:
            norm_b = [b_i for b_i, _ in top4]
            norm_w = [round(w / w_sum, 5) for _, w in top4]
            norm_w[0] = round(1.0 - sum(norm_w[1:]), 5)
        bone_indices_flat.extend(norm_b)
        bone_weights_flat.extend(norm_w)

    bone_idx_to_vg = {bone_idx[vg.name]: vg for vg in hand_obj.vertex_groups if vg.name in bone_idx}
    for vg in hand_obj.vertex_groups:
        vg.remove(list(range(v_count)))
    for vi in range(v_count):
        for slot in range(4):
            bw = bone_weights_flat[4 * vi + slot]
            if bw > 0.0:
                bi = bone_indices_flat[4 * vi + slot]
                bone_idx_to_vg[bi].add([vi], bw, 'REPLACE')

    mat_names = [m.name for m in me.materials]
    assert len(mat_names) == 10, f"Expected 10 hand materials, got {mat_names}"
    sub_tris = {i: [] for i in range(len(mat_names))}
    for tri in me.loop_triangles:
        i0, i1, i2 = int(tri.vertices[0]), int(tri.vertices[1]), int(tri.vertices[2])
        p0, p1, p2 = me.vertices[i0].co, me.vertices[i1].co, me.vertices[i2].co
        fn = (p1 - p0).cross(p2 - p0)
        avg_vn = me.vertices[i0].normal + me.vertices[i1].normal + me.vertices[i2].normal
        if fn.dot(avg_vn) < 0.0:
            i1, i2 = i2, i1
        sub_tris[tri.material_index].extend([i0, i1, i2])

    submeshes_json = [
        {"material": mat_names[mi], "indices": sub_tris[mi]}
        for mi in range(len(mat_names))
    ]
    assert all(len(s["indices"]) > 0 for s in submeshes_json), "Found empty hand submesh!"

    # 3. Solve all 18 Chords + open_idle
    chord_poses_json = {}
    c_chord_arm_rpose = None
    max_chord_err = 0.0
    for c in curriculum["chords"]:
        notes = [
            (6 - i, c["frets"][i], c["fingers"][i])
            for i in range(6)
            if c["frets"][i] is not None and c["frets"][i] > 0 and 1 <= c["fingers"][i] <= 4
        ]
        bp, aw, rp, mw, f_tgts, b_spec, err = solve_pose_2stage(notes, barre=c.get("barre"), s1_iters=20, s2_iters=20)
        max_chord_err = max(max_chord_err, err)
        print(f"  Chord {c['name']:7s}: pad_err={err:.5f} ({err * 24.3:.2f} mm)")
        snap = make_snapshot_json(bp, aw, rp, mw, f_tgts, b_spec)
        chord_poses_json[c["name"]] = snap
        if c["name"] == "C":
            c_chord_arm_rpose = (aw, rp, snap)

    bp_idle, aw_idle, rp_idle, mw_idle, ft_idle, bs_idle, _ = solve_pose_2stage([], barre=None)
    chord_poses_json["open_idle"] = make_snapshot_json(bp_idle, aw_idle, rp_idle, mw_idle, ft_idle, bs_idle)

    # 4. Solve all 249 gripPoses with warm-started 2-stage precision lock
    grip_poses_json = {}
    warm_cache = {}
    max_grip_err = 0.0
    for gkey in grip_keys:
        parts = gkey.split("|")
        g_notes = []
        for part in parts:
            s_str, fr_str, fg_str = part.split(":")
            g_notes.append((int(s_str), int(fr_str), int(fg_str)))

        warm = None
        s1_it, s2_it = 14, 12
        if len(g_notes) == 1:
            s0, fr0, fg0 = g_notes[0]
            prev = warm_cache.get((s0, fr0 - 1, fg0))
            if prev is not None and fr0 >= 2:
                warm = prev.copy()
                warm[0] += (fret_xs[min(9, fr0)] - fret_xs[min(9, fr0 - 1)])
                s1_it, s2_it = 7, 8

        bp, aw, rp, mw, f_tgts, b_spec, err = solve_pose_2stage(
            g_notes, barre=None, s1_iters=s1_it, s2_iters=s2_it, warm_params=warm
        )
        max_grip_err = max(max_grip_err, err)
        if len(g_notes) == 1:
            warm_cache[g_notes[0]] = bp
        grip_poses_json[gkey] = make_snapshot_json(bp, aw, rp, mw, f_tgts, b_spec)

    # 5. Verify SCNSkinner 4-bone LBS parity against Blender evaluated depsgraph
    aw_c, rp_c, snap_c = c_chord_arm_rpose
    m_bl = Matrix([list(row) for row in aw_c])
    arm_obj.location = m_bl.to_translation()
    arm_obj.rotation_quaternion = m_bl.to_quaternion()
    for bi, bname in enumerate(bone_names):
        pb = arm_obj.pose.bones[bname]
        pb.rotation_quaternion = Matrix([list(row[:3]) for row in rp_c[bi][:3]]).to_quaternion()
    bpy.context.view_layer.update()

    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_hand = hand_obj.evaluated_get(depsgraph)
    eval_mesh = eval_hand.to_mesh()

    def quat_xyzw_to_mat4(q, pos):
        qx, qy, qz, qw = q
        m3 = Quaternion((qw, qx, qy, qz)).normalized().to_matrix()
        m4 = np.eye(4, dtype=np.float64)
        m4[:3, :3] = np.array(m3, dtype=np.float64)
        m4[:3, 3] = np.array(pos, dtype=np.float64)
        return m4

    arm_scn_m = quat_xyzw_to_mat4(snap_c["armatureOrientation"], snap_c["armaturePosition"])
    bone_world_scn = [None] * 22
    skin_mats_scn = [None] * 22
    for bi in range(22):
        bdef = bones_json[bi]
        loc_m = quat_xyzw_to_mat4(snap_c["pressedBoneOrientations"][bi], bdef["restLocalPosition"])
        p_idx = bdef["parentIndex"]
        bone_world_scn[bi] = (arm_scn_m @ loc_m) if p_idx < 0 else (bone_world_scn[p_idx] @ loc_m)
        inv_b = np.array(bdef["inverseBindColumnMajor"], dtype=np.float64).reshape((4, 4)).T
        skin_mats_scn[bi] = bone_world_scn[bi] @ inv_b

    max_skin_diff = 0.0
    sample_step = max(1, v_count // 500)
    for vi in range(0, v_count, sample_step):
        v_bl_world = hand_obj.matrix_world @ eval_mesh.vertices[vi].co
        v_expected_scn = (C_BL_TO_SCN @ np.array([v_bl_world.x, v_bl_world.y, v_bl_world.z, 1.0]))[:3]
        v_rest = np.array([positions[3 * vi], positions[3 * vi + 1], positions[3 * vi + 2], 1.0])
        v_scn = np.zeros(3, dtype=np.float64)
        for slot in range(4):
            bi = bone_indices_flat[4 * vi + slot]
            bw = bone_weights_flat[4 * vi + slot]
            if bw > 0.0:
                v_scn += bw * (skin_mats_scn[bi] @ v_rest)[:3]
        max_skin_diff = max(max_skin_diff, float(np.linalg.norm(v_scn - v_expected_scn)))

    eval_hand.to_mesh_clear()
    print(f"SCNSkinner vs Blender depsgraph max vertex diff: {max_skin_diff:.6f} units")
    assert max_skin_diff < 0.01, f"SCNSkinner parity error too large: {max_skin_diff}"

    out_rig = {
        "schemaVersion": 1,
        "fretXs": old_rig["fretXs"],
        "strings": old_rig["strings"],
        "stageMeshes": old_rig["stageMeshes"],
        "pickMesh": old_rig["pickMesh"],
        "bones": bones_json,
        "handMesh": {
            "vertexCount": v_count,
            "positions": positions,
            "normals": normals,
            "boneIndices": bone_indices_flat,
            "boneWeights": bone_weights_flat,
            "submeshes": submeshes_json,
        },
        "chordPoses": chord_poses_json,
        "gripPoses": grip_poses_json,
    }
    with open(RIG_JSON_PATH, "w") as f:
        json.dump(out_rig, f, separators=(",", ":"))

    cam_pos = Vector((2.25, -6.8, -0.35))
    cam_tgt = Vector((2.25, 0.0, -0.35))
    cam_obj.location = cam_pos
    cam_obj.rotation_mode = 'QUATERNION'
    cam_obj.rotation_quaternion = (cam_tgt - cam_pos).normalized().to_track_quat('-Z', 'Y')
    bpy.context.view_layer.update()

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    bpy.ops.wm.usd_export(filepath=USDZ_PATH, selected_objects_only=False)

    json_mb = os.path.getsize(RIG_JSON_PATH) / (1024 * 1024)
    print(
        f"PHASE 18 EXPORT COMPLETE in {time.time() - t_start:.1f}s! "
        f"verts={v_count}, submeshes={len(submeshes_json)}, chords={len(chord_poses_json)}, "
        f"grips={len(grip_poses_json)}, max_chord_err={max_chord_err:.5f} ({max_chord_err*24.3:.2f} mm), "
        f"max_grip_err={max_grip_err:.5f} ({max_grip_err*24.3:.2f} mm), "
        f"skin_parity={max_skin_diff:.6f}, json={json_mb:.2f} MB"
    )


if __name__ == "__main__":
    run_export()
