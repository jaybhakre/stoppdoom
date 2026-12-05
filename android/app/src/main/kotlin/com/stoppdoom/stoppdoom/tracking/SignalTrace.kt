package com.stoppdoom.stoppdoom.tracking

import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityEvent

/** Temporary handset diagnostics. Only compiled, host-owned resource names may leave the process. */
internal class SignalTrace(private val context: Context) {
    private val tag = "StoppdoomSignal"
    val enabled get() = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 &&
        Log.isLoggable(tag, Log.DEBUG)
    private val names = mutableMapOf<Pair<Host, String>, String?>()
    private val pattern = Regex("[a-z][a-z0-9_]{0,79}")
    private val last = mutableMapOf<String, Pair<String, Long>>()

    private fun name(host: Host, id: String): String? {
        if (!pattern.matches(id)) return null
        val key = host to id
        if (!names.containsKey(key)) {
            if (names.size >= 1024) return null
            val res = runCatching { context.packageManager.getResourcesForApplication(host.pkg) }.getOrNull() ?: return null
            val valid = res.getIdentifier(id, "id", host.pkg) != 0
            names[key] = id.takeIf { valid }
        }
        return names[key]
    }

    fun message(key: String, value: String) {
        if (!enabled) return
        val now = SystemClock.elapsedRealtime()
        val prev = last[key]
        if (prev != null && now - prev.second < (if (prev.first == value) 3000 else 120)) return
        last[key] = value to now
        Log.d(tag, "$key $value")
    }

    fun event(host: Host, e: AccessibilityEvent) {
        if (!enabled) return
        val paging = e.eventType == AccessibilityEvent.TYPE_VIEW_SCROLLED || e.eventType == AccessibilityEvent.TYPE_VIEW_SELECTED
        val info = if (paging) {
            val source = e.source
            val id = source?.viewIdResourceName?.takeIf { source.packageName == host.pkg && it.startsWith("${host.pkg}:id/") }
            "src=${id?.let { name(host, it.substringAfter(":id/")) }} range=${e.fromIndex}..${e.toIndex} current=${e.currentItemIndex} dy=${if (android.os.Build.VERSION.SDK_INT >= 28) e.scrollDeltaY else 0}"
        } else ""
        message("event/${host.name}/${e.eventType}", info)
    }

    fun tree(host: Host, ids: Set<String>, visited: Int, complete: Boolean, page: Int?, surface: Surface) {
        if (!enabled) return
        val known = ids.mapNotNull { name(host, it) }.sorted().take(110)
        message("tree/${host.name}", "surface=$surface complete=$complete visited=$visited page=$page ids=${known.joinToString(",")}")
    }
}
