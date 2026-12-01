package io.music_assistant.client.api

import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow

/**
 * App-wide bus for user-visible error messages emitted from non-UI layers
 * (currently: RPC error responses from the server).
 *
 * Backed by a buffered [Channel] rather than a `SharedFlow`, because
 * `MutableSharedFlow.tryEmit` with `replay = 0` drops values when no
 * subscriber is active — and the UI collector only exists while
 * `MainNavigationRoot` is composed. Channels buffer until consumed,
 * so an error emitted before the collector attaches still gets delivered.
 *
 * Single-consumer by construction (only `MainNavigationRoot` collects).
 */
class ErrorMessageBus {
    private val channel = Channel<String>(capacity = Channel.BUFFERED)
    val messages = channel.receiveAsFlow()

    /** Non-suspending — safe to call from any context. */
    fun emit(message: String) {
        val localized = if (io.music_assistant.client.utils.platformLocale().startsWith("zh", ignoreCase = true)) {
            when (message) {
                "The data provided is invalid or could not be processed." -> "服务器无法处理该曲目数据。服务器收藏需要曲目可解析并能加入资料库。"
                else -> "服务器操作失败，请检查媒体来源、设备状态及服务端支持。"
            }
        } else message
        channel.trySend(localized)
    }
}
