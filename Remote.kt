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
                if (r.exitCode == 0) { dadb = d; true } else { d.close(); false }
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

    fun send(cmd: String) {
        scope.launch(Dispatchers.IO) {
            lock.withLock {
                val d = dadb
                if (d == null) { message.value = "Not connected"; return@withLock }
                try {
                    val r = d.shell(cmd)
                    message.value = if (r.exitCode != 0) "Command failed: " + r.allOutput.take(80) else ""
                } catch (e: Exception) {
                    dadb = null
                    status.value = Status.Offline
                    message.value = "TV went offline"
                    if (prefs.autoConnect) scope.launch { cycle() }
                }
            }
        }
    }

    fun key(code: Int) = send("input keyevent $code")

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
