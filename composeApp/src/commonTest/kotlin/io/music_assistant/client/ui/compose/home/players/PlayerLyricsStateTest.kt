package io.music_assistant.client.ui.compose.home.players

import io.music_assistant.client.data.model.client.AppMediaItemFixtures
import io.music_assistant.client.data.model.client.LrcLine
import io.music_assistant.client.data.model.client.Lyrics
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.runCurrent
import kotlin.test.*

class PlayerLyricsStateTest {
    @Test fun fallbackIsSharedAndRequestedOnlyOnce() = runTest {
        var calls = 0
        val lines = Lyrics.Synced(listOf(LrcLine(1000, "first"), LrcLine(3000, "next")))
        val state = PlayerLyricsState(backgroundScope) { calls++; Result.success(lines) }
        val track = AppMediaItemFixtures.track()
        state.load(track); state.load(track)
        runCurrent()
        assertEquals(1, calls)
        state.offset(track, 200)
        val entry = state.entries.value.getValue(state.key(track))
        assertEquals(lines, entry.lyrics)
        assertEquals("next", compactLyric(entry.lyrics, 2.8, entry.offsetMs))
        assertEquals("first", compactLyric(entry.lyrics, 1.2, entry.offsetMs))
        repeat(3) { assertEquals("first", compactLyric(entry.lyrics, 1.2, entry.offsetMs)) }
        state.load(track); runCurrent()
        assertEquals(1, calls)
        assertEquals(200, state.entries.value.getValue(state.key(track)).offsetMs)
        state.offset(track, 9000)
        assertEquals(2000, state.entries.value.getValue(state.key(track)).offsetMs)
    }
    @Test fun missingOrFailedLyricsDoNotPollOrInventLines() = runTest {
        var calls = 0
        val state = PlayerLyricsState(backgroundScope) { calls++; Result.failure(IllegalStateException("offline")) }
        val track = AppMediaItemFixtures.track()
        state.load(track); runCurrent(); state.load(track); runCurrent()
        assertEquals(1, calls)
        assertNull(compactLyric(state.entries.value.getValue(state.key(track)).lyrics, 42.0))
    }
}
