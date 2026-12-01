package io.music_assistant.client.data

import io.music_assistant.client.api.Request
import io.music_assistant.client.data.model.server.ServerMediaItem
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/** Read-only MA playlog, current authenticated user across queues; no local observation or writes. */
object PlaybackHistory {
    fun request() = Request("music/recently_played_items", buildJsonObject {
        put("limit", JsonPrimitive(200))
        put("media_types", JsonArray(listOf(JsonPrimitive("track"))))
        put("fully_played_only", JsonPrimitive(false))
    })

    fun references(rows: List<ServerMediaItem>, imageUrl: (ServerMediaItem) -> String? = { null }): List<PlaybackHistoryTrack> = rows
        .filter { it.mediaType == "track" && it.available != false && safeIdentity(it.provider, it.itemId) }
        .distinctBy { it.provider to it.itemId }
        .take(200)
        .map { PlaybackHistoryTrack(it.provider, it.itemId, it.name, it.artists?.joinToString(" · ") { artist -> artist.name }.orEmpty(), imageUrl(it)) }
}

/** Transient server history reference, not a local persistence store. */
data class PlaybackHistoryTrack(val provider: String, val itemId: String, val name: String, val artist: String, val imageUrl: String? = null) {
    val uri: String get() = "$provider://track/$itemId"
}

internal fun safeIdentity(provider: String, itemId: String): Boolean =
    Regex("[A-Za-z0-9_-]+").matches(provider) && itemId.isNotBlank() &&
        !itemId.contains("://") && !itemId.contains('?') && !itemId.contains('#')
