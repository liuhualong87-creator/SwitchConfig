package com.switchconfig.android

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.switchconfig.android.ui.SwitchConfigRoot
import com.switchconfig.android.ui.SwitchConfigTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(0xFF08101D.toInt())
        )
        setContent {
            SwitchConfigTheme {
                SwitchConfigRoot()
            }
        }
    }
}
