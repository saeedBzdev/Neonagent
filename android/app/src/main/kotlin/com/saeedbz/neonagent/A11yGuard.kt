package com.saeedbz.neonagent

/**
 * Pure (Android-free) guard and snapshot-filter logic for the accessibility
 * service, so it can be unit-tested on the JVM (android/app/src/test).
 *
 * Fail closed: an action is refused when its target is NeonAgent itself
 * (so the agent can never press its own permission sheet) or when the
 * target app cannot be determined.
 */
object A11yGuard {
    const val REFUSED_SELF = "error: refused: target is NeonAgent itself"
    const val REFUSED_UNKNOWN = "error: refused: target app unknown"
    const val SELF_FOREGROUND = "NeonAgent is in the foreground; target app not visible"

    /** A window as seen by getWindows(): its app, z-order and screen bounds. */
    data class Win(val pkg: String?, val layer: Int, val left: Int, val top: Int, val right: Int, val bottom: Int) {
        fun contains(x: Int, y: Int) = x >= left && x < right && y >= top && y < bottom
    }

    /** Why [pkg] may not be acted on (own package / unknown), or null. */
    fun packageRefusal(selfPkg: String, pkg: String?): String? {
        val p = pkg?.trim() ?: ""
        if (p.isEmpty() || selfPkg.isBlank()) return REFUSED_UNKNOWN
        if (p.equals(selfPkg, ignoreCase = true)) return REFUSED_SELF
        return null
    }

    /** Same rule as the app's isDenied(). */
    fun deniedReason(pkg: String, deny: List<String>): String? {
        val p = pkg.lowercase()
        if (p.isEmpty()) return null
        val hit = deny.any { d -> d.isNotBlank() && p.contains(d.trim().lowercase()) }
        return if (hit) "error: refused: foreground app $pkg is on the deny list" else null
    }

    /**
     * Checks every package an action touches (the active window, the target
     * node, the window under each point). Own package or unknown first, then
     * the deny list. Null means the action may go ahead.
     */
    fun targetRefusal(selfPkg: String, pkgs: List<String?>, deny: List<String>): String? {
        if (pkgs.isEmpty()) return REFUSED_UNKNOWN
        for (p in pkgs) packageRefusal(selfPkg, p)?.let { return it }
        for (p in pkgs) deniedReason(p!!, deny)?.let { return it }
        return null
    }

    /** Package of the topmost window (highest layer) containing (x,y), or null. */
    fun packageAt(x: Int, y: Int, wins: List<Win>): String? =
        wins.filter { it.contains(x, y) }.maxByOrNull { it.layer }?.pkg?.takeIf { it.isNotBlank() }

    /** True when a node of [nodePkg] must not enter the snapshot (own package or unknown). */
    fun skipNode(selfPkg: String, nodePkg: String?): Boolean = packageRefusal(selfPkg, nodePkg) != null

    /**
     * Walks a node tree depth-first, skipping NeonAgent's own nodes with
     * their whole subtree; a node of unknown package is not shown but its
     * children are still checked one by one. [visit] returns true when it
     * emitted the node (children are then indented one level deeper), false
     * when it did not (children are still walked) and null to skip the
     * node's subtree (invisible, or the node limit was reached). With no own
     * package to compare against nothing is walked (fail closed).
     */
    fun <N> walk(
        root: N?,
        selfPkg: String,
        pkgOf: (N) -> String?,
        childCount: (N) -> Int,
        childAt: (N, Int) -> N?,
        visit: (N, Int) -> Boolean?,
    ) {
        if (selfPkg.isBlank()) return
        fun go(n: N?, depth: Int) {
            if (n == null) return
            val p = pkgOf(n)?.trim() ?: ""
            if (p.isNotEmpty() && p.equals(selfPkg, ignoreCase = true)) return
            var d = depth
            if (p.isNotEmpty()) {
                when (visit(n, depth)) {
                    null -> return // not visible / limit reached: skip subtree
                    true -> d = depth + 1
                    false -> {}
                }
            }
            for (i in 0 until childCount(n)) go(childAt(n, i), d)
        }
        go(root, 0)
    }
}
