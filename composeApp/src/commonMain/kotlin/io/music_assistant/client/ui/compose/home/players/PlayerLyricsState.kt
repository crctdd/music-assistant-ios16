package io.music_assistant.client.ui.compose.home.players

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf
import io.music_assistant.client.data.model.client.Lyrics
import io.music_assistant.client.data.model.client.items.Track
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** Screen-owned, bounded read-only metadata cache. No polling and no playback commands. */
class PlayerLyricsState(
    private val scope: CoroutineScope,
    private val fetch: suspend (Track) -> Result<Lyrics?>,
) {
    data class Entry(val lyrics: Lyrics? = null, val offsetMs: Int = 0)
    private val mutable = MutableStateFlow<Map<String, Entry>>(emptyMap())
    val entries: StateFlow<Map<String, Entry>> = mutable
    private val pending = mutableSetOf<String>()
    fun key(track: Track): String = "${track.provider}/${track.itemId}"

    fun load(track: Track) {
        val key = key(track)
        if (key in mutable.value || key in pending) return
        pending += key
        put(key, Entry(track.lyrics))
        if (track.lyrics != null) { pending -= key; return }
        scope.launch {
            try {
                val lyrics = fetch(track).getOrNull()
                // An evicted answer must not replace a newer entry or grow the cache.
                mutable.value[key]?.let { put(key, it.copy(lyrics = lyrics)) }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                // Keep the subtitle fallback; no automatic retries or network loop.
            } finally { pending -= key }
        }
    }
    fun offset(track: Track, ms: Int) {
        val key = key(track)
        val entry = mutable.value[key] ?: Entry(track.lyrics)
        put(key, entry.copy(offsetMs = ms.coerceIn(-2000, 2000)))
    }
    private fun put(key: String, entry: Entry) {
        mutable.value = (mutable.value - key + (key to entry)).entries.toList()
            .takeLast(8).associate { it.toPair() }
    }
}

internal val LocalPlayerLyricsState = staticCompositionLocalOf<PlayerLyricsState?> { null }
internal val LocalPlayerLyricsTrack = staticCompositionLocalOf<Track?> { null }

@Composable
internal fun rememberPlayerLyrics(track: Track?, state: PlayerLyricsState? = LocalPlayerLyricsState.current): PlayerLyricsState.Entry {
    if (track == null || state == null) return PlayerLyricsState.Entry(track?.lyrics)
    LaunchedEffect(state, track.provider, track.itemId, track.lyrics) { state.load(track) }
    val entries by state.entries.collectAsState()
    return entries[state.key(track)] ?: PlayerLyricsState.Entry(track.lyrics)
}
