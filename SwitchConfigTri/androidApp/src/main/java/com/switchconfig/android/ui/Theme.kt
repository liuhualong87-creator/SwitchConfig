package com.switchconfig.android.ui

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object AppColors {
    val Bg = Color(0xFF08101D)
    val BgDeep = Color(0xFF050B14)
    val Card = Color(0xFF101B2D)
    val CardAlt = Color(0xFF0C1626)
    val Border = Color(0xFF1D2E45)
    val BorderStrong = Color(0xFF2A425F)
    val Text = Color(0xFFE8F1FB)
    val TextSub = Color(0xFF93A7BF)
    val TextFaint = Color(0xFF5F7691)
    val Accent = Color(0xFF2DD4BF)
    val AccentDeep = Color(0xFF0F766E)
    val AccentInk = Color(0xFF04231F)
    val OkSoft = Color(0xFF0F2A28)
    val PurpleBg = Color(0xFF231B3A)
    val TerminalText = Color(0xFFBFE3DC)
    val Cyan = Color(0xFF38BDF8)
    val Blue = Color(0xFF60A5FA)
    val Warn = Color(0xFFFBBF24)
    val Danger = Color(0xFFF87171)
    val Ok = Color(0xFF34D399)
    val Purple = Color(0xFFA78BFA)
    val TerminalBg = Color(0xFF04090F)
    val OkBg = Color(0xFF12352E)
    val WarnBg = Color(0xFF3A2E12)
    val DangerBg = Color(0xFF3B1B1D)
    val InfoBg = Color(0xFF122A3A)
}

private val SwitchColors = darkColorScheme(
    primary = AppColors.Accent,
    onPrimary = Color(0xFF04231F),
    primaryContainer = AppColors.AccentDeep,
    onPrimaryContainer = AppColors.Text,
    secondary = AppColors.Cyan,
    onSecondary = Color(0xFF04231F),
    tertiary = AppColors.Warn,
    onTertiary = Color(0xFF2A2410),
    background = AppColors.Bg,
    onBackground = AppColors.Text,
    surface = AppColors.Card,
    onSurface = AppColors.Text,
    surfaceVariant = AppColors.CardAlt,
    onSurfaceVariant = AppColors.TextSub,
    outline = AppColors.Border,
    outlineVariant = AppColors.BorderStrong,
    error = AppColors.Danger,
    onError = Color(0xFF2A1414)
)

private val SwitchTypography = Typography(
    displaySmall = Typography().displaySmall.copy(fontFamily = FontFamily.SansSerif),
    headlineMedium = Typography().headlineMedium.copy(fontFamily = FontFamily.SansSerif),
    titleLarge = Typography().titleLarge.copy(fontFamily = FontFamily.SansSerif, fontSize = 22.sp),
    titleMedium = Typography().titleMedium.copy(fontFamily = FontFamily.SansSerif),
    bodyLarge = Typography().bodyLarge.copy(fontFamily = FontFamily.SansSerif),
    bodyMedium = Typography().bodyMedium.copy(fontFamily = FontFamily.SansSerif),
    bodySmall = Typography().bodySmall.copy(fontFamily = FontFamily.SansSerif),
    labelLarge = Typography().labelLarge.copy(fontFamily = FontFamily.SansSerif)
)

private val SwitchShapes = Shapes(
    extraSmall = RoundedCornerShape(6.dp),
    small = RoundedCornerShape(9.dp),
    medium = RoundedCornerShape(12.dp),
    large = RoundedCornerShape(18.dp),
    extraLarge = RoundedCornerShape(24.dp)
)

@Composable
fun SwitchConfigTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = SwitchColors,
        typography = SwitchTypography,
        shapes = SwitchShapes,
        content = content
    )
}
