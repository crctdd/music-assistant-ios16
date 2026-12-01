package io.music_assistant.client.di

import io.music_assistant.client.api.DeepLinkBus
import io.music_assistant.client.api.DeepLinkDestination
import io.music_assistant.client.api.ErrorMessageBus
import io.music_assistant.client.auth.AuthState
import io.music_assistant.client.auth.OAuthCallback
import io.music_assistant.client.data.model.server.AuthProvider
import io.music_assistant.client.data.model.client.QueueOption
import io.music_assistant.client.data.model.client.items.AppMediaItem
import io.music_assistant.client.data.play.PlayDispatcher
import io.music_assistant.client.data.play.PlayRequest
import io.music_assistant.client.settings.SettingsRepository
import io.music_assistant.client.ui.compose.common.action.PlayerAction
import io.music_assistant.client.ui.compose.common.action.QueueAction
import io.music_assistant.client.ui.compose.settings.SettingsViewModel
import io.music_assistant.client.ui.theme.ThemeSetting
import io.music_assistant.client.utils.AuthProcessState
import io.music_assistant.client.utils.DataConnectionState
import io.music_assistant.client.utils.SessionState
import io.music_assistant.client.webrtc.model.RemoteId
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import org.koin.core.component.KoinComponent
import org.koin.core.component.inject

enum class PhoneConnection { CONNECTING, AWAITING_LOGIN, CONNECTED, DISCONNECTED }
enum class PhoneConnectionIssue { LOCAL_NETWORK_DENIED, CONNECTION_FAILED }

data class PhoneConnectionStatus(
    val connection: PhoneConnection,
    val issue: PhoneConnectionIssue? = null,
)
enum class PhoneSetting { LOCAL_PLAYBACK, LOCK_SCREEN_LYRICS, LANDSCAPE }

data class PhoneQueueItem(val id: String, val title: String, val subtitle: String?, val isPlayable: Boolean)

data class PhonePlayerState(
    val id: String,
    val name: String,
    val title: String?,
    val subtitle: String?,
    val artworkUrl: String?,
    val duration: Double?,
    val isPlaying: Boolean,
    val canPause: Boolean,
    val canSeek: Boolean,
    val volume: Double?,
    val shuffle: Boolean?,
    val repeatMode: String?,
    val currentItemId: String?,
    val canTransfer: Boolean,
    val queue: List<PhoneQueueItem>?,
    val trackId: String?,
)

object PhoneUiBridge : KoinComponent {
    private val helper = KmpHelper
    private val settings: SettingsRepository by inject()
    private val dispatcher: PlayDispatcher by inject()
    private val deepLinks: DeepLinkBus by inject()
    private val errors: ErrorMessageBus by inject()
    private val connectionSettings: SettingsViewModel by inject()
    private val data get() = helper.mainDataSource

    fun observeErrors(changed: (String) -> Unit): Cancellable {
        val job = helper.mainScope.launch { errors.messages.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }

    fun setForeground(foreground: Boolean) {
        if (foreground) helper.serviceClient.onAppForeground()
        else helper.serviceClient.onAppBackground()
    }

    fun observeConnection(changed: (PhoneConnectionStatus) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(
                helper.serviceClient.sessionState,
                connectionSettings.connectAttemptInFlight,
                connectionSettings.localNetworkBlocked,
            ) { session, preparing, blocked ->
                val status = connectionStatus(session)
                when {
                    status.connection == PhoneConnection.CONNECTED -> status
                    blocked -> PhoneConnectionStatus(PhoneConnection.DISCONNECTED, PhoneConnectionIssue.LOCAL_NETWORK_DENIED)
                    preparing -> PhoneConnectionStatus(PhoneConnection.CONNECTING)
                    else -> status
                }
            }.distinctUntilChanged().collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }

    private fun connectionStatus(session: SessionState): PhoneConnectionStatus = when (session) {
        is SessionState.Connected -> when (val state = session.dataConnectionState) {
            is DataConnectionState.Authenticated -> PhoneConnectionStatus(PhoneConnection.CONNECTED)
            is DataConnectionState.AwaitingAuth -> PhoneConnectionStatus(
                if (state.authProcessState is AuthProcessState.InProgress &&
                    helper.authManager.willAutoLoginOnLaunch
                ) PhoneConnection.CONNECTING else PhoneConnection.AWAITING_LOGIN,
            )
            DataConnectionState.AwaitingServerInfo -> PhoneConnectionStatus(PhoneConnection.CONNECTING)
        }
        SessionState.Connecting, SessionState.Disconnected.Backgrounded, is SessionState.Reconnecting ->
            PhoneConnectionStatus(PhoneConnection.CONNECTING)
        SessionState.Disconnected.Initial -> PhoneConnectionStatus(
            if (helper.authManager.willAutoLoginOnLaunch) PhoneConnection.CONNECTING else PhoneConnection.DISCONNECTED,
        )
        is SessionState.Disconnected.Error ->
            PhoneConnectionStatus(PhoneConnection.DISCONNECTED, PhoneConnectionIssue.CONNECTION_FAILED)
        else -> PhoneConnectionStatus(PhoneConnection.DISCONNECTED)
    }

    fun savedServerUrl(): String? = settings.connectionInfo.value?.webUrl
    fun savedRemoteId(): String = settings.webrtcRemoteId.value

    fun connectDirect(host: String, port: String, secure: Boolean, basePath: String) {
        connectionSettings.attemptConnection(host, port, secure, basePath)
    }

    fun disconnect() = connectionSettings.disconnect()

    fun connectRemote(remoteId: String): Boolean {
        if (RemoteId.parse(remoteId) == null) return false
        settings.setWebrtcRemoteId(remoteId)
        connectionSettings.attemptWebRTCConnection(remoteId)
        return true
    }

    fun loadAuthProviders(changed: (List<AuthProvider>?) -> Unit): Cancellable {
        val job = helper.mainScope.launch { changed(helper.authManager.getProviders().getOrNull()) }
        return Cancellable { job.cancel() }
    }

    fun login(
        provider: AuthProvider?,
        username: String,
        password: String,
        token: String,
        completion: (String?) -> Unit,
    ) {
        helper.mainScope.launch {
            val auth = helper.authManager
            val result = when {
                provider == null -> auth.loginWithToken(token)
                provider.type == "builtin" -> auth.loginWithCredentials(provider.id, username, password)
                else -> auth.getOAuthUrl(provider, OAuthCallback.RETURN_URL).fold(
                    onSuccess = { auth.startOAuthFlow(it) },
                    onFailure = { Result.failure(it) },
                )
            }
            completion(result.exceptionOrNull()?.let { it.message ?: "Sign-in failed." })
        }
    }

    fun observeAuthError(changed: (String?) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            helper.authManager.authState
                .map { (it as? AuthState.Error)?.message }
                .distinctUntilChanged()
                .collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }

    fun logout() = connectionSettings.logout()

    fun observeTheme(changed: (ThemeSetting) -> Unit): Cancellable {
        val job = helper.mainScope.launch { settings.theme.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }

    fun changeTheme(theme: ThemeSetting) = settings.switchTheme(theme)

    fun observePlayers(changed: (List<PhonePlayerState>, String?) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(data.displayedPlayers, data.selectedPlayerId) { players, selectedId ->
                players.map { entry ->
                    val media = entry.player.currentMedia
                    val info = entry.queueInfo
                    PhonePlayerState(
                        id = entry.playerId,
                        name = entry.player.name,
                        title = media?.title,
                        subtitle = media?.subtitle,
                        artworkUrl = media?.imageUrl,
                        duration = media?.duration,
                        isPlaying = entry.player.isPlaying,
                        canPause = entry.canPauseContent,
                        canSeek = entry.canPauseContent && info != null && (media?.duration ?: 0.0) > 0,
                        volume = entry.player.currentVolume?.takeIf { entry.player.isVolumeSliderAccessible }?.toDouble(),
                        shuffle = info?.shuffleEnabled,
                        repeatMode = info?.repeatMode?.name,
                        currentItemId = info?.currentItem?.id,
                        canTransfer = info != null,
                        queue = entry.queueItems?.map {
                            PhoneQueueItem(it.id, it.track.displayName, it.track.subtitle, it.isPlayable)
                        },
                        trackId = media?.queueItemId ?: media?.uri,
                    )
                } to selectedId
            }.distinctUntilChanged().collect { (players, selectedId) -> changed(players, selectedId) }
        }
        return Cancellable { job.cancel() }
    }

    fun observeDeepLinks(changed: (String, String?) -> Boolean): Cancellable {
        val job = helper.mainScope.launch {
            deepLinks.pending.collect { destination ->
                val handled = when (destination) {
                    DeepLinkDestination.Home -> changed("home", null)
                    is DeepLinkDestination.Library -> changed("library", destination.mediaType?.name)
                    DeepLinkDestination.Search -> changed("search", null)
                    is DeepLinkDestination.Players -> changed("players", destination.playerIdOrName)
                    null -> false
                }
                if (handled && destination != null) deepLinks.consume(destination)
            }
        }
        return Cancellable { job.cancel() }
    }

    fun selectPlayer(idOrName: String) {
        val players = data.displayedPlayers.value
        val selected = players.firstOrNull { it.playerId == idOrName }
            ?: players.firstOrNull { it.player.name.equals(idOrName, ignoreCase = true) }
        selected?.let { data.selectPlayer(it.player) }
    }

    fun position(playerId: String): Double {
        val entry = data.displayedPlayers.value.firstOrNull { it.playerId == playerId } ?: return 0.0
        return data.positionTracker.effectiveSec(entry.queueOrPlayerId) ?: entry.queueInfo?.elapsedTime ?: 0.0
    }

    fun performCommand(playerId: String, command: String, value: Double): Boolean {
        val entry = data.displayedPlayers.value.firstOrNull { it.playerId == playerId } ?: return false
        val action = when (command) {
            "toggle" -> if (!entry.player.isPlaying) PlayerAction.Play
                else if (entry.canPauseContent) PlayerAction.Pause else PlayerAction.Stop
            "previous" -> PlayerAction.Previous
            "next" -> PlayerAction.Next
            "seek" -> if (value.isFinite() && value >= 0) PlayerAction.SeekTo(value.toLong()) else return false
            "volume" -> {
                if (!value.isFinite() || !entry.player.isVolumeSliderAccessible) return false
                val level = value.coerceIn(0.0, 100.0)
                if (entry.player.usesGroupVolume) PlayerAction.GroupVolumeSet(level) else PlayerAction.VolumeSet(level)
            }
            "shuffle" -> PlayerAction.ToggleShuffle(entry.queueInfo?.shuffleEnabled ?: return false)
            "repeat" -> PlayerAction.ToggleRepeatMode(entry.queueInfo?.repeatMode ?: return false)
            else -> return false
        }
        data.playerAction(entry, action)
        return true
    }

    fun play(item: AppMediaItem, option: QueueOption): Boolean {
        val uri = item.mediaUri ?: return false
        val player = data.selectedPlayer ?: return false
        dispatcher.play(PlayRequest(player.queueOrPlayerId, listOf(uri), option))
        return true
    }

    fun playQueueItem(playerId: String, itemId: String): Boolean {
        val entry = data.displayedPlayers.value.firstOrNull { it.playerId == playerId } ?: return false
        val queueId = entry.queueId ?: return false
        if (entry.queueItems?.none { it.id == itemId && it.isPlayable } != false) return false
        data.queueAction(QueueAction.PlayQueueItem(queueId, itemId))
        return true
    }

    fun observeSetting(setting: PhoneSetting, changed: (Boolean) -> Unit): Cancellable {
        val flow = when (setting) {
            PhoneSetting.LOCAL_PLAYBACK -> settings.sendspinEnabled
            PhoneSetting.LOCK_SCREEN_LYRICS -> settings.lockScreenLyrics
            PhoneSetting.LANDSCAPE -> settings.allowLandscapeOnAllDevices
        }
        val job = helper.mainScope.launch { flow.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }

    fun changeSetting(setting: PhoneSetting, enabled: Boolean) {
        when (setting) {
            PhoneSetting.LOCAL_PLAYBACK -> settings.setSendspinEnabled(enabled)
            PhoneSetting.LOCK_SCREEN_LYRICS -> settings.setLockScreenLyrics(enabled)
            PhoneSetting.LANDSCAPE -> settings.setAllowLandscapeOnAllDevices(enabled)
        }
    }
}
