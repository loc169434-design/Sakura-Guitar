package com.loctandev.sakuraguitar.ui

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
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.PlayArrow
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
import androidx.compose.ui.draw.shadow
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
    // Crisp US Daylight Minimalist Surfaces (Apple / Fender Play / Linear / Duolingo Clean)
    val background = Color(0xFFF6F7F9)
    val surface = Color(0xFFFFFFFF)
    val surfaceMuted = Color(0xFFF1F3F6)
    val surfaceSubtle = Color(0xFFF8FAFC)
    val raised = Color(0xFFF1F3F6)
    val border = Color(0xFFE5E7EB)
    val borderSubtle = Color(0xFFE2E8F0)
    val lip = Color(0xFFD1D5DB)

    // High-Contrast US Charcoal-Slate Ink & Monochrome Filter Tokens
    val ink = Color(0xFF111827)
    val inkSecondary = Color(0xFF64748B)
    val muted = Color(0xFF64748B)
    val slateActive = Color(0xFF0F172A)
    val slateInactiveFg = Color(0xFF475569)
    val inkMuted: Color get() = muted
    val surfaceRaised: Color get() = raised
    val borderStrong: Color get() = lip

    // Disciplined US Functional Accents:
    // Emerald Green strictly for Primary CTAs & Active Tab/Progress; Amber for Streak/Stars; Rose for Hearts
    val tactileGreen = Color(0xFF22C55E)
    val primary = Color(0xFF16A34A)
    val primaryDeep = Color(0xFF15803D)
    val primaryLip: Color get() = primaryDeep
    val mint = Color(0xFF16A34A)
    val mintSoft = Color(0xFFECFDF5)
    val onMint = Color.White
    val action = primary

    val sky = Color(0xFF0284C7)
    val skyBright = Color(0xFF38BDF8)
    val teal = Color(0xFF0D9488)
    val oceanBlue = Color(0xFF0284C7)
    val gold = Color(0xFFF59E0B)
    val amberDeep = Color(0xFFB45309)
    val brownAmber = Color(0xFF92400E)
    val starGold = Color(0xFFF59E0B)
    val tangerine = Color(0xFFF59E0B)
    val warning = Color(0xFFEA580C)
    val pink = Color(0xFFF43F5E)
    val coralRose = Color(0xFFE11D48)
    val lavender = Color(0xFF475569)

    // Handcrafted Guitar Wood, Clean Studio Paper & Meadow Stage Tokens
    val rosewood = Color(0xFF3B2418)
    val rosewoodDeep = Color(0xFF241611)
    val mapleEdge = Color(0xFFD8B480)
    val ivoryPaper = Color(0xFFFAFAFC)
    val parchmentLight = Color(0xFFF8FAFC)
    val parchmentDark = Color(0xFFF1F5F9)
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
        colors = listOf(Color(0xFFF0FDF4), Color(0xFFF8FAFC))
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
            slateActive, ink -> Color(0xFF020617)
            teal -> Color(0xFF0F766E)
            sky, skyBright, oceanBlue -> Color(0xFF0369A1)
            gold, starGold, tangerine, warning -> Color(0xFFB45309)
            pink, coralRose -> Color(0xFFBE123C)
            lavender -> Color(0xFF334155)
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
    radius: Dp = 18.dp,
    fill: Color = GuitarTheme.surface,
    borderColor: Color = GuitarTheme.border,
    @Suppress("UNUSED_PARAMETER") lipColor: Color = GuitarTheme.lip,
    @Suppress("UNUSED_PARAMETER") lipHeight: Dp = 0.dp,
    borderWidth: Dp = 1.dp
): Modifier {
    val shape = RoundedCornerShape(radius)
    return this
        .shadow(
            elevation = 2.dp,
            shape = shape,
            ambientColor = Color(0x140F172A),
            spotColor = Color(0x1A0F172A)
        )
        .background(fill, shape)
        .border(borderWidth, borderColor, shape)
        .clip(shape)
        .padding(padding)
}

@Composable
fun GuitarCard(
    modifier: Modifier = Modifier,
    padding: Dp = 14.dp,
    radius: Dp = 18.dp,
    fill: Color = GuitarTheme.surface,
    borderColor: Color = GuitarTheme.border,
    @Suppress("UNUSED_PARAMETER") lipColor: Color = GuitarTheme.lip,
    @Suppress("UNUSED_PARAMETER") lipHeight: Dp = 0.dp,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val shape = RoundedCornerShape(radius)
    val strokeWidth = if (borderColor != GuitarTheme.border) 1.5.dp else 1.dp
    val effectiveFill = if (onClick != null && isPressed && fill == GuitarTheme.surface) {
        GuitarTheme.surfaceSubtle
    } else {
        fill
    }

    Column(
        modifier = modifier
            .shadow(
                elevation = if (onClick != null && isPressed) 1.dp else 2.dp,
                shape = shape,
                ambientColor = Color(0x140F172A),
                spotColor = Color(0x1A0F172A)
            )
            .background(effectiveFill, shape)
            .border(strokeWidth, borderColor, shape)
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
    sakuraIcon: SakuraIconName? = null,
    tint: Color = GuitarTheme.ink,
    trailing: @Composable RowScope.() -> Unit = {}
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp)
    ) {
        if (sakuraIcon != null) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .background(GuitarTheme.surfaceMuted, RoundedCornerShape(8.dp))
                    .border(1.dp, GuitarTheme.border, RoundedCornerShape(8.dp)),
                contentAlignment = Alignment.Center
            ) {
                SakuraIcon(
                    name = sakuraIcon,
                    size = 15.dp,
                    tint = GuitarTheme.ink
                )
            }
        } else if (icon != null) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .background(GuitarTheme.surfaceMuted, RoundedCornerShape(8.dp))
                    .border(1.dp, GuitarTheme.border, RoundedCornerShape(8.dp)),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = tint,
                    modifier = Modifier.size(15.dp)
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
    sakuraIcon: SakuraIconName? = null,
    trailingSakuraIcon: SakuraIconName? = null,
    minHeight: Dp = 48.dp,
    radius: Dp = 14.dp,
    isEnabled: Boolean = true
) {
    val baseFill = fill ?: if (isPrimary) GuitarTheme.primary else GuitarTheme.surface
    val effectiveFill = if (isEnabled) baseFill else GuitarTheme.surfaceMuted
    val baseLip = lip ?: GuitarTheme.lipColor(baseFill)
    val effectiveLip = if (isEnabled) baseLip else GuitarTheme.border
    val labelColor = if (!isEnabled) {
        GuitarTheme.muted
    } else {
        foreground ?: if (isPrimary) GuitarTheme.contrastForeground(baseFill) else GuitarTheme.ink
    }

    val reduceMotion = rememberReduceMotionEnabled()
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val shape = RoundedCornerShape(radius)

    if (isPrimary) {
        // Tactile 3D depth reserved EXCLUSIVELY for primary CTA buttons
        val lipDepth = 3.5.dp
        val pressOffset by animateDpAsState(
            targetValue = if (isPressed && isEnabled && !reduceMotion) lipDepth else 0.dp,
            animationSpec = if (reduceMotion) snap() else spring(stiffness = 800f),
            label = "btnOffset"
        )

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
                    width = 1.dp,
                    color = effectiveLip.copy(alpha = 0.45f),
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
            ButtonInnerContent(
                text = text,
                labelColor = labelColor,
                icon = icon,
                trailingIcon = trailingIcon,
                sakuraIcon = sakuraIcon,
                trailingSakuraIcon = trailingSakuraIcon
            )
        }
    } else {
        // Crisp US Hairline Secondary Button (no chunky cartoon bottom lip)
        val secondaryFill = if (isPressed && isEnabled && fill == null) {
            GuitarTheme.surfaceMuted
        } else {
            effectiveFill
        }
        Box(
            modifier = modifier
                .defaultMinSize(minHeight = minHeight)
                .shadow(
                    elevation = 1.dp,
                    shape = shape,
                    ambientColor = Color(0x100F172A),
                    spotColor = Color(0x160F172A)
                )
                .background(secondaryFill, shape)
                .border(1.dp, GuitarTheme.border, shape)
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
            ButtonInnerContent(
                text = text,
                labelColor = labelColor,
                icon = icon,
                trailingIcon = trailingIcon,
                sakuraIcon = sakuraIcon,
                trailingSakuraIcon = trailingSakuraIcon
            )
        }
    }
}

@Composable
private fun ButtonInnerContent(
    text: String,
    labelColor: Color,
    icon: ImageVector?,
    trailingIcon: ImageVector?,
    sakuraIcon: SakuraIconName?,
    trailingSakuraIcon: SakuraIconName?
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        if (sakuraIcon != null) {
            SakuraIcon(
                name = sakuraIcon,
                size = 16.dp,
                tint = labelColor
            )
        } else if (icon != null) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = labelColor,
                modifier = Modifier.size(17.dp)
            )
        }
        Text(
            text = text,
            style = MaterialTheme.typography.titleSmall,
            color = labelColor,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        if (trailingSakuraIcon != null) {
            SakuraIcon(
                name = trailingSakuraIcon,
                size = 15.dp,
                tint = labelColor
            )
        } else if (trailingIcon != null) {
            Icon(
                imageVector = trailingIcon,
                contentDescription = null,
                tint = labelColor,
                modifier = Modifier.size(17.dp)
            )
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
    sakuraIcon: SakuraIconName? = null,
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
        sakuraIcon = sakuraIcon,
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
    activeTint: Color = GuitarTheme.slateActive,
    leadingText: String? = null,
    icon: ImageVector? = null,
    sakuraIcon: SakuraIconName? = null,
    badgeText: String? = null,
    minHeight: Dp = 38.dp,
    contentPadding: PaddingValues = PaddingValues(horizontal = 13.dp, vertical = 6.dp)
) {
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val fill = when {
        isSelected -> activeTint
        isPressed -> GuitarTheme.surfaceMuted
        else -> GuitarTheme.surface
    }
    val fg = if (isSelected) {
        GuitarTheme.contrastForeground(activeTint)
    } else {
        GuitarTheme.slateInactiveFg
    }
    val borderCol = if (isSelected) {
        activeTint
    } else {
        GuitarTheme.border
    }
    val shape = RoundedCornerShape(50)

    Box(
        modifier = modifier
            .defaultMinSize(minHeight = minHeight)
            .shadow(
                elevation = if (isSelected) 1.5.dp else 0.5.dp,
                shape = shape,
                ambientColor = Color(0x120F172A),
                spotColor = Color(0x180F172A)
            )
            .background(fill, shape)
            .border(1.dp, borderCol, shape)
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
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = fg
                )
            }
            if (sakuraIcon != null) {
                SakuraIcon(
                    name = sakuraIcon,
                    size = 15.dp,
                    tint = fg
                )
            } else if (icon != null) {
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
                            color = if (isSelected) Color.White.copy(alpha = 0.22f) else GuitarTheme.surfaceMuted,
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
    sakuraIcon: SakuraIconName? = null,
    minHeight: Dp = 44.dp
) {
    GuitarPillButton(
        text = text,
        onClick = onClick,
        modifier = modifier,
        isSelected = isSelected,
        activeTint = accent,
        icon = icon,
        sakuraIcon = sakuraIcon,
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
    size: Dp = 44.dp
) {
    val fg = foreground ?: GuitarTheme.contrastForeground(fill)
    val needsHairline = fill == GuitarTheme.surface || fill == GuitarTheme.raised || fill == GuitarTheme.background
    Box(
        modifier = modifier
            .size(size)
            .shadow(
                elevation = 1.5.dp,
                shape = CircleShape,
                ambientColor = Color(0x140F172A),
                spotColor = Color(0x1A0F172A)
            )
            .background(fill, CircleShape)
            .then(
                if (needsHairline) {
                    Modifier.border(1.dp, GuitarTheme.border, CircleShape)
                } else {
                    Modifier
                }
            )
            .clip(CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = icon,
            contentDescription = contentDescription,
            tint = fg,
            modifier = Modifier.size(size * 0.44f)
        )
    }
}

@Composable
fun CircleIconButton(
    sakuraIcon: SakuraIconName,
    contentDescription: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    fill: Color = GuitarTheme.surface,
    foreground: Color? = null,
    size: Dp = 44.dp
) {
    val fg = foreground ?: GuitarTheme.contrastForeground(fill)
    val needsHairline = fill == GuitarTheme.surface || fill == GuitarTheme.raised || fill == GuitarTheme.background
    Box(
        modifier = modifier
            .size(size)
            .shadow(
                elevation = 1.5.dp,
                shape = CircleShape,
                ambientColor = Color(0x140F172A),
                spotColor = Color(0x1A0F172A)
            )
            .background(fill, CircleShape)
            .then(
                if (needsHairline) {
                    Modifier.border(1.dp, GuitarTheme.border, CircleShape)
                } else {
                    Modifier
                }
            )
            .clip(CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        SakuraIcon(
            name = sakuraIcon,
            contentDescription = contentDescription,
            tint = fg,
            size = size * 0.42f
        )
    }
}

@Composable
fun GuitarBackButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    title: String = localized("Quay lại", "Back")
) {
    GuitarPillButton(
        text = title,
        sakuraIcon = SakuraIconName.Back,
        onClick = onClick,
        modifier = modifier,
        minHeight = 44.dp,
        contentPadding = PaddingValues(start = 11.dp, end = 14.dp, top = 4.dp, bottom = 4.dp)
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
            contentDescription = localized("$filled trên $total sao", "$filled of $total stars")
        },
        horizontalArrangement = Arrangement.spacedBy((size.value * 0.18f).coerceAtLeast(2f).dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        for (index in 0 until total) {
            val isEarned = index < filled
            SakuraIcon(
                name = if (isEarned) SakuraIconName.StarFilled else SakuraIconName.Star,
                size = size,
                tint = if (isEarned) GuitarTheme.gold else Color(0xFFD1D5DB)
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
    contentDescriptionText: String = localized("Chơi", "Play")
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
    text: String = localized("Bắt đầu", "Start"),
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
            .shadow(3.dp, RoundedCornerShape(50))
            .background(GuitarTheme.slateActive, RoundedCornerShape(50))
            .padding(horizontal = 10.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        SakuraIcon(
            name = SakuraIconName.Play,
            size = 12.dp,
            tint = Color.White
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
            1 to localized("1 Trỏ", "1 Index"),
            2 to localized("2 Giữa", "2 Middle"),
            3 to localized("3 Áp", "3 Ring"),
            4 to localized("4 Út", "4 Little")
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
                contentDescription = if (isLit) localized("Ngọn lửa đang cháy", "Streak active") else localized("Ngọn lửa chưa thắp", "No active streak")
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
    icons: List<SakuraIconName?>? = null,
    @Suppress("UNUSED_PARAMETER") activeTint: Color = GuitarTheme.surface
) {
    val trackShape = RoundedCornerShape(50)
    Row(
        modifier = modifier
            .background(GuitarTheme.surfaceMuted, trackShape)
            .border(1.dp, GuitarTheme.border, trackShape)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        options.forEachIndexed { idx, label ->
            val selected = idx == selectedIndex
            val thumbShape = RoundedCornerShape(50)
            val optionIcon = icons?.getOrNull(idx)
            val fgColor = if (selected) GuitarTheme.ink else GuitarTheme.inkSecondary
            Box(
                modifier = Modifier
                    .defaultMinSize(minHeight = 38.dp)
                    .then(
                        if (selected) {
                            Modifier
                                .shadow(
                                    elevation = 2.dp,
                                    shape = thumbShape,
                                    ambientColor = Color(0x160F172A),
                                    spotColor = Color(0x220F172A)
                                )
                                .background(GuitarTheme.surface, thumbShape)
                                .border(1.dp, GuitarTheme.borderSubtle, thumbShape)
                        } else {
                            Modifier
                        }
                    )
                    .clip(thumbShape)
                    .clickable { onSelect(idx) }
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                contentAlignment = Alignment.Center
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    if (optionIcon != null) {
                        SakuraIcon(
                            name = optionIcon,
                            size = 15.dp,
                            tint = fgColor
                        )
                    }
                    Text(
                        text = label,
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold,
                        color = fgColor,
                        maxLines = 1
                    )
                }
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
    iconFor: ((T) -> SakuraIconName?)? = null,
    activeTint: Color = GuitarTheme.surface
) {
    val selectedIdx = options.indexOf(selected).coerceAtLeast(0)
    SimpleSegmentedToggle(
        options = options.map(labelFor),
        selectedIndex = selectedIdx,
        onSelect = { idx -> options.getOrNull(idx)?.let(onSelect) },
        modifier = modifier,
        icons = iconFor?.let { fn -> options.map(fn) },
        activeTint = activeTint
    )
}
