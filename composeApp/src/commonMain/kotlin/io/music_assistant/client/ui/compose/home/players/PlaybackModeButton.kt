package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.music_assistant.client.data.model.client.PlayerData
import io.music_assistant.client.data.model.client.RepeatMode
import io.music_assistant.client.data.model.client.items.AudioSource
import io.music_assistant.client.data.model.client.items.isLongFormSpokenContent
import io.music_assistant.client.ui.compose.common.action.PlayerAction
import io.music_assistant.client.ui.compose.common.icons.ShuffleOffIcon
import io.music_assistant.client.ui.compose.common.icons.ShuffleOnIcon

/** The server has two independent axes; never collapse them into a lossy single enum. */
@Composable
internal fun PlaybackModeButton(data: PlayerData, action: (PlayerData, PlayerAction) -> Unit, tint: Color, size: Dp) {
    var open by remember { mutableStateOf(false) }
    val queue = data.queueInfo
    val supported = queue != null && !queue.currentItem?.track.isLongFormSpokenContent &&
        queue.currentItem?.track !is AudioSource && !queue.isDynamicPlaylist
    IconButton(modifier = Modifier.size(size), onClick = { open = true }) {
        Icon(if (queue?.shuffleEnabled == true) ShuffleOnIcon else ShuffleOffIcon,
            contentDescription = "播放模式", tint = tint, modifier = Modifier.size(size - 12.dp))
    }
    if (open) AlertDialog(
        onDismissRequest = { open = false },
        title = { Text("播放模式") },
        text = {
            Column {
                if (!supported) Text("当前内容不支持随机或循环播放；历史播放仍可从主行打开。")
                Text("播放顺序")
                listOf(false to "顺序播放", true to "随机播放").forEach { (target, label) ->
                    TextButton(enabled = supported, onClick = {
                        queue?.let { if (it.shuffleEnabled != target) action(data, PlayerAction.ToggleShuffle(it.shuffleEnabled)) }
                    }) { Text((if (queue?.shuffleEnabled == target) "✓ " else "") + label) }
                }
                Text("循环方式")
                listOf(RepeatMode.OFF to "不循环", RepeatMode.ALL to "列表循环", RepeatMode.ONE to "单曲循环").forEach { (target, label) ->
                    TextButton(enabled = supported && queue?.repeatMode != null, onClick = {
                        queue?.repeatMode?.let { current ->
                            if (current != target) action(data, PlayerAction.ToggleRepeatMode(repeatPredecessor(target)))
                        }
                    }) { Text((if (queue?.repeatMode == target) "✓ " else "") + label) }
                }
            }
        },
        confirmButton = { TextButton(onClick = { open = false }) { Text("完成") } },
    )
}

/** ToggleRepeatMode carries the current state; choose the predecessor to request an exact target. */
internal fun repeatPredecessor(target: RepeatMode): RepeatMode = when (target) {
    RepeatMode.OFF -> RepeatMode.ONE
    RepeatMode.ALL -> RepeatMode.OFF
    RepeatMode.ONE -> RepeatMode.ALL
}
