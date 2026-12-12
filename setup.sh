#!/bin/bash
set -e
mkdir -p "./app"
cat > "./app/build.gradle.kts" <<'EOF_AR'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "com.arghya.appleremote"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.arghya.appleremote"
        minSdk = 24
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
    composeOptions { kotlinCompilerExtensionVersion = "1.5.14" }
    packaging { resources { excludes += setOf("/META-INF/{AL2.0,LGPL2.1}", "META-INF/DEPENDENCIES") } }
}
dependencies {
    implementation(platform("androidx.compose:compose-bom:2024.06.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.9.0")
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
    implementation("dev.mobile:dadb:1.2.10")
}
EOF_AR
mkdir -p "./app"
cat > "./app/proguard-rules.pro" <<'EOF_AR'
-keep class dadb.** { *; }
-dontwarn **
EOF_AR
mkdir -p "./app/src/main"
cat > "./app/src/main/AndroidManifest.xml" <<'EOF_AR'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <application
        android:allowBackup="false"
        android:icon="@mipmap/ic_launcher"
        android:label="Apple Remote"
        android:theme="@style/Theme.AppleRemote">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:screenOrientation="portrait">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF_AR
mkdir -p "./app/src/main/java/com/arghya/appleremote"
cat > "./app/src/main/java/com/arghya/appleremote/MainActivity.kt" <<'EOF_AR'
package com.arghya.appleremote

import android.graphics.Color as AColor
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.compose.ui.platform.LocalContext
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
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.hypot
import kotlinx.coroutines.Job
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
    LaunchedEffect(Unit) { a.animateTo(1f, tween(300)); delay(150); done() }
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

// Each button has its own rhythm (timings in ms: pause, buzz, pause, buzz...) and strength (0-255).
private val PATTERNS: Map<Int, Pair<LongArray, IntArray>> = mapOf(
    // Minimal: one clean tick per press. Power and Mute keep their own longer feel.
    19 to (longArrayOf(0, 28) to intArrayOf(0, 255)),                 // UP
    20 to (longArrayOf(0, 28) to intArrayOf(0, 255)),                 // DOWN
    21 to (longArrayOf(0, 28) to intArrayOf(0, 255)),                 // LEFT
    22 to (longArrayOf(0, 28) to intArrayOf(0, 255)),                 // RIGHT
    23 to (longArrayOf(0, 38) to intArrayOf(0, 255)),                 // OK: slightly firmer
    4 to (longArrayOf(0, 32) to intArrayOf(0, 255)),                  // BACK
    3 to (longArrayOf(0, 32) to intArrayOf(0, 255)),                  // HOME
    85 to (longArrayOf(0, 32) to intArrayOf(0, 255)),                 // PLAY/PAUSE
    24 to (longArrayOf(0, 22) to intArrayOf(0, 235)),                 // VOL+
    25 to (longArrayOf(0, 22) to intArrayOf(0, 235)),                 // VOL-
    164 to (longArrayOf(0, 110) to intArrayOf(0, 140)),               // MUTE: unchanged
    26 to (longArrayOf(0, 100, 90, 50) to intArrayOf(0, 255, 0, 255)) // POWER: unchanged
)

fun buzz(ctx: Context, code: Int = 0) {
    try {
        val v: Vibrator = if (Build.VERSION.SDK_INT >= 31)
            (ctx.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        else @Suppress("DEPRECATION") (ctx.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator)
        val (t, a) = PATTERNS[code] ?: (longArrayOf(0, 15) to intArrayOf(0, 160))
        if (Build.VERSION.SDK_INT >= 26) v.vibrate(VibrationEffect.createWaveform(t, a, -1))
        else @Suppress("DEPRECATION") v.vibrate(t, -1)
    } catch (_: Exception) {}
}

fun feedback(ctx: Context, prefs: Prefs, code: Int) {
    if (prefs.vibration) buzz(ctx, code)
}

@Composable
fun Ic(id: Int, size: Dp = 28.dp) {
    Image(painterResource(id), null, Modifier.size(size).drawBehind {
        drawCircle(Brush.radialGradient(listOf(Color(0x33FFC8D7), Color.Transparent), radius = this.size.minDimension * 0.8f))
    })
}

@Composable
fun PillHalf(modifier: Modifier, onDown: () -> Unit, onUp: () -> Unit, content: @Composable () -> Unit) {
    var pressed by remember { mutableStateOf(false) }
    val d by rememberUpdatedState(onDown)
    val u by rememberUpdatedState(onUp)
    Box(
        modifier.background(if (pressed) C.Glow.copy(alpha = 0.35f) else Color.Transparent)
            .pointerInput(Unit) {
                detectTapGestures(onPress = {
                    pressed = true
                    d()
                    try { tryAwaitRelease() } finally { pressed = false; u() }
                })
            },
        contentAlignment = Alignment.Center
    ) { content() }
}

@Composable
fun DPad(w: Dp, onKey: (Int) -> Unit, onRelease: () -> Unit) {
    var active by remember { mutableStateOf(0) }
    val fire by rememberUpdatedState(onKey)
    val rel by rememberUpdatedState(onRelease)
    Box(
        Modifier.size(w)
            .drawBehind {
                drawCircle(Brush.radialGradient(listOf(C.Sh.copy(alpha = 0.55f), Color.Transparent), radius = this.size.minDimension * 0.62f))
            }
            .clip(CircleShape).background(C.Btn).border(1.dp, C.Bd, CircleShape)
            .pointerInput(Unit) {
                awaitEachGesture {
                    val cx = size.width / 2f
                    val cy = size.height / 2f
                    // 0 = outside pad, 23 = OK (center), 19/20/21/22 = up/down/left/right (90 degree sectors)
                    fun sectorOf(p: Offset): Int {
                        val dx = p.x - cx
                        val dy = p.y - cy
                        val r = hypot(dx, dy)
                        if (r > cx) return 0
                        if (r < cx * 0.45f) return 23
                        val deg = atan2(dy, dx) * 180f / PI.toFloat()
                        return when {
                            deg >= -45f && deg < 45f -> 22
                            deg >= 45f && deg < 135f -> 20
                            deg >= 135f || deg < -135f -> 21
                            else -> 19
                        }
                    }
                    val down = awaitFirstDown(requireUnconsumed = false)
                    down.consume()
                    var cur = -1
                    fun switchTo(k: Int) {
                        if (cur > 0) rel()
                        cur = k
                        active = k
                        if (k > 0) fire(k)
                    }
                    try {
                        switchTo(sectorOf(down.position))
                        var pressed = true
                        while (pressed) {
                            val ev = awaitPointerEvent()
                            val ch = ev.changes.firstOrNull { it.id == down.id }
                            if (ch == null || !ch.pressed) {
                                pressed = false
                            } else {
                                ch.consume()
                                val sct = sectorOf(ch.position)
                                if (sct != cur) switchTo(sct)
                            }
                        }
                    } finally {
                        if (cur > 0) rel()
                        active = 0
                    }
                }
            },
        contentAlignment = Alignment.Center
    ) {
        val k = w * 0.3f
        @Composable fun Spot(code: Int, mod: Modifier) {
            val g by animateFloatAsState(if (active == code) 0.9f else 0f, tween(120), label = "d")
            Box(mod.size(k).drawBehind {
                drawCircle(Brush.radialGradient(listOf(C.Glow.copy(alpha = g), Color.Transparent), radius = this.size.minDimension * 0.75f))
            }, contentAlignment = Alignment.Center) { Box(Modifier.size(6.dp).background(C.Tx, CircleShape)) }
        }
        Spot(19, Modifier.align(Alignment.TopCenter).padding(top = w * 0.03f))
        Spot(20, Modifier.align(Alignment.BottomCenter).padding(bottom = w * 0.03f))
        Spot(21, Modifier.align(Alignment.CenterStart).padding(start = w * 0.03f))
        Spot(22, Modifier.align(Alignment.CenterEnd).padding(end = w * 0.03f))
        val og by animateFloatAsState(if (active == 23) 0.9f else 0.45f, tween(120), label = "o")
        val os by animateFloatAsState(if (active == 23) 0.92f else 1f, tween(100), label = "os")
        Box(Modifier.size(w * 0.45f).graphicsLayer { scaleX = os; scaleY = os }
            .drawBehind {
                drawCircle(Brush.radialGradient(listOf(C.Glow.copy(alpha = og), Color.Transparent), radius = this.size.minDimension * 0.75f))
            }.clip(CircleShape).background(C.Btn).border(1.dp, C.Bd, CircleShape))
    }
}

@Composable
fun RemoteScreen(tv: TvController, prefs: Prefs, openSettings: () -> Unit) {
    val status by tv.status.collectAsState()
    val msg by tv.message.collectAsState()
    val ctx = LocalContext.current
    fun act(code: Int, block: () -> Unit): () -> Unit = {
        feedback(ctx, prefs, code)
        block()
    }
    val act2: (Int) -> Unit = { code ->
        feedback(ctx, prefs, code)
        tv.press(code)
    }
    BoxWithConstraints(Modifier.fillMaxSize().systemBarsPadding().padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 40.dp)) {
        val w = minOf(maxWidth - 36.dp, 260.dp, (maxHeight - 130.dp) / 2.5f)
        val c = (w - 14.dp) / 2
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f).clickable { if (status != Status.Connected) openSettings() }) {
                    GlowText(status.label, 12.sp, if (status == Status.Connected) C.Tx else C.Tx2)
                    if (msg.isNotEmpty()) Text(msg, color = C.Tx2, fontSize = 11.sp, maxLines = 2)
                }
                TextButton(onClick = openSettings) { Text("\u2699", color = C.Tx2, fontSize = 22.sp) }
            }
            Column(
                Modifier.width(w + 36.dp).clip(RoundedCornerShape(30.dp))
                    .background(Brush.verticalGradient(listOf(Color(0xFF2C000C), Color(0xFF1C0007))))
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Box(Modifier.fillMaxWidth().height(44.dp), contentAlignment = Alignment.CenterEnd) {
                    RoundButton(44.dp, onPress = act(26) { tv.key(26) }) { Ic(R.drawable.ic_power, 22.dp) }
                }
                DPad(w, act2) { tv.release() }
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    RoundButton(c, onPress = act(4) { tv.key(4) }) { Ic(R.drawable.ic_back) }
                    RoundButton(c, onPress = act(3) { tv.key(3) }) { Ic(R.drawable.ic_tv) }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        RoundButton(c, onPress = act(85) { tv.key(85) }) { Ic(R.drawable.ic_playpause) }
                        RoundButton(c, onPress = act(164) { tv.key(164) }) { Ic(R.drawable.ic_mute) }
                    }
                    Column(Modifier.size(width = c, height = c * 2 + 14.dp).clip(RoundedCornerShape(c / 2))
                        .background(C.Btn).border(1.dp, C.Bd, RoundedCornerShape(c / 2))) {
                        PillHalf(Modifier.weight(1f).fillMaxWidth(), act(24) { tv.press(24) }, { tv.release() }) { Ic(R.drawable.ic_plus) }
                        Box(Modifier.fillMaxWidth().height(1.dp).background(C.Bd))
                        PillHalf(Modifier.weight(1f).fillMaxWidth(), act(25) { tv.press(25) }, { tv.release() }) { Ic(R.drawable.ic_minus) }
                    }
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
    var fast by remember { mutableStateOf(prefs.fastKeys) }
    var ip by remember { mutableStateOf(prefs.host ?: "") }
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
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("Fast keys (experimental)", color = C.Tx)
                Text("Turn off if buttons stop working", color = C.Tx2, fontSize = 12.sp)
            }
            Switch(fast, { fast = it; prefs.fastKeys = it })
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
EOF_AR
mkdir -p "./app/src/main/java/com/arghya/appleremote"
cat > "./app/src/main/java/com/arghya/appleremote/Remote.kt" <<'EOF_AR'
package com.arghya.appleremote

import android.content.Context
import android.net.ConnectivityManager
import dadb.AdbKeyPair
import dadb.Dadb
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.Socket

enum class Status(val label: String) {
    Idle("Not connected"), Searching("Searching for TV..."), Found("TV Found"),
    Connecting("Connecting..."), Connected("Connected"), Failed("Connection Failed"), Offline("TV Offline")
}

class Prefs(ctx: Context) {
    private val sp = ctx.getSharedPreferences("remote", Context.MODE_PRIVATE)
    var host: String?
        get() = sp.getString("host", null)
        set(v) { sp.edit().putString("host", v).apply() }
    var autoConnect: Boolean
        get() = sp.getBoolean("auto", true)
        set(v) { sp.edit().putBoolean("auto", v).apply() }
    var fastKeys: Boolean
        get() = sp.getBoolean("fast", true)
        set(v) { sp.edit().putBoolean("fast", v).apply() }
    var sound: Boolean
        get() = sp.getBoolean("snd", true)
        set(v) { sp.edit().putBoolean("snd", v).apply() }
    var vibration: Boolean
        get() = sp.getBoolean("vib", true)
        set(v) { sp.edit().putBoolean("vib", v).apply() }
    fun actionType(i: Int): String = sp.getString("a${i}_t", if (i == 1) "HOME" else "BACK")!!
    fun actionValue(i: Int): String = sp.getString("a${i}_v", "")!!
    fun setAction(i: Int, type: String, value: String) {
        sp.edit().putString("a${i}_t", type).putString("a${i}_v", value).apply()
    }
}

class TvController(private val ctx: Context, private val prefs: Prefs, private val scope: CoroutineScope) {
    val status = MutableStateFlow(Status.Idle)
    val message = MutableStateFlow("")
    val found = MutableStateFlow<List<String>>(emptyList())

    @Volatile private var dadb: Dadb? = null
    @Volatile private var busy = false
    private val lock = Mutex()
    private val ordered = kotlinx.coroutines.channels.Channel<String>(kotlinx.coroutines.channels.Channel.UNLIMITED)
    private var held: Int? = null
    private var heldFast = false
    private var repeatJob: kotlinx.coroutines.Job? = null
    private var watchdog: kotlinx.coroutines.Job? = null
    private var longJob: kotlinx.coroutines.Job? = null
    private var longSent = false
    private val keyQueue = java.util.concurrent.ConcurrentLinkedQueue<Int>()
    private val draining = java.util.concurrent.atomic.AtomicBoolean(false)
    @Volatile private var fastDev: String? = null
    @Volatile private var fastBroken = false
    private val linuxKey = mapOf(19 to 103, 20 to 108, 21 to 105, 22 to 106, 23 to 28,
        24 to 115, 25 to 114, 164 to 113, 4 to 158, 3 to 102, 26 to 116, 85 to 164)

    private fun keyPair(): AdbKeyPair {
        val priv = File(ctx.filesDir, "adbkey")
        val pub = File(ctx.filesDir, "adbkey.pub")
        if (!priv.exists() || !pub.exists()) AdbKeyPair.generate(priv, pub)
        return AdbKeyPair.read(priv, pub)
    }

    private fun localIp(): String? {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val net = cm.activeNetwork ?: return null
        val lp = cm.getLinkProperties(net) ?: return null
        return lp.linkAddresses.map { it.address }
            .firstOrNull { it is Inet4Address && !it.isLoopbackAddress }?.hostAddress
    }

    private fun portOpen(host: String): Boolean = try {
        Socket().use { it.connect(InetSocketAddress(host, 5555), 400); true }
    } catch (e: Exception) { false }

    private suspend fun scan(): List<String> = withContext(Dispatchers.IO) {
        val ip = localIp() ?: return@withContext emptyList()
        val prefix = ip.substringBeforeLast('.') + "."
        coroutineScope {
            (1..254).map { i ->
                async { val h = prefix + i; if (h != ip && portOpen(h)) h else null }
            }.awaitAll().filterNotNull()
        }
    }

    private suspend fun tryConnect(host: String): Boolean {
        status.value = Status.Connecting
        message.value = ""
        val ok = withContext(Dispatchers.IO) {
            try {
                dadb?.close()
                dadb = null
                val d = Dadb.create(host, 5555, keyPair())
                val r = d.shell("echo ok")
                if (r.exitCode == 0) {
                    dadb = d
                    fastDev = try { findInputDevice(d.shell("getevent -pl").allOutput) } catch (e: Exception) { null }
                    fastBroken = false
                    true
                } else { d.close(); false }
            } catch (e: Exception) {
                message.value = e.message ?: "Unknown error"
                false
            }
        }
        if (ok) { prefs.host = host; status.value = Status.Connected }
        else status.value = Status.Failed
        return ok
    }

    private suspend fun cycle() {
        if (busy) return
        busy = true
        try {
            if (localIp() == null) { status.value = Status.Offline; message.value = "Connect to Wi-Fi first"; return }
            val saved = prefs.host
            var savedTried = false
            if (saved != null) {
                savedTried = true
                if (tryConnect(saved)) return
            }
            status.value = Status.Searching
            val hosts = scan()
            found.value = hosts
            if (hosts.isEmpty()) {
                status.value = if (saved != null) Status.Offline else Status.Failed
                message.value = "No TV with ADB port 5555 found. Use manual IP in Settings."
                return
            }
            status.value = Status.Found
            val others = hosts.filter { it != saved }
            val target = when {
                saved != null && saved in hosts && !savedTried -> saved
                others.size == 1 -> others[0]
                else -> null
            }
            if (target != null) tryConnect(target)
            else if (others.isEmpty()) { status.value = Status.Offline }
            else message.value = "Several devices found. Pick one in Settings."
        } finally { busy = false }
    }

    fun start() { status.value = Status.Searching; scope.launch { cycle() } }

    fun ensureConnected() {
        val s = status.value
        if ((s == Status.Offline || s == Status.Failed) && prefs.autoConnect && prefs.host != null) scope.launch { cycle() }
    }

    fun rescan() { scope.launch { cycle() } }

    fun connectTo(host: String) {
        scope.launch {
            if (busy) return@launch
            busy = true
            try { tryConnect(host.trim()) } finally { busy = false }
        }
    }

    fun disconnect() {
        scope.launch(Dispatchers.IO) { try { dadb?.close() } catch (_: Exception) {}; dadb = null }
        prefs.host = null
        found.value = emptyList()
        status.value = Status.Idle
        message.value = ""
    }

    private fun findInputDevice(out: String): String? {
        for (block in out.split("add device").drop(1)) {
            val path = Regex("/dev/input/event\\d+").find(block)?.value ?: continue
            if (listOf("KEY_UP", "KEY_DOWN", "KEY_LEFT", "KEY_RIGHT").all { block.contains(it) }) return path
        }
        return null
    }

    private suspend fun exec(cmd: String): Boolean = lock.withLock {
        val d = dadb
        if (d == null) { message.value = "Not connected"; return@withLock false }
        try {
            val r = d.shell(cmd)
            if (r.exitCode != 0) { message.value = "Command failed: " + r.allOutput.take(80); false }
            else { message.value = ""; true }
        } catch (e: Exception) {
            dadb = null
            status.value = Status.Offline
            message.value = "TV went offline"
            if (prefs.autoConnect) scope.launch { cycle() }
            false
        }
    }

    init {
        scope.launch(Dispatchers.IO) { for (c in ordered) { if (!exec(c)) fastBroken = true } }
    }

    private fun fastOk(code: Int) = prefs.fastKeys && !fastBroken && fastDev != null && code in linuxKey

    /** Finger down: real key-down (TV repeats it while held). Falls back to paced repeats without fast mode. */
    fun press(code: Int) {
        release()
        held = code
        if (code == 23 && !fastOk(code)) {
            // OK: never auto-repeat. Tap = one OK on release, hold = one long-press.
            heldFast = false
            longSent = false
            longJob = scope.launch { delay(500); longSent = true; send("input keyevent --longpress 23") }
            return
        }
        if (fastOk(code)) {
            heldFast = true
            val d = fastDev!!
            val k = linuxKey[code]!!
            ordered.trySend("sendevent $d 1 $k 1 && sendevent $d 0 0 0")
            watchdog = scope.launch { delay(10000); release() }
        } else {
            heldFast = false
            key(code)
            repeatJob = scope.launch {
                delay(500)
                while (true) {
                    if (!draining.get() && keyQueue.isEmpty()) key(code)
                    delay(40)
                }
            }
        }
    }

    /** Finger up: real key-up, stops repeating. */
    fun release() {
        val c = held ?: return
        held = null
        repeatJob?.cancel()
        watchdog?.cancel()
        longJob?.cancel()
        if (c == 23 && !heldFast) {
            if (!longSent) key(23)
            return
        }
        if (heldFast) {
            val d = fastDev ?: return
            val k = linuxKey[c] ?: return
            ordered.trySend("sendevent $d 1 $k 0 && sendevent $d 0 0 0")
        }
    }

    fun send(cmd: String) { scope.launch(Dispatchers.IO) { exec(cmd) } }

    fun key(code: Int) {
        if (keyQueue.size >= 8) return
        keyQueue.add(code)
        kick()
    }

    private fun kick() {
        if (!draining.compareAndSet(false, true)) return
        scope.launch(Dispatchers.IO) {
            try {
                while (true) {
                    val codes = ArrayList<Int>()
                    while (true) { codes.add(keyQueue.poll() ?: break) }
                    if (codes.isEmpty()) break
                    val dev = fastDev
                    if (prefs.fastKeys && !fastBroken && dev != null && codes.all { it in linuxKey }) {
                        val cmd = codes.joinToString(" && ") {
                            val k = linuxKey[it]
                            "sendevent $dev 1 $k 1 && sendevent $dev 0 0 0 && sendevent $dev 1 $k 0 && sendevent $dev 0 0 0"
                        }
                        if (!exec(cmd)) {
                            fastBroken = true
                            exec("input keyevent " + codes.joinToString(" "))
                        }
                    } else exec("input keyevent " + codes.joinToString(" "))
                }
            } finally {
                draining.set(false)
                if (keyQueue.isNotEmpty()) kick()
            }
        }
    }

    fun runAction(i: Int) {
        val v = prefs.actionValue(i)
        when (prefs.actionType(i)) {
            "HOME" -> key(3)
            "BACK" -> key(4)
            "YOUTUBE" -> launchApp("com.google.android.youtube.tv")
            "APP" -> if (v.isNotBlank()) launchApp(v) else message.value = "Set a package name in Settings"
            "CMD" -> if (v.isNotBlank()) send(v) else message.value = "Set a command in Settings"
        }
    }

    private fun launchApp(pkg: String) = send("monkey -p $pkg -c android.intent.category.LAUNCHER 1")
}
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_apple.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#FFF1F3"
        android:pathData="M54,43 C49,39 40,38 35,45 C30,53 33,67 40,75 C44,80 49,81 54,79 C59,81 64,80 68,75 C72,70 75,64 76,60 C76,52 76,46 72,43 C67,39 59,39 54,43 Z" />
    <path android:fillColor="#FFF1F3"
        android:pathData="M54,41 C54,35 58,31 63,30 C63,36 59,40 54,41 Z" />
    <path android:fillColor="#240009"
        android:pathData="M77,45 a7,7 0 1,0 0.01,0 Z" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_back.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFF1F3" android:strokeWidth="1.8" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M15,5 L8,12 L15,19" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_minus.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFF1F3" android:strokeWidth="1.8" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M5,12 L19,12" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_mute.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFF1F3" android:strokeWidth="1.8" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M4,9 h4 l5,-4 v14 l-5,-4 h-4 z M4,4 L20,20" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_playpause.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFF1F3" android:strokeWidth="1.8" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M4,6 L12,12 L4,18 Z M15,6 L15,18 M20,6 L20,18" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_plus.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFF1F3" android:strokeWidth="1.8" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M12,5 L12,19 M5,12 L19,12" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_power.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFF1F3" android:strokeWidth="1.8" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M12,3 L12,11 M6.5,6.5 a8,8 0 1,0 11,0" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/drawable"
cat > "./app/src/main/res/drawable/ic_tv.xml" <<'EOF_AR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFF1F3" android:strokeWidth="1.8" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M5,4 h14 a2,2 0 0 1 2,2 v8 a2,2 0 0 1 -2,2 h-14 a2,2 0 0 1 -2,-2 v-8 a2,2 0 0 1 2,-2 z M8,20 h8 M12,16 v4" />
</vector>
EOF_AR
mkdir -p "./app/src/main/res/mipmap-anydpi-v26"
cat > "./app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml" <<'EOF_AR'
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/maroon_bg" />
    <foreground android:drawable="@drawable/ic_apple" />
</adaptive-icon>
EOF_AR
mkdir -p "./app/src/main/res/mipmap-anydpi"
cat > "./app/src/main/res/mipmap-anydpi/ic_launcher.xml" <<'EOF_AR'
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/maroon_bg" />
    <item android:drawable="@drawable/ic_apple" />
</layer-list>
EOF_AR
mkdir -p "./app/src/main/res/values"
cat > "./app/src/main/res/values/themes.xml" <<'EOF_AR'
<resources>
    <color name="maroon_bg">#240009</color>
    <style name="Theme.AppleRemote" parent="android:Theme.Material.NoActionBar">
        <item name="android:windowBackground">@color/maroon_bg</item>
        <item name="android:statusBarColor">@android:color/transparent</item>
        <item name="android:navigationBarColor">@android:color/transparent</item>
    </style>
</resources>
EOF_AR
mkdir -p "."
cat > "./build.gradle.kts" <<'EOF_AR'
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
EOF_AR
mkdir -p "."
cat > "./gradle.properties" <<'EOF_AR'
org.gradle.jvmargs=-Xmx2g
android.useAndroidX=true
kotlin.code.style=official
EOF_AR
mkdir -p "./gradle/wrapper"
cat > "./gradle/wrapper/gradle-wrapper.properties" <<'EOF_AR'
distributionBase=GRADLE_USER_HOME
distributionPath=wrapper/dists
distributionUrl=https\://services.gradle.org/distributions/gradle-8.7-bin.zip
zipStoreBase=GRADLE_USER_HOME
zipStorePath=wrapper/dists
EOF_AR
mkdir -p "."
cat > "./settings.gradle.kts" <<'EOF_AR'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS); repositories { google(); mavenCentral() } }
rootProject.name = "AppleRemote"
include(":app")
EOF_AR
if ! command -v gradle >/dev/null; then
  curl -sL https://services.gradle.org/distributions/gradle-8.7-bin.zip -o g.zip && unzip -q g.zip && export PATH=$PWD/gradle-8.7/bin:$PATH
fi
gradle assembleDebug --no-daemon
