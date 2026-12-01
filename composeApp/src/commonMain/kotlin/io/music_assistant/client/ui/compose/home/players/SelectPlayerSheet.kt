// Compose layout values (sizes, alphas, animation durations) are visual design tokens.
@file:Suppress("MagicNumber")

package io.music_assistant.client.ui.compose.home.players

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import compose.icons.TablerIcons
import compose.icons.tablericons.GripVertical
import io.music_assistant.client.data.model.client.PlayerData
import io.music_assistant.client.data.model.client.PlayerDelay
import io.music_assistant.client.data.model.client.byId
import io.music_assistant.client.sharedicons.SharedIcons
import io.music_assistant.client.ui.alphaOn
import io.music_assistant.client.ui.compose.common.OverflowMenuButton
import io.music_assistant.client.ui.compose.common.OverflowMenuOption
import io.music_assistant.client.ui.compose.common.action.PlayerAction
import io.music_assistant.client.ui.compose.common.icons.NowPlayingIcon
import musicassistantclient.composeapp.generated.resources.*
import musicassistantclient.composeapp.generated.resources.cd_close
import musicassistantclient.composeapp.generated.resources.cd_more
import musicassistantclient.composeapp.generated.resources.player_unavailable
import musicassistantclient.composeapp.generated.resources.players_group_settings
import musicassistantclient.composeapp.generated.resources.players_hide_unavailable
import musicassistantclient.composeapp.generated.resources.players_title
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import org.jetbrains.compose.resources.vectorResource
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState

/**
 * Keeps a scroll inside the sheet content from moving the sheet. The sheet collapses from
 * the leftover of a content scroll (post-scroll and post-fling), so consuming that leftover
 * here leaves the drag handle, the header, the back gesture and the close button as the
 * only ways to close it.
 */
private object SheetStaysOnContentScroll : NestedScrollConnection {
    override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource) = available
    override suspend fun onPostFling(consumed: Velocity, available: Velocity) = available
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SelectPlayerSheet(
    selectedPlayer: PlayerData,
    players: List<PlayerData>,
    onDismissRequest: () -> Unit = {},
    onMoveToPlayer: (String) -> Unit = {},
    onTransferToPlayer: (String) -> Unit = {},
    onReorder: (List<String>) -> Unit = {},
    onPlayerAction: (String, PlayerAction) -> Unit = { _, _ -> },
    hideUnavailable: Boolean = false,
    onToggleHideUnavailable: () -> Unit = {},
    playerDelays: Map<String, PlayerDelay> = emptyMap(),
    onLoadPlayerDelays: (Collection<String>) -> Unit = {},
    onAdjustPlayerDelay: (String, Int) -> Unit = { _, _ -> },
    canLeaveGroup: Boolean = false,
) {
    val sheetState = rememberBottomSheetState(
        initialValue = SheetValue.Hidden,
        enabledValues = setOf(SheetValue.Hidden, SheetValue.Expanded),
    )

    ModalBottomSheet(
        sheetState = sheetState,
        onDismissRequest = onDismissRequest,
        dragHandle = { SheetHandle(onClose = onDismissRequest) },
    ) {
        var transferMode by remember { mutableStateOf(false) }
        var showGroupSettings by remember { mutableStateOf<String?>(null) }
        // One adaptive header: never reserve 240+dp before the device/member list.
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth()) {
        val headerLimit = (maxHeight * 0.30f).coerceIn(120.dp, 220.dp)
        Column(Modifier.fillMaxWidth().heightIn(max = headerLimit)
            .verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("输出与控制", style = MaterialTheme.typography.titleLarge)
            Text("当前控制：" + selectedPlayer.player.name, style = MaterialTheme.typography.titleMedium)
            Text("控制目标不代表已确认出声。仅控制不会移动音乐；转移由服务器确认后更新。",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                androidx.compose.material3.FilterChip(selected = !transferMode, onClick = { transferMode = false },
                    label = { Text("仅控制设备") })
                androidx.compose.material3.FilterChip(selected = transferMode, onClick = { transferMode = true },
                    enabled = selectedPlayer.queueInfo != null, label = { Text("转移音乐") })
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                androidx.compose.material3.TextButton(onClick = {
                    showGroupSettings = if (showGroupSettings == null) (selectedPlayer.parentBind?.id ?: selectedPlayer.playerId) else null
                }) { Text(if (showGroupSettings == null) "展开组成员" else "返回设备列表") }
                SystemAudioRoutePicker()
            }
            var discoveryHelp by remember { mutableStateOf(false) }
            androidx.compose.material3.TextButton(onClick = { discoveryHelp = !discoveryHelp }) { Text("设备来源与添加说明") }
            if (discoveryHelp) Text(stringResource(Res.string.cast_discovery_help), style = MaterialTheme.typography.bodySmall)
        }
        }
        val groupPlayer = showGroupSettings?.let { players.byId(it) }

        if (groupPlayer != null) {
            GroupLayout(
                player = groupPlayer,
                players = players,
                onDismissRequest = onDismissRequest,
                onPlayerAction = onPlayerAction,
                playerDelays = playerDelays,
                onLoadPlayerDelays = onLoadPlayerDelays,
                onAdjustPlayerDelay = onAdjustPlayerDelay,
                canLeaveGroup = canLeaveGroup,
            )
        } else {
            PlayerLayout(
                players = players,
                selectedPlayer = selectedPlayer,
                onDismissRequest = onDismissRequest,
                onMoveToPlayer = { id -> if (transferMode) onTransferToPlayer(id) else onMoveToPlayer(id) },
                onReorder = onReorder,
                onGroupRequest = { player -> showGroupSettings = player.playerId },
                hideUnavailable = hideUnavailable,
                onToggleHideUnavailable = onToggleHideUnavailable,
            )
        }
    }
}

@Composable
private fun PlayerLayout(
    players: List<PlayerData>,
    selectedPlayer: PlayerData,
    onDismissRequest: () -> Unit,
    onMoveToPlayer: (String) -> Unit,
    onReorder: (List<String>) -> Unit,
    onGroupRequest: (PlayerData) -> Unit,
    hideUnavailable: Boolean,
    onToggleHideUnavailable: () -> Unit,
) {
    Column(modifier = Modifier.fillMaxWidth().fillMaxHeight()) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                "MA 设备 · " + if (players.isEmpty()) "暂无设备" else "选择控制目标",
                style = MaterialTheme.typography.titleMedium,
            )

            OverflowMenuButton(
                options = listOf(
                    OverflowMenuOption(
                        title = stringResource(Res.string.players_hide_unavailable),
                        icon = Icons.Default.VisibilityOff,
                        trailingIcon = Icons.Default.Check.takeIf { hideUnavailable },
                        onClick = onToggleHideUnavailable,
                    ),
                ),
            ) { onClick ->
                IconButton(onClick = onClick) {
                    Icon(
                        imageVector = Icons.Default.MoreVert,
                        contentDescription = stringResource(Res.string.cd_more),
                    )
                }
            }
        }

        // The selected player stays listed even when unavailable, so the
        // selection never disappears from the list.
        val shownPlayers = remember(players, selectedPlayer, hideUnavailable) {
            if (hideUnavailable) {
                players.filter {
                    it.player.isSelectable || it.player.id == selectedPlayer.player.id
                }
            } else {
                players
            }
        }

        Box(modifier = Modifier.weight(1f).padding(16.dp).nestedScroll(SheetStaysOnContentScroll)) {
            PlayerSelection(
                players = shownPlayers,
                selectedPlayer = selectedPlayer,
                onDismissRequest = onDismissRequest,
                onSelectPlayer = onMoveToPlayer,
                onReorder = { reordered, movedId ->
                    onReorder(
                        mergeReorderedPlayers(
                            players.map { it.player.id },
                            reordered,
                            movedId,
                        ),
                    )
                },
                onGroupRequest = onGroupRequest,
            )
        }
    }
}

@Composable
private fun GroupLayout(
    player: PlayerData,
    players: List<PlayerData>,
    onDismissRequest: () -> Unit,
    onPlayerAction: (String, PlayerAction) -> Unit,
    playerDelays: Map<String, PlayerDelay>,
    onLoadPlayerDelays: (Collection<String>) -> Unit,
    onAdjustPlayerDelay: (String, Int) -> Unit,
    canLeaveGroup: Boolean,
) {
    // The pivot and the bound members show controls, so their delays load; a new member loads on join.
    val memberIds = remember(player.playerId, player.childrenBinds) {
        listOf(player.playerId) + player.childrenBinds.filter { it.isBound }.map { it.id }
    }
    LaunchedEffect(memberIds) { onLoadPlayerDelays(memberIds) }
    Column(modifier = Modifier.fillMaxHeight()) {
        Text(
            text = stringResource(Res.string.players_group_settings),
            style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.padding(start = 16.dp),
        )

        Box(modifier = Modifier.padding(16.dp).nestedScroll(SheetStaysOnContentScroll)) {
            GroupSettings(
                player = player,
                onDismiss = onDismissRequest,
                playerAction = onPlayerAction,
                localPlayerId = players.firstOrNull { it.isLocal }?.playerId,
                playerDelays = playerDelays,
                onAdjustPlayerDelay = onAdjustPlayerDelay,
                canLeaveGroup = canLeaveGroup,
                showPivotVolume = false,
            )
        }
    }
}

/** The drag handle of the sheet, with the close button at its end. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SheetHandle(onClose: () -> Unit) {
    Box(modifier = Modifier.fillMaxWidth()) {
        BottomSheetDefaults.DragHandle(modifier = Modifier.align(Alignment.Center))
        IconButton(onClick = onClose, modifier = Modifier.align(Alignment.CenterEnd)) {
            Icon(
                imageVector = Icons.Default.Close,
                contentDescription = stringResource(Res.string.cd_close),
            )
        }
    }
}

@Composable
private fun PlayerSelection(
    players: List<PlayerData>,
    selectedPlayer: PlayerData,
    onDismissRequest: () -> Unit,
    onSelectPlayer: (String) -> Unit,
    onReorder: (reordered: List<String>, movedId: String) -> Unit,
    onGroupRequest: (PlayerData) -> Unit,
) {
    val plateShape = RoundedCornerShape(12.dp)

    var internalPlayers by remember { mutableStateOf(players) }
    var dragEndIndex by remember { mutableStateOf<Int?>(null) }
    val listState = rememberLazyListState()
    val reorderableLazyListState =
        rememberReorderableLazyListState(listState) { from, to ->
            // The local player is pinned first (see MainDataSource.buildPlayerDataList):
            // nothing moves onto its slot, so nothing can land above it.
            if (internalPlayers.getOrNull(to.index)?.isLocal == true) return@rememberReorderableLazyListState
            internalPlayers = internalPlayers.toMutableList().apply {
                add(to.index, removeAt(from.index))
            }
            dragEndIndex = to.index
        }

    // Upstream emits frequently while a player is playing. Adopting them emits
    // mid-drag wipes the user's reorder and the list jumps. Sync upstream into
    // internal state only when no drag is in progress; refresh content in place
    // when the membership matches, so play/stop never reshuffles the order.
    LaunchedEffect(players, reorderableLazyListState.isAnyItemDragging) {
        if (reorderableLazyListState.isAnyItemDragging) return@LaunchedEffect
        val byId = players.associateBy { it.player.id }
        internalPlayers = if (byId.keys == internalPlayers.mapTo(mutableSetOf()) { it.player.id }) {
            internalPlayers.map { byId.getValue(it.player.id) }
        } else {
            players
        }
    }

    LazyColumn(
        modifier = Modifier
            .testTag("PlayersList")
            .selectableGroup(),
        state = listState,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        items(
            items = internalPlayers,
            key = { item -> item.player.id },
        ) { item ->
            val selected = item.player.id == selectedPlayer.player.id
            val borderColor = if (selected) {
                MaterialTheme.colorScheme.primary
            } else {
                MaterialTheme.colorScheme.outlineVariant
            }
            val backgroundColor = if (selected) {
                MaterialTheme.colorScheme.primary.copy(alpha = 0.2f)
            } else {
                Color.Transparent
            }

            ReorderableItem(
                state = reorderableLazyListState,
                key = item.player.id,
                enabled = !item.isLocal,
            ) {
                Row(
                    modifier = Modifier
                        .heightIn(min = 72.dp)
                        .fillMaxWidth()
                        .clip(shape = plateShape)
                        .background(color = backgroundColor)
                        .border(
                            1.dp,
                            color = borderColor,
                            shape = plateShape,
                        )
                        .selectable(
                            selected = selected,
                            enabled = item.player.isSelectable,
                            onClick = {
                                onDismissRequest()
                                onSelectPlayer(item.player.id)
                            },
                            role = Role.RadioButton,
                        )
                        .padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    // A dormant player the app can still act on stays selectable: pinning the
                    // selection to it keeps it there when the speaker wakes up. One it cannot
                    // act on is listed but disabled.
                    val dormant = item.player.isPoweredOff
                    Icon(
                        painter = painterResource(item.iconRes()),
                        modifier = Modifier.size(20.dp).alphaOn(!dormant),
                        contentDescription = null,
                    )

                    Column(Modifier.padding(start = 8.dp).weight(1f).padding(vertical = 8.dp)) {
                        Text(
                            text = item.player.name,
                            modifier = Modifier.alphaOn(!dormant),
                            style = MaterialTheme.typography.bodyLarge,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = friendlyPlayerSource(item),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }

                    if (item.player.isPlaying || item.player.isAnnouncing) {
                        NowPlayingIcon(
                            modifier = Modifier.padding(start = 8.dp),
                            size = 12.dp,
                            color = if (item.player.isAnnouncing) {
                                Color(0xFFFF9800)
                            } else {
                                Color(0xFF2196F3)
                            },
                        )
                    }

                    // The phone offers grouping only while the server lists it (then it has
                    // child candidates), like the web frontend, which hides a hidden player.
                    if (!item.isLocal || item.childrenBinds.isNotEmpty() || item.player.isGrouped) {
                        item.groupBadge()?.let {
                            GroupCountBadge(it, modifier = Modifier.padding(start = 8.dp))
                        }
                        IconButton(onClick = { onGroupRequest(item) }) {
                            Icon(
                                vectorResource(SharedIcons.getResource(SharedIcons.SPEAKER)),
                                contentDescription = null,
                            )
                        }
                    }

                    if (!item.player.isSelectable) {
                        Text(
                            text = stringResource(Res.string.player_unavailable),
                            modifier = Modifier.padding(start = 8.dp).alpha(0.6f),
                            style = MaterialTheme.typography.bodySmall,
                            maxLines = 1,
                        )
                    }

                    // The local player is pinned first, so its handle is invisible and inert;
                    // it keeps the group buttons of all rows aligned.
                    val handle = if (item.isLocal) {
                        Modifier.alpha(0f)
                    } else {
                        Modifier.draggableHandle(
                            onDragStopped = {
                                dragEndIndex?.let {
                                    onReorder(
                                        internalPlayers.map { p -> p.player.id },
                                        item.player.id,
                                    )
                                }
                            },
                        )
                    }
                    Icon(
                        modifier = Modifier
                            .padding(start = 8.dp)
                            .then(handle)
                            .size(16.dp),
                        imageVector = TablerIcons.GripVertical,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.secondary,
                    )
                }
            }
        }
    }
}

/** Friendly labels retain raw provider attribution instead of hiding the actual source. */
internal fun friendlyPlayerSource(item: PlayerData): String {
    val provider = item.player.provider.substringBefore("--")
    val label = when {
        item.isLocal -> "本机播放器"
        item.player.isGrouped -> "MA 播放组"
        provider.contains("airplay", ignoreCase = true) -> "MA AirPlay 设备"
        provider.contains("chromecast", ignoreCase = true) -> "Google Cast 设备"
        provider.contains("sonos", ignoreCase = true) -> "Sonos 音箱"
        provider.contains("dlna", ignoreCase = true) -> "DLNA 设备"
        provider.contains("sendspin", ignoreCase = true) -> "Sendspin 播放器"
        else -> "MA 播放设备"
    }
    return "$label · $provider"
}
