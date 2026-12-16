package com.locnguyen.sakuraguitar.feature.settings

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.CameraAlt
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.IosShare
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.RecordVoiceOver
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.GuitarUIMode
import com.locnguyen.sakuraguitar.core.progression.TutorScript
import com.locnguyen.sakuraguitar.di.SakuraGuitarContainer
import com.locnguyen.sakuraguitar.ui.CircleIconButton
import com.locnguyen.sakuraguitar.ui.ComposerAssetPortrait
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

private const val MIN_REFERENCE_A4_HZ = 435
private const val MAX_REFERENCE_A4_HZ = 445
private const val STANDARD_A4_HZ = 440
private const val MIN_TTS_RATE = 0.75f
private const val MAX_TTS_RATE = 1.35f

enum class SettingsTab(val label: String) {
    PREFERENCES("Tuỳ chỉnh & Dữ liệu AI"),
    SONG_CREDITS("Nguồn bài hát")
}

sealed interface SettingsIntent {
    data class SelectTab(val tab: SettingsTab) : SettingsIntent
    data class SetExportFeedback(val message: String?) : SettingsIntent
}

data class SettingsUiState(
    val selectedTab: SettingsTab = SettingsTab.PREFERENCES,
    val exportFeedbackMessage: String? = null
)

class SettingsViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(SettingsUiState())
    val uiState: StateFlow<SettingsUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: SettingsIntent) {
        when (intent) {
            is SettingsIntent.SelectTab -> {
                _uiState.update { it.copy(selectedTab = intent.tab) }
            }

            is SettingsIntent.SetExportFeedback -> {
                _uiState.update { it.copy(exportFeedbackMessage = intent.message) }
            }
        }
    }
}

@Composable
fun SettingsDialog(
    container: SakuraGuitarContainer,
    curriculum: Curriculum,
    uiMode: GuitarUIMode,
    onUiModeChange: (GuitarUIMode) -> Unit,
    instrument: GuitarInstrument,
    onInstrumentChange: (GuitarInstrument) -> Unit,
    referenceA4Hz: Int,
    onReferenceA4Change: (Int) -> Unit,
    isVoiceTutorEnabled: Boolean,
    onVoiceTutorEnabledChange: (Boolean) -> Unit,
    voiceTutorSpeechRate: Float,
    onVoiceTutorSpeechRateChange: (Float) -> Unit,
    onTestVoiceTutor: (String) -> Unit,
    shouldAutoPromptWarmup: Boolean,
    onAutoPromptWarmupChange: (Boolean) -> Unit,
    soundEngine: PracticeSoundEngine,
    onDismiss: () -> Unit,
    onStopVoiceTutor: () -> Unit = {},
    viewModel: SettingsViewModel = viewModel()
) {
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val uiState by viewModel.uiState.collectAsState()

    val creditedLessons = remember(curriculum.lessons) {
        curriculum.lessons.filter { it.credit != null }
    }
    var reviewEventCount by remember { mutableIntStateOf(0) }
    LaunchedEffect(uiState.exportFeedbackMessage) {
        reviewEventCount = withContext(Dispatchers.IO) {
            container.reviewEventsCount()
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            onStopVoiceTutor()
            soundEngine.stop()
        }
    }

    val handleDismiss: () -> Unit = {
        onStopVoiceTutor()
        soundEngine.stop()
        onDismiss()
    }

    fun shareExportedFile(file: File, mimeType: String, chooserTitle: String) {
        runCatching {
            val authority = "${context.packageName}.fileprovider"
            val contentUri = FileProvider.getUriForFile(context, authority, file)
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, contentUri)
                putExtra(Intent.EXTRA_SUBJECT, file.name)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(sendIntent, chooserTitle).apply {
                if (context !is android.app.Activity) {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            }
            context.startActivity(chooser)
            viewModel.handleIntent(
                SettingsIntent.SetExportFeedback("Đã mở chia sẻ tệp ${file.name}")
            )
        }.onFailure { err ->
            viewModel.handleIntent(
                SettingsIntent.SetExportFeedback("Đã xuất tệp tại ${file.name} (${err.localizedMessage ?: "OK"})")
            )
        }
    }

    Dialog(
        onDismissRequest = handleDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.42f))
                .padding(horizontal = 24.dp, vertical = 14.dp),
            contentAlignment = Alignment.Center
        ) {
            val isCompactHeight = maxHeight < 460.dp

            GuitarCard(
                modifier = Modifier
                    .fillMaxWidth(0.95f)
                    .fillMaxHeight(0.94f),
                padding = if (isCompactHeight) 12.dp else 16.dp
            ) {
                Column(
                    modifier = Modifier.fillMaxSize(),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    // Header + Tab Switcher
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Settings,
                                contentDescription = null,
                                tint = GuitarTheme.teal,
                                modifier = Modifier.size(22.dp)
                            )
                            Text(
                                text = "Cài đặt Sakura Guitar",
                                color = GuitarTheme.ink,
                                fontSize = 18.sp,
                                fontWeight = FontWeight.Black
                            )

                            GuitarPillButton(
                                text = SettingsTab.PREFERENCES.label,
                                isSelected = uiState.selectedTab == SettingsTab.PREFERENCES,
                                accent = GuitarTheme.teal,
                                onClick = {
                                    viewModel.handleIntent(SettingsIntent.SelectTab(SettingsTab.PREFERENCES))
                                }
                            )

                            GuitarPillButton(
                                text = "${SettingsTab.SONG_CREDITS.label} (${creditedLessons.size})",
                                icon = Icons.Rounded.LibraryMusic,
                                isSelected = uiState.selectedTab == SettingsTab.SONG_CREDITS,
                                accent = GuitarTheme.gold,
                                onClick = {
                                    viewModel.handleIntent(SettingsIntent.SelectTab(SettingsTab.SONG_CREDITS))
                                }
                            )
                        }

                        CircleIconButton(
                            icon = Icons.Rounded.Close,
                            contentDescription = "Đóng cài đặt",
                            size = 44.dp,
                            onClick = handleDismiss
                        )
                    }

                    when (uiState.selectedTab) {
                        SettingsTab.PREFERENCES -> {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .weight(1f),
                                horizontalArrangement = Arrangement.spacedBy(14.dp)
                            ) {
                                // Left Column: UI Mode, Instrument, Reference A4, Warmup Prompt
                                Column(
                                    modifier = Modifier
                                        .weight(0.50f)
                                        .fillMaxHeight()
                                        .verticalScroll(rememberScrollState()),
                                    verticalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    // UI Mode
                                    SettingSectionBox(title = "Chế độ hiển thị giao diện") {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(
                                                text = "Dễ (gọn gàng) hoặc Chuyên nghiệp (đầy đủ thông số)",
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = 11.sp,
                                                modifier = Modifier.weight(1f)
                                            )
                                            SimpleSegmentedToggle(
                                                options = listOf(GuitarUIMode.EASY, GuitarUIMode.PRO),
                                                selected = uiMode,
                                                labelFor = { it.shortTitle },
                                                onSelect = onUiModeChange
                                            )
                                        }
                                    }

                                    // Instrument Sound
                                    SettingSectionBox(title = "Âm sắc đàn mẫu (Studio Sample Bank)") {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            SimpleSegmentedToggle(
                                                options = listOf(GuitarInstrument.ACOUSTIC, GuitarInstrument.CLASSICAL),
                                                selected = instrument,
                                                labelFor = { it.title },
                                                onSelect = { nextInst ->
                                                    onInstrumentChange(nextInst)
                                                    val cChord = curriculum.chord("C") ?: curriculum.chords.first()
                                                    soundEngine.playChord(chord = cChord, instrument = nextInst)
                                                }
                                            )

                                            GuitarPillButton(
                                                text = "Nghe thử",
                                                icon = Icons.AutoMirrored.Rounded.VolumeUp,
                                                isSelected = false,
                                                accent = GuitarTheme.sky,
                                                onClick = {
                                                    val cChord = curriculum.chord("C") ?: curriculum.chords.first()
                                                    soundEngine.playChord(chord = cChord, instrument = instrument)
                                                }
                                            )
                                        }
                                    }

                                    // Reference Pitch A4 (435..445 Hz)
                                    SettingSectionBox(title = "Tần số chuẩn A4: $referenceA4Hz Hz") {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                                GuitarPillButton(
                                                    text = "-1 Hz",
                                                    isSelected = false,
                                                    accent = GuitarTheme.teal,
                                                    onClick = {
                                                        onReferenceA4Change(
                                                            (referenceA4Hz - 1).coerceIn(MIN_REFERENCE_A4_HZ, MAX_REFERENCE_A4_HZ)
                                                        )
                                                    }
                                                )
                                                GuitarPillButton(
                                                    text = "+1 Hz",
                                                    isSelected = false,
                                                    accent = GuitarTheme.teal,
                                                    onClick = {
                                                        onReferenceA4Change(
                                                            (referenceA4Hz + 1).coerceIn(MIN_REFERENCE_A4_HZ, MAX_REFERENCE_A4_HZ)
                                                        )
                                                    }
                                                )
                                            }
                                            GuitarPillButton(
                                                text = "Chuẩn 440 Hz",
                                                isSelected = referenceA4Hz == STANDARD_A4_HZ,
                                                accent = GuitarTheme.mint,
                                                onClick = { onReferenceA4Change(STANDARD_A4_HZ) }
                                            )
                                        }
                                    }

                                    // Auto Warmup Toggle
                                    SettingSectionBox(title = "Nhắc Ôn bài mỗi ngày") {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(
                                                text = "Hiển thị thẻ gợi ý ôn tập thông minh đầu buổi",
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = 11.sp,
                                                modifier = Modifier.weight(1f)
                                            )
                                            Switch(
                                                checked = shouldAutoPromptWarmup,
                                                onCheckedChange = onAutoPromptWarmupChange,
                                                colors = SwitchDefaults.colors(
                                                    checkedTrackColor = GuitarTheme.primary
                                                )
                                            )
                                        }
                                    }
                                }

                                // Right Column: Vietnamese TTS Voice Tutor + JSONL AI Training Bundle Exporter
                                Column(
                                    modifier = Modifier
                                        .weight(0.50f)
                                        .fillMaxHeight()
                                        .verticalScroll(rememberScrollState()),
                                    verticalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    // Vietnamese TTS Voice Tutor
                                    SettingSectionBox(title = "Gia sư giọng nói Tiếng Việt (vi-VN TTS)") {
                                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Row(
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Icon(
                                                        imageVector = Icons.Rounded.RecordVoiceOver,
                                                        contentDescription = null,
                                                        tint = GuitarTheme.lavender,
                                                        modifier = Modifier.size(18.dp)
                                                    )
                                                    Text(
                                                        text = "Đọc lời hướng dẫn & cổ vũ khi tập",
                                                        color = GuitarTheme.ink,
                                                        fontSize = 12.sp,
                                                        fontWeight = FontWeight.SemiBold
                                                    )
                                                }
                                                Switch(
                                                    checked = isVoiceTutorEnabled,
                                                    onCheckedChange = onVoiceTutorEnabledChange,
                                                    colors = SwitchDefaults.colors(
                                                        checkedTrackColor = GuitarTheme.lavender
                                                    )
                                                )
                                            }

                                            Text(
                                                text = String.format("Tốc độ giọng đọc: %.2fx", voiceTutorSpeechRate),
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = 11.sp
                                            )

                                            Slider(
                                                value = voiceTutorSpeechRate,
                                                onValueChange = {
                                                    onVoiceTutorSpeechRateChange(
                                                        it.coerceIn(MIN_TTS_RATE, MAX_TTS_RATE)
                                                    )
                                                },
                                                valueRange = MIN_TTS_RATE..MAX_TTS_RATE,
                                                colors = SliderDefaults.colors(
                                                    thumbColor = GuitarTheme.lavender,
                                                    activeTrackColor = GuitarTheme.lavender,
                                                    inactiveTrackColor = GuitarTheme.border
                                                )
                                            )

                                            GuitarPillButton(
                                                text = "Nghe thử giọng Gia sư Tiếng Việt",
                                                icon = Icons.AutoMirrored.Rounded.VolumeUp,
                                                isSelected = false,
                                                accent = GuitarTheme.lavender,
                                                onClick = {
                                                    onTestVoiceTutor(
                                                        TutorScript.sampleLine(
                                                            seed = (System.currentTimeMillis() % 10).toInt()
                                                        )
                                                    )
                                                }
                                            )
                                        }
                                    }

                                    // Share JSONL AI Training Bundle
                                    SettingSectionBox(title = "Dữ liệu Huấn luyện AI & Nhật ký JSONL") {
                                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                            Text(
                                                text = "Đã ghi nhận $reviewEventCount lượt phản xạ ôn tập cục bộ (100% riêng tư trên máy). Xuất tệp JSON/JSONL để huấn luyện lại mô hình Sakura Review AI.",
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = 11.sp,
                                                lineHeight = 15.sp
                                            )

                                            GuitarTactileButton(
                                                text = "Chia sẻ gói AI Training Bundle (.json)",
                                                icon = Icons.Rounded.IosShare,
                                                color = GuitarTheme.teal,
                                                lipColor = Color(0xFF0F766E),
                                                onClick = {
                                                    coroutineScope.launch {
                                                        val bundleFile = withContext(Dispatchers.IO) {
                                                            container.exportTrainingBundleFile()
                                                        }
                                                        shareExportedFile(
                                                            file = bundleFile,
                                                            mimeType = "application/json",
                                                            chooserTitle = "Chia sẻ Sakura AI Training Bundle"
                                                        )
                                                    }
                                                },
                                                modifier = Modifier.fillMaxWidth()
                                            )

                                            GuitarPillButton(
                                                text = "Xuất nhật ký review-events.jsonl",
                                                icon = Icons.Rounded.IosShare,
                                                isSelected = false,
                                                accent = GuitarTheme.sky,
                                                onClick = {
                                                    coroutineScope.launch {
                                                        val jsonlFile = withContext(Dispatchers.IO) {
                                                            container.exportReviewEventsFile()
                                                        }
                                                        shareExportedFile(
                                                            file = jsonlFile,
                                                            mimeType = "application/jsonl",
                                                            chooserTitle = "Chia sẻ review-events.jsonl"
                                                        )
                                                    }
                                                }
                                            )

                                            val msg = uiState.exportFeedbackMessage
                                            if (!msg.isNullOrBlank()) {
                                                Text(
                                                    text = msg,
                                                    color = GuitarTheme.mint,
                                                    fontSize = 11.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        SettingsTab.SONG_CREDITS -> {
                            SongCreditsListComposable(
                                lessons = creditedLessons,
                                context = context,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .weight(1f)
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SettingSectionBox(
    title: String,
    content: @Composable () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(GuitarTheme.surfaceRaised)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(14.dp))
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = title,
            color = GuitarTheme.ink,
            fontSize = 13.sp,
            fontWeight = FontWeight.ExtraBold
        )
        content()
    }
}

@Composable
private fun SongCreditsListComposable(
    lessons: List<GuitarLesson>,
    context: Context,
    modifier: Modifier = Modifier
) {
    LazyColumn(
        modifier = modifier,
        contentPadding = PaddingValues(vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        items(lessons, key = { it.id }) { lesson ->
            val credit = lesson.credit ?: return@items
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(GuitarTheme.surfaceRaised)
                    .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                    .padding(10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                if (!credit.portraitAsset.isNullOrBlank()) {
                    ComposerAssetPortrait(
                        assetName = credit.portraitAsset,
                        contentDescription = credit.artist ?: credit.composer,
                        modifier = Modifier
                            .size(52.dp)
                            .clip(RoundedCornerShape(10.dp))
                    )
                }

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = lesson.title,
                            color = GuitarTheme.ink,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.ExtraBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        if (credit.year != null) {
                            Text(
                                text = "NĂM ${credit.year}",
                                color = Color(0xFF92400E),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.ExtraBold,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(GuitarTheme.gold.copy(alpha = 0.20f))
                                    .padding(horizontal = 7.dp, vertical = 1.dp)
                            )
                        }
                    }

                    Text(
                        text = "${credit.artist ?: credit.composer} · ${credit.eraNote ?: credit.composer}",
                        color = GuitarTheme.inkSecondary,
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )

                    Text(
                        text = credit.displayLine,
                        color = GuitarTheme.inkMuted,
                        fontSize = 11.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                Text(
                    text = "Phạm vi công cộng",
                    color = GuitarTheme.mint,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(GuitarTheme.mint.copy(alpha = 0.14f))
                        .padding(horizontal = 8.dp, vertical = 4.dp)
                )
            }
        }

        item(key = "chord_photos_cc_by_sa_attribution") {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(GuitarTheme.surfaceRaised)
                    .border(1.dp, GuitarTheme.teal.copy(alpha = 0.40f), RoundedCornerShape(12.dp))
                    .padding(12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(GuitarTheme.teal.copy(alpha = 0.14f)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Rounded.CameraAlt,
                        contentDescription = null,
                        tint = GuitarTheme.teal,
                        modifier = Modifier.size(24.dp)
                    )
                }

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Text(
                        text = "Ảnh mẫu thế tay hợp âm: © Alexander Mikhalenko & Elenaf (Wikimedia Commons · CC BY-SA 3.0)",
                        color = GuitarTheme.ink,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.ExtraBold
                    )
                    Text(
                        text = "Bộ 19 ảnh chụp tay thật cho các hợp âm giáo trình được biên tập khung cần đàn 16:9 và cấp phép theo giấy phép Creative Commons Attribution-ShareAlike 3.0 Unported.",
                        color = GuitarTheme.inkSecondary,
                        fontSize = 11.sp,
                        lineHeight = 15.sp
                    )
                }

                Text(
                    text = "CC BY-SA 3.0",
                    color = GuitarTheme.teal,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(GuitarTheme.teal.copy(alpha = 0.14f))
                        .padding(horizontal = 8.dp, vertical = 4.dp)
                )
            }
        }
    }
}
