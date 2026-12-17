package com.locnguyen.sakuraguitar.feature.tuner

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.app.ActivityCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.PitchReading
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.ui.*
import kotlinx.coroutines.delay
import kotlin.math.roundToInt

private const val MIN_QUICK_TUNER_CONFIDENCE = 0.55
private const val MIN_PITCH_RMS_LEVEL = 0.002f
private const val MIN_ATTACK_LEVEL_DELTA = 0.025f
private const val SIGNAL_CLEAR_DELAY_MS = 150L
private const val SILENCE_AUTO_STOP_MS = 20_000L
private const val POLL_INTERVAL_MS = 50L

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

@Composable
fun QuickTuner(
    audio: GuitarAudioEngine,
    sound: PracticeSoundEngine,
    instrument: GuitarInstrument,
    reference: Int,
    tuner: TunerViewModel = viewModel()
) {
    val context = LocalContext.current
    val state by tuner.uiState.collectAsState()
    var open by remember { mutableStateOf(false) }
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(instrument, reference) {
        tuner.handleIntent(TunerIntent.SyncExternalConfig(instrument, reference))
    }
    Row(
        Modifier.fillMaxWidth().background(GuitarTheme.surface, RoundedCornerShape(15.dp))
            .clickable { open = true }.heightIn(min = 44.dp).padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        SakuraIcon(SakuraIconName.Tuner, size = 18.dp, tint = GuitarTheme.primary)
        Text(localized("Lên dây nhanh", "Quick tune"), color = GuitarTheme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.weight(1f))
        Text(state.selectedTuning.noteLetters, color = GuitarTheme.primary, fontSize = 11.sp)
    }
    if (!open) return

    val listening by audio.isListening.collectAsState()
    val error by audio.errorMessage.collectAsState()
    val permissionDenied by audio.permissionDenied.collectAsState()
    var hasRecordPermission by remember { mutableStateOf(audio.hasRecordPermission()) }
    var permanentlyDenied by remember { mutableStateOf(false) }

    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        hasRecordPermission = granted || audio.hasRecordPermission()
        if (!hasRecordPermission) {
            val activity = context.findActivity()
            val shouldShowRationale = activity != null &&
                ActivityCompat.shouldShowRequestPermissionRationale(activity, Manifest.permission.RECORD_AUDIO)
            permanentlyDenied = !shouldShowRationale
        } else {
            permanentlyDenied = false
        }
        if (open && owner.lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) {
            audio.onPermissionResult(granted)
        }
    }

    fun start() {
        sound.stop()
        if (audio.hasRecordPermission()) {
            hasRecordPermission = true
            permanentlyDenied = false
            audio.startListening()
        } else {
            launcher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    DisposableEffect(owner, audio) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_STOP -> {
                    audio.stop()
                    sound.stop()
                    tuner.handleIntent(TunerIntent.OnPitchReading(null))
                }
                Lifecycle.Event.ON_RESUME -> {
                    hasRecordPermission = audio.hasRecordPermission()
                    if (hasRecordPermission) {
                        permanentlyDenied = false
                    }
                }
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose {
            owner.lifecycle.removeObserver(observer)
            audio.stop()
            sound.stop()
            tuner.handleIntent(TunerIntent.OnPitchReading(null))
        }
    }

    LaunchedEffect(listening) {
        tuner.handleIntent(TunerIntent.OnPitchReading(null))
        if (!listening) return@LaunchedEffect
        var lastSignal = SystemClock.elapsedRealtime()
        var lastReadingRef: PitchReading? = null
        var lastLevel = audio.level.value
        while (audio.isListening.value) {
            val now = SystemClock.elapsedRealtime()
            val rawReading = audio.reading.value
            val currentLevel = audio.level.value
            val isFreshReading = rawReading != null && rawReading !== lastReadingRef
            val hasAttackLevelSpike = currentLevel - lastLevel >= MIN_ATTACK_LEVEL_DELTA
            lastReadingRef = rawReading
            lastLevel = currentLevel

            val reading = rawReading?.takeIf {
                isFreshReading && it.confidence >= MIN_QUICK_TUNER_CONFIDENCE && currentLevel >= MIN_PITCH_RMS_LEVEL
            }
            if (reading != null) {
                lastSignal = now
                tuner.handleIntent(TunerIntent.OnPitchReading(reading))
            } else {
                if (hasAttackLevelSpike) {
                    lastSignal = now
                }
                if (now - lastSignal >= SIGNAL_CLEAR_DELAY_MS) {
                    tuner.handleIntent(TunerIntent.OnPitchReading(null))
                }
            }
            if (now - lastSignal >= SILENCE_AUTO_STOP_MS) {
                audio.stop()
                break
            }
            delay(POLL_INTERVAL_MS)
        }
    }

    val activity = remember(context) { context.findActivity() }
    val showOpenSettings = !listening && !hasRecordPermission && (
        permanentlyDenied || (
            permissionDenied && (
                activity == null || !ActivityCompat.shouldShowRequestPermissionRationale(
                    activity,
                    Manifest.permission.RECORD_AUDIO
                )
            )
        )
    )

    Dialog(onDismissRequest = { open = false }) {
        GuitarCard(modifier = Modifier.fillMaxWidth(), padding = 16.dp, radius = 20.dp) {
            Column(Modifier.verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                Text("${state.selectedTuning.title}  ·  A4 $reference Hz", color = GuitarTheme.ink)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                    for (string in 6 downTo 1) {
                        val midi = state.selectedTuning.midiForString(string)
                        Text(
                            Pitch.name(midi),
                            fontWeight = FontWeight.Bold,
                            color = if (state.activeString == string) GuitarTheme.primary else GuitarTheme.ink,
                            modifier = Modifier.clickable {
                                audio.stop()
                                tuner.handleIntent(TunerIntent.SelectString(string))
                                sound.playNote(midi = midi, reference = reference, instrument = instrument)
                            }.padding(vertical = 12.dp, horizontal = 5.dp)
                        )
                    }
                }
                val cents = state.rawDeviationCents.roundToInt()
                val guide = when {
                    !listening -> error ?: localized("Chạm nốt để nghe mẫu", "Tap a note to hear it")
                    !state.isSignalPresent -> localized("Gảy một dây", "Pluck one string")
                    state.isInTune -> localized("Đúng cao độ", "In tune")
                    cents < 0 -> localized("Siết dây", "Tighten")
                    else -> localized("Nới dây", "Loosen")
                }
                if (listening && state.isSignalPresent) {
                    Text(
                        "${localized("Dây", "String")} ${state.activeString}  ·  ${Pitch.name(state.selectedTuning.midiForString(state.activeString))}  ·  ${if (cents > 0) "+" else ""}$cents ¢",
                        fontWeight = FontWeight.Bold,
                        fontSize = 20.sp,
                        color = GuitarTheme.primary
                    )
                }
                Text(guide, color = GuitarTheme.ink)
                if (showOpenSettings) {
                    Spacer(Modifier.height(6.dp))
                    TextButton(
                        onClick = {
                            val settingsIntent = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:${context.packageName}")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            runCatching { context.startActivity(settingsIntent) }
                        }
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            SakuraIcon(SakuraIconName.Settings, size = 16.dp, tint = GuitarTheme.teal)
                            Text(
                                localized("Mở Cài đặt", "Open Settings"),
                                color = GuitarTheme.teal,
                                fontWeight = FontWeight.Bold
                            )
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    TextButton(onClick = { if (listening) audio.stop() else start() }) {
                        Text(
                            if (listening) localized("Dừng micro", "Stop mic") else localized("Bật micro", "Start mic"),
                            color = GuitarTheme.primary
                        )
                    }
                    TextButton(onClick = { open = false }) {
                        Text(localized("Xong", "Done"), color = GuitarTheme.ink)
                    }
                }
            }
        }
    }
}
