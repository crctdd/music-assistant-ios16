package io.music_assistant.client.di

import androidx.lifecycle.ViewModelStore
import io.music_assistant.client.data.model.client.Lyrics
import io.music_assistant.client.data.model.client.QueueOption
import io.music_assistant.client.data.model.client.SortConfig
import io.music_assistant.client.data.model.client.SortField
import io.music_assistant.client.data.model.client.SortOption
import io.music_assistant.client.data.model.client.items.AppMediaItem
import io.music_assistant.client.data.model.client.items.Audiobook
import io.music_assistant.client.data.model.client.items.Artist
import io.music_assistant.client.data.model.client.items.RecommendationFolder
import io.music_assistant.client.data.play.PlayMode
import io.music_assistant.client.settings.SettingsRepository
import io.music_assistant.client.settings.ViewMode
import io.music_assistant.client.ui.compose.common.DataState
import io.music_assistant.client.ui.compose.item.ItemDetailsTab
import io.music_assistant.client.ui.compose.item.ItemDetailsViewModel
import io.music_assistant.client.ui.compose.item.subState
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import org.koin.core.component.KoinComponent
import org.koin.core.component.get
import org.koin.core.component.inject
import org.koin.core.parameter.parametersOf

data class PhoneItemDetailsState(
    val item: AppMediaItem,
    val tabs: List<ItemDetailsTab>,
    val selected: ItemDetailsTab?,
    val sections: List<PhoneItemSection>,
    val tracks: List<AppMediaItem>,
    val canRefresh: Boolean,
    val refreshing: Boolean,
    val loading: Boolean,
    val sortFields: List<SortField>,
    val sort: SortOption?,
    val lyrics: PhoneLyrics?,
    val canFilterEpisodes: Boolean,
    val hidePlayedEpisodes: Boolean,
    val genres: List<AppMediaItem>,
    val grid: Boolean,
)

data class PhoneItemSection(val title: String, val items: List<AppMediaItem>)

/** Owns the Kotlin detail ViewModel for the lifetime of one SwiftUI navigation destination. */
class PhoneItemDetails(private val item: AppMediaItem) : KoinComponent {
    private val settings: SettingsRepository by inject()
    private val valid = item !is RecommendationFolder
    private val store = ViewModelStore()
    private val model = if (valid) {
        get<ItemDetailsViewModel> { parametersOf(item.itemId, item.mediaType, item.provider) }
            .also { store.put("item-details", it) }
    } else null

    fun observe(changed: (PhoneItemDetailsState) -> Unit): Cancellable {
        val viewModel = model ?: return Cancellable {}
        val job = KmpHelper.mainScope.launch {
            combine(viewModel.state, viewModel.refreshAction, settings.viewMode(item.mediaType)) { state, refresh, view ->
                val current = state.itemState.dataOrNull ?: item
                val tab = state.selectedTab
                val tracks = tab?.subState(state)?.dataOrNull.orEmpty().filterIsInstance<AppMediaItem>()
                val sections = if (current is Artist) listOf(
                    PhoneItemSection("Albums", state.albumsState.dataOrNull.orEmpty()),
                    PhoneItemSection("Tracks", state.playableItemsState.dataOrNull.orEmpty().filterIsInstance<AppMediaItem>()),
                    PhoneItemSection("Similar artists", state.similarArtistsState.dataOrNull.orEmpty()),
                ).filter { it.items.isNotEmpty() } else emptyList()
                PhoneItemDetailsState(
                    current, state.tabs, tab, sections, tracks, refresh != null, state.refreshingItem,
                    state.itemState is DataState.Loading || state.subItemsLoading,
                    tab?.sortContext?.let { SortConfig.fieldsFor(it) }.orEmpty(),
                    state.playableItemsSortOption,
                    when (val lyrics = state.lyrics) {
                        is Lyrics.Plain -> PhoneLyrics(lyrics.text, emptyList())
                        is Lyrics.Synced -> PhoneLyrics(null, lyrics.lines)
                        null -> null
                    },
                    tab == ItemDetailsTab.PODCAST_EPISODES || tab == ItemDetailsTab.OTHER_EPISODES,
                    state.episodesPlayedFilter.name != "ALL",
                    state.genres,
                    view == ViewMode.GRID,
                )
            }.collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }

    fun selectTab(tab: ItemDetailsTab) { model?.onTabSelected(tab) }
    fun togglePlayed() { model?.onEpisodesPlayedFilterToggled() }
    fun query(value: String) { model?.onPlayableItemsQueryChanged(value) }
    fun refresh() { model?.refreshItem() }
    fun refreshPlaylist() { model?.refreshPlaylistTracks() }
    fun similarArtists() { model?.loadSimilarArtists() }
    fun close() = store.clear()
    fun grid(enabled: Boolean) = settings.setViewMode(item.mediaType, if (enabled) ViewMode.GRID else ViewMode.LIST)

    fun sort(field: SortField, descending: Boolean) {
        val viewModel = model ?: return
        val context = viewModel.state.value.selectedTab?.sortContext ?: return
        viewModel.onPlayableItemsSortChanged(context, SortOption(field, descending))
    }

    fun chapter(index: Int) {
        if (item is Audiobook) model?.onChapterClick(index)
    }

    fun play(item: AppMediaItem, mode: String) {
        val action = when (mode) {
            "shuffle" -> PlayMode(QueueOption.PLAY, shuffle = true)
            "endless" -> PlayMode(QueueOption.PLAY, endlessMix = true)
            "beginning" -> PlayMode(QueueOption.PLAY, startFromBeginning = true)
            "fromHere" -> PlayMode(QueueOption.PLAY, fromHereInParent = true)
            else -> return
        }
        model?.onPlayClick(item, action)
    }
}
