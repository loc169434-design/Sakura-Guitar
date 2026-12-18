package com.loctandev.sakuraguitar.ui

import java.util.Locale

/** For domain feedback and formatted labels outside a composable resource context. */
fun localized(vi: String, en: String): String =
    if (Locale.getDefault().language == "vi") vi else en
