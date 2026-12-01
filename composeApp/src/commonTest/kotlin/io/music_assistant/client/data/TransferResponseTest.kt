package io.music_assistant.client.data

import io.music_assistant.client.api.Answer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class TransferResponseTest {
    @Test fun transportSuccessWithRpcErrorCannotChangeTarget() {
        val answer = Answer(Json.parseToJsonElement("""{"message_id":"1","error_code":9,"details":"Unavailable"}""").jsonObject)
        val accepted = Result.success(answer).mapCatching(::requireAcceptedTransfer)
        assertTrue(accepted.isFailure)
        assertEquals("phone", selectionAfterTransfer("phone", "speaker", accepted.isSuccess))
    }

    @Test fun successfulNullResultCanFollowGroupDestination() {
        val answer = Answer(Json.parseToJsonElement("""{"message_id":"1","result":null}""").jsonObject)
        val accepted = Result.success(answer).mapCatching(::requireAcceptedTransfer)
        assertTrue(accepted.isSuccess)
        assertEquals("group", selectionAfterTransfer("phone", "group", accepted.isSuccess))
    }
}
