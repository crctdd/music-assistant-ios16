package io.music_assistant.client.data

import io.music_assistant.client.api.Request
import io.music_assistant.client.data.model.client.PlayerDataFixtures
import io.music_assistant.client.data.model.client.PlayerType
import io.music_assistant.client.ui.compose.common.action.PlayerAction
import io.music_assistant.client.utils.localizedProviderTitle
import io.music_assistant.client.utils.defaultPhoneName
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.assertFalse

class CastControlRegressionTest {
    @Test fun volumeUsesUniversalPlayerIdAndInteger() {
        val request = Request.Player.setVolume("universal-target", 43.9)
        assertEquals(JsonPrimitive("universal-target"), request.args?.get("player_id"))
        assertEquals(JsonPrimitive(43), request.args?.get("volume_level"))
    }
    @Test fun volumeClampsToServerRange() {
        assertEquals(JsonPrimitive(100), Request.Player.setVolume("speaker", 120.0).args?.get("volume_level"))
        assertEquals(JsonPrimitive(0), Request.Player.setGroupVolume("group", -2.0).args?.get("volume_level"))
    }
    @Test fun transferUsesQueueIdsNotVolumeControllerIds() {
        val request = Request.Queue.transfer("phone-queue", "speaker-queue", true)
        assertEquals(JsonPrimitive("phone-queue"), request.args?.get("source_queue_id"))
        assertEquals(JsonPrimitive("speaker-queue"), request.args?.get("target_queue_id"))
        assertEquals(JsonPrimitive(true), request.args?.get("auto_play"))
    }
    @Test fun externalVolumeControllerRemainsSupported() {
        val player = PlayerDataFixtures.player().copy(volumeControl = "ap-protocol-device")
        assertTrue(player.canControlVolume)
        assertTrue(player.isVolumeSliderAccessible)
    }
    @Test fun unknownGroupLevelStillAllowsSteps() {
        val player = PlayerDataFixtures.player(playerType = PlayerType.GROUP).copy(groupVolume = null)
        assertTrue(player.usesGroupVolume)
        assertTrue(player.canControlVolume)
        assertFalse(player.isVolumeSliderAccessible)
    }
    @Test fun noneVolumeControlIsUnavailable() {
        assertFalse(PlayerDataFixtures.player().copy(volumeControl = "none").canControlVolume)
    }
    @Test fun stopPauseAndVolumeTargetSpeakerNotPhoneOrRoonQueue() {
        val factory = PlayerRequestFactory(PlayerPositionTracker(), UserPreferences(FakePreferencesClient()))
        val data = PlayerDataFixtures.playerData().let { it.copy(player = it.player.copy(id = "speaker", queueId = "roon-source")) }
        listOf(PlayerAction.Stop, PlayerAction.Pause, PlayerAction.VolumeSet(40.7)).forEach {
            assertEquals(JsonPrimitive("speaker"), factory.buildRequest(data, it)?.args?.get("player_id"))
        }
    }
    @Test fun markedSystemTitleTranslated() {
        assertEquals("私人电台", localizedProviderTitle("Personal Radio", "folder", "personal_radio", "zh-CN"))
    }
    @Test fun songsAndUserNamesNeverTranslated() {
        assertEquals("Personal FM", localizedProviderTitle("Personal FM", "track", "system.key", "zh-CN"))
        assertEquals("Heart Mode", localizedProviderTitle("Heart Mode", "playlist", null, "zh-CN"))
        assertEquals("Personal Radio", localizedProviderTitle("Personal Radio", "folder", "system.key", "en-US"))
    }
    @Test fun lxRadioSystemTitleTranslated() {
        assertEquals("LX 电台", localizedProviderTitle("LX Radio", "folder", "radio", "zh-CN"))
        assertEquals("LX Radio", localizedProviderTitle("LX Radio", "playlist", null, "zh-CN"))
    }
    @Test fun switchingExternalSourceDoesNotRetainOldQueue() {
        val old = PlayerDataFixtures.playerData()
        val next = old.copy(player = old.player.copy(queueId = "external-roon"), queue = io.music_assistant.client.ui.compose.common.DataState.NoData())
        assertEquals(next, old.updateFrom(next))
    }
    @Test fun transferSelectionChangesOnlyOnSuccess() {
        assertEquals("speaker", selectionAfterTransfer("phone", "speaker", true))
        assertEquals("phone", selectionAfterTransfer("phone", "speaker", false))
    }
    @Test fun groupMemberUsesLeaderQueueAndExternalSourceIsNotQueue() {
        val data = PlayerDataFixtures.playerData()
        val leader = data.player.copy(id = "leader", queueId = data.queueInfo!!.id)
        val member = data.player.copy(id = "child", queueId = "roon", syncedTo = "leader")
        assertEquals(data.queueInfo, resolveActiveQueue(member, listOf(member, leader), listOf(data.queueInfo!!)))
        assertEquals(null, resolveActiveQueue(member.copy(syncedTo = null), listOf(member), listOf(data.queueInfo!!)))
    }
    @Test fun cyclicGroupDoesNotResolveUnrelatedQueue() {
        val first = PlayerDataFixtures.player().copy(id = "a", syncedTo = "b")
        val second = first.copy(id = "b", syncedTo = "a")
        assertEquals(null, resolveActiveQueue(first, listOf(first, second), emptyList()))
    }
    @Test fun phoneDefaultIsLocalized() { assertEquals("我的手机", defaultPhoneName("zh-Hans")) }
}
