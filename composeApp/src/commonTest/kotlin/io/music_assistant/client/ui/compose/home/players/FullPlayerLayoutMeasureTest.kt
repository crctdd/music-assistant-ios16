@file:OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.*
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import io.music_assistant.client.data.model.client.PlayerDataFixtures
import io.music_assistant.client.data.model.client.PlayerDataFixtures.toQueue
import io.music_assistant.client.data.model.client.PlayerDataFixtures.toQueueTrack
import io.music_assistant.client.data.model.client.AppMediaItemFixtures
import io.music_assistant.client.data.model.client.PlayerType
import io.music_assistant.client.ui.compose.common.PlayerColors
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertTrue

/** Production full page AND production volume; 852dp phone minus header, badges, queue, insets. */
class FullPlayerLayoutMeasureTest {
    @Test fun phonePage() = measure(393, 590, 1f, false, false)
    @Test fun remotePageWithVolume() = measure(393, 590, 1f, false, true)
    @Test fun groupPageWithVolume() = measure(393, 590, 1f, true, true)
    @Test fun remotePageShortLargeText() = measure(320, 340, 2f, false, true)
    @Test fun phoneShortLargeText() = measure(320, 340, 2f, false, false)
    private fun measure(width: Int, height: Int, scale: Float, group: Boolean, volume: Boolean) = runComposeUiTest {
        val fixture = PlayerDataFixtures.playerData(listOf(AppMediaItemFixtures.track().copy(uri = "library://track/layout-test").toQueueTrack()).toQueue())
        val item = fixture.copy(player = fixture.player.copy(
            type = if (group) PlayerType.GROUP else PlayerType.PLAYER,
            canSetVolume = volume, volumeControl = if (volume) "native" else "none",
            groupVolume = if (group) 40f else null,
        ))
        val colors = PlayerColors(Color.Gray, Color.Black)
        setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale)) {
                MaterialTheme {
                    Box(Modifier.width(width.dp).height(height.dp)) {
                        FullPlayerItem(
                            modifier = Modifier.fillMaxSize(), item = item, colors = colors,
                            playerAction = { _, _ -> }, onFavoriteChange = { _, _ -> },
                            livePositionFlow = null, lyricsAvailable = true,
                            volumeContent = { PlayerVolumeControls(item, colors) { _, _ -> } },
                        )
                    }
                }
            }
        }
        fun bounds(tag: String) = onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val art = bounds(FullPlayerSemantics.ARTWORK_TAG)
        assertTrue(art.width >= 220f, "Artwork must stay large, not the old 160dp: $art")
        assertTrue(abs(art.width - art.height) < 1f && abs(art.center.x - width / 2f) < 1f, "square centered artwork: $art")
        if (scale == 1f) {
            val volumeBounds = bounds("full-player-volume")
            assertTrue(volumeBounds.height >= 36f && volumeBounds.bottom <= height, "normal phone volume fully visible without scrolling: $volumeBounds")
        } else onNodeWithTag("seven-key-panel").performScrollTo()
        val controls = bounds("seven-key-panel")
        val play = bounds("primary-play")
        assertTrue(controls.left >= 0 && controls.right <= width, "full page width overflow: $controls")
        assertTrue(abs(play.center.x - width / 2f) <= 3f, "play must be on page center: $play")
        val heart = bounds("server-heart")
        val lyrics = bounds("lyrics-slot")
        val transport = bounds("main-transport")
        assertTrue(heart.right <= transport.left && transport.right <= lyrics.left, "seven-key overlap")
        assertTrue(abs((play.center.x-heart.center.x)-(lyrics.center.x-play.center.x)) <= 3f, "asymmetric seven-key spacing")
        // Actual button descendants, not merely the three outer regions used by build66.
        val hits = onNodeWithTag("seven-key-panel").fetchSemanticsNode().let { node ->
            fun collect(n: androidx.compose.ui.semantics.SemanticsNode): List<androidx.compose.ui.geometry.Rect> =
                if (n.config.contains(androidx.compose.ui.semantics.SemanticsActions.OnClick)) listOf(n.boundsInRoot)
                else n.children.flatMap { collect(it) }
            collect(node).sortedBy { it.center.x }
        }
        assertTrue(hits.size == 7, "expected seven real clickable controls, got ${hits.size}")
        hits.zipWithNext().forEach { (a, b) ->
            val gap = b.center.x - a.center.x
            assertTrue(gap in 35f..70f, "adjacent centers too tight or isolated: $gap")
        }
        onNodeWithTag("full-player-volume").performScrollTo()
        val vol = bounds("full-player-volume")
        val lastControls = bounds("seven-key-panel")
        assertTrue(vol.top - lastControls.bottom in 0f..16f, "hundreds of dp blank before volume: $vol vs $lastControls")
        assertTrue(vol.bottom <= height + 1f, "volume cannot be reached by scrolling")
        println("FULL_PLAYER_MEASUREMENT width=$width height=$height font=$scale group=$group volume=$volume artwork=$art play=$play controls=$controls volumeBounds=$vol")
    }
}
