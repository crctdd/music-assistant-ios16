package io.music_assistant.client.ui.compose.home.players

import io.music_assistant.client.data.model.client.LrcLine
import io.music_assistant.client.data.model.client.Lyrics
import kotlin.test.*

class CompactLyricTest {
    private val lyrics = Lyrics.Synced(listOf(LrcLine(1000, "第一行"), LrcLine(3000, "第二行")))
    @Test fun clockSeekAndPause() {
        assertNull(compactLyric(lyrics, 0.5))
        assertEquals("第一行", compactLyric(lyrics, 1.0))
        assertEquals("第二行", compactLyric(lyrics, 3.0))
        assertEquals("第一行", compactLyric(lyrics, 1.2)) // seek backwards
        repeat(3) { assertEquals("第一行", compactLyric(lyrics, 1.2)) } // frozen paused clock
        assertEquals("第二行", compactLyric(lyrics, 2.8, 200))
    }
    @Test fun absentPlainAndInstrumentalDoNotReserveSpace() {
        assertNull(compactLyric(null, 10.0))
        assertNull(compactLyric(Lyrics.Plain("无同步时间"), 10.0))
        assertNull(compactLyric(Lyrics.Synced(emptyList()), 10.0))
    }
}
