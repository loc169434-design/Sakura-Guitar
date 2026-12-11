"""
Solves biomechanical human guitarist IK poses for all 18 chords + open_idle + 231 single/multi-note
grips on the CC0 anatomical sculpted LeftHand_Mesh + 22-bone LeftHand_Armature in Blender 5.2.2 LTS,
verifies SceneKit SCNSkinner 4-bone LBS skinning parity against Blender's evaluated depsgraph,
and exports:
  - Sakura Guitar/Resources/guitar-hand-rig.json
  - StoreAssets/3D-Source/SakuraGuitarHandRig.blend
  - StoreAssets/3D-Source/SakuraGuitarHandRig.usdz
"""

import json
import math
import os
import time
import bmesh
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

# Blender Z-up (X=neck, -Y=front strings, +Z=bass top) -> SceneKit Y-up (X=neck, +Y=bass top, +Z=front strings)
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


def run_export():
    t_start = time.time()

    arm_obj = bpy.data.objects["LeftHand_Armature"]
    hand_obj = bpy.data.objects["LeftHand_Mesh"]
    cam_obj = bpy.data.objects["StudioCamera"]

    # Remove temporary helper empties & animation keyframes so .blend/.usdz stay clean
    for helper_name in ["NeckPoseFocus", "TipFocus", "Preview_MPFB_Hand"]:
        h = bpy.data.objects.get(helper_name)
        if h:
            bpy.data.objects.remove(h, do_unlink=True)
    arm_obj.animation_data_clear()
    cam_obj.animation_data_clear()

    # Match SceneKit SCNSkinner 4-bone Linear Blend Skinning
    for mod in hand_obj.modifiers:
        if mod.type == 'ARMATURE':
            mod.use_deform_preserve_volume = False

    # Reset armature & mesh to bind pose at origin before reading rest geometry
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
    grip_keys = sorted(old_rig["gripPoses"].keys())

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
    for idx, p in enumerate(parents):
        assert p < idx, f"Topological order violated at bone {idx} ({bone_names[idx]}), parent {p}"

    m_rest_np = [np.array(b.matrix_local, dtype=np.float64) for b in arm_obj.data.bones]
    m_inv_np = [np.linalg.inv(m) for m in m_rest_np]
    l_rest_np = [
        (m_inv_np[parents[i]] @ m_rest_np[i]) if parents[i] >= 0 else m_rest_np[i].copy()
        for i in range(22)
    ]
    bone_len = [float(b.length) for b in arm_obj.data.bones]
    r_ratio = 29.2 / 34.5

    pad_local = {
        1: np.array([0.0, 0.78 * bone_len[bone_idx["index_03_L"]],  -0.145 * r_ratio, 1.0]),
        2: np.array([0.0, 0.78 * bone_len[bone_idx["middle_03_L"]], -0.145 * r_ratio, 1.0]),
        3: np.array([0.0, 0.78 * bone_len[bone_idx["ring_03_L"]],   -0.145 * r_ratio, 1.0]),
        4: np.array([0.0, 0.78 * bone_len[bone_idx["pinky_03_L"]],  -0.125 * r_ratio, 1.0]),
    }
    thumb_pad_local = np.array([0.0, 0.60 * bone_len[bone_idx["thumb_03_L"]], -0.21 * r_ratio, 1.0])

    finger_chain = {
        1: [bone_idx["index_meta_L"],  bone_idx["index_01_L"],  bone_idx["index_02_L"],  bone_idx["index_03_L"]],
        2: [bone_idx["middle_meta_L"], bone_idx["middle_01_L"], bone_idx["middle_02_L"], bone_idx["middle_03_L"]],
        3: [bone_idx["ring_meta_L"],   bone_idx["ring_01_L"],   bone_idx["ring_02_L"],   bone_idx["ring_03_L"]],
        4: [bone_idx["pinky_meta_L"],  bone_idx["pinky_01_L"],  bone_idx["pinky_02_L"],  bone_idx["pinky_03_L"]],
    }

    def build_pose_from_params(params):
        wx, wy, wz = params[0], params[1], params[2]
        p_pitch, p_yaw, p_roll = params[3], params[4], params[5]

        r_palm_world = (rz4(p_yaw) @ ry4(p_roll) @ rx4(p_pitch))[:3, :3]
        r_wrist_bend_hand = (ry4(0.54) @ rx4(0.30))[:3, :3]
        r_bend_40 = (ry4(0.54 * 0.40) @ rx4(0.30 * 0.40))[:3, :3]
        r_arm_world = r_palm_world @ r_wrist_bend_hand.T

        arm_world = np.eye(4, dtype=np.float64)
        arm_world[:3, :3] = r_arm_world

        r_pose = [np.eye(4, dtype=np.float64) for _ in range(22)]
        r_ft_rest = m_rest_np[1][:3, :3]
        r_pose[1][:3, :3] = r_ft_rest.T @ r_bend_40 @ r_ft_rest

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
            r_pose[c_meta] = rx4(-0.08 * mcp_flex) @ rz4(0.22 * mcp_splay)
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
        """
        Hover pose keeps trunk & thumb (fingerGroup == 0) bit-for-bit IDENTICAL to pressed,
        while lifting active fingers cleanly off the strings (~0.45 units toward camera)!
        """
        hp = pressed_params.copy()
        for f in range(1, 5):
            base = 6 + (f - 1) * 5
            if f in active_fgs:
                if f == 1 and full_barre:
                    hp[base] = max(math.radians(-8), hp[base] - math.radians(22))
                    hp[base + 3] = hp[base + 3] + math.radians(8)
                else:
                    hp[base] = max(math.radians(-5), hp[base] - math.radians(17))
                    hp[base + 3] = max(math.radians(12), hp[base + 3] - math.radians(14))
                    hp[base + 4] = max(math.radians(6), hp[base + 4] - math.radians(8))
            else:
                hp[base] = max(math.radians(10), hp[base] - math.radians(4))
        _, r_pose_hover, _ = build_pose_from_params(hp)
        # Enforce bit-for-bit trunk/thumb invariance (fingerGroup == 0)
        for idx, bname in enumerate(bone_names):
            if FINGER_GROUPS[bname] == 0:
                r_pose_hover[idx] = r_pose_pressed[idx].copy()
        return r_pose_hover

    def solve_pose_spec(raw_notes, barre=None, max_iters=24, warm_params=None):
        full_barre = barre is not None and (abs(barre["to"] - barre["from"]) >= 3)

        by_fret = {}
        for s_num, fr, fg in raw_notes:
            if barre and fg == 1 and fr == barre["fret"]:
                continue
            by_fret.setdefault(fr, []).append((fg, s_num))

        fret_x_for = {}
        for fr, items in by_fret.items():
            items_sorted = sorted(items, key=lambda x: (x[0], -x[1]))
            fr_clamped = max(1, min(len(fret_xs) - 1, fr))
            x0 = fret_xs[fr_clamped - 1]
            x1 = fret_xs[fr_clamped]
            w = x1 - x0
            n = len(items_sorted)
            min_fr_all = min([f for _, f, _ in raw_notes], default=fr)
            max_fr_all = max([f for _, f, _ in raw_notes], default=fr)
            wide_span = (max_fr_all - min_fr_all) >= 2
            for k, (fg, s_num) in enumerate(items_sorted):
                if n == 1:
                    if wide_span and fr == min_fr_all:
                        frac = 0.84
                    elif wide_span and fr == max_fr_all:
                        frac = 0.54
                    else:
                        frac = 0.74
                elif n == 2:
                    frac = 0.52 + 0.25 * k
                else:
                    frac = 0.38 + 0.21 * k
                fret_x_for[(fg, s_num)] = x0 + w * frac

        finger_targets = {}
        for s_num, fr, fg in raw_notes:
            if barre and fg == 1 and fr == barre["fret"]:
                continue
            if fg not in finger_targets:
                tx = fret_x_for[(fg, s_num)]
                sp = string_point_bl(s_num, tx)
                finger_targets[fg] = (s_num, fr, np.array([sp[0], sp[1] - 0.008, sp[2]], dtype=np.float64))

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
        min_fret = min([fr for _, fr, _ in raw_notes], default=1)
        max_fret = max([fr for _, fr, _ in raw_notes], default=2)
        is_diagonal_stretch = (max_fret - min_fret >= 2) and not full_barre

        ideal_wx = anchor_x + (0.35 if is_diagonal_stretch else 0.20)
        ideal_wy = 0.45 if full_barre else (1.22 if is_diagonal_stretch else 1.42)
        ideal_wz = -1.52 if max_string >= 5 else -1.82
        if full_barre:
            ideal_wz = -2.20
        ideal_pitch = 0.45 if full_barre else (0.96 if is_diagonal_stretch else 1.04)
        ideal_yaw = 0.0 if full_barre else (-0.28 if is_diagonal_stretch else -0.18)
        ideal_roll = 0.0 if full_barre else (-0.22 if is_diagonal_stretch else -0.14)

        lo = np.zeros(29, dtype=np.float64)
        hi = np.zeros(29, dtype=np.float64)
        init = np.zeros(29, dtype=np.float64)

        lo[0], hi[0], init[0] = anchor_x - 1.7, anchor_x + 2.2, ideal_wx
        lo[1], hi[1], init[1] = (-0.20 if full_barre else 0.35), 2.25, ideal_wy
        lo[2], hi[2], init[2] = -2.95, -0.95, ideal_wz

        lo[3], hi[3], init[3] = (0.08 if full_barre else 0.42), 1.48, ideal_pitch
        lo[4], hi[4], init[4] = -0.68, 0.15, ideal_yaw
        lo[5], hi[5], init[5] = -0.68, 0.35, ideal_roll

        for f in range(1, 5):
            b = 6 + (f - 1) * 5
            if f == 1 and barre_spec is not None and full_barre:
                lo[b:b + 5]   = [math.radians(2),  math.radians(-24), math.radians(-16), math.radians(0),  math.radians(-3)]
                hi[b:b + 5]   = [math.radians(82), math.radians(24),  math.radians(16),  math.radians(20), math.radians(15)]
                init[b:b + 5] = [math.radians(32), math.radians(-3),  0.0,               math.radians(5),  math.radians(3)]
            elif f == 1 and barre_spec is not None and not full_barre:
                lo[b:b + 5]   = [math.radians(14), math.radians(-26), math.radians(-16), math.radians(10), math.radians(0)]
                hi[b:b + 5]   = [math.radians(88), math.radians(26),  math.radians(16),  math.radians(78), math.radians(40)]
                init[b:b + 5] = [math.radians(48), math.radians(-4),  0.0,               math.radians(40), math.radians(12)]
            else:
                lo[b:b + 5]   = [math.radians(8),  math.radians(-28), math.radians(-18), math.radians(35), math.radians(18)]
                hi[b:b + 5]   = [math.radians(92), math.radians(28),  math.radians(18),  math.radians(108), math.radians(78)]
                init[b:b + 5] = [math.radians(52), 0.0,               0.0,               math.radians(66), math.radians(42)]

        lo[26:29]   = [math.radians(-32), math.radians(-40), math.radians(-14)]
        hi[26:29]   = [math.radians(54),  math.radians(38),  math.radians(58)]
        init[26:29] = [math.radians(12),  math.radians(10),  math.radians(22)]

        if warm_params is not None:
            init = np.clip(warm_params, lo + 1e-4, hi - 1e-4)

        def u_to_p(u):
            s = 1.0 / (1.0 + np.exp(-np.clip(u, -12.0, 12.0)))
            return lo + (hi - lo) * s

        if not raw_notes and not barre_spec:
            best_p = init.copy()
            for f in range(1, 5):
                b = 6 + (f - 1) * 5
                best_p[b:b + 5] = [math.radians(46), 0.0, 0.0, math.radians(58), math.radians(34)]
            arm_w, r_pose, mw = build_pose_from_params(best_p)
            return best_p, arm_w, r_pose, mw, {}, barre_spec, 0.0

        t_norm = np.clip((init - lo) / np.maximum(1e-6, hi - lo), 0.03, 0.97)
        u = np.log(t_norm / (1.0 - t_norm))

        def residuals(u_vec):
            p = u_to_p(u_vec)
            _, _, mw = build_pose_from_params(p)
            res = []

            for fg, (_, _, tgt) in finger_targets.items():
                b03 = finger_chain[fg][3]
                m03 = mw[b03]
                pad_w = (m03 @ pad_local[fg])[:3]
                res.extend((pad_w - tgt) * 42.0)
                dist_dir = m03[:3, 1]
                res.append(max(0.0, 0.62 - dist_dir[1]) * 7.0)

            if barre_spec is not None:
                _, s_lo, s_hi, bx = barre_spec
                p_lo = string_point_bl(s_lo, bx)
                p_hi = string_point_bl(s_hi, bx)
                if full_barre:
                    m01 = mw[finger_chain[1][1]]
                    m02 = mw[finger_chain[1][2]]
                    m03 = mw[finger_chain[1][3]]
                    tip_pad = (m03 @ np.array([0.0, 0.78 * bone_len[finger_chain[1][3]], -0.15 * r_ratio, 1.0]))[:3]
                    mid_pad = (m02 @ np.array([0.0, 0.50 * bone_len[finger_chain[1][2]], -0.17 * r_ratio, 1.0]))[:3]
                    prx_pad = (m01 @ np.array([0.0, 0.45 * bone_len[finger_chain[1][1]], -0.19 * r_ratio, 1.0]))[:3]
                    res.extend((tip_pad - np.array([bx, p_hi[1] - 0.01, p_hi[2] + 0.03])) * 36.0)
                    res.extend((mid_pad - np.array([bx, 0.5 * (p_lo[1] + p_hi[1]) - 0.01, 0.5 * (p_lo[2] + p_hi[2])])) * 34.0)
                    res.extend((prx_pad - np.array([bx, p_lo[1] - 0.01, p_lo[2] - 0.05])) * 32.0)
                else:
                    m03 = mw[finger_chain[1][3]]
                    tip_pad = (m03 @ pad_local[1])[:3]
                    dip_pad = (m03 @ np.array([0.0, 0.12 * bone_len[finger_chain[1][3]], -0.16 * r_ratio, 1.0]))[:3]
                    res.extend((tip_pad - np.array([bx, p_hi[1] - 0.008, p_hi[2]])) * 36.0)
                    res.extend((dip_pad - np.array([bx, p_lo[1] - 0.008, p_lo[2]])) * 34.0)

            active_fgs = set(finger_targets.keys()) | ({1} if barre_spec else set())
            for fg in range(1, 5):
                b = 6 + (fg - 1) * 5
                mcp_f, mcp_s, mcp_t, pip_f, dip_f = p[b:b + 5]
                if fg not in active_fgs:
                    res.append((mcp_f - math.radians(48)) * 4.5)
                    res.append(mcp_s * 5.0)
                    res.append(mcp_t * 5.0)
                    res.append((pip_f - math.radians(58)) * 4.5)
                    res.append((dip_f - math.radians(34)) * 4.5)
                    tip_w = (mw[finger_chain[fg][3]] @ pad_local[fg])[:3]
                    res.append(max(0.0, tip_w[1] - (-0.38)) * 18.0)
                else:
                    if not (fg == 1 and barre_spec):
                        res.append((pip_f - math.radians(66)) * 0.7)
                        res.append((dip_f - 0.65 * pip_f) * 1.2)
                    res.append(mcp_s * 0.7)
                    res.append(mcp_t * 1.1)

            for fg in range(1, 5):
                _, c_01, c_02, c_03 = finger_chain[fg]
                mcp_p = mw[c_01][:3, 3]
                pip_p = mw[c_02][:3, 3]
                dip_p = mw[c_03][:3, 3]
                mcp_z_ceil = -0.38 if (fg >= 3 and max_string >= 5) else (-0.58 if max_string >= 5 else -0.78)
                res.append(max(0.0, mcp_p[2] - mcp_z_ceil) * 24.0)
                if mcp_p[2] > -0.96 and mcp_p[1] > -0.36 and mcp_p[1] < 0.80:
                    res.append(min(mcp_p[1] - (-0.36), 0.80 - mcp_p[1]) * 26.0)
                else:
                    res.append(0.0)
                for jp in (pip_p, dip_p):
                    if jp[2] > -0.92:
                        tol = -0.14 if (fg == 1 and full_barre) else -0.22
                        res.append(max(0.0, jp[1] - tol) * 24.0)
                    else:
                        res.append(0.0)

            for tb in (19, 20):
                tp = mw[tb][:3, 3]
                if tp[2] > -0.98:
                    res.append(max(0.0, 0.58 - tp[1]) * 28.0)
                else:
                    res.append(0.0)

            pts_check = []
            for fg in range(1, 5):
                c_02, c_03 = finger_chain[fg][2], finger_chain[fg][3]
                pts_check.append((fg, mw[c_02][:3, 3], (mw[c_03] @ pad_local[fg])[:3], mw[c_03][:3, 3]))
            for i in range(len(pts_check)):
                for j in range(i + 1, len(pts_check)):
                    _, pip_i, tip_i, dip_i = pts_check[i]
                    _, pip_j, tip_j, dip_j = pts_check[j]
                    res.append(max(0.0, 0.29 - float(np.linalg.norm(tip_i - tip_j))) * 22.0)
                    res.append(max(0.0, 0.30 - float(np.linalg.norm(dip_i - dip_j))) * 20.0)
                    res.append(max(0.0, 0.32 - float(np.linalg.norm(pip_i - pip_j))) * 16.0)

            th_pad = (mw[21] @ thumb_pad_local)[:3]
            if full_barre:
                th_tgt = np.array([anchor_x - 0.05, 0.78, 0.08], dtype=np.float64)
                res.extend((th_pad - th_tgt) * 14.0)
            else:
                th_tgt = np.array([max(0.45, anchor_x - 0.25), 0.66, 0.66], dtype=np.float64)
                res.extend((th_pad - th_tgt) * 12.0)

            res.append((p[0] - ideal_wx) * 0.75)
            res.append((p[1] - ideal_wy) * 0.85)
            res.append((p[2] - ideal_wz) * 0.85)
            res.append((p[3] - ideal_pitch) * 1.1)
            res.append((p[4] - ideal_yaw) * 1.8)
            res.append((p[5] - ideal_roll) * 1.2)
            res.extend((u_vec * 0.035))
            return np.array(res, dtype=np.float64)

        lam = 1e-2
        r0 = residuals(u)
        cost0 = float(np.dot(r0, r0))
        eps = 1e-5
        for _ in range(max_iters):
            j_mat = np.zeros((len(r0), len(u)), dtype=np.float64)
            for j in range(len(u)):
                uj = u.copy()
                uj[j] += eps
                j_mat[:, j] = (residuals(uj) - r0) / eps
            jtj = j_mat.T @ j_mat + lam * np.eye(len(u))
            g = j_mat.T @ r0
            try:
                du = -np.linalg.solve(jtj, g)
            except np.linalg.LinAlgError:
                break
            u_try = u + du
            r_try = residuals(u_try)
            cost_try = float(np.dot(r_try, r_try))
            if cost_try < cost0:
                improv = cost0 - cost_try
                u, r0, cost0 = u_try, r_try, cost_try
                lam = max(1e-4, lam * 0.5)
                if improv < 1e-4:
                    break
            else:
                lam *= 4.0

        best_p = u_to_p(u)
        arm_w, r_pose, mw = build_pose_from_params(best_p)
        max_err = 0.0
        for fg, (_, _, tgt) in finger_targets.items():
            pad_w = (mw[finger_chain[fg][3]] @ pad_local[fg])[:3]
            max_err = max(max_err, float(np.linalg.norm(pad_w - tgt)))
        return best_p, arm_w, r_pose, mw, finger_targets, barre_spec, max_err

    def make_snapshot_json(best_p, arm_w_bl, r_pose_pressed, finger_targets, barre_spec):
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
        for fg, (s_num, fr, tgt_bl) in sorted(finger_targets.items()):
            # Use exact string surface point at tgt_bl[0] so target halos & string bend align cleanly on the string
            sp = string_point_bl(s_num, tgt_bl[0])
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
        # Column-major 16 floats for simd_float4x4(columns:)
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

    # 2. Extract RigSkinnedHandMesh (triangulated per material slot, top-4 normalized bone weights)
    me = hand_obj.data
    me.calc_loop_triangles()
    v_count = len(me.vertices)

    positions = []
    normals = []
    for v in me.vertices:
        positions.extend([round(float(v.co.x), 5), round(float(v.co.y), 5), round(float(v.co.z), 5)])
        n = v.normal.normalized()
        normals.extend([round(float(n.x), 5), round(float(n.y), 5), round(float(n.z), 5)])

    vg_idx_to_bone_idx = {}
    for vg in hand_obj.vertex_groups:
        if vg.name in bone_idx:
            vg_idx_to_bone_idx[vg.index] = bone_idx[vg.name]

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
            # Fix rounding drift on largest weight so sum == 1.00000 exactly!
            norm_w[0] = round(1.0 - sum(norm_w[1:]), 5)
        bone_indices_flat.extend(norm_b)
        bone_weights_flat.extend(norm_w)

    # Prune Blender vertex groups on hand_obj to exact normalized top-4 so .blend, .usdz, and SCNSkinner match 1:1!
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
    assert len(mat_names) == 6, f"Expected 6 hand materials, got {mat_names}"
    sub_tris = {i: [] for i in range(len(mat_names))}
    for tri in me.loop_triangles:
        i0, i1, i2 = int(tri.vertices[0]), int(tri.vertices[1]), int(tri.vertices[2])
        # Verify outward CCW winding against vertex normals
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
        bp, aw, rp, mw, f_tgts, b_spec, err = solve_pose_spec(notes, barre=c.get("barre"), max_iters=26)
        max_chord_err = max(max_chord_err, err)
        snap = make_snapshot_json(bp, aw, rp, f_tgts, b_spec)
        chord_poses_json[c["name"]] = snap
        if c["name"] == "C":
            c_chord_arm_rpose = (aw, rp, snap)

    bp_idle, aw_idle, rp_idle, _, ft_idle, bs_idle, _ = solve_pose_spec([], barre=None)
    chord_poses_json["open_idle"] = make_snapshot_json(bp_idle, aw_idle, rp_idle, ft_idle, bs_idle)

    # 4. Solve all 231 gripPoses with smart single-note warm-starting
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
        iters = 18
        if len(g_notes) == 1:
            s0, fr0, fg0 = g_notes[0]
            prev = warm_cache.get((s0, fr0 - 1, fg0))
            if prev is not None and fr0 >= 2:
                warm = prev.copy()
                dx = (fret_xs[min(9, fr0)] - fret_xs[min(9, fr0 - 1)])
                warm[0] += dx
                iters = 11

        bp, aw, rp, _, f_tgts, b_spec, err = solve_pose_spec(g_notes, barre=None, max_iters=iters, warm_params=warm)
        max_grip_err = max(max_grip_err, err)
        if len(g_notes) == 1:
            warm_cache[g_notes[0]] = bp
        grip_poses_json[gkey] = make_snapshot_json(bp, aw, rp, f_tgts, b_spec)

    # 5. Verify SCNSkinner 4-bone LBS skinning parity against Blender evaluated depsgraph on C chord!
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

    # Reconstruct SceneKit SCNSkinner world vertices purely from exported JSON numbers!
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
    assert max_skin_diff < 0.02, f"SCNSkinner parity error too large: {max_skin_diff}"

    # 6. Write Sakura Guitar/Resources/guitar-hand-rig.json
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

    # 7. Frame StudioCamera nicely on C chord, save .blend and export .usdz
    cam_pos = Vector((2.35, -6.8, -0.35))
    cam_tgt = Vector((2.35, 0.0, -0.35))
    cam_obj.location = cam_pos
    cam_obj.rotation_mode = 'QUATERNION'
    cam_obj.rotation_quaternion = (cam_tgt - cam_pos).normalized().to_track_quat('-Z', 'Y')
    bpy.context.view_layer.update()

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    bpy.ops.wm.usd_export(filepath=USDZ_PATH, selected_objects_only=False)

    json_mb = os.path.getsize(RIG_JSON_PATH) / (1024 * 1024)
    print(
        f"EXPORT COMPLETE in {time.time() - t_start:.1f}s! "
        f"verts={v_count}, chords={len(chord_poses_json)}, grips={len(grip_poses_json)}, "
        f"max_chord_err={max_chord_err:.4f}, max_grip_err={max_grip_err:.4f}, "
        f"skin_parity={max_skin_diff:.5f}, json={json_mb:.2f} MB"
    )


if __name__ == "__main__":
    run_export()
