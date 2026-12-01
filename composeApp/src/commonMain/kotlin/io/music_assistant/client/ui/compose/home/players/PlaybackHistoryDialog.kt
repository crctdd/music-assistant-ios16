package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil3.compose.AsyncImage
import io.music_assistant.client.data.PlaybackHistoryTrack

/** A bounded viewport, independent of the length of the currently visible titles. */
@Composable
fun PlaybackHistoryDialog(
    tracks: List<PlaybackHistoryTrack>, status: String,
    artworkUrl: String? = null,
    colorsSource: io.music_assistant.client.ui.compose.common.ExtractedColorsSource = io.music_assistant.client.ui.compose.common.rememberExtractedColorsSource(),
    dynamicColorsEnabled: Boolean = io.music_assistant.client.ui.compose.common.rememberDynamicColorsEnabled(),
    onDismiss: () -> Unit, onRefresh: () -> Unit, onPlay: (PlaybackHistoryTrack) -> Unit,
) {
    val colors = io.music_assistant.client.ui.compose.common.rememberAnimatedPlayerColors(
        imageUrl = artworkUrl,
        fallback = MaterialTheme.colorScheme.surfaceContainerHigh,
        source = colorsSource,
        enabled = dynamicColorsEnabled,
    ).value
    val scheme = MaterialTheme.colorScheme.copy(
        surfaceContainerHigh = colors.dominant,
        onSurface = colors.controlTint,
        onSurfaceVariant = colors.controlTint.copy(alpha = 0.8f),
        primary = colors.controlTint,
    )
    MaterialTheme(colorScheme = scheme) {
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        BoxWithConstraints(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 32.dp), contentAlignment = Alignment.Center) {
            Surface(Modifier.widthIn(max = 560.dp).fillMaxWidth().height(maxHeight * 0.85f)
                .testTag("history-panel"), shape = RoundedCornerShape(28.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("历史播放歌曲（${tracks.size}）", style = MaterialTheme.typography.titleLarge)
                    Text(status, style = MaterialTheme.typography.bodySmall, maxLines = 4,
                        overflow = TextOverflow.Ellipsis, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    LazyColumn(Modifier.weight(1f).fillMaxWidth().testTag("history-list")) {
                        if (tracks.isEmpty()) item { Text("暂无可显示的历史歌曲。") }
                        items(tracks, key = { it.uri }) { track ->
                            Row(Modifier.fillMaxWidth().height(72.dp).clickable { onPlay(track) }
                                .padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                Surface(Modifier.size(48.dp), shape = RoundedCornerShape(8.dp),
                                    color = MaterialTheme.colorScheme.secondaryContainer) {
                                    if (track.imageUrl != null) AsyncImage(model = track.imageUrl,
                                        contentDescription = "歌曲封面", contentScale = ContentScale.Crop,
                                        modifier = Modifier.fillMaxSize())
                                    else Box(contentAlignment = Alignment.Center) { Text("♪") }
                                }
                                Column(Modifier.weight(1f)) {
                                    Text(track.name, maxLines = 1, overflow = TextOverflow.Ellipsis,
                                        style = MaterialTheme.typography.bodyLarge)
                                    Text(track.artist, maxLines = 1, overflow = TextOverflow.Ellipsis,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                        TextButton(onClick = onDismiss) { Text("关闭") }
                        TextButton(onClick = onRefresh) { Text("刷新") }
                    }
                }
            }
        }
    }
    }
}
