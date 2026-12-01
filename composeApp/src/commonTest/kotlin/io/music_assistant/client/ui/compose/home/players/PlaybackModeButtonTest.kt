@file:OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.*
import androidx.compose.ui.unit.dp
import io.music_assistant.client.data.model.client.PlayerDataFixtures
import io.music_assistant.client.data.model.client.RepeatMode
import io.music_assistant.client.ui.compose.common.action.PlayerAction
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class PlaybackModeButtonTest {
    @Test fun targetRepeatRequestsPreserveExactProtocolMode() {
        assertEquals(RepeatMode.ONE, repeatPredecessor(RepeatMode.OFF))
        assertEquals(RepeatMode.OFF, repeatPredecessor(RepeatMode.ALL))
        assertEquals(RepeatMode.ALL, repeatPredecessor(RepeatMode.ONE))
    }
    @Test fun independentShuffleRepeatAndHistory() = runComposeUiTest {
        val actions = mutableListOf<PlayerAction>()
        var historyOpened = false
        setContent {
            MaterialTheme {
                PlayerControls(Modifier.width(310.dp), PlayerDataFixtures.playerData(),
                    { _, a -> actions.add(a) }, mainButtonSize = 52.dp,
                    fullPlayerMode = true, onOpenHistory = { historyOpened = true })
            }
        }
        onNodeWithContentDescription("历史播放歌曲").performClick()
        assertTrue(historyOpened)
        onNodeWithContentDescription("播放模式").performClick()
        onNodeWithText("随机播放", substring = true).performClick()
        assertEquals(PlayerAction.ToggleShuffle(false), actions.last())
        onNodeWithText("单曲循环", substring = true).performClick()
        assertEquals(PlayerAction.ToggleRepeatMode(RepeatMode.ALL), actions.last())
        assertEquals(2, actions.size)
    }
}
