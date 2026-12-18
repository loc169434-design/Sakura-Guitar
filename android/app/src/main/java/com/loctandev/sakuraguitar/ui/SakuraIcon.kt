package com.loctandev.sakuraguitar.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.loctandev.sakuraguitar.R

enum class SakuraIconName(@DrawableRes val drawableRes: Int) {
    Learn(R.drawable.ic_sakura_learn),
    Songs(R.drawable.ic_sakura_songs),
    Tuner(R.drawable.ic_sakura_tuner),
    Studio(R.drawable.ic_sakura_studio),
    Settings(R.drawable.ic_sakura_settings),
    Back(R.drawable.ic_sakura_back),
    Close(R.drawable.ic_sakura_close),
    Flame(R.drawable.ic_sakura_flame),
    Star(R.drawable.ic_sakura_star),
    StarFilled(R.drawable.ic_sakura_star_filled),
    Heart(R.drawable.ic_sakura_heart),
    HeartFilled(R.drawable.ic_sakura_heart_filled),
    Trophy(R.drawable.ic_sakura_trophy),
    Crown(R.drawable.ic_sakura_crown),
    Check(R.drawable.ic_sakura_check),
    Lock(R.drawable.ic_sakura_lock),
    Hand3d(R.drawable.ic_sakura_hand_3d),
    CameraPhoto(R.drawable.ic_sakura_camera_photo),
    Capo(R.drawable.ic_sakura_capo),
    AnchorPin(R.drawable.ic_sakura_anchor_pin),
    Guitar(R.drawable.ic_sakura_guitar),
    ChordGrid(R.drawable.ic_sakura_chord_grid),
    TabStaff(R.drawable.ic_sakura_tab_staff),
    ScanTab(R.drawable.ic_sakura_scan_tab),
    Metronome(R.drawable.ic_sakura_metronome),
    Ear(R.drawable.ic_sakura_ear),
    RotateCw(R.drawable.ic_sakura_rotate_cw),
    RotateCcw(R.drawable.ic_sakura_rotate_ccw),
    Speed(R.drawable.ic_sakura_speed),
    Mic(R.drawable.ic_sakura_mic),
    MicOff(R.drawable.ic_sakura_mic_off),
    Speaker(R.drawable.ic_sakura_speaker),
    Play(R.drawable.ic_sakura_play),
    Pause(R.drawable.ic_sakura_pause),
    Refresh(R.drawable.ic_sakura_refresh),
    Quiz(R.drawable.ic_sakura_quiz),
    Theory(R.drawable.ic_sakura_theory),
    EyePov(R.drawable.ic_sakura_eye_pov),
    CubeAngle(R.drawable.ic_sakura_cube_angle),
    ArchTunnel(R.drawable.ic_sakura_arch_tunnel),
    TargetFront(R.drawable.ic_sakura_target_front),
    PaletteBand(R.drawable.ic_sakura_palette_band),
    CalendarPlan(R.drawable.ic_sakura_calendar_plan),
    Sparkles(R.drawable.ic_sakura_sparkles),
}

@Composable
fun SakuraIcon(
    name: SakuraIconName,
    modifier: Modifier = Modifier,
    size: Dp = 18.dp,
    tint: Color = LocalContentColor.current,
    contentDescription: String? = null,
) {
    Icon(
        painter = painterResource(id = name.drawableRes),
        contentDescription = contentDescription,
        modifier = modifier.size(size),
        tint = tint,
    )
}
