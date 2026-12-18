package com.loctandev.sakuraguitar

import android.os.Bundle
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import com.loctandev.sakuraguitar.ui.StudioSplash
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.ui.Modifier
import com.loctandev.sakuraguitar.di.SakuraGuitarContainer
import com.loctandev.sakuraguitar.feature.navigation.SakuraGuitarAppRoot
import com.loctandev.sakuraguitar.ui.GuitarTheme
import com.loctandev.sakuraguitar.ui.SakuraGuitarTheme

class MainActivity : ComponentActivity() {

    private val container: SakuraGuitarContainer by lazy {
        getOrCreateContainer(this)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(
                WARM_DAYLIGHT_BAR_COLOR,
                WARM_DAYLIGHT_BAR_COLOR
            ),
            navigationBarStyle = SystemBarStyle.light(
                WARM_DAYLIGHT_BAR_COLOR,
                WARM_DAYLIGHT_BAR_COLOR
            )
        )
        super.onCreate(savedInstanceState)
        // Keep non-Compose course labels and TTS in sync with Android app language.
        resources.configuration.locales[0]?.let { java.util.Locale.setDefault(it) }

        val initialTabHint = intent?.getStringExtra(EXTRA_START_TAB)
        val initialRouteHint = intent?.getStringExtra(EXTRA_OPEN_ROUTE)
        val initialFilterHint = intent?.getStringExtra(EXTRA_LIBRARY_FILTER)
        val skipDailyOverlay = intent?.getBooleanExtra(EXTRA_SKIP_STREAK_OVERLAY, false) ?: false
        val initialCapoOverride = intent?.getIntExtra(EXTRA_INITIAL_CAPO, -1)?.takeIf { it >= 0 }
        val forceDemoAutoPlay = intent?.getBooleanExtra(EXTRA_DEMO_AUTOPLAY, false) ?: false

        setContent {
            SakuraGuitarTheme {
                Surface(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(GuitarTheme.background),
                    color = GuitarTheme.background
                ) {
                    var opening by rememberSaveable { mutableStateOf(savedInstanceState == null && !skipDailyOverlay && initialRouteHint == null) }
                    if (opening) StudioSplash { opening = false }
                    else SakuraGuitarAppRoot(
                        container = container,
                        initialTabHint = initialTabHint,
                        initialRouteHint = initialRouteHint,
                        initialLibraryFilterHint = initialFilterHint,
                        skipDailyStreakOverlay = skipDailyOverlay,
                        initialCapoOverride = initialCapoOverride,
                        forceDemoAutoPlay = forceDemoAutoPlay
                    )
                }
            }
        }
    }

    override fun onPause() {
        super.onPause()
        if (!isChangingConfigurations) {
            container.audioEngine.stop()
        }
    }

    companion object {
        private const val WARM_DAYLIGHT_BAR_COLOR: Int = 0xFFF6F7F9.toInt()
        const val EXTRA_START_TAB = "start_tab"
        const val EXTRA_OPEN_ROUTE = "open_route"
        const val EXTRA_LIBRARY_FILTER = "library_filter"
        const val EXTRA_SKIP_STREAK_OVERLAY = "skip_streak_overlay"
        const val EXTRA_INITIAL_CAPO = "initial_capo"
        const val EXTRA_DEMO_AUTOPLAY = "demo_autoplay"
        const val EXTRA_DEBUG_TUTOR_DEMO = "debug_tutor_demo"

        @Volatile
        private var sharedContainer: SakuraGuitarContainer? = null

        fun getOrCreateContainer(activity: ComponentActivity): SakuraGuitarContainer {
            return sharedContainer ?: synchronized(this) {
                sharedContainer ?: SakuraGuitarContainer(activity.applicationContext).also {
                    sharedContainer = it
                }
            }
        }
    }
}
