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
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.PictureAsPdf
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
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
import com.locnguyen.sakuraguitar.ui.CircleIconButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarNotice
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import com.locnguyen.sakuraguitar.ui.TabAndStaffPreviewComposable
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
    val customTitle: String = "Bản Tab đã quét",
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
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val viewModel = remember { TabScannerViewModel() }
    val uiState by viewModel.uiState.collectAsState()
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

    fun runUriScan(uri: Uri) {
        activeScanJob?.cancel()
        viewModel.handleIntent(TabScannerIntent.StartScanning)
        val title = uiState.customTitle.trim().ifEmpty { "Bản Tab đã quét" }
        val omrMode = OmrScanMode.entries.getOrElse(uiState.modeIndex) { OmrScanMode.AUTO }
        activeScanJob = scope.launch {
            try {
                val lesson = withContext(Dispatchers.Default) {
                    tabOmrScanner.scanUri(context, uri, title, omrMode)
                }
                viewModel.handleIntent(TabScannerIntent.ScanSuccess(lesson))
            } catch (ce: CancellationException) {
                throw ce
            } catch (e: Exception) {
                viewModel.handleIntent(
                    TabScannerIntent.ScanError(
                        e.message ?: "Không thể nhận diện ảnh hoặc PDF này. Hãy chọn ảnh rõ nét hơn."
                    )
                )
            }
        }
    }

    fun runSampleBitmapScan() {
        activeScanJob?.cancel()
        viewModel.handleIntent(TabScannerIntent.StartScanning)
        val title = uiState.customTitle.trim().ifEmpty { "Giai Điệu Xuân Mẫu (OMR)" }
        val omrMode = OmrScanMode.entries.getOrElse(uiState.modeIndex) { OmrScanMode.AUTO }
        activeScanJob = scope.launch {
            try {
                val lesson = withContext(Dispatchers.Default) {
                    val sampleBmp = createPrintableSampleTabBitmap()
                    tabOmrScanner.scanBitmap(sampleBmp, title, omrMode)
                }
                viewModel.handleIntent(TabScannerIntent.ScanSuccess(lesson))
            } catch (ce: CancellationException) {
                throw ce
            } catch (e: Exception) {
                viewModel.handleIntent(
                    TabScannerIntent.ScanError(e.message ?: "Không thể quét bản mẫu.")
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
                Column {
                    Text(
                        text = "Quét Tab & Khuông Nhạc (Offline OMR)",
                        style = MaterialTheme.typography.headlineSmall,
                        color = GuitarTheme.ink
                    )
                    Text(
                        text = "Chọn Ảnh chụp bản Tab 6 dây hoặc tài liệu PDF để chuyển thành bài chơi đàn 3D",
                        style = MaterialTheme.typography.bodySmall,
                        color = GuitarTheme.muted
                    )
                }
                CircleIconButton(
                    icon = Icons.Rounded.Close,
                    contentDescription = "Đóng",
                    size = 44.dp,
                    onClick = handleDismiss
                )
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
                        .height(40.dp)
                        .background(GuitarTheme.raised, RoundedCornerShape(12.dp))
                        .border(1.2.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                        .padding(horizontal = 12.dp),
                    contentAlignment = Alignment.CenterStart
                ) {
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
                    options = listOf("Tự động", "Tab 6 dây", "Khuông nhạc"),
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
                    text = "Chọn Ảnh Tab",
                    icon = Icons.Rounded.Image,
                    onClick = { imagePickerLauncher.launch("image/*") },
                    isEnabled = !uiState.isScanning,
                    minHeight = 46.dp,
                    modifier = Modifier.weight(1f)
                )
                GuitarTactileButton(
                    text = "Chọn File PDF",
                    icon = Icons.Rounded.PictureAsPdf,
                    fill = GuitarTheme.teal,
                    onClick = { pdfPickerLauncher.launch("application/pdf") },
                    isEnabled = !uiState.isScanning,
                    minHeight = 46.dp,
                    modifier = Modifier.weight(1f)
                )
                GuitarTactileButton(
                    text = "Quét Bản Mẫu",
                    icon = Icons.Rounded.AutoFixHigh,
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
                        text = "  Đang phân tích dòng kẻ & nhận diện số phím...",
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
                Text(
                    text = "✓ Đã nhận diện ${scanned.events.size} sự kiện nốt · Xem trước Ô nhịp 1:",
                    style = MaterialTheme.typography.labelLarge,
                    color = GuitarTheme.mint
                )
                Spacer(modifier = Modifier.height(8.dp))
                TabAndStaffPreviewComposable(
                    lesson = scanned,
                    barIndex = 0,
                    showStaff = false
                )
                Spacer(modifier = Modifier.height(14.dp))
                GuitarTactileButton(
                    text = "Lưu & Vào Chơi Đàn 3D",
                    trailingIcon = Icons.Rounded.PlayArrow,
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
