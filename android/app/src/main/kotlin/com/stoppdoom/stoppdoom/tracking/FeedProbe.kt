package com.stoppdoom.stoppdoom.tracking

// Candidate resource names. Qualify with the active package before matching.
internal enum class Host(val pkg: String, val pager: Set<String>, val controls: Set<String>) {
    REELS("com.instagram.android", setOf("clips_viewer_view_pager", "clips_viewer_pager"),
        setOf("clips_like_button", "clips_action_bar", "clips_video_container")),
    SHORTS("com.google.android.youtube", setOf("reel_recycler", "reel_watch_sequence_pager"),
        setOf("reel_player_page_container", "reel_like_button", "reel_watch_player"))
}

internal enum class Surface { OUTSIDE, UNKNOWN, CANDIDATE, FEED }

private val commentIds = setOf("comments_bottom_sheet", "comments_list", "comment_thread")
private val panelIds = setOf("engagement_panel", "bottom_sheet_container")

internal fun hasFeedOverlay(host: Host, ids: Set<String>): Boolean =
    ids.any { it in commentIds } ||
        (host == Host.SHORTS && "engagement_panel" in ids) ||
        (ids.any { it in panelIds } && ids.any { it in host.pager || it in host.controls })

internal fun classify(host: Host, ids: Set<String>, complete: Boolean): Surface {
    if (!complete || ids.any { it in commentIds || it in panelIds }) return Surface.UNKNOWN
    if (host == Host.SHORTS && ids.none { it in host.pager } &&
        "home_tabs_bar" in ids && "results" in ids) return Surface.OUTSIDE
    if (ids.none { it in host.pager } && ids.any { it in setOf("direct_thread_recycler_view", "feed_tab", "watch_player", "watch_while_activity_root_view") }) return Surface.OUTSIDE
    if (ids.none { it in host.pager }) return Surface.UNKNOWN
    return if (ids.any { it in host.controls }) Surface.FEED else Surface.CANDIDATE
}

// Inputs are settled, single-page indices from the qualified host pager.
// A temporary loss of structural evidence hides the probe but retains its baseline.
internal class FeedProbe {
    private var host: Host? = null
    private var page: Int? = null
    var pending: Pair<Host, Int>? = null
        private set
    var count = 0
        private set

    // Only a changed target starts a new settle deadline. Repeated layout
    // updates for that target must not postpone confirmation indefinitely.
    fun propose(next: Host, index: Int, visible: Boolean): Boolean {
        val target = next to index
        if (pending == target || (pending == null && visible && host == next && page == index)) return false
        pending = target
        return true
    }

    fun rebase(next: Host, index: Int?): Boolean {
        if (host != next || page == null) return false
        pending = null
        if (index != null) page = index
        return true
    }

    fun suspendObservation() { pending = null }

    fun exit() {
        suspendObservation()
        host = null
        page = null
        count = 0
    }

    fun confirm() {
        val (next, index) = pending ?: return
        pending = null
        if (next != host) exit()
        if (page != index) count++
        host = next
        page = index
    }
}

// Recycler hosts can expose no adapter index. Accept one settled, aligned page
// after approximately one viewport of net vertical movement on that pager.
internal class SnappedPager {
    private var distance = 0L
    private var position = 0
    private var initialized = false

    fun move(delta: Int) { distance += delta }
    fun cancelMotion() { distance = 0 }
    fun reset() { distance = 0; position = 0; initialized = false }

    fun settle(height: Int): Int {
        require(height > 0)
        val fraction = distance.toDouble() / height
        if (initialized && kotlin.math.abs(fraction) in 0.80..1.20) {
            position += if (distance > 0) 1 else -1
        }
        initialized = true
        distance = 0
        return position
    }
}
