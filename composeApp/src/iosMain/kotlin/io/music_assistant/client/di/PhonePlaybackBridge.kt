package io.music_assistant.client.di

import io.music_assistant.client.data.UserPreferences
import io.music_assistant.client.data.announcement.AnnouncementOptions
import io.music_assistant.client.data.announcement.AnnouncementRepository
import io.music_assistant.client.data.model.client.LrcLine
import io.music_assistant.client.data.model.client.Lyrics
import io.music_assistant.client.data.model.client.PlayerData
import io.music_assistant.client.data.model.client.items.description
import io.music_assistant.client.data.model.client.chapterSeekSeconds
import io.music_assistant.client.data.model.client.items.AppMediaItem
import io.music_assistant.client.data.model.client.items.Audiobook
import io.music_assistant.client.data.model.client.items.PodcastEpisode
import io.music_assistant.client.data.model.client.items.Track
import io.music_assistant.client.data.repository.MediaItemRepository
import io.music_assistant.client.data.repository.SendspinDelayRepository
import io.music_assistant.client.data.repository.QueueOverlayRepository
import io.music_assistant.client.settings.SettingsRepository
import io.music_assistant.client.ui.compose.common.DataState
import io.music_assistant.client.ui.compose.common.action.PlayerAction
import io.music_assistant.client.ui.compose.common.action.QueueAction
import io.music_assistant.client.ui.compose.home.players.DspSettingsViewModel
import io.music_assistant.client.ui.compose.home.players.QueueDjViewModel
import io.music_assistant.client.ui.compose.home.players.menuFor
import io.music_assistant.client.ui.compose.provider.ProviderViewModel
import io.music_assistant.client.data.model.server.DspConfigPreset
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import org.koin.core.component.KoinComponent
import org.koin.core.component.inject

data class PhoneOutput(
    val id: String,
    val name: String,
    val provider: String,
    val local: Boolean,
    val available: Boolean,
    val selectable: Boolean,
    val canPower: Boolean,
    val powered: Boolean,
    val canGroup: Boolean,
    val groupId: String?,
    val volume: Double?,
    val muted: Boolean?,
    val delay: Int?,
    val canSpeedUp: Boolean,
    val canSlowDown: Boolean,
    val members: List<PlayerData.ChildBind>,
)

data class PhonePlaybackDetails(
    val item: AppMediaItem?,
    val chapters: List<PhoneChapter>,
    val speed: Double?,
    val sleepTimer: Double?,
    val canSetSleepTimer: Boolean,
    val canUseDsp: Boolean,
    val canEditLibrary: Boolean,
    val canFavoriteStream: Boolean,
    val canAnnounce: Boolean,
    val canUseAmbient: Boolean,
)

data class PhoneChapter(val title: String, val start: Long)
data class PhoneLyrics(val text: String?, val lines: List<LrcLine>)
data class PhoneAudioStage(val name: String?, val format: String?)
data class PhoneAudioChain(val input: PhoneAudioStage, val outputs: List<PhoneAudioStage>, val origin: AppMediaItem?)

object PhonePlaybackBridge : KoinComponent {
    private val helper = KmpHelper
    private val settings: SettingsRepository by inject()
    private val media: MediaItemRepository by inject()
    private val home get() = PhoneLibraryBridge.home
    private val delays: SendspinDelayRepository by inject()
    private val preferences: UserPreferences by inject()
    private val dsp: DspSettingsViewModel by inject()
    private val dj: QueueDjViewModel by inject()
    private val announcements: AnnouncementRepository by inject()
    private val providers: ProviderViewModel by inject()
    private val overlay: QueueOverlayRepository by inject()
    private val data get() = helper.mainDataSource

    private fun allPlayers(): List<PlayerData> = when (val state = data.playersData.value) {
        is DataState.Data -> state.data
        is DataState.Stale -> state.data
        else -> emptyList()
    }

    private fun player(id: String) = allPlayers().firstOrNull { it.playerId == id }

    fun observeOutputs(changed: (List<PhoneOutput>, Boolean) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(data.playersData, settings.hideUnavailablePlayers, delays.delays) { state, hidden, delayMap ->
                val players = when (state) {
                    is DataState.Data -> state.data
                    is DataState.Stale -> state.data
                    else -> emptyList()
                }
                players.map { entry ->
                    val player = entry.player
                    val delay = delayMap[player.id]
                    PhoneOutput(
                        id = player.id,
                        name = player.nameAndSuffix,
                        provider = player.providerType,
                        local = entry.isLocal,
                        available = player.isAvailable,
                        selectable = player.isSelectable,
                        canPower = player.canPower && player.isAvailable,
                        powered = player.isPowered,
                        canGroup = entry.childrenBinds.isNotEmpty() || entry.parentBind != null,
                        groupId = entry.parentBind?.id,
                        volume = player.currentVolume?.takeIf { player.isVolumeSliderAccessible }?.toDouble(),
                        muted = player.currentMuteState.takeIf { player.canMute && player.isAvailable },
                        delay = delay?.valueMs,
                        canSpeedUp = delay?.canSpeedUp == true,
                        canSlowDown = delay?.canSlowDown == true,
                        members = entry.childrenBinds,
                    )
                } to hidden
            }.distinctUntilChanged().collect { (outputs, hidden) -> changed(outputs, hidden) }
        }
        return Cancellable { job.cancel() }
    }

    fun setHideUnavailable(hide: Boolean) = settings.setHideUnavailablePlayers(hide)
    fun reorderOutputs(ids: List<String>) {
        val all = allPlayers().map { it.playerId }
        val ordered = ids.distinct().filter { it in all }.iterator()
        data.onPlayersSortChanged(all.map { if (it in ids && ordered.hasNext()) ordered.next() else it })
    }

    fun loadDelays(ids: List<String>) = delays.load(ids)
    fun adjustDelay(id: String, delta: Int) = delays.adjust(id, delta)

    fun setMember(groupId: String, memberId: String, included: Boolean): Boolean {
        val entry = player(groupId) ?: return false
        val member = entry.childrenBinds.firstOrNull { it.id == memberId && it.isManageable } ?: return false
        if (member.isBound != included) {
            data.playerAction(groupId, if (included) PlayerAction.GroupManage(toAdd = listOf(memberId))
                else PlayerAction.GroupManage(toRemove = listOf(memberId)))
        }
        return true
    }

    fun leaveGroup(id: String): Boolean {
        if (player(id)?.player?.canLeaveOwnGroup != true || !home.leaderLeaveSupported.value) return false
        data.playerAction(id, PlayerAction.LeaveGroup)
        return true
    }

    fun canLeaveGroup(id: String): Boolean =
        player(id)?.player?.canLeaveOwnGroup == true && home.leaderLeaveSupported.value

    fun setPower(id: String, on: Boolean) {
        val entry = player(id) ?: return
        if (entry.player.isAvailable && entry.player.canPower) data.playerAction(id, PlayerAction.SetPower(on))
    }

    fun toggleMute(id: String) {
        val entry = player(id) ?: return
        if (entry.player.isAvailable && entry.player.canMute) {
            val value = entry.player.currentMuteState
            data.playerAction(id, if (entry.player.usesGroupVolume) PlayerAction.GroupToggleMute(value)
                else PlayerAction.ToggleMute(value))
        }
    }

    fun setVolume(id: String, volume: Double) {
        val entry = player(id) ?: return
        if (!volume.isFinite() || !entry.player.isVolumeSliderAccessible) return
        data.playerAction(id, if (entry.player.usesGroupVolume) PlayerAction.GroupVolumeSet(volume.coerceIn(0.0, 100.0))
            else PlayerAction.VolumeSet(volume.coerceIn(0.0, 100.0)))
    }

    fun transfer(source: String, target: String): Boolean {
        val current = player(source) ?: return false
        val queue = current.queueInfo ?: return false
        val destination = player(target)?.player ?: return false
        if (current.playerId == target || !destination.isAvailable || !destination.canPlay) return false
        data.queueAction(QueueAction.Transfer(queue.id, target, current.player.isPlaying))
        return true
    }

    fun observeTransferError(changed: (Boolean) -> Unit): Cancellable {
        val job = helper.mainScope.launch { data.transferError.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }

    fun clearTransferError() { data.transferError.value = false }

    fun audioChain(id: String): PhoneAudioChain? {
        val player = player(id) ?: return null
        val track = player.queueInfo?.currentItem ?: return null
        val names = buildMap {
            put(player.playerId, player.player.name)
            player.childrenBinds.forEach { put(it.id, it.name) }
            player.parentBind?.let { put(it.id, it.name) }
        }
        val input = PhoneAudioStage(track.provider?.let { providers.getProviderDetails(it)?.name }, track.format?.description)
        val outputs = track.audioProcessingChain?.outputs.orEmpty().map { output ->
            PhoneAudioStage(output.playerIds?.mapNotNull { names[it] }?.joinToString()?.ifEmpty { null }, output.format?.description)
        }
        return PhoneAudioChain(input, outputs, track.origin)
    }

    fun playbackDetails(id: String): PhonePlaybackDetails? {
        val player = player(id) ?: return null
        val track = player.queueInfo?.currentItem?.track as? AppMediaItem
        val chapters = (track as? Audiobook)?.chapters.orEmpty()
        return PhonePlaybackDetails(
            item = track,
            chapters = if (preferences.isChapterProgressEnabled) chapters.map {
                PhoneChapter(it.name, chapterSeekSeconds(it.start))
            } else emptyList(),
            speed = player.queueInfo?.playbackSpeed,
            sleepTimer = player.player.sleepTimerExpiresAt,
            canSetSleepTimer = home.sleepTimerSupported.value,
            canUseDsp = data.grantedScopes.value.canConfigurePlayers && !player.player.isGroup && player.player.isAvailable,
            canEditLibrary = data.grantedScopes.value.canEditLibrary,
            canFavoriteStream = data.grantedScopes.value.canEditLibrary && data.canFavoriteCurrentlyPlaying(player),
            canAnnounce = player.player.isAvailable &&
                with(announcements.availability.value) { text || (voice && !player.isLocal) },
            canUseAmbient = overlay.available.value && player.queueInfo?.overlay != null,
        )
    }

    fun setSpeed(id: String, speed: Double) {
        val entry = player(id) ?: return
        if (entry.queueInfo?.playbackSpeed != null && speed.isFinite() && speed in 0.5..3.0) {
            data.playerAction(entry, PlayerAction.SetPlaybackSpeed(speed))
        }
    }

    fun setSleepTimer(id: String, seconds: Int) {
        if (player(id) == null || !home.sleepTimerSupported.value) return
        if (seconds > 0) data.setSleepTimer(id, seconds) else data.clearSleepTimer(id)
    }

    fun fetchLyrics(id: String, completion: (PhoneLyrics?) -> Unit): Cancellable {
        val item = player(id)?.queueInfo?.currentItem?.track
        val job = helper.mainScope.launch {
            val lyrics = when (item) {
                is Track -> item.lyrics ?: media.fetchTrackLyrics(item).getOrNull()
                is PodcastEpisode -> media.fetchEpisodeTranscript(item).getOrNull()
                else -> null
            }
            completion(when (lyrics) {
                is Lyrics.Synced -> PhoneLyrics(null, lyrics.lines)
                is Lyrics.Plain -> PhoneLyrics(lyrics.text, emptyList())
                null -> null
            })
        }
        return Cancellable { job.cancel() }
    }

    fun observeHistory(changed: (List<io.music_assistant.client.data.PlaybackHistoryTrack>, String) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(home.historyTracks, home.historyStatus) { tracks, status -> tracks to status }
                .collect { (tracks, status) -> changed(tracks, status) }
        }
        return Cancellable { job.cancel() }
    }

    fun loadHistory() = home.loadPlaybackHistory()
    fun playHistory(track: io.music_assistant.client.data.PlaybackHistoryTrack) = home.playHistoryTrack(track)

    fun favoriteStream(id: String, completion: (Boolean) -> Unit) {
        val entry = player(id)
        helper.mainScope.launch {
            completion(entry != null && data.grantedScopes.value.canEditLibrary &&
                data.favoriteCurrentlyPlaying(entry).isSuccess)
        }
    }

    fun removeQueueItems(id: String, itemIds: List<String>) {
        val entry = player(id) ?: return
        val queue = entry.queueId ?: return
        val live = entry.queueItems.orEmpty().map { it.id }.toSet()
        val valid = itemIds.filter { it in live && it != entry.queueInfo?.currentItem?.id }
        if (valid.isNotEmpty()) data.queueAction(QueueAction.RemoveItems(queue, valid))
    }

    fun moveQueueItem(id: String, item: String, index: Int) {
        val entry = player(id) ?: return
        val queue = entry.queueId ?: return
        val items = entry.queueItems ?: return
        val from = items.indexOfFirst { it.id == item }
        val current = items.indexOfFirst { it.id == entry.queueInfo?.currentItem?.id }
        if (from > current && index > current && index in items.indices && from != index) {
            data.queueAction(QueueAction.MoveItem(queue, item, from, index))
        }
    }

    fun currentOverlay(id: String) = player(id)?.queueInfo?.overlay
    fun loadAmbient(changed: (List<PhoneChoice>?) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            changed(overlay.soundEffects().getOrNull()?.mapNotNull { sound ->
                sound.uri?.let { PhoneChoice(it, sound.name) }
            })
        }
        return Cancellable { job.cancel() }
    }
    fun setAmbient(id: String, uri: String?, volume: Int) {
        if (overlay.available.value) player(id)?.queueId?.let { overlay.apply(it, uri, volume.coerceIn(5, 200)) }
    }

    fun bufferedSeconds(id: String): Double =
        if (settings.showBufferVisualization.value && data.localPlayer.value?.playerId == id)
            data.localBufferedSeconds.value
        else 0.0

    fun announcementAvailability(id: String) = with(announcements.availability.value) {
        copy(voice = voice && player(id)?.isLocal == false)
    }
    fun announcementChime(id: String, changed: (Boolean?) -> Unit): Cancellable {
        val job = helper.mainScope.launch { changed(announcements.chimeSetting(id)) }
        return Cancellable { job.cancel() }
    }
    fun announce(id: String, message: String, chime: Boolean, volume: Int) {
        val text = message.trim()
        if (announcements.availability.value.text && text.isNotEmpty() && player(id)?.player?.isAvailable == true) {
            announcements.type(id, text, AnnouncementOptions(chime, volume.takeIf { it in 0..100 }))
        }
    }

    fun startVoice(id: String, chime: Boolean, volume: Int) =
        if (announcementAvailability(id).voice && player(id)?.player?.isAvailable == true)
            announcements.speak(id, AnnouncementOptions(chime, volume.takeIf { it in 0..100 }))
        else null

    fun clearQueue(id: String) {
        player(id)?.queueId?.let { data.queueAction(QueueAction.ClearQueue(it)) }
    }

    fun queueMedia(id: String, item: String): AppMediaItem? =
        player(id)?.queueItems?.firstOrNull { it.id == item }?.track as? AppMediaItem

    fun observeDsp(changed: (DspSettingsViewModel.DspDialogState) -> Unit): Cancellable {
        val job = helper.mainScope.launch { dsp.state.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }
    fun loadDsp(id: String) = dsp.load(id)
    fun toggleDsp(id: String) = dsp.toggleEnabled(id)
    fun applyDsp(id: String, preset: DspConfigPreset) = dsp.applyPreset(id, preset)

    fun queueDjMenu(id: String) = player(id)?.queueId?.let { dj.state.value?.menuFor(it) }
    fun setQueueDj(id: String, hostId: String?) {
        player(id)?.queueId?.let { dj.select(it, hostId) }
    }
}
