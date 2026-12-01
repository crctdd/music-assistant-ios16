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
import io.music_assistant.client.data.model.client.*
import io.music_assistant.client.data.model.client.PlayerDataFixtures.toQueue
import io.music_assistant.client.data.model.client.PlayerDataFixtures.toQueueTrack
import io.music_assistant.client.ui.compose.common.PlayerColors
import com.russhwolf.settings.MapSettings
import io.music_assistant.client.settings.SettingsRepository
import org.koin.compose.KoinIsolatedContext
import org.koin.dsl.koinApplication
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.unit.IntSize
import org.koin.dsl.module
import kotlin.test.Test
import kotlin.test.assertTrue

class PlayerRegression70Test {
    private fun fixture() = PlayerDataFixtures.playerData(listOf(AppMediaItemFixtures.track()
        .copy(uri = "library://track/layout70").toQueueTrack()).toQueue()).let {
        it.copy(player = it.player.copy(canSetVolume = true, volumeControl = "native"))
    }
    @Test fun compactKeepsArtworkTextAndThreeButtons() = runComposeUiTest {
        val item = fixture()
        setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) { MaterialTheme {
            Box(Modifier.width(393.dp).height(84.dp)) {
                CompactPlayerItem(Modifier.fillMaxWidth(), item, PlayerColors(Color.Gray, Color.Black), sendSpinState = null)
            }
        } } }
        val plays = onNodeWithTag("primary-play", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue(plays.width >= 39f && plays.right <= 393f)
        val clicks = onAllNodes(hasClickAction(), useUnmergedTree = true).fetchSemanticsNodes()
        assertTrue(clicks.size == 3, "mini must expose previous/play/next: ${clicks.size}")
        val art = onAllNodes(hasContentDescription(item.player.currentMedia?.title.orEmpty()), useUnmergedTree = true).fetchSemanticsNodes()
        assertTrue(art.any { it.boundsInRoot.width >= 48f }, "mini cover must not be squeezed out")
    }
    @Test fun fullExpandedPageVolumeVisibleWithoutScrolling() = fullPage(false)
    @Test fun queueTopKeepsMiniTransport() = fullPage(true)
    private fun fullPage(queueExpanded: Boolean) = runComposeUiTest {
        val item = fixture()
        // The real overflow menu observes SettingsRepository, even while closed.
        // Supply its actual implementation with memory stores; do not use inspection mode
        // (which would bypass the production dependency and preference observation).
        val settingsModule = module { single { SettingsRepository(MapSettings(), MapSettings()) } }
        val context = koinApplication { modules(settingsModule) }
        try {
        setContent { KoinIsolatedContext(context) {
            // Box constraints alone do not change adaptive window breakpoints. With
            // Density(1f), the simulator's pixel width otherwise looks like a tablet.
            val platformWindow = LocalWindowInfo.current
            val phoneWindow = object : WindowInfo by platformWindow {
                override val containerSize = IntSize(393, 852)
            }
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalWindowInfo provides phoneWindow) { MaterialTheme {
            Box(Modifier.width(393.dp).height(852.dp).padding(top = 59.dp, bottom = 34.dp)) {
                ExpandedPlayerPage(item, PlayerColors(Color.Gray, Color.Black), onSelectPlayer = {},
                    onDspButton = null, onSleepTimerButton = null, onAnnounceButton = null, onAmbientSoundButton = null,
                    playerAction = { _, _ -> }, onFavoriteChange = { _, _ -> }, onClose = {}, queueAction = {},
                    allPlayers = listOf(item), moveToPlayer = {}, isWideScreen = false, sendspinState = null,
                    isQueueExpanded = queueExpanded, onExpandQueue = {}, contentPadding = PaddingValues(),
                    isCurrentPage = true, livePositionFlow = null, lyricsAvailable = true)
            }
        } } } }
        waitForIdle()
        if (!queueExpanded) {
            val volume = onNodeWithTag("full-player-volume", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            val art = onNodeWithTag(FullPlayerSemantics.ARTWORK_TAG, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            val queue = onNodeWithTag("page-queue", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            assertTrue(art.width >= 220f, "large artwork remains: $art")
            assertTrue(volume.height >= 36f && volume.bottom <= queue.top && queue.bottom <= 818f,
                "same viewport, no scroll: art=$art volume=$volume queue=$queue")
            println("FULL_EXPANDED_PAGE_70 artwork=$art volume=$volume queue=$queue")
        } else {
            onNodeWithTag("primary-play", useUnmergedTree = true).assertIsDisplayed()
            assertTrue(onAllNodes(hasClickAction(), useUnmergedTree = true).fetchSemanticsNodes().size >= 3)
        }
        } finally { context.close() }
    }
}
