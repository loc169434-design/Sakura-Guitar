package com.locnguyen.sakuraguitar.ui

import android.animation.ValueAnimator
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.delay
import kotlin.math.*

/** Fire Blossom. Every petal follows the same arc on every frame. */
@Composable
fun StudioSplash(onFinish: () -> Unit) {
    val motion = remember { ValueAnimator.areAnimatorsEnabled() }
    val time = remember { Animatable(if (motion) 0f else 3.2f) }
    LaunchedEffect(Unit) {
        if (motion) time.animateTo(4.4f, tween(3600, easing = LinearEasing)) else delay(650)
        onFinish()
    }
    Box(Modifier.fillMaxSize().clickable(onClickLabel = localized("Bỏ qua", "Skip"), onClick = onFinish)) {
        Canvas(Modifier.fillMaxSize()) {
            val t = time.value
            val unit = size.minDimension
            val source = Offset(center.x, size.height * .415f)
            drawRect(Brush.verticalGradient(listOf(Color(0xFF0B081F), Color(0xFF281447), Color(0xFF8B386C))))
            repeat(94) { i ->
                drawCircle(Color.White.copy(alpha = .32f + .23f * sin(t * 2 + i)),
                    unit * (1 + i % 3) / 1400, Offset(size.width * ((i * .618034f) % 1), size.height * ((i * .754878f) % 1)))
            }
            val k = ((t - 1.35f) / 2.8f).coerceIn(0f, 1f)
            val burst = 1f - (1f - k).pow(4)
            val sun = source + Offset(.28f * unit, -size.height * .52f) * (1 - t / 1.35f).coerceAtLeast(0f)
            val amber = Color(0xFFFFDFAD)
            val pink = Color(0xFFFF8FAC)
            drawCircle(Brush.radialGradient(listOf(pink.copy(.65f), Color.Transparent), sun, unit * (.11f + .39f * burst)),
                unit * (.11f + .39f * burst), sun)
            if (t < 1.35f) {
                val tail = sun + Offset(.16f * unit, -size.height * .298f)
                drawLine(Brush.linearGradient(listOf(amber, Color.Transparent), sun, tail), sun, tail, unit * .014f, StrokeCap.Round)
                drawCircle(amber, .015f * unit, sun)
            } else {
                repeat(94) { i ->
                    val angle = i * 2.39996f
                    val reach = unit * (.09f + (i * 47 % 101) * .0048f) * burst
                    val p = source + Offset(cos(angle) * reach + k * k * unit * .12f, sin(angle) * reach * .78f + k * k * unit * .18f)
                    val r = unit * (.003f + (i % 8) * .0013f) * (1f - k * .68f)
                    rotate(i * 31f + k * 225, p) {
                        drawOval(if (i % 3 == 0) amber else pink.copy(.8f), p - Offset(r, r * .5f), Size(2*r, r))
                    }
                }
                val radius = unit * .095f * burst
                repeat(5) { i ->
                    rotate(i * 72f + k * 24, source) {
                        val petal = Path().apply {
                            moveTo(source.x, source.y)
                            relativeCubicTo(-radius, -radius * .64f, -radius * .38f, -radius * 1.45f, 0f, -radius)
                            relativeCubicTo(radius * .38f, -radius * .45f, radius, radius * .36f, 0f, radius)
                            close()
                        }
                        drawPath(petal, Brush.verticalGradient(listOf(Color(0xFFFFDBE8), pink), source.y-radius*1.2f, source.y))
                    }
                }
                drawCircle(amber, .016f * unit, source)
            }
        }
        Column(Modifier.align(Alignment.Center).fillMaxHeight(.92f).graphicsLayer {
            alpha = ((time.value - 1.9f) / .85f).coerceIn(0f, 1f)
            translationY = size.height * (.22f + (1f-alpha)*.036f)
        }, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Text("Fire Blossom", style = TextStyle(fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic,
                fontSize = 42.sp, brush = Brush.verticalGradient(listOf(Color(0xFFFFDFA9), Color(0xFFFF9CC5)))))
            Text("STUDIO", color = Color.White.copy(.8f), fontSize = 13.sp, letterSpacing = 6.sp, fontFamily = FontFamily.Serif)
        }
    }
}
