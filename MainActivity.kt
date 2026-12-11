package com.arghya.appleremote

import android.graphics.Color as AColor
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.Image
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

object C {
    val Bg = Color(0xFF240009); val Bg2 = Color(0xFF30000D); val Btn = Color(0xFF410015)
    val Bd = Color(0xFF720025); val Tx = Color(0xFFFFF1F3); val Tx2 = Color(0xFFD8A6B1)
    val Glow = Color(0xFFB51E48); val Sh = Color(0xFF70001F)
}

class MainActivity : ComponentActivity() {
    private lateinit var tv: TvController

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val bar = SystemBarStyle.dark(AColor.TRANSPARENT)
        enableEdgeToEdge(statusBarStyle = bar, navigationBarStyle = bar)
        val prefs = Prefs(applicationContext)
        tv = TvController(applicationContext, prefs, lifecycleScope)
        setContent { App(tv, prefs) }
        tv.start()
    }

    override fun onResume() { super.onResume(); if (::tv.isInitialized) tv.ensureConnected() }
}

@Composable
fun App(tv: TvController, prefs: Prefs) {
    var splash by remember { mutableStateOf(true) }
    var settings by remember { mutableStateOf(false) }
    MaterialTheme(colorScheme = darkColorScheme(
        primary = C.Glow, onPrimary = C.Tx, background = C.Bg, surface = C.Bg2,
        onSurface = C.Tx, onBackground = C.Tx, surfaceVariant = C.Btn, onSurfaceVariant = C.Tx2, outline = C.Bd)) {
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(C.Bg2, C.Bg, C.Bg)))) {
            when {
                splash -> Splash { splash = false }
                settings -> SettingsScreen(tv, prefs) { settings = false }
                else -> RemoteScreen(tv, prefs) { settings = true }
            }
        }
    }
}

@Composable
fun Splash(done: () -> Unit) {
    val a = remember { Animatable(0f) }
    LaunchedEffect(Unit) { a.animateTo(1f, tween(800)); delay(500); done() }
    Box(Modifier.fillMaxSize().background(C.Bg), contentAlignment = Alignment.Center) {
        Image(painterResource(R.drawable.ic_apple), null, Modifier.size(160.dp).graphicsLayer { alpha = a.value })
    }
}

@Composable
fun GlowText(t: String, size: TextUnit = 13.sp, color: Color = C.Tx) {
    Text(t, color = color, fontSize = size, fontWeight = FontWeight.SemiBold, letterSpacing = 1.sp,
        style = TextStyle(shadow = Shadow(Color(0xAAFFC8D7), Offset.Zero, 14f)))
}

@Composable
fun RoundButton(size: Dp, flat: Boolean = false, bright: Boolean = false, repeat: Boolean = false,
                onPress: () -> Unit, content: @Composable () -> Unit) {
    var pressed by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(if (pressed) 0.92f else 1f, tween(100), label = "s")
    val glow by animateFloatAsState(if (pressed) 0.9f else if (bright) 0.45f else if (flat) 0f else 0.22f, tween(120), label = "g")
    val scope = rememberCoroutineScope()
    val cb by rememberUpdatedState(onPress)
    Box(
        Modifier.size(size)
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .drawBehind {
                drawCircle(Brush.radialGradient(listOf(C.Glow.copy(alpha = glow), Color.Transparent), radius = this.size.minDimension * 0.75f))
            }
            .clip(CircleShape)
            .background(if (flat && !pressed) Color.Transparent else C.Btn)
            .border(1.dp, if (flat && !pressed) Color.Transparent else C.Bd, CircleShape)
            .pointerInput(repeat) {
                detectTapGestures(onPress = {
                    pressed = true
                    cb()
                    val job = if (repeat) scope.launch { delay(450); while (true) { cb(); delay(130) } } else null
                    try { tryAwaitRelease() } finally { job?.cancel(); pressed = false }
                })
            },
        contentAlignment = Alignment.Center
    ) { content() }
}

@Composable
fun RemoteScreen(tv: TvController, prefs: Prefs, openSettings: () -> Unit) {
    val status by tv.status.collectAsState()
    val msg by tv.message.collectAsState()
    val haptic = LocalHapticFeedback.current
    fun act(block: () -> Unit): () -> Unit = {
        if (prefs.vibration) haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        block()
    }
    BoxWithConstraints(Modifier.fillMaxSize().systemBarsPadding().padding(horizontal = 24.dp, vertical = 12.dp)) {
        val d = minOf(maxWidth * 0.82f, 300.dp, maxHeight * 0.42f)
        val big = minOf(maxWidth * 0.2f, 72.dp)
        val mid = minOf(maxWidth * 0.24f, 84.dp)
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.SpaceBetween) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f).clickable { if (status != Status.Connected) openSettings() }) {
                    GlowText(status.label, 13.sp, if (status == Status.Connected) C.Tx else C.Tx2)
                    if (msg.isNotEmpty()) Text(msg, color = C.Tx2, fontSize = 11.sp, maxLines = 2)
                }
                TextButton(onClick = openSettings) { Text("⚙", color = C.Tx2, fontSize = 22.sp) }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                RoundButton(big, onPress = act { tv.key(26) }) { GlowText("POWER", 11.sp) }
                RoundButton(big, onPress = act { tv.key(164) }) { GlowText("MUTE", 11.sp) }
            }
            Box(Modifier.size(d).drawBehind {
                drawCircle(Brush.radialGradient(listOf(C.Sh.copy(alpha = 0.55f), Color.Transparent), radius = this.size.minDimension * 0.62f))
            }.clip(CircleShape).background(C.Bg2).border(1.dp, C.Bd, CircleShape), contentAlignment = Alignment.Center) {
                val k = d * 0.3f
                Box(Modifier.align(Alignment.TopCenter).padding(top = d * 0.05f)) { RoundButton(k, flat = true, repeat = true, onPress = act { tv.key(19) }) { GlowText("↑", 26.sp) } }
                Box(Modifier.align(Alignment.BottomCenter).padding(bottom = d * 0.05f)) { RoundButton(k, flat = true, repeat = true, onPress = act { tv.key(20) }) { GlowText("↓", 26.sp) } }
                Box(Modifier.align(Alignment.CenterStart).padding(start = d * 0.05f)) { RoundButton(k, flat = true, repeat = true, onPress = act { tv.key(21) }) { GlowText("←", 26.sp) } }
                Box(Modifier.align(Alignment.CenterEnd).padding(end = d * 0.05f)) { RoundButton(k, flat = true, repeat = true, onPress = act { tv.key(22) }) { GlowText("→", 26.sp) } }
                RoundButton(k, bright = true, onPress = act { tv.key(23) }) { GlowText("OK", 16.sp) }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    RoundButton(mid, repeat = true, onPress = act { tv.key(24) }) { GlowText("VOL +", 12.sp) }
                    RoundButton(mid, repeat = true, onPress = act { tv.key(25) }) { GlowText("VOL -", 12.sp) }
                }
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    RoundButton(mid, onPress = act { tv.runAction(1) }) { GlowText("ACTION\n1", 11.sp) }
                    RoundButton(mid, onPress = act { tv.runAction(2) }) { GlowText("ACTION\n2", 11.sp) }
                }
            }
        }
    }
}

private val OPTIONS = listOf("HOME" to "Home", "BACK" to "Back", "YOUTUBE" to "YouTube",
    "APP" to "Launch app (package name)", "CMD" to "Custom shell command")

private fun actionLabel(p: Prefs, i: Int): String {
    val t = p.actionType(i); val v = p.actionValue(i)
    val base = OPTIONS.first { it.first == t }.second
    return if (t == "APP" || t == "CMD") "$base: $v" else base
}

@Composable
fun SettingsScreen(tv: TvController, prefs: Prefs, onClose: () -> Unit) {
    BackHandler(onBack = onClose)
    val status by tv.status.collectAsState()
    val msg by tv.message.collectAsState()
    val found by tv.found.collectAsState()
    var auto by remember { mutableStateOf(prefs.autoConnect) }
    var vib by remember { mutableStateOf(prefs.vibration) }
    var ip by remember { mutableStateOf(prefs.host ?: "") }
    var editing by remember { mutableStateOf(0) }
    var rev by remember { mutableStateOf(0) }
    Column(Modifier.fillMaxSize().systemBarsPadding().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { GlowText("SETTINGS", 16.sp) }
            TextButton(onClick = onClose) { Text("Done", color = C.Tx2) }
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Auto Connect", color = C.Tx, modifier = Modifier.weight(1f))
            Switch(auto, { auto = it; prefs.autoConnect = it })
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Vibration", color = C.Tx, modifier = Modifier.weight(1f))
            Switch(vib, { vib = it; prefs.vibration = it })
        }
        for (i in 1..2) {
            key(rev) {
                Column(Modifier.fillMaxWidth().clickable { editing = i }) {
                    Text("Action $i", color = C.Tx)
                    Text(actionLabel(prefs, i), color = C.Tx2, fontSize = 13.sp)
                }
            }
        }
        HorizontalDivider(color = C.Bd)
        Text("Connection", color = C.Tx)
        Text("Status: ${status.label}", color = C.Tx2, fontSize = 13.sp)
        Text("Saved TV: ${prefs.host ?: "none"}", color = C.Tx2, fontSize = 13.sp)
        if (msg.isNotEmpty()) Text(msg, color = C.Tx2, fontSize = 12.sp)
        found.forEach { h -> TextButton(onClick = { tv.connectTo(h) }) { Text("Connect to $h", color = C.Tx) } }
        OutlinedTextField(ip, { ip = it }, singleLine = true, label = { Text("Manual TV IP") }, modifier = Modifier.fillMaxWidth())
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = { if (ip.isNotBlank()) tv.connectTo(ip) }, colors = ButtonDefaults.buttonColors(containerColor = C.Btn)) { Text("Connect", color = C.Tx) }
            Button(onClick = { tv.rescan() }, colors = ButtonDefaults.buttonColors(containerColor = C.Btn)) { Text("Scan again", color = C.Tx) }
            Button(onClick = { tv.disconnect(); ip = "" }, colors = ButtonDefaults.buttonColors(containerColor = C.Btn)) { Text("Disconnect", color = C.Tx) }
        }
    }
    if (editing != 0) ActionDialog(editing, prefs) { editing = 0; rev++ }
}

@Composable
fun ActionDialog(i: Int, prefs: Prefs, onDone: () -> Unit) {
    var type by remember { mutableStateOf(prefs.actionType(i)) }
    var value by remember { mutableStateOf(prefs.actionValue(i)) }
    AlertDialog(
        onDismissRequest = onDone, containerColor = C.Bg2,
        title = { Text("Action $i", color = C.Tx) },
        text = {
            Column {
                OPTIONS.forEach { (k, l) ->
                    Row(Modifier.fillMaxWidth().clickable { type = k }, verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(selected = type == k, onClick = { type = k })
                        Text(l, color = C.Tx)
                    }
                }
                if (type == "APP" || type == "CMD") {
                    OutlinedTextField(value, { value = it }, singleLine = true,
                        label = { Text(if (type == "APP") "Package name" else "Shell command") })
                }
            }
        },
        confirmButton = { TextButton(onClick = { prefs.setAction(i, type, value.trim()); onDone() }) { Text("Save", color = C.Tx) } },
        dismissButton = { TextButton(onClick = onDone) { Text("Cancel", color = C.Tx2) } }
    )
}
