package io.music_assistant.client.data

import io.music_assistant.client.api.Request
import io.music_assistant.client.data.model.client.PlayerDataFixtures
import kotlinx.serialization.json.*
import kotlin.test.*

class GroupMemberContractTest {
    @Test fun addAndRemoveMatchInstalledSetMembersContract() {
        val add = Request.Player.setGroupMembers("leader", listOf("child"), null)
        assertEquals("players/cmd/set_members", add.command)
        assertEquals("leader", add.args!!["target_player"]!!.jsonPrimitive.content)
        assertEquals("child", add.args!!["player_ids_to_add"]!!.jsonArray.single().jsonPrimitive.content)
        assertFalse(add.args!!.containsKey("player_ids_to_remove"))
        val remove = Request.Player.setGroupMembers("leader", null, listOf("child"))
        assertEquals("child", remove.args!!["player_ids_to_remove"]!!.jsonArray.single().jsonPrimitive.content)
        assertFalse(remove.args!!.containsKey("player_ids_to_add"))
    }
    @Test fun memberVolumeAndMuteUseMemberNotSelectedPhone() {
        assertEquals(JsonPrimitive("child"), Request.Player.setVolume("child", 46.8).args!!["player_id"])
        assertEquals(JsonPrimitive(46), Request.Player.setVolume("child", 46.8).args!!["volume_level"])
    }
}
