package com.locnguyen.sakuraguitar.feature.learn

import android.Manifest
import android.app.TimePickerDialog
import android.content.pm.PackageManager
import android.os.Build
import android.text.format.DateFormat
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import androidx.core.app.NotificationManagerCompat
import com.locnguyen.sakuraguitar.ui.*
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable
internal fun PracticePlanCard(days: Int, active: Boolean, open: () -> Unit) {
    val context = LocalContext.current
    var minutes by remember { mutableStateOf(PracticeReminder.minutes(context)) }
    var pending by rememberSaveable { mutableIntStateOf(1140) }
    fun save(value: Int?) {
        if (value != null && !NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            Toast.makeText(context, localized("Bật thông báo trong Cài đặt", "Enable notifications in Settings"), Toast.LENGTH_LONG).show()
            return
        }
        PracticeReminder.set(context, value)
        minutes = value
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) save(pending)
        else Toast.makeText(context, localized("Chưa bật nhắc tập", "Practice reminder is off"), Toast.LENGTH_SHORT).show()
    }
    val scale = remember { Animatable(1f) }
    LaunchedEffect(active, days) {
        if (active) {
            scale.snapTo(.74f)
            scale.animateTo(1f, spring(.42f, 320f))
        }
    }
    GuitarCard(Modifier.fillMaxWidth(), padding = 6.dp, radius = 17.dp) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).clip(RoundedCornerShape(12.dp)).clickable(onClick = open)
                .heightIn(min = 46.dp).padding(horizontal = 8.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                Box(Modifier.graphicsLayer { scaleX = scale.value; scaleY = scale.value }) {
                    SakuraIcon(SakuraIconName.Flame, size = 21.dp, tint = if (active || days > 0) GuitarTheme.tangerine else GuitarTheme.inkSecondary)
                }
                Text(localized("$days ngày", if (days == 1) "1 day" else "$days days"),
                    color = GuitarTheme.ink, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                if (active) SakuraIcon(SakuraIconName.Check, size = 13.dp, tint = GuitarTheme.mint)
            }
            Row(Modifier.clip(RoundedCornerShape(12.dp)).background(GuitarTheme.primary.copy(alpha = .08f))
                .clickable {
                    val time = minutes ?: 1140
                    TimePickerDialog(context, { _, h, m ->
                        pending = h * 60 + m
                        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
                            permission.launch(Manifest.permission.POST_NOTIFICATIONS)
                        else save(pending)
                    }, time / 60, time % 60, DateFormat.is24HourFormat(context)).show()
                }.heightIn(min = 46.dp).padding(horizontal = 13.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                SakuraIcon(SakuraIconName.CalendarPlan, size = 17.dp, tint = GuitarTheme.primary)
                Text(minutes?.let { LocalTime.of(it/60, it%60).format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)) }
                    ?: localized("Nhắc tập", "Remind me"), fontSize = 13.sp, color = GuitarTheme.primary, fontWeight = FontWeight.Bold)
            }
            if (minutes != null) TextButton(onClick = { save(null) }, contentPadding = PaddingValues(6.dp)) {
                Text(localized("Tắt", "Off"), color = GuitarTheme.inkSecondary)
            }
        }
    }
}
