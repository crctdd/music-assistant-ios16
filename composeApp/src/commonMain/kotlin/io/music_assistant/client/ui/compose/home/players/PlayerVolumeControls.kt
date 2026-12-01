package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import io.music_assistant.client.data.model.client.PlayerData
import io.music_assistant.client.ui.alphaOn
import io.music_assistant.client.ui.inactive
import io.music_assistant.client.ui.compose.common.PlayerColors
import io.music_assistant.client.ui.compose.common.action.PlayerAction
import io.music_assistant.client.ui.compose.common.icons.VolumeIcon
import io.music_assistant.client.ui.compose.common.icons.VolumeMutedIcon
import musicassistantclient.composeapp.generated.resources.Res
import musicassistantclient.composeapp.generated.resources.cd_mute
import musicassistantclient.composeapp.generated.resources.cd_unmute
import org.jetbrains.compose.resources.stringResource
import kotlin.math.roundToInt

@Composable
internal fun PlayerVolumeControls(
    player: PlayerData,
    colors: PlayerColors,
    playerAction: (PlayerData, PlayerAction) -> Unit,
) {
                    if (player.player.canControlVolume && player.player.currentVolume == null) {
                        Row(horizontalArrangement = Arrangement.Center, modifier = Modifier.fillMaxWidth()) {
                            androidx.compose.material3.TextButton(onClick = {
                                playerAction(player, if (player.player.usesGroupVolume) PlayerAction.GroupVolumeDown else PlayerAction.VolumeDown)
                            }) { Text("−") }
                            Icon(VolumeIcon, contentDescription = null, tint = colors.controlTint)
                            androidx.compose.material3.TextButton(onClick = {
                                playerAction(player, if (player.player.usesGroupVolume) PlayerAction.GroupVolumeUp else PlayerAction.VolumeUp)
                            }) { Text("+") }
                        }
                    }
                    // Fixed-height shell keeps album art space consistent whether
                    // the volume control is shown for this player.
                    Box(modifier = Modifier.fillMaxWidth().height(36.dp)) {
                        if (player.player.isVolumeSliderAccessible && player.player.currentVolume != null) {
                            var currentVolume by remember(player.player.currentVolume) {
                                mutableStateOf(player.player.currentVolume)
                            }
                            val controlTint = colors.controlTint
                            val volumeSliderColors = SliderDefaults.colors().copy(
                                thumbColor = controlTint,
                                activeTrackColor = controlTint,
                                inactiveTrackColor = controlTint.inactive(),
                            )
                            val isGroupBound = player.player.usesGroupVolume
                            val isGroupForGesture by rememberUpdatedState(isGroupBound)
                            Row(
                                modifier = Modifier.fillMaxSize().padding(horizontal = 32.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Icon(
                                    modifier = Modifier
                                        .size(24.dp)
                                        .alphaOn(player.player.canMute)
                                        .clickable(enabled = player.player.canMute) {
                                            playerAction(
                                                player,
                                                if (!player.player.usesGroupVolume) {
                                                    PlayerAction.ToggleMute(player.player.currentMuteState)
                                                } else {
                                                    PlayerAction.GroupToggleMute(player.player.currentMuteState)
                                                },
                                            )
                                        },
                                    imageVector = if (player.player.currentMuteState) {
                                        VolumeMutedIcon
                                    } else {
                                        VolumeIcon
                                    },
                                    contentDescription = if (player.player.currentMuteState) {
                                        stringResource(
                                            Res.string.cd_unmute,
                                        )
                                    } else {
                                        stringResource(Res.string.cd_mute)
                                    },
                                    tint = controlTint,
                                )
                                VolumeSliderBox(
                                    modifier = Modifier.weight(1f),
                                    hintColor = controlTint,
                                    hintIconColor = MaterialTheme.colorScheme.background,
                                    volume = { currentVolume },
                                    onStepDown = {
                                        playerAction(
                                            player,
                                            if (isGroupForGesture) {
                                                PlayerAction.GroupVolumeDown
                                            } else {
                                                PlayerAction.VolumeDown
                                            },
                                        )
                                    },
                                    onStepUp = {
                                        playerAction(
                                            player,
                                            if (isGroupForGesture) {
                                                PlayerAction.GroupVolumeUp
                                            } else {
                                                PlayerAction.VolumeUp
                                            },
                                        )
                                    },
                                ) {
                                    Slider(
                                        modifier = Modifier.fillMaxWidth(),
                                        value = currentVolume,
                                        valueRange = 0f..100f,
                                        onValueChange = {
                                            currentVolume = it
                                        },
                                        onValueChangeFinished = {
                                            playerAction(
                                                player,
                                                if (!player.player.usesGroupVolume) {
                                                    PlayerAction.VolumeSet(currentVolume.toDouble())
                                                } else {
                                                    PlayerAction.GroupVolumeSet(currentVolume.toDouble())
                                                },
                                            )
                                        },
                                        thumb = {
                                            SliderDefaults.Thumb(
                                                interactionSource = remember { MutableInteractionSource() },
                                                thumbSize = DpSize(16.dp, 16.dp),
                                                colors = volumeSliderColors,
                                            )
                                        },
                                        track = { sliderState ->
                                            SliderDefaults.Track(
                                                sliderState = sliderState,
                                                colors = volumeSliderColors,
                                                thumbTrackGapSize = 0.dp,
                                                trackInsideCornerSize = 0.dp,
                                                drawStopIndicator = null,
                                                // Square inside corners leave 0 % and 100 % with a square end.
                                                modifier = Modifier.height(4.dp).clip(CircleShape),
                                            )
                                        },
                                    )
                                }
                                VolumeValue(
                                    volume = currentVolume.roundToInt(),
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = controlTint,
                                )
                            }
                        }
                    }


}
