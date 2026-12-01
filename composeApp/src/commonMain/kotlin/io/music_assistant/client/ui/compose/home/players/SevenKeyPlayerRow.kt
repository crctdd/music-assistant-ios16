package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp

/** Normal phones keep the original seven icons; accessibility/narrow panes get two bounded rows. */
@Composable
internal fun SevenKeyPlayerRow(
    modifier: Modifier = Modifier,
    heart: @Composable () -> Unit,
    transport: @Composable (Modifier) -> Unit,
    lyrics: @Composable () -> Unit,
) {
    BoxWithConstraints(modifier.fillMaxWidth().testTag("seven-key-panel")) {
        if (maxWidth >= 292.dp) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween) {
                Box(Modifier.size(40.dp).testTag("server-heart"), contentAlignment = Alignment.Center) { heart() }
                transport(Modifier.weight(1f).testTag("main-transport"))
                Box(Modifier.size(40.dp).testTag("lyrics-slot"), contentAlignment = Alignment.Center) { lyrics() }
            }
        } else {
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                transport(Modifier.fillMaxWidth().testTag("main-transport"))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Box(Modifier.size(48.dp).testTag("server-heart"), contentAlignment = Alignment.Center) { heart() }
                    Box(Modifier.size(48.dp).testTag("lyrics-slot"), contentAlignment = Alignment.Center) { lyrics() }
                }
            }
        }
    }
}
