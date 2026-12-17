package com.locnguyen.sakuraguitar.feature.library

import android.graphics.Bitmap
import android.graphics.Canvas as AndroidCanvas
import android.graphics.Color as AndroidColor
import android.graphics.Paint
import android.graphics.Typeface
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.ViewModel
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.progression.OmrScanMode
import com.locnguyen.sakuraguitar.core.progression.TabOmrScanner
import com.locnguyen.sakuraguitar.core.progression.TabScanQuotaStore
import com.locnguyen.sakuraguitar.ui.CircleIconButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarNotice
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import com.locnguyen.sakuraguitar.ui.TabAndStaffPreviewComposable
import com.locnguyen.sakuraguitar.ui.localized
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

sealed interface TabScannerIntent {
    data class UpdateTitle(val title: String) : TabScannerIntent
    data class SelectModeIndex(val index: Int) : TabScannerIntent
    data object StartScanning : TabScannerIntent
    data class ScanSuccess(val lesson: GuitarLesson) : TabScannerIntent
    data class ScanError(val message: String) : TabScannerIntent
}

data class TabScannerUiState(
    val customTitle: String = "",
    val modeIndex: Int = 0, // 0 = Auto, 1 = Tab, 2 = Sheet
    val isScanning: Boolean = false,
    val scannedLesson: GuitarLesson? = null,
    val errorMessage: String? = null
)

class TabScannerViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(TabScannerUiState())
    val uiState: StateFlow<TabScannerUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: TabScannerIntent) {
        when (intent) {
            is TabScannerIntent.UpdateTitle -> {
                _uiState.update { it.copy(customTitle = intent.title) }
            }
            is TabScannerIntent.SelectModeIndex -> {
                _uiState.update { it.copy(modeIndex = intent.index) }
            }
            TabScannerIntent.StartScanning -> {
                _uiState.update { it.copy(isScanning = true, errorMessage = null) }
            }
            is TabScannerIntent.ScanSuccess -> {
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        scannedLesson = intent.lesson,
                        errorMessage = null
                    )
                }
            }
            is TabScannerIntent.ScanError -> {
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        errorMessage = intent.message
                    )
                }
            }
        }
    }
}

@Composable
fun TabScannerDialog(
    tabOmrScanner: TabOmrScanner,
    onLessonScanned: (GuitarLesson) -> Unit,
    onDismiss: () -> Unit,
    isSubscriber: Boolean = false,
    tabScanQuotaStore: TabScanQuotaStore? = null,
    onOpenPaywall: () -> Unit = {}
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val viewModel = remember { TabScannerViewModel() }
    val uiState by viewModel.uiState.collectAsState()
    val effectiveQuotaStore = remember(tabScanQuotaStore, context) {
        tabScanQuotaStore ?: TabScanQuotaStore(context)
    }
    var usedToday by remember(isSubscriber, effectiveQuotaStore) {
        mutableIntStateOf(effectiveQuotaStore.usedToday())
    }
    val remainingToday = if (isSubscriber) {
        Int.MAX_VALUE
    } else {
        (TabScanQuotaStore.FREE_DAILY_LIMIT - usedToday).coerceAtLeast(0)
    }
    var activeScanJob by remember { mutableStateOf<Job?>(null) }

    DisposableEffect(Unit) {
        onDispose {
            activeScanJob?.cancel()
            activeScanJob = null
        }
    }

    val handleDismiss: () -> Unit = {
        activeScanJob?.cancel()
        activeScanJob = null
        onDismiss()
    }

    fun ensureCanScanOrShowPaywall(): Boolean {
        if (effectiveQuotaStore.canScan(isPro = isSubscriber)) {
            return true
        }
        activeScanJob?.cancel()
        activeScanJob = null
        onOpenPaywall()
        return false
    }

    fun runUriScan(uri: Uri) {
        if (!ensureCanScanOrShowPaywall()) return
        activeScanJob?.cancel()
        viewModel.handleIntent(TabScannerIntent.StartScanning)
        val title = uiState.customTitle.trim().ifEmpty { localized("Bản Tab đã quét", "Scanned TAB") }
        val omrMode = OmrScanMode.entries.getOrElse(uiState.modeIndex) { OmrScanMode.AUTO }
        activeScanJob = scope.launch {
            try {
                val lesson = withContext(Dispatchers.Default) {
                    tabOmrScanner.scanUri(context, uri, title, omrMode)
                }
                if (!isSubscriber) {
                    usedToday = effectiveQuotaStore.recordSuccessfulScan()
                }
                viewModel.handleIntent(TabScannerIntent.ScanSuccess(lesson))
            } catch (ce: CancellationException) {
                throw ce
            } catch (e: Exception) {
                viewModel.handleIntent(
                    TabScannerIntent.ScanError(
                        e.message ?: localized(
                            "Không thể nhận diện ảnh hoặc PDF này. Hãy chọn ảnh rõ nét hơn.",
                            "Could not recognize this image or PDF. Choose a clearer image."
                        )
                    )
                )
            }
        }
    }

    fun runSampleBitmapScan() {
        if (!ensureCanScanOrShowPaywall()) return
        activeScanJob?.cancel()
        viewModel.handleIntent(TabScannerIntent.StartScanning)
        val title = uiState.customTitle.trim().ifEmpty {
            localized("Giai Điệu Xuân Mẫu (OMR)", "Spring Melody Sample (OMR)")
        }
        val omrMode = OmrScanMode.entries.getOrElse(uiState.modeIndex) { OmrScanMode.AUTO }
        activeScanJob = scope.launch {
            try {
                val lesson = withContext(Dispatchers.Default) {
                    val sampleBmp = createPrintableSampleTabBitmap()
                    tabOmrScanner.scanBitmap(sampleBmp, title, omrMode)
                }
                if (!isSubscriber) {
                    usedToday = effectiveQuotaStore.recordSuccessfulScan()
                }
                viewModel.handleIntent(TabScannerIntent.ScanSuccess(lesson))
            } catch (ce: CancellationException) {
                throw ce
            } catch (e: Exception) {
                viewModel.handleIntent(
                    TabScannerIntent.ScanError(
                        e.message ?: localized("Không thể quét bản mẫu.", "Could not scan the sample.")
                    )
                )
            }
        }
    }

    val imagePickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri != null) runUriScan(uri)
    }

    val pdfPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri != null) runUriScan(uri)
    }

    Dialog(
        onDismissRequest = handleDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        GuitarCard(
            modifier = Modifier
                .widthIn(max = 760.dp)
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 12.dp)
                .verticalScroll(rememberScrollState()),
            padding = 20.dp,
            radius = 24.dp
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Column(modifier = Modifier.weight(1f).padding(end = 10.dp)) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = localized(
                                "Quét Tab & Khuông Nhạc (Offline OMR)",
                                "Scan TAB and Staff (Offline OMR)"
                            ),
                            style = MaterialTheme.typography.headlineSmall,
                            color = GuitarTheme.ink
                        )
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = localized(
                            "Chọn Ảnh chụp bản Tab 6 dây hoặc tài liệu PDF để chuyển thành bài chơi đàn 3D",
                            "Choose a six-string TAB photo or PDF to create a practice lesson"
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = GuitarTheme.muted
                    )
                }

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    val quotaBadgeText = if (isSubscriber) {
                        "Pro ∞"
                    } else {
                        localized(
                            "Còn $remainingToday/${TabScanQuotaStore.FREE_DAILY_LIMIT} lượt hôm nay",
                            "$remainingToday/${TabScanQuotaStore.FREE_DAILY_LIMIT} left today"
                        )
                    }
                    val isDepleted = !isSubscriber && remainingToday <= 0
                    Row(
                        modifier = Modifier
                            .defaultMinSize(minHeight = 36.dp)
                            .clip(CircleShape)
                            .background(
                                when {
                                    isSubscriber -> GuitarTheme.mintSoft
                                    isDepleted -> GuitarTheme.coralRose.copy(alpha = 0.12f)
                                    else -> GuitarTheme.surfaceSubtle
                                }
                            )
                            .border(
                                width = 1.dp,
                                color = when {
                                    isSubscriber -> GuitarTheme.primary.copy(alpha = 0.35f)
                                    isDepleted -> GuitarTheme.coralRose.copy(alpha = 0.45f)
                                    else -> GuitarTheme.border
                                },
                                shape = CircleShape
                            )
                            .then(
                                if (!isSubscriber) {
                                    Modifier.clickable(onClick = onOpenPaywall)
                                } else {
                                    Modifier
                                }
                            )
                            .padding(horizontal = 11.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        SakuraIcon(
                            name = if (isSubscriber) SakuraIconName.Crown else SakuraIconName.ScanTab,
                            size = 14.dp,
                            tint = when {
                                isSubscriber -> GuitarTheme.primaryDeep
                                isDepleted -> GuitarTheme.coralRose
                                else -> GuitarTheme.teal
                            }
                        )
                        Text(
                            text = quotaBadgeText,
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.ExtraBold,
                            color = when {
                                isSubscriber -> GuitarTheme.primaryDeep
                                isDepleted -> GuitarTheme.coralRose
                                else -> GuitarTheme.ink
                            }
                        )
                    }

                    CircleIconButton(
                        sakuraIcon = SakuraIconName.Close,
                        contentDescription = localized("Đóng", "Close"),
                        size = 44.dp,
                        onClick = handleDismiss
                    )
                }
            }

            Spacer(modifier = Modifier.height(14.dp))

            // Title input + OMR Mode selector
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(42.dp)
                        .background(GuitarTheme.raised, RoundedCornerShape(12.dp))
                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                        .padding(horizontal = 12.dp),
                    contentAlignment = Alignment.CenterStart
                ) {
                    if (uiState.customTitle.isEmpty()) {
                        Text(
                            text = localized("Bản Tab đã quét", "Scanned TAB"),
                            fontSize = 13.sp,
                            color = GuitarTheme.muted
                        )
                    }
                    BasicTextField(
                        value = uiState.customTitle,
                        onValueChange = { viewModel.handleIntent(TabScannerIntent.UpdateTitle(it)) },
                        singleLine = true,
                        textStyle = TextStyle(
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = GuitarTheme.ink
                        ),
                        cursorBrush = SolidColor(GuitarTheme.primary),
                        modifier = Modifier.fillMaxWidth()
                    )
                }

                SimpleSegmentedToggle(
                    options = listOf(
                        localized("Tự động", "Auto"),
                        localized("Tab 6 dây", "6-string TAB"),
                        localized("Khuông nhạc", "Staff notation")
                    ),
                    selectedIndex = uiState.modeIndex,
                    onSelect = { viewModel.handleIntent(TabScannerIntent.SelectModeIndex(it)) }
                )
            }

            Spacer(modifier = Modifier.height(14.dp))

            // Picker buttons: Photo / PDF / Sample Test
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                GuitarTactileButton(
                    text = localized("Chọn Ảnh Tab", "Choose TAB image"),
                    sakuraIcon = SakuraIconName.CameraPhoto,
                    onClick = {
                        if (ensureCanScanOrShowPaywall()) {
                            imagePickerLauncher.launch("image/*")
                        }
                    },
                    isEnabled = !uiState.isScanning,
                    minHeight = 46.dp,
                    modifier = Modifier.weight(1f)
                )
                GuitarTactileButton(
                    text = localized("Chọn File PDF", "Choose PDF"),
                    sakuraIcon = SakuraIconName.TabStaff,
                    fill = GuitarTheme.teal,
                    onClick = {
                        if (ensureCanScanOrShowPaywall()) {
                            pdfPickerLauncher.launch("application/pdf")
                        }
                    },
                    isEnabled = !uiState.isScanning,
                    minHeight = 46.dp,
                    modifier = Modifier.weight(1f)
                )
                GuitarTactileButton(
                    text = localized("Quét Bản Mẫu", "Scan sample"),
                    sakuraIcon = SakuraIconName.Sparkles,
                    isPrimary = false,
                    onClick = ::runSampleBitmapScan,
                    isEnabled = !uiState.isScanning,
                    minHeight = 46.dp,
                    modifier = Modifier.weight(1f)
                )
            }

            if (uiState.isScanning) {
                Spacer(modifier = Modifier.height(16.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    CircularProgressIndicator(
                        color = GuitarTheme.primary,
                        strokeWidth = 3.dp,
                        modifier = Modifier.size(22.dp)
                    )
                    Text(
                        text = localized(
                            "  Đang phân tích dòng kẻ & nhận diện số phím...",
                            "  Analyzing lines and recognizing frets..."
                        ),
                        style = MaterialTheme.typography.bodyMedium,
                        color = GuitarTheme.mint
                    )
                }
            }

            uiState.errorMessage?.let { err ->
                Spacer(modifier = Modifier.height(12.dp))
                GuitarNotice(
                    message = err,
                    icon = Icons.Rounded.Warning,
                    tint = GuitarTheme.warning
                )
            }

            val scanned = uiState.scannedLesson
            if (scanned != null && !uiState.isScanning) {
                Spacer(modifier = Modifier.height(14.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.Check,
                        tint = GuitarTheme.mint,
                        size = 15.dp
                    )
                    Text(
                        text = localized(
                            "Đã nhận diện ${scanned.events.size} sự kiện nốt · Xem trước Ô nhịp 1:",
                            "Recognized ${scanned.events.size} note events · Preview bar 1:"
                        ),
                        style = MaterialTheme.typography.labelLarge,
                        color = GuitarTheme.mint
                    )
                }
                Spacer(modifier = Modifier.height(8.dp))
                TabAndStaffPreviewComposable(
                    lesson = scanned,
                    barIndex = 0,
                    showStaff = false
                )
                Spacer(modifier = Modifier.height(14.dp))
                GuitarTactileButton(
                    text = localized("Lưu & Vào Chơi Đàn 3D", "Save and start practice"),
                    trailingSakuraIcon = SakuraIconName.Play,
                    onClick = { onLessonScanned(scanned) },
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = 50.dp
                )
            }
        }
    }
}

private fun createPrintableSampleTabBitmap(): Bitmap {
    val width = 920
    val height = 300
    val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    val canvas = AndroidCanvas(bmp)
    canvas.drawColor(AndroidColor.WHITE)

    val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = AndroidColor.rgb(30, 36, 43)
        strokeWidth = 2.4f
    }
    val topY = 64f
    val spacing = 30f
    for (i in 0 until 6) {
        val y = topY + i * spacing
        canvas.drawLine(48f, y, width - 48f, y, linePaint)
    }

    val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = AndroidColor.WHITE
        style = Paint.Style.FILL
    }
    val digitPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = AndroidColor.BLACK
        textSize = 26f
        typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
        textAlign = Paint.Align.CENTER
    }

    // Simple festive C major Ode to Joy / New Year phrase on strings 1 & 2
    val sampleNotes = listOf(
        0 to "0",
        0 to "0",
        0 to "1",
        0 to "3",
        0 to "3",
        0 to "1",
        0 to "0",
        1 to "3"
    )
    sampleNotes.forEachIndexed { idx, (strRow, fretDigit) ->
        val x = 130f + idx * 92f
        val y = topY + strRow * spacing
        canvas.drawCircle(x, y, 14f, bgPaint)
        canvas.drawText(fretDigit, x, y + 9f, digitPaint)
    }
    return bmp
}
