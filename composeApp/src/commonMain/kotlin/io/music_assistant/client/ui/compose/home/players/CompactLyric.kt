package io.music_assistant.client.ui.compose.home.players

import io.music_assistant.client.data.model.client.Lyrics

/** Same last timestamp <= clock rule as SyncedLyrics; LRC global offsets are parsed upstream.
 * A seek recomputes immediately; the queue clock itself freezes while paused.
 * Plain text is never misrepresented as time-synchronised lyrics.
 */
internal fun compactLyric(lyrics: Lyrics?, positionSec: Double, offsetMs: Int = 0): String? =
    (lyrics as? Lyrics.Synced)?.lines?.lastOrNull {
        it.timeMs <= (positionSec * 1000).toLong() + offsetMs
    }?.text?.takeIf { it.isNotBlank() }
