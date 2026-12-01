@file:OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
package io.music_assistant.client.ui.compose.home.players

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.*
import androidx.compose.ui.unit.Density
import io.music_assistant.client.data.PlaybackHistoryTrack
import io.music_assistant.client.ui.compose.common.ExtractedColors
import io.music_assistant.client.ui.compose.common.ExtractedColorsSource
import kotlin.test.*

class HistoryRegression74Test {
    @Test fun titleChangesDoNotResizePanelAndArtworkUrlReachesPaletteSource() = runComposeUiTest {
        val requested = mutableListOf<String>()
        val source = object : ExtractedColorsSource {
            override fun peek(imageUrl: String): ExtractedColors? { requested += imageUrl; return null }
            override suspend fun fetch(imageUrl: String): ExtractedColors {
                requested += imageUrl
                return ExtractedColors(Color.Blue, Color.Blue, Color.White, Color.Black)
            }
        }
        var long by mutableStateOf(false)
        var played: PlaybackHistoryTrack? = null
        setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) { MaterialTheme {
            PlaybackHistoryDialog(
                tracks = listOf(PlaybackHistoryTrack("library", "1", if (long) "很长的歌曲名称".repeat(20) else "短歌", "歌手")),
                status = "ready", artworkUrl = "https://example.invalid/artwork", colorsSource = source,
                dynamicColorsEnabled = true, onDismiss = {}, onRefresh = {}, onPlay = { played = it },
            )
        } } }
        waitForIdle()
        val before = onNodeWithTag("history-panel").fetchSemanticsNode().boundsInRoot
        runOnIdle { long = true }
        waitForIdle()
        val after = onNodeWithTag("history-panel").fetchSemanticsNode().boundsInRoot
        assertEquals(before.size, after.size)
        assertTrue(requested.contains("https://example.invalid/artwork"))
        onNodeWithText("很长的歌曲名称".repeat(20)).performClick()
        runOnIdle { assertEquals("library://track/1", played?.uri) }
    }
}
