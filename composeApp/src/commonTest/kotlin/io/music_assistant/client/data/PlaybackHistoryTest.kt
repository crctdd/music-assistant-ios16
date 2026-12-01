package io.music_assistant.client.data

import io.music_assistant.client.api.Answer
import io.music_assistant.client.data.model.server.ServerMediaItem
import io.music_assistant.client.utils.myJson
import kotlinx.serialization.json.*
import kotlin.test.*

class PlaybackHistoryTest {
    @Test fun requestMatchesInstalledReadOnlyContract() {
        val request = PlaybackHistory.request()
        assertEquals("music/recently_played_items", request.command)
        assertEquals(200, request.args!!["limit"]!!.jsonPrimitive.int)
        assertEquals(false, request.args!!["fully_played_only"]!!.jsonPrimitive.boolean)
        assertEquals("track", request.args!!["media_types"]!!.jsonArray.single().jsonPrimitive.content)
        assertFalse(request.args!!.containsKey("userid")) // authenticated user, never another user
        assertFalse(request.args!!.containsKey("queue_id")) // explicit all-device default
    }
    @Test fun realItemMappingShapeDoesNotRequireFullTrackOrPersistStreamUri() {
        val answer = Answer(myJson.parseToJsonElement("""{"result":[{"item_id":"42","provider":"library","media_type":"track","name":"Song","image":null,"available":true},{"item_id":"42","provider":"library","media_type":"track","name":"Song"},{"item_id":"9","provider":"library","media_type":"album","name":"Album"},{"item_id":"x?token=secret","provider":"https","media_type":"track","name":"Unsafe"}]}""").jsonObject)
        val rows = answer.resultAs<List<ServerMediaItem>>()!!
        val tracks = PlaybackHistory.references(rows)
        assertEquals(1, tracks.size)
        assertEquals("library://track/42", tracks.single().uri)
        assertFalse(tracks.toString().contains("secret"))
    }
    @Test fun malformedHistoryIsNotSuccessfulEmptyHistory() {
        val answer = Answer(myJson.parseToJsonElement("""{"result":{"error":"denied"}}""").jsonObject)
        assertNull(answer.resultAs<List<ServerMediaItem>>())
    }
    @Test fun unavailableTracksExcludedAndCapacityLimited() {
        val rows = (0..250).map { ServerMediaItem(it.toString(), "library", "Song", mediaType = "track") }
        assertEquals(200, PlaybackHistory.references(rows).size)
        assertTrue(PlaybackHistory.references(listOf(rows.first().copy(available = false))).isEmpty())
    }
}
