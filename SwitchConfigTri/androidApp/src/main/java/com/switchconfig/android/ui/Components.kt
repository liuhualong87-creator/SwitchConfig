package com.switchconfig.android.ui

import android.content.Context
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.switchconfig.android.Strings
import com.switchconfig.android.TaskState
import com.switchconfig.core.CheckItem

enum class PillTone { Ok, Warn, Danger, Info, Muted }

enum class ButtonTone { Accent, Primary, Ghost, Danger, Warn }

fun showToast(context: Context, message: String) {
    Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
}

fun shortTime(iso: String): String {
    return if (iso.length >= 16) iso.substring(0, 16).replace('T', ' ') else iso
}

private fun pillBg(tone: PillTone): Color = when (tone) {
    PillTone.Ok -> AppColors.OkBg
    PillTone.Warn -> AppColors.WarnBg
    PillTone.Danger -> AppColors.DangerBg
    PillTone.Info -> AppColors.InfoBg
    PillTone.Muted -> AppColors.CardAlt
}

private fun pillFg(tone: PillTone): Color = when (tone) {
    PillTone.Ok -> AppColors.Ok
    PillTone.Warn -> AppColors.Warn
    PillTone.Danger -> AppColors.Danger
    PillTone.Info -> AppColors.Cyan
    PillTone.Muted -> AppColors.TextFaint
}

@Composable
fun StatusPill(text: String, tone: PillTone, modifier: Modifier = Modifier) {
    Text(
        text = text,
        fontSize = 10.sp,
        color = pillFg(tone),
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier
            .clip(RoundedCornerShape(999.dp))
            .background(pillBg(tone))
            .border(1.dp, pillFg(tone).copy(alpha = 0.35f), RoundedCornerShape(999.dp))
            .padding(horizontal = 8.dp, vertical = 3.dp)
    )
}

@Composable
fun ScreenHeader(
    str: Strings,
    title: String,
    subtitle: String,
    connected: Boolean? = null,
    onBack: (() -> Unit)? = null
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (onBack != null) {
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(AppColors.Card)
                    .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                    .clickable(onClick = onBack),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "‹",
                    fontSize = 24.sp,
                    color = AppColors.Text,
                    modifier = Modifier.padding(bottom = 3.dp)
                )
            }
            Spacer(Modifier.width(10.dp))
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                fontSize = 21.sp,
                fontWeight = FontWeight.Bold,
                color = AppColors.Text,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (subtitle.isNotEmpty()) {
                Spacer(Modifier.height(2.dp))
                Text(
                    text = subtitle,
                    fontSize = 10.sp,
                    color = AppColors.TextFaint,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
        if (connected != null) {
            Spacer(Modifier.width(10.dp))
            StatusPill(
                text = if (connected) str.t("common.connected") else str.t("common.disconnected"),
                tone = if (connected) PillTone.Ok else PillTone.Muted
            )
        }
    }
}

@Composable
fun ActionButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    tone: ButtonTone = ButtonTone.Primary,
    enabled: Boolean = true,
    compact: Boolean = false
) {
    val background = when {
        !enabled -> AppColors.CardAlt
        tone == ButtonTone.Accent -> AppColors.Accent
        tone == ButtonTone.Primary -> Color(0xFF0E7490)
        tone == ButtonTone.Ghost -> AppColors.Card
        tone == ButtonTone.Danger -> Color(0xFF7F1D1D)
        else -> Color(0xFF5C4410)
    }
    val foreground = when {
        !enabled -> AppColors.TextFaint
        tone == ButtonTone.Accent -> Color(0xFF04231F)
        tone == ButtonTone.Ghost -> AppColors.TextSub
        else -> AppColors.Text
    }
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.height(if (compact) 34.dp else 44.dp),
        shape = RoundedCornerShape(12.dp),
        contentPadding = PaddingValues(horizontal = if (compact) 12.dp else 16.dp, vertical = 0.dp),
        border = if (tone == ButtonTone.Ghost && enabled) {
            androidx.compose.foundation.BorderStroke(1.dp, AppColors.BorderStrong)
        } else {
            null
        },
        colors = ButtonDefaults.buttonColors(
            containerColor = background,
            contentColor = foreground,
            disabledContainerColor = AppColors.CardAlt,
            disabledContentColor = AppColors.TextFaint
        )
    ) {
        Text(
            text = text,
            fontSize = if (compact) 12.sp else 14.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
fun ChipButton(
    text: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    accent: Boolean = true
) {
    Text(
        text = text,
        fontSize = 11.sp,
        color = if (selected) Color(0xFF04231F) else AppColors.TextSub,
        maxLines = 1,
        modifier = modifier
            .clip(RoundedCornerShape(999.dp))
            .background(if (selected && accent) AppColors.Accent else AppColors.CardAlt)
            .border(
                1.dp,
                if (selected) AppColors.Accent else AppColors.Border,
                RoundedCornerShape(999.dp)
            )
            .clickable(onClick = onClick)
            .padding(horizontal = 11.dp, vertical = 7.dp)
    )
}

@Composable
fun ChipRow(content: @Composable RowScope.() -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
        content = content
    )
}

@Composable
fun CardBox(
    modifier: Modifier = Modifier,
    spacing: Dp = 12.dp,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(AppColors.Card)
            .border(1.dp, AppColors.Border, RoundedCornerShape(18.dp))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(spacing),
        content = content
    )
}

@Composable
fun SectionLabel(text: String, hint: String = "") {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier
                .width(3.dp)
                .height(16.dp)
                .clip(RoundedCornerShape(2.dp))
                .background(AppColors.Accent)
        )
        Spacer(Modifier.width(8.dp))
        Text(
            text = text,
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            color = AppColors.Text
        )
        Spacer(Modifier.weight(1f))
        if (hint.isNotEmpty()) {
            Text(
                text = hint,
                fontSize = 10.sp,
                color = AppColors.TextFaint,
                maxLines = 1
            )
        }
    }
}

@Composable
fun Field(
    str: Strings,
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    required: Boolean = false,
    numeric: Boolean = false,
    password: Boolean = false,
    helper: String = "",
    mono: Boolean = false,
    imeAction: ImeAction = ImeAction.Next
) {
    Column(modifier = modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = label,
                fontSize = 12.sp,
                color = AppColors.TextSub
            )
            if (required) {
                Text(
                    text = " *",
                    fontSize = 12.sp,
                    color = AppColors.Danger
                )
            }
        }
        Spacer(Modifier.height(5.dp))
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp),
            textStyle = MaterialTheme.typography.bodyMedium.copy(
                color = AppColors.Text,
                fontSize = 14.sp,
                fontFamily = if (mono) FontFamily.Monospace else FontFamily.SansSerif
            ),
            placeholder = {
                if (placeholder.isNotEmpty()) {
                    Text(
                        text = placeholder,
                        fontSize = 13.sp,
                        color = AppColors.TextFaint,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            },
            singleLine = true,
            shape = RoundedCornerShape(12.dp),
            visualTransformation = if (password) {
                PasswordVisualTransformation()
            } else {
                VisualTransformation.None
            },
            keyboardOptions = KeyboardOptions(
                keyboardType = if (numeric) KeyboardType.Number else KeyboardType.Text,
                imeAction = imeAction
            ),
            colors = OutlinedTextFieldDefaults.colors(
                focusedTextColor = AppColors.Text,
                unfocusedTextColor = AppColors.Text,
                focusedContainerColor = AppColors.CardAlt,
                unfocusedContainerColor = AppColors.CardAlt,
                focusedBorderColor = AppColors.Accent,
                unfocusedBorderColor = AppColors.BorderStrong,
                cursorColor = AppColors.Accent
            )
        )
        if (helper.isNotEmpty()) {
            Spacer(Modifier.height(3.dp))
            Text(
                text = helper,
                fontSize = 10.sp,
                lineHeight = 14.sp,
                color = AppColors.TextFaint
            )
        }
    }
}

@Composable
fun AreaField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    required: Boolean = false,
    mono: Boolean = true,
    minHeight: Int = 170
) {
    Column(modifier = modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(text = label, fontSize = 12.sp, color = AppColors.TextSub)
            if (required) Text(text = " *", fontSize = 12.sp, color = AppColors.Danger)
        }
        Spacer(Modifier.height(5.dp))
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = minHeight.dp),
            textStyle = MaterialTheme.typography.bodyMedium.copy(
                color = AppColors.Text,
                fontSize = 12.sp,
                lineHeight = 17.sp,
                fontFamily = if (mono) FontFamily.Monospace else FontFamily.SansSerif
            ),
            placeholder = {
                if (placeholder.isNotEmpty()) {
                    Text(
                        text = placeholder,
                        fontSize = 12.sp,
                        color = AppColors.TextFaint,
                        fontFamily = FontFamily.Monospace
                    )
                }
            },
            minLines = 7,
            maxLines = 14,
            shape = RoundedCornerShape(12.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedTextColor = AppColors.Text,
                unfocusedTextColor = AppColors.Text,
                focusedContainerColor = AppColors.CardAlt,
                unfocusedContainerColor = AppColors.CardAlt,
                focusedBorderColor = AppColors.Accent,
                unfocusedBorderColor = AppColors.BorderStrong,
                cursorColor = AppColors.Accent
            )
        )
    }
}

@Composable
fun CommandPreview(
    str: Strings,
    text: String,
    modifier: Modifier = Modifier,
    title: String = "",
    hint: String = "",
    height: Int = 160
) {
    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = title.ifEmpty { str.t("config.preview") },
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                color = AppColors.TextSub
            )
            Spacer(Modifier.weight(1f))
            if (hint.isNotEmpty()) {
                Text(text = hint, fontSize = 10.sp, color = AppColors.TextFaint)
            }
        }
        Box(
            Modifier
                .fillMaxWidth()
                .height(height.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(AppColors.TerminalBg)
                .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
        ) {
            val scroll = rememberScrollState()
            Text(
                text = text.ifEmpty { str.t("config.noCommands") },
                fontSize = 11.sp,
                lineHeight = 17.sp,
                fontFamily = FontFamily.Monospace,
                color = if (text.isNotEmpty()) Color(0xFFBFE3DC) else AppColors.TextFaint,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(10.dp)
                    .verticalScroll(scroll)
            )
        }
    }
}

@Composable
fun VerifyView(
    str: Strings,
    items: List<CheckItem>,
    summaryText: String,
    loading: Boolean,
    modifier: Modifier = Modifier
) {
    CardBox(modifier = modifier, spacing = 8.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = str.t("config.validate"),
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = AppColors.TextSub
            )
            Spacer(Modifier.weight(1f))
            if (loading) {
                Text(text = "…", fontSize = 14.sp, color = AppColors.Accent)
            }
        }
        if (summaryText.isNotEmpty()) {
            Text(
                text = summaryText,
                fontSize = 11.sp,
                color = AppColors.TextSub
            )
        }
        if (items.isEmpty() && !loading) {
            Text(
                text = str.t("verify.notRun"),
                fontSize = 11.sp,
                color = AppColors.TextFaint
            )
        }
        items.forEach { item ->
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val tone = when (item.status) {
                        "pass" -> PillTone.Ok
                        "warn" -> PillTone.Warn
                        "fail" -> PillTone.Danger
                        else -> PillTone.Muted
                    }
                    StatusPill(text = str.t("verify.${item.status}"), tone = tone)
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = str.t("verify.${item.key}"),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        color = AppColors.Text
                    )
                }
                Text(
                    text = str.tf(item.detailKey, *item.detailArgs.toTypedArray()),
                    fontSize = 11.sp,
                    lineHeight = 16.sp,
                    color = AppColors.TextSub
                )
                if (item.raw.isNotEmpty()) {
                    Text(
                        text = item.raw,
                        fontSize = 9.sp,
                        lineHeight = 14.sp,
                        fontFamily = FontFamily.Monospace,
                        color = AppColors.TextFaint,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .background(AppColors.CardAlt)
                            .padding(8.dp)
                    )
                }
                HorizontalDivider(color = AppColors.Border)
            }
        }
    }
}

@Composable
fun EmptyState(text: String, glyph: String = "∅") {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(text = glyph, fontSize = 30.sp, color = AppColors.TextFaint)
        Text(
            text = text,
            fontSize = 12.sp,
            color = AppColors.TextFaint,
            modifier = Modifier.padding(horizontal = 24.dp)
        )
    }
}

@Composable
fun InfoBanner(text: String, tone: PillTone = PillTone.Warn, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(pillBg(tone).copy(alpha = 0.55f))
            .border(1.dp, pillFg(tone).copy(alpha = 0.25f), RoundedCornerShape(12.dp))
            .padding(10.dp),
        verticalAlignment = Alignment.Top
    ) {
        Text(
            text = "!",
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            color = pillFg(tone)
        )
        Spacer(Modifier.width(8.dp))
        Text(
            text = text,
            fontSize = 11.sp,
            lineHeight = 16.sp,
            color = AppColors.TextSub
        )
    }
}

@Composable
fun LabeledSwitch(
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(modifier = Modifier.weight(1f)) {
            Text(text = title, fontSize = 13.sp, color = AppColors.Text)
            if (subtitle.isNotEmpty()) {
                Text(
                    text = subtitle,
                    fontSize = 10.sp,
                    lineHeight = 14.sp,
                    color = AppColors.TextFaint
                )
            }
        }
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = Color(0xFF04231F),
                checkedTrackColor = AppColors.Accent,
                uncheckedThumbColor = AppColors.TextSub,
                uncheckedTrackColor = AppColors.BorderStrong,
                uncheckedBorderColor = AppColors.Border
            )
        )
    }
}

@Composable
fun ConfirmDialog(
    str: Strings,
    title: String,
    message: String,
    confirmText: String,
    requireNote: Boolean,
    onConfirm: (String) -> Unit,
    onDismiss: () -> Unit,
    danger: Boolean = true
) {
    var note by remember(title, message) { mutableStateOf("") }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(dismissOnBackPress = true, dismissOnClickOutside = true)
    ) {
        Surface(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 18.dp),
            shape = RoundedCornerShape(18.dp),
            color = AppColors.Card,
            border = androidx.compose.foundation.BorderStroke(1.dp, AppColors.BorderStrong)
        ) {
            Column(
                modifier = Modifier.padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .size(26.dp)
                            .clip(RoundedCornerShape(13.dp))
                            .background(AppColors.DangerBg),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "!",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Bold,
                            color = AppColors.Danger
                        )
                    }
                    Spacer(Modifier.width(9.dp))
                    Text(
                        text = title,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold,
                        color = AppColors.Text,
                        modifier = Modifier.weight(1f)
                    )
                }
                Box(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(max = 200.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(AppColors.CardAlt)
                        .padding(10.dp)
                ) {
                    Text(
                        text = message,
                        fontSize = 11.sp,
                        lineHeight = 17.sp,
                        fontFamily = FontFamily.Monospace,
                        color = AppColors.TextSub,
                        modifier = Modifier.verticalScroll(rememberScrollState())
                    )
                }
                if (requireNote) {
                    Field(
                        str = str,
                        label = str.t("common.note") + " · " + str.t("common.required"),
                        value = note,
                        onValueChange = { note = it },
                        placeholder = str.t("common.notePlaceholder"),
                        required = true,
                        imeAction = ImeAction.Done
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    ActionButton(
                        text = str.t("common.cancel"),
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        tone = ButtonTone.Ghost
                    )
                    ActionButton(
                        text = confirmText,
                        onClick = { onConfirm(note.trim()) },
                        modifier = Modifier.weight(1f),
                        tone = if (danger) ButtonTone.Danger else ButtonTone.Accent,
                        enabled = !requireNote || note.trim().isNotEmpty()
                    )
                }
            }
        }
    }
}

@Composable
fun TaskDialog(
    str: Strings,
    task: TaskState,
    onStop: () -> Unit,
    onContinue: () -> Unit,
    onClose: () -> Unit
) {
    Dialog(
        onDismissRequest = {
            if (task.finished) onClose()
        },
        properties = DialogProperties(
            dismissOnBackPress = task.finished,
            dismissOnClickOutside = false,
            usePlatformDefaultWidth = false
        )
    ) {
        Surface(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            shape = RoundedCornerShape(18.dp),
            color = AppColors.Card,
            border = androidx.compose.foundation.BorderStroke(1.dp, AppColors.BorderStrong)
        ) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(11.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = task.title,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = AppColors.Text
                        )
                        Text(
                            text = task.status,
                            fontSize = 10.sp,
                            color = AppColors.TextSub,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    if (task.finished) {
                        ActionButton(
                            text = str.t("common.close"),
                            onClick = onClose,
                            compact = true,
                            tone = ButtonTone.Ghost
                        )
                    }
                }
                LinearProgressIndicator(
                    progress = { (task.percent / 100f).coerceIn(0f, 1f) },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(6.dp)
                        .clip(RoundedCornerShape(3.dp)),
                    color = if (task.finished) AppColors.Ok else AppColors.Accent,
                    trackColor = Color(0xFF142235)
                )
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(210.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(AppColors.TerminalBg)
                        .border(1.dp, AppColors.Border, RoundedCornerShape(12.dp))
                ) {
                    val scroll = rememberScrollState()
                    LaunchedEffect(task.log.length) {
                        scroll.scrollTo(scroll.maxValue)
                    }
                    Text(
                        text = task.log.ifEmpty { str.t("term.noLog") },
                        fontSize = 10.sp,
                        lineHeight = 15.sp,
                        fontFamily = FontFamily.Monospace,
                        color = if (task.log.isNotEmpty()) Color(0xFFB8D9D2) else AppColors.TextFaint,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(10.dp)
                            .verticalScroll(scroll)
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (task.paused) {
                        ActionButton(
                            text = str.t("common.start"),
                            onClick = onContinue,
                            modifier = Modifier.weight(1f),
                            tone = ButtonTone.Accent
                        )
                    }
                    if ((task.running || task.paused) && task.canStop) {
                        ActionButton(
                            text = str.t("common.stop"),
                            onClick = onStop,
                            modifier = Modifier.weight(1f),
                            tone = ButtonTone.Danger
                        )
                    }
                    if (task.finished) {
                        ActionButton(
                            text = str.t("common.close"),
                            onClick = onClose,
                            modifier = Modifier.weight(1f),
                            tone = ButtonTone.Ghost
                        )
                    }
                }
            }
        }
    }
}
