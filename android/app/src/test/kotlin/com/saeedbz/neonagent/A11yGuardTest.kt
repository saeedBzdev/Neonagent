package com.saeedbz.neonagent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class A11yGuardTest {
    private val self = "com.saeedbz.neonagent"
    private val deny = listOf("org.telegram")

    @Test
    fun ownPackageAndUnknownAreRefused() {
        assertEquals(A11yGuard.REFUSED_SELF, A11yGuard.targetRefusal(self, listOf(self), deny))
        assertEquals(A11yGuard.REFUSED_SELF, A11yGuard.targetRefusal(self, listOf("com.android.settings", self), deny))
        assertEquals(A11yGuard.REFUSED_UNKNOWN, A11yGuard.targetRefusal(self, listOf(null), deny))
        assertEquals(A11yGuard.REFUSED_UNKNOWN, A11yGuard.targetRefusal(self, listOf("com.android.settings", ""), deny))
        assertEquals(A11yGuard.REFUSED_UNKNOWN, A11yGuard.targetRefusal(self, emptyList(), deny))
        assertEquals(A11yGuard.REFUSED_UNKNOWN, A11yGuard.targetRefusal("", listOf("com.android.settings"), deny))
    }

    @Test
    fun denyListStillApplies() {
        assertTrue(A11yGuard.targetRefusal(self, listOf("org.telegram.messenger"), deny)!!.contains("deny list"))
        assertNull(A11yGuard.targetRefusal(self, listOf("com.android.settings", "com.android.settings"), deny))
    }

    @Test
    fun coordinateTapResolvesTheTopmostWindowUnderThePoint() {
        val wins = listOf(
            A11yGuard.Win("com.android.settings", 1, 0, 0, 1080, 2400),
            A11yGuard.Win(self, 5, 0, 1600, 1080, 2400), // permission sheet on top
        )
        assertEquals(self, A11yGuard.packageAt(785, 2100, wins))
        assertEquals("com.android.settings", A11yGuard.packageAt(785, 500, wins))
        assertNull(A11yGuard.packageAt(2000, 500, wins))
        assertEquals(A11yGuard.REFUSED_SELF, A11yGuard.targetRefusal(self, listOf("com.android.settings", A11yGuard.packageAt(785, 2100, wins)), deny))
        assertEquals(A11yGuard.REFUSED_UNKNOWN, A11yGuard.targetRefusal(self, listOf("com.android.settings", A11yGuard.packageAt(2000, 500, wins)), deny))
    }

    private class N(val pkg: String?, val text: String, vararg val kids: N)

    private fun snapshot(root: N, selfPkg: String = self): List<String> {
        val out = ArrayList<String>()
        A11yGuard.walk(root, selfPkg, { it.pkg }, { it.kids.size }, { n, i -> n.kids[i] }) { n, _ ->
            out.add(n.text); true
        }
        return out
    }

    @Test
    fun snapshotDropsOwnNodesIncludingAllowOnce() {
        val tree = N(
            "com.android.settings", "Settings",
            N("com.android.settings", "Wi-Fi"),
            N(self, "sheet", N(self, "Allow once"), N(self, "Deny")),
            N(null, "unknown", N("com.android.settings", "Bluetooth")),
        )
        val s = snapshot(tree)
        assertEquals(listOf("Settings", "Wi-Fi", "Bluetooth"), s)
        assertFalse(s.contains("Allow once"))
    }

    @Test
    fun snapshotOfNeonItselfIsEmptyAndUnknownSelfFailsClosed() {
        assertTrue(snapshot(N(self, "root", N(self, "Allow once"))).isEmpty())
        assertTrue(snapshot(N("com.android.settings", "Wi-Fi"), selfPkg = "").isEmpty())
        assertTrue(A11yGuard.skipNode(self, self))
        assertTrue(A11yGuard.skipNode(self, null))
        assertFalse(A11yGuard.skipNode(self, "com.android.settings"))
    }
}
