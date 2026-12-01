@file:OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.*
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.Color
import io.music_assistant.client.data.model.client.PlayerDataFixtures
import kotlin.test.Test
import kotlin.test.assertTrue

class PlayerLayoutMeasureTest {
    @Test fun originalSevenKeysFitPhone() = measure(358, 740, 1f)
    @Test fun originalSevenKeysFitSmallPhone() = measure(320, 568, 1f)
    @Test fun narrowPaneAndLargeTextUseBoundedRows() = measure(240, 480, 2f)
    @Test fun largeTextPhoneRetainsIconRow() = measure(393, 650, 2f)
    private fun measure(width: Int, height: Int, fontScale: Float) = runComposeUiTest {
        setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, fontScale)) {
                MaterialTheme {
                    Column(Modifier.width(width.dp).height(height.dp).testTag("panel")) {
                        SevenKeyPlayerRow(
                            heart = { Box(Modifier.size(40.dp)) },
                            transport = { PlayerControls(it, PlayerDataFixtures.playerData(), { _, _ -> }, true, 52.dp) },
                            lyrics = { Box(Modifier.size(40.dp)) },
                        )
                        PlayerControls(Modifier.fillMaxWidth().testTag("mini"), PlayerDataFixtures.playerData(), { _, _ -> }, false, 48.dp)
                    }
                }
            }
        }
        val panel = onNodeWithTag("panel").fetchSemanticsNode().boundsInRoot
        for (tag in listOf("seven-key-panel", "main-transport", "server-heart", "lyrics-slot", "mini")) {
            val bounds = onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot
            assertTrue(bounds.left >= panel.left && bounds.right <= panel.right, "$tag overflows $bounds vs $panel")
            assertTrue(bounds.top >= panel.top && bounds.bottom <= panel.bottom, "$tag vertically overflows")
        }
        val heart = onNodeWithTag("server-heart").fetchSemanticsNode().boundsInRoot
        val lyrics = onNodeWithTag("lyrics-slot").fetchSemanticsNode().boundsInRoot
        val transport = onNodeWithTag("main-transport").fetchSemanticsNode().boundsInRoot
        if (width >= 292) {
            assertTrue(heart.right <= transport.left && transport.right <= lyrics.left, "Seven-key regions overlap")
        } else assertTrue(heart.top >= transport.bottom && lyrics.top >= transport.bottom)
    }
}
