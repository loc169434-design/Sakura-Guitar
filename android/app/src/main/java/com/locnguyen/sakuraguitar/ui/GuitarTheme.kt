package com.locnguyen.sakuraguitar.ui

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.repeatable
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

object GuitarTheme {
    // Core Warm Daylight Surfaces
    val background = Color(0xFFF7F4EC)
    val surface = Color(0xFFFFFFFF)
    val raised = Color(0xFFEFECE3)
    val border = Color(0xFFE3DEC9)
    val lip = Color(0xFFD5CEB8)

    // High-Contrast Ink & Surface Aliases
    val ink = Color(0xFF18221D)
    val inkSecondary = Color(0xFF475569)
    val muted = Color(0xFF667080)
    val inkMuted: Color get() = muted
    val surfaceRaised: Color get() = raised
    val borderStrong: Color get() = lip

    // Vibrant Gamified Accents (Light-Safe)
    val tactileGreen = Color(0xFF58CC02)
    val primary = Color(0xFF22C55E)
    val primaryDeep = Color(0xFF169C46)
    val primaryLip: Color get() = primaryDeep
    val mint = Color(0xFF16A34A)
    val mintSoft = Color(0xFFDCFCE7)
    val onMint = Color.White
    val action = primary

    val sky = Color(0xFF0EA5E9)
    val skyBright = Color(0xFF38BDF8)
    val teal = Color(0xFF0D9488)
    val oceanBlue = Color(0xFF0284C7)
    val gold = Color(0xFFF59E0B)
    val amberDeep = Color(0xFFB45309)
    val brownAmber = Color(0xFF92400E)
    val starGold = Color(0xFFFACC15)
    val tangerine = Color(0xFFF97316)
    val warning = Color(0xFFEA580C)
    val pink = Color(0xFFEC4899)
    val coralRose = Color(0xFFE11D48)
    val lavender = Color(0xFF8B5CF6)

    // Handcrafted Guitar Wood & Meadow Stage Tokens
    val rosewood = Color(0xFF3B2418)
    val rosewoodDeep = Color(0xFF241611)
    val mapleEdge = Color(0xFFD8B480)
    val ivoryPaper = Color(0xFFFCFBF2)
    val parchmentLight = Color(0xFFFAF6EC)
    val parchmentDark = Color(0xFFEDE3CE)
    val bronzeString = Color(0xFFD9A55B)
    val silverString = Color(0xFFE2E8F0)

    val meadowTop = Color(0xFF9BD068)
    val meadowMid = Color(0xFFBBE28E)
    val meadowBottom = Color(0xFFD7F0B5)

    // Finger Colors 1..4 (Index, Middle, Ring, Pinky)
    val fingerColors: List<Color> = listOf(
        Color(0xFF38BDF8), // 1: Sky Blue
        Color(0xFF22C55E), // 2: Leaf Green
        Color(0xFFFACC15), // 3: Sunbeam Gold
        Color(0xFFFB7185)  // 4: Coral Rose
    )

    const val READABLE_MAX_WIDTH_DP = 760
    const val WIDE_PAGE_MAX_WIDTH_DP = 1140
    const val CANVAS_MAX_WIDTH_DP = 1320
    const val COMPACT_LANDSCAPE_HEIGHT_DP = 480

    val heroBrush: Brush = Brush.linearGradient(
        colors = listOf(Color(0xFFEBFBF1), Color(0xFFE8F6FE))
    )

    val meadowBrush: Brush = Brush.verticalGradient(
        colors = listOf(meadowTop, meadowMid, meadowBottom)
    )

    fun fingerColor(finger: Int?, fallback: Color = mint): Color {
        return when (finger) {
            1 -> fingerColors[0]
            2 -> fingerColors[1]
            3 -> fingerColors[2]
            4 -> fingerColors[3]
            else -> fallback
        }
    }

    fun fingerForeground(finger: Int?): Color {
        return when (finger) {
            1, 3 -> ink
            2, 4 -> Color.White
            else -> Color.White
        }
    }

    fun contrastForeground(fill: Color): Color {
        val luminance = 0.299f * fill.red + 0.587f * fill.green + 0.114f * fill.blue
        return if (luminance > 0.72f) ink else Color.White
    }

    fun lipColor(fill: Color): Color {
        return when (fill) {
            primary, mint, tactileGreen -> primaryDeep
            teal -> Color(0xFF0F766E)
            sky, skyBright, oceanBlue -> Color(0xFF0369A1)
            gold, tangerine, warning -> Color(0xFFC2410C)
            starGold -> Color(0xFFCA8A04)
            pink, coralRose -> Color(0xFFBE123C)
            lavender -> Color(0xFF5B21B6)
            else -> lip
        }
    }

    fun trackColor(track: String?): Color {
        return when (track?.lowercase()) {
            "basics" -> teal
            "fingers" -> tangerine
            "chords" -> primary
            "fingerstyle" -> pink
            else -> primary
        }
    }

    fun tierColor(level: Int): Color {
        return when (level) {
            0, 1 -> if (level <= 0) primary else primary
            2 -> teal
            3 -> tangerine
            else -> lavender
        }
    }

    fun unitColor(colorKey: String?, index: Int): Color {
        val palette = listOf(
            oceanBlue,
            primary,
            teal,
            pink,
            lavender,
            tangerine,
            gold
        )
        if (index in palette.indices) return palette[index]
        return when (colorKey) {
            "teal" -> teal
            "mint" -> primary
            "pink" -> pink
            "lavender" -> lavender
            "gold" -> tangerine
            else -> primary
        }
    }
}

private val SakuraLightColorScheme = lightColorScheme(
    primary = GuitarTheme.primary,
    onPrimary = Color.White,
    primaryContainer = GuitarTheme.mintSoft,
    onPrimaryContainer = GuitarTheme.ink,
    secondary = GuitarTheme.teal,
    onSecondary = Color.White,
    secondaryContainer = GuitarTheme.raised,
    onSecondaryContainer = GuitarTheme.ink,
    tertiary = GuitarTheme.gold,
    onTertiary = Color.White,
    background = GuitarTheme.background,
    onBackground = GuitarTheme.ink,
    surface = GuitarTheme.surface,
    onSurface = GuitarTheme.ink,
    surfaceVariant = GuitarTheme.raised,
    onSurfaceVariant = GuitarTheme.muted,
    outline = GuitarTheme.border,
    error = GuitarTheme.coralRose,
    onError = Color.White
)

private val SakuraTypography = Typography(
    displaySmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.ExtraBold,
        fontSize = 32.sp,
        lineHeight = 38.sp
    ),
    headlineMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 24.sp,
        lineHeight = 30.sp
    ),
    headlineSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 20.sp,
        lineHeight = 26.sp
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 17.sp,
        lineHeight = 22.sp
    ),
    titleSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 15.sp,
        lineHeight = 20.sp
    ),
    bodyMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 14.sp,
        lineHeight = 20.sp
    ),
    bodySmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 12.sp,
        lineHeight = 16.sp
    ),
    labelLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 14.sp,
        lineHeight = 18.sp
    ),
    labelMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 12.sp,
        lineHeight = 16.sp
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 10.sp,
        lineHeight = 13.sp
    )
)

private val SakuraShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(12.dp),
    medium = RoundedCornerShape(16.dp),
    large = RoundedCornerShape(20.dp),
    extraLarge = RoundedCornerShape(26.dp)
)

@Composable
fun rememberReduceMotionEnabled(): Boolean {
    val context = LocalContext.current
    return remember(context) {
        val scale = runCatching {
            Settings.Global.getFloat(
                context.contentResolver,
                Settings.Global.ANIMATOR_DURATION_SCALE,
                1.0f
            )
        }.getOrDefault(1.0f)
        scale <= 0.01f
    }
}

@Composable
fun SakuraGuitarTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = SakuraLightColorScheme,
        typography = SakuraTypography,
        shapes = SakuraShapes
    ) {
        CompositionLocalProvider(LocalContentColor provides GuitarTheme.ink) {
            content()
        }
    }
}

fun Modifier.guitarCard(
    padding: Dp = 14.dp,
    radius: Dp = 20.dp,
    fill: Color = GuitarTheme.surface,
    borderColor: Color = GuitarTheme.border,
    lipColor: Color = GuitarTheme.lip,
    lipHeight: Dp = 3.5.dp,
    borderWidth: Dp = 1.5.dp
): Modifier {
    val shape = RoundedCornerShape(radius)
    return this
        .padding(bottom = lipHeight)
        .drawBehind {
            val cr = CornerRadius(radius.toPx(), radius.toPx())
            val lipPx = lipHeight.toPx()
            drawRoundRect(
                color = lipColor,
                topLeft = Offset(0f, lipPx),
                size = size,
                cornerRadius = cr
            )
            drawRoundRect(
                color = fill,
                topLeft = Offset.Zero,
                size = size,
                cornerRadius = cr
            )
        }
        .border(borderWidth, borderColor, shape)
        .clip(shape)
        .padding(padding)
}

@Composable
fun GuitarCard(
    modifier: Modifier = Modifier,
    padding: Dp = 14.dp,
    radius: Dp = 20.dp,
    fill: Color = GuitarTheme.surface,
    borderColor: Color = GuitarTheme.border,
    lipColor: Color = GuitarTheme.lip,
    lipHeight: Dp = 3.5.dp,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    val reduceMotion = rememberReduceMotionEnabled()
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val pressOffset by animateDpAsState(
        targetValue = if (onClick != null && isPressed && !reduceMotion) lipHeight else 0.dp,
        animationSpec = if (reduceMotion) snap() else spring(stiffness = 700f),
        label = "cardPressOffset"
    )
    val shape = RoundedCornerShape(radius)

    Column(
        modifier = modifier
            .offset(y = pressOffset)
            .padding(bottom = lipHeight)
            .drawBehind {
                val cr = CornerRadius(radius.toPx(), radius.toPx())
                val lipPx = if (onClick != null && isPressed) 0f else lipHeight.toPx()
                if (lipPx > 0f) {
                    drawRoundRect(
                        color = lipColor,
                        topLeft = Offset(0f, lipPx),
                        size = size,
                        cornerRadius = cr
                    )
                }
                drawRoundRect(
                    color = fill,
                    topLeft = Offset.Zero,
                    size = size,
                    cornerRadius = cr
                )
            }
            .border(1.5.dp, borderColor, shape)
            .clip(shape)
            .then(
                if (onClick != null) {
                    Modifier.clickable(
                        interactionSource = interactionSource,
                        indication = null,
                        onClick = onClick
                    )
                } else {
                    Modifier
                }
            )
            .padding(padding),
        content = content
    )
}

@Composable
fun SectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    tint: Color = GuitarTheme.mint,
    trailing: @Composable RowScope.() -> Unit = {}
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        if (icon != null) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .background(tint, RoundedCornerShape(9.dp)),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = GuitarTheme.contrastForeground(tint),
                    modifier = Modifier.size(16.dp)
                )
            }
        }
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            color = GuitarTheme.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(modifier = Modifier.weight(1f))
        trailing()
    }
}

@Composable
fun SectionHeader(
    title: String,
    subtitle: String,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            color = GuitarTheme.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            text = subtitle,
            style = MaterialTheme.typography.bodySmall,
            color = GuitarTheme.muted,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
fun BentoCard(
    title: String? = null,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    tint: Color = GuitarTheme.mint,
    padding: Dp = 16.dp,
    trailing: @Composable RowScope.() -> Unit = {},
    content: @Composable ColumnScope.() -> Unit
) {
    GuitarCard(
        modifier = modifier.fillMaxWidth(),
        padding = padding,
        radius = 22.dp
    ) {
        if (title != null) {
            SectionHeader(
                title = title,
                icon = icon,
                tint = tint,
                trailing = trailing
            )
            Spacer(modifier = Modifier.height(10.dp))
        }
        content()
    }
}

@Composable
fun GuitarTactileButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    isPrimary: Boolean = true,
    fill: Color? = null,
    lip: Color? = null,
    foreground: Color? = null,
    icon: ImageVector? = null,
    trailingIcon: ImageVector? = null,
    minHeight: Dp = 50.dp,
    radius: Dp = 16.dp,
    isEnabled: Boolean = true
) {
    val baseFill = fill ?: if (isPrimary) GuitarTheme.primary else GuitarTheme.surface
    val effectiveFill = if (isEnabled) baseFill else GuitarTheme.raised
    val baseLip = lip ?: if (isPrimary) GuitarTheme.lipColor(baseFill) else GuitarTheme.lip
    val effectiveLip = if (isEnabled) baseLip else GuitarTheme.border
    val labelColor = if (!isEnabled) {
        GuitarTheme.muted
    } else {
        foreground ?: if (isPrimary) GuitarTheme.contrastForeground(baseFill) else GuitarTheme.ink
    }

    val reduceMotion = rememberReduceMotionEnabled()
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val lipDepth = 4.dp
    val pressOffset by animateDpAsState(
        targetValue = if (isPressed && isEnabled && !reduceMotion) lipDepth else 0.dp,
        animationSpec = if (reduceMotion) snap() else spring(stiffness = 800f),
        label = "btnOffset"
    )
    val shape = RoundedCornerShape(radius)

    Box(
        modifier = modifier
            .offset(y = pressOffset)
            .padding(bottom = lipDepth)
            .defaultMinSize(minHeight = minHeight)
            .drawBehind {
                val cr = CornerRadius(radius.toPx(), radius.toPx())
                if (!isPressed || !isEnabled) {
                    drawRoundRect(
                        color = effectiveLip,
                        topLeft = Offset(0f, lipDepth.toPx()),
                        size = size,
                        cornerRadius = cr
                    )
                }
                drawRoundRect(
                    color = effectiveFill,
                    topLeft = Offset.Zero,
                    size = size,
                    cornerRadius = cr
                )
            }
            .border(
                width = if (!isPrimary && fill == null) 1.5.dp else 1.dp,
                color = if (!isPrimary && fill == null) GuitarTheme.border else effectiveLip.copy(alpha = 0.4f),
                shape = shape
            )
            .clip(shape)
            .clickable(
                enabled = isEnabled,
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            )
            .padding(horizontal = 16.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            if (icon != null) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = labelColor,
                    modifier = Modifier.size(18.dp)
                )
            }
            Text(
                text = text,
                style = MaterialTheme.typography.titleSmall,
                color = labelColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (trailingIcon != null) {
                Icon(
                    imageVector = trailingIcon,
                    contentDescription = null,
                    tint = labelColor,
                    modifier = Modifier.size(18.dp)
                )
            }
        }
    }
}

@Composable
fun GuitarTactileButton(
    text: String,
    onClick: () -> Unit,
    color: Color,
    modifier: Modifier = Modifier,
    lipColor: Color = GuitarTheme.lipColor(color),
    icon: ImageVector? = null,
    enabled: Boolean = true,
    minHeight: Dp = 46.dp,
    radius: Dp = 14.dp
) {
    GuitarTactileButton(
        text = text,
        onClick = onClick,
        modifier = modifier,
        isPrimary = true,
        fill = color,
        lip = lipColor,
        icon = icon,
        minHeight = minHeight,
        radius = radius,
        isEnabled = enabled
    )
}

@Composable
fun GuitarPillButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    isSelected: Boolean = false,
    activeTint: Color = GuitarTheme.primary,
    leadingText: String? = null,
    icon: ImageVector? = null,
    badgeText: String? = null,
    minHeight: Dp = 36.dp,
    contentPadding: PaddingValues = PaddingValues(horizontal = 12.dp, vertical = 4.dp)
) {
    val fill = if (isSelected) activeTint else GuitarTheme.surface
    val lip = if (isSelected) GuitarTheme.lipColor(activeTint) else GuitarTheme.lip
    val fg = if (isSelected) GuitarTheme.contrastForeground(activeTint) else GuitarTheme.ink
    val reduceMotion = rememberReduceMotionEnabled()
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val lipDepth = 2.5.dp
    val pressOffset by animateDpAsState(
        targetValue = if (isPressed && !reduceMotion) lipDepth else 0.dp,
        animationSpec = if (reduceMotion) snap() else spring(stiffness = 800f),
        label = "pillOffset"
    )
    val shape = RoundedCornerShape(50)

    Box(
        modifier = modifier
            .offset(y = pressOffset)
            .padding(bottom = lipDepth)
            .defaultMinSize(minHeight = minHeight)
            .drawBehind {
                val cr = CornerRadius(size.height / 2f, size.height / 2f)
                if (!isPressed) {
                    drawRoundRect(
                        color = lip,
                        topLeft = Offset(0f, lipDepth.toPx()),
                        size = size,
                        cornerRadius = cr
                    )
                }
                drawRoundRect(
                    color = fill,
                    topLeft = Offset.Zero,
                    size = size,
                    cornerRadius = cr
                )
            }
            .then(
                if (!isSelected) {
                    Modifier.border(1.4.dp, GuitarTheme.border, shape)
                } else {
                    Modifier
                }
            )
            .clip(shape)
            .clickable(
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            )
            .padding(contentPadding),
        contentAlignment = Alignment.Center
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            if (leadingText != null) {
                Text(
                    text = leadingText,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = fg
                )
            }
            if (icon != null) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = fg,
                    modifier = Modifier.size(15.dp)
                )
            }
            Text(
                text = text,
                style = MaterialTheme.typography.labelMedium,
                color = fg,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (badgeText != null) {
                Box(
                    modifier = Modifier
                        .background(
                            color = if (isSelected) Color.White.copy(alpha = 0.25f) else GuitarTheme.raised,
                            shape = RoundedCornerShape(50)
                        )
                        .padding(horizontal = 6.dp, vertical = 1.5.dp)
                ) {
                    Text(
                        text = badgeText,
                        style = MaterialTheme.typography.labelSmall,
                        color = if (isSelected) fg else GuitarTheme.muted
                    )
                }
            }
        }
    }
}

@Composable
fun GuitarPillButton(
    text: String,
    isSelected: Boolean,
    accent: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    minHeight: Dp = 44.dp
) {
    GuitarPillButton(
        text = text,
        onClick = onClick,
        modifier = modifier,
        isSelected = isSelected,
        activeTint = accent,
        icon = icon,
        minHeight = minHeight
    )
}

@Composable
fun CircleIconButton(
    icon: ImageVector,
    contentDescription: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    fill: Color = GuitarTheme.surface,
    foreground: Color? = null,
    size: Dp = 46.dp
) {
    val fg = foreground ?: GuitarTheme.contrastForeground(fill)
    val lip = GuitarTheme.lipColor(fill)
    val reduceMotion = rememberReduceMotionEnabled()
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val lipDepth = 3.dp
    val pressOffset by animateDpAsState(
        targetValue = if (isPressed && !reduceMotion) lipDepth else 0.dp,
        animationSpec = if (reduceMotion) snap() else spring(stiffness = 800f),
        label = "circlePress"
    )

    Box(
        modifier = modifier
            .offset(y = pressOffset)
            .padding(bottom = lipDepth)
            .size(size)
            .drawBehind {
                if (!isPressed) {
                    drawCircle(
                        color = lip,
                        radius = this.size.minDimension / 2f,
                        center = Offset(this.size.width / 2f, this.size.height / 2f + lipDepth.toPx())
                    )
                }
                drawCircle(
                    color = fill,
                    radius = this.size.minDimension / 2f
                )
            }
            .then(
                if (fill == GuitarTheme.surface || fill == GuitarTheme.raised || fill == GuitarTheme.background) {
                    Modifier.border(1.5.dp, GuitarTheme.border, CircleShape)
                } else {
                    Modifier
                }
            )
            .clip(CircleShape)
            .clickable(
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            ),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = icon,
            contentDescription = contentDescription,
            tint = fg,
            modifier = Modifier.size(size * 0.46f)
        )
    }
}

@Composable
fun GuitarBackButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    title: String = "Quay lại"
) {
    GuitarPillButton(
        text = title,
        icon = Icons.AutoMirrored.Rounded.KeyboardArrowLeft,
        onClick = onClick,
        modifier = modifier,
        minHeight = 44.dp,
        contentPadding = PaddingValues(start = 10.dp, end = 14.dp, top = 4.dp, bottom = 4.dp)
    )
}

@Composable
fun GuitarNotice(
    message: String,
    modifier: Modifier = Modifier,
    icon: ImageVector = Icons.Rounded.Info,
    tint: Color = GuitarTheme.teal
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(18.dp)
        )
        Text(
            text = message,
            style = MaterialTheme.typography.bodySmall,
            color = GuitarTheme.ink
        )
    }
}

@Composable
fun GuitarNotice(
    text: String,
    accent: Color,
    modifier: Modifier = Modifier
) {
    GuitarNotice(
        message = text,
        modifier = modifier
            .fillMaxWidth()
            .background(accent.copy(alpha = 0.14f), RoundedCornerShape(12.dp))
            .border(1.dp, accent.copy(alpha = 0.42f), RoundedCornerShape(12.dp))
            .padding(horizontal = 12.dp, vertical = 8.dp),
        tint = accent
    )
}

@Composable
fun StarRow(
    earned: Int,
    max: Int = 3,
    starSize: Dp = 18.dp,
    modifier: Modifier = Modifier
) {
    StarRow(
        filled = earned,
        modifier = modifier,
        total = max,
        size = starSize
    )
}

@Composable
fun StarRow(
    filled: Int,
    modifier: Modifier = Modifier,
    total: Int = 3,
    size: Dp = 18.dp
) {
    Row(
        modifier = modifier.semantics {
            contentDescription = "$filled trên $total sao"
        },
        horizontalArrangement = Arrangement.spacedBy((size.value * 0.16f).coerceAtLeast(2f).dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        for (index in 0 until total) {
            Icon(
                imageVector = Icons.Rounded.Star,
                contentDescription = null,
                tint = if (index < filled) GuitarTheme.starGold else GuitarTheme.lip,
                modifier = Modifier.size(size)
            )
        }
    }
}

@Composable
fun PulsingPlayButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: Dp = 84.dp,
    icon: ImageVector = Icons.Rounded.PlayArrow,
    tint: Color = GuitarTheme.primary,
    contentDescriptionText: String = "Chơi"
) {
    val reduceMotion = rememberReduceMotionEnabled()
    val pulseProgress = remember { Animatable(0f) }

    LaunchedEffect(reduceMotion) {
        if (reduceMotion) {
            pulseProgress.snapTo(0f)
        } else {
            pulseProgress.snapTo(0f)
            pulseProgress.animateTo(
                targetValue = 1f,
                animationSpec = repeatable(
                    iterations = 4,
                    animation = tween(durationMillis = 1500, easing = FastOutSlowInEasing),
                    repeatMode = RepeatMode.Restart
                )
            )
            pulseProgress.snapTo(0f)
        }
    }

    val p = pulseProgress.value
    val pulseScale = 1.0f + 0.34f * p
    val pulseAlpha = if (p <= 0.001f) 0f else 0.42f * (1f - p)

    Box(
        modifier = modifier.size(size * 1.28f),
        contentAlignment = Alignment.Center
    ) {
        if (pulseAlpha > 0.001f) {
            Box(
                modifier = Modifier
                    .size(size)
                    .scale(pulseScale)
                    .border(3.dp, tint.copy(alpha = pulseAlpha), CircleShape)
            )
        }
        CircleIconButton(
            icon = icon,
            contentDescription = contentDescriptionText,
            onClick = onClick,
            fill = tint,
            foreground = GuitarTheme.contrastForeground(tint),
            size = size
        )
    }
}

@Composable
fun PulsingPlayButton(
    onClick: () -> Unit,
    size: Dp,
    color: Color,
    icon: ImageVector,
    modifier: Modifier = Modifier
) {
    PulsingPlayButton(
        onClick = onClick,
        modifier = modifier,
        size = size,
        icon = icon,
        tint = color
    )
}

@Composable
fun TapHint(
    text: String = "Bấm vào đây",
    modifier: Modifier = Modifier
) {
    val reduceMotion = rememberReduceMotionEnabled()
    val dyAnim = remember { Animatable(0f) }

    LaunchedEffect(reduceMotion) {
        if (reduceMotion) {
            dyAnim.snapTo(0f)
        } else {
            dyAnim.snapTo(0f)
            dyAnim.animateTo(
                targetValue = -4f,
                animationSpec = repeatable(
                    iterations = 4,
                    animation = tween(durationMillis = 750, easing = FastOutSlowInEasing),
                    repeatMode = RepeatMode.Reverse
                )
            )
            dyAnim.snapTo(0f)
        }
    }

    Row(
        modifier = modifier
            .offset(y = dyAnim.value.dp)
            .background(GuitarTheme.tangerine, RoundedCornerShape(50))
            .border(1.dp, GuitarTheme.lipColor(GuitarTheme.tangerine), RoundedCornerShape(50))
            .padding(horizontal = 10.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Icon(
            imageVector = Icons.Rounded.TouchApp,
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size(13.dp)
        )
        Text(
            text = text,
            style = MaterialTheme.typography.labelSmall,
            color = Color.White,
            maxLines = 1
        )
    }
}

@Composable
fun FingerLegendRow(modifier: Modifier = Modifier) {
    val items = remember {
        listOf(
            1 to "1 Trỏ",
            2 to "2 Giữa",
            3 to "3 Áp",
            4 to "4 Út"
        )
    }
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        items.forEach { (finger, label) ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(9.dp)
                        .background(GuitarTheme.fingerColor(finger), CircleShape)
                )
                Text(
                    text = label,
                    style = MaterialTheme.typography.labelSmall,
                    color = GuitarTheme.muted
                )
            }
        }
    }
}

@Composable
fun StreakFlameComposable(
    size: Dp,
    isLit: Boolean,
    modifier: Modifier = Modifier
) {
    val reduceMotion = rememberReduceMotionEnabled()
    val phaseAnim = remember { Animatable(0f) }

    // Settle continuous 60fps flame sway after a 1.8s ignition window (0 GPU churn when unlit or settled)
    LaunchedEffect(isLit, reduceMotion) {
        phaseAnim.snapTo(0f)
        if (isLit && !reduceMotion) {
            phaseAnim.animateTo(
                targetValue = (2.0 * PI).toFloat(),
                animationSpec = tween(durationMillis = 1800, easing = LinearEasing)
            )
            phaseAnim.snapTo(0f)
        }
    }

    val phase = if (isLit) phaseAnim.value else 0f

    Canvas(
        modifier = modifier
            .size(size)
            .semantics {
                contentDescription = if (isLit) "Ngọn lửa đang cháy" else "Ngọn lửa chưa thắp"
            }
    ) {
        val w = this.size.width
        val h = this.size.height
        if (isLit) {
            drawLitFlame(w = w, h = h, phase = phase)
        } else {
            drawUnlitFlame(w = w, h = h)
        }
    }
}

@Composable
fun StreakFlameComposable(
    streakDays: Int,
    isActiveToday: Boolean,
    size: Dp,
    modifier: Modifier = Modifier
) {
    StreakFlameComposable(
        size = size,
        isLit = isActiveToday || streakDays > 0,
        modifier = modifier
    )
}

private fun DrawScope.drawLitFlame(w: Float, h: Float, phase: Float) {
    val swayOuter = sin(phase) * w * 0.045f
    val swayMid = cos(phase * 1.3f) * w * 0.035f
    val baseBottom = h * 0.92f
    val outerH = h * 0.78f
    val outerW = w * 0.66f

    if (w >= 32f) {
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(
                    Color(0x55FF731A),
                    Color.Transparent
                ),
                center = Offset(w * 0.5f, h * 0.60f),
                radius = w * 0.48f
            ),
            radius = w * 0.48f,
            center = Offset(w * 0.5f, h * 0.60f)
        )
    }

    val outerPath = buildTeardropPath(
        left = (w - outerW) / 2f,
        top = baseBottom - outerH,
        width = outerW,
        height = outerH,
        tipOffsetX = swayOuter,
        fullness = 0.54f
    )
    drawPath(
        path = outerPath,
        brush = Brush.verticalGradient(
            colors = listOf(Color(0xFFFF8F10), Color(0xFFFF3D1F)),
            startY = baseBottom - outerH,
            endY = baseBottom
        )
    )

    val midH = outerH * 0.67f
    val midW = outerW * 0.68f
    val midPath = buildTeardropPath(
        left = (w - midW) / 2f + swayOuter * 0.15f,
        top = baseBottom - midH - h * 0.03f,
        width = midW,
        height = midH,
        tipOffsetX = swayMid,
        fullness = 0.52f
    )
    drawPath(
        path = midPath,
        brush = Brush.verticalGradient(
            colors = listOf(Color(0xFFFFE633), Color(0xFFFF9E0D)),
            startY = baseBottom - midH,
            endY = baseBottom
        )
    )

    val coreH = outerH * 0.38f
    val coreW = outerW * 0.38f
    val corePath = buildTeardropPath(
        left = (w - coreW) / 2f,
        top = baseBottom - coreH - h * 0.05f,
        width = coreW,
        height = coreH,
        tipOffsetX = 0f,
        fullness = 0.50f
    )
    drawPath(
        path = corePath,
        brush = Brush.verticalGradient(
            colors = listOf(Color.White, Color(0xFFFFF094)),
            startY = baseBottom - coreH,
            endY = baseBottom
        )
    )
}

private fun DrawScope.drawUnlitFlame(w: Float, h: Float) {
    val baseBottom = h * 0.90f
    val outerH = h * 0.68f
    val outerW = w * 0.60f
    val path = buildTeardropPath(
        left = (w - outerW) / 2f,
        top = baseBottom - outerH,
        width = outerW,
        height = outerH,
        tipOffsetX = 0f,
        fullness = 0.52f
    )
    drawPath(path = path, color = GuitarTheme.muted.copy(alpha = 0.14f))
    drawPath(
        path = path,
        color = GuitarTheme.muted.copy(alpha = 0.68f),
        style = Stroke(
            width = (w * 0.06f).coerceAtLeast(1.5f),
            cap = StrokeCap.Round,
            join = StrokeJoin.Round
        )
    )
}

private fun buildTeardropPath(
    left: Float,
    top: Float,
    width: Float,
    height: Float,
    tipOffsetX: Float,
    fullness: Float
): Path {
    val midX = left + width * 0.5f
    val right = left + width
    val bottom = top + height
    val tipX = midX + tipOffsetX
    val waistY = top + height * 0.56f
    val bellyY = bottom - height * 0.06f

    return Path().apply {
        moveTo(tipX, top)
        cubicTo(
            midX + width * 0.16f + tipOffsetX * 0.4f,
            top + height * 0.24f,
            right,
            waistY - height * 0.14f,
            right,
            top + height * fullness
        )
        cubicTo(
            right,
            bellyY,
            midX + width * 0.24f,
            bottom,
            midX,
            bottom
        )
        cubicTo(
            midX - width * 0.24f,
            bottom,
            left,
            bellyY,
            left,
            top + height * fullness
        )
        cubicTo(
            left,
            waistY - height * 0.14f,
            midX - width * 0.16f + tipOffsetX * 0.4f,
            top + height * 0.24f,
            tipX,
            top
        )
        close()
    }
}

@Composable
fun SimpleSegmentedToggle(
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    activeTint: Color = GuitarTheme.primary
) {
    Row(
        modifier = modifier
            .background(GuitarTheme.raised, RoundedCornerShape(50))
            .border(1.2.dp, GuitarTheme.border, RoundedCornerShape(50))
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        options.forEachIndexed { idx, label ->
            val selected = idx == selectedIndex
            Box(
                modifier = Modifier
                    .defaultMinSize(minHeight = 38.dp)
                    .clip(RoundedCornerShape(50))
                    .background(
                        color = if (selected) activeTint else Color.Transparent,
                        shape = RoundedCornerShape(50)
                    )
                    .clickable { onSelect(idx) }
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = label,
                    style = MaterialTheme.typography.labelMedium,
                    color = if (selected) GuitarTheme.contrastForeground(activeTint) else GuitarTheme.ink
                )
            }
        }
    }
}

@Composable
fun <T> SimpleSegmentedToggle(
    options: List<T>,
    selected: T,
    labelFor: (T) -> String,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    activeTint: Color = GuitarTheme.primary
) {
    val selectedIdx = options.indexOf(selected).coerceAtLeast(0)
    SimpleSegmentedToggle(
        options = options.map(labelFor),
        selectedIndex = selectedIdx,
        onSelect = { idx -> options.getOrNull(idx)?.let(onSelect) },
        modifier = modifier,
        activeTint = activeTint
    )
}
