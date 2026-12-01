package io.music_assistant.client.di

import io.music_assistant.client.data.UserPreferences
import io.music_assistant.client.data.model.client.AlbumType
import io.music_assistant.client.data.model.client.LibraryFilters
import io.music_assistant.client.data.model.client.MediaType
import io.music_assistant.client.data.model.client.QueueOption
import io.music_assistant.client.data.model.server.aiRadioStationUri
import io.music_assistant.client.data.play.PlayDispatcher
import io.music_assistant.client.data.play.PlayRequest
import io.music_assistant.client.data.model.client.SortField
import io.music_assistant.client.data.model.client.SortOffer
import io.music_assistant.client.data.model.client.SortOption
import io.music_assistant.client.data.model.client.items.AppMediaItem
import io.music_assistant.client.data.model.client.ArtistType
import io.music_assistant.client.data.model.client.items.MarkableItem
import io.music_assistant.client.data.model.client.items.PlayableItem
import io.music_assistant.client.data.model.client.items.Playlist
import io.music_assistant.client.data.model.client.items.canBeFavorited
import io.music_assistant.client.data.repository.ProviderRepository
import io.music_assistant.client.settings.SettingsRepository
import io.music_assistant.client.settings.ViewMode
import io.music_assistant.client.ui.compose.common.DataState
import io.music_assistant.client.ui.compose.common.viewmodel.ActionsViewModel
import io.music_assistant.client.ui.compose.home.HomeScreenViewModel
import io.music_assistant.client.ui.compose.library.LibraryListViewModel
import io.music_assistant.client.ui.compose.search.SearchSources
import io.music_assistant.client.ui.compose.search.SearchViewModel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import org.koin.core.component.KoinComponent
import org.koin.core.component.get
import org.koin.core.component.inject
import org.koin.core.parameter.parametersOf

data class PhoneChoice(val id: String, val name: String)
data class PhoneHomeRow(val id: String, val name: String, val enabled: Boolean, val items: List<AppMediaItem>)
data class PhoneHomeListing(val rows: List<PhoneHomeRow>, val loading: Boolean, val failed: Boolean)
data class PhoneLibraryListing(
    val items: List<AppMediaItem>?,
    val failed: Boolean,
    val loadingMore: Boolean,
    val canLoadMore: Boolean,
    val grid: Boolean,
    val sorts: List<SortOffer>,
    val sort: SortOption,
    val filters: LibraryFilters,
    val groupsSeries: Boolean,
    val providers: List<PhoneChoice>,
    val genres: List<PhoneChoice>,
    val authorTypes: List<ArtistType>,
)
data class PhoneSearchListing(
    val sections: List<PhoneSearchSection>,
    val loading: Boolean,
    val failed: Boolean,
    val recents: List<String>,
    val sources: List<PhoneChoice>,
    val sourcesSupported: Boolean,
    val selectedSources: List<String>,
)
data class PhoneSearchSection(val type: String, val items: List<AppMediaItem>)

object PhoneLibraryBridge : KoinComponent {
    private val helper = KmpHelper
    internal val home: HomeScreenViewModel by inject()
    private val dispatcher: PlayDispatcher by inject()
    private val settings: SettingsRepository by inject()
    private val actions: ActionsViewModel by inject()
    private val preferences: UserPreferences by inject()
    private val search: SearchViewModel by inject()
    private val providers: ProviderRepository by inject()
    private val lists = mutableMapOf<MediaType, LibraryListViewModel>()
    private val data get() = helper.mainDataSource

    private fun list(section: String): LibraryListViewModel =
        lists.getOrPut(MediaType.valueOf(section)) { get { parametersOf(MediaType.valueOf(section)) } }

    fun observeHome(changed: (PhoneHomeListing) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            home.state.collect { state ->
                val rows = mutableListOf<PhoneHomeRow>()
                val shortcuts = state.shortcuts.dataOrNull.orEmpty().map { it.item }
                if (shortcuts.isNotEmpty()) rows += PhoneHomeRow("shortcuts", "", true, shortcuts)
                rows += state.recommendations.dataOrNull.orEmpty()
                    .filter { it.resolvedItems?.isNotEmpty() == true || it.items is DataState.Loading }
                    .distinctBy { it.folder.itemId }
                    .map { PhoneHomeRow(it.folder.itemId, it.folder.displayName, true, it.resolvedItems.orEmpty()) }
                val byId = rows.associateBy { it.id }
                val saved = state.homeRowsConfig.mapNotNull { pref ->
                    byId[pref.id]?.copy(enabled = pref.enabled)
                }
                val known = saved.map { it.id }.toSet()
                changed(PhoneHomeListing(
                    rows = saved + rows.filterNot { it.id in known },
                    loading = state.recommendations is DataState.Loading || state.recommendations is DataState.NoData,
                    failed = state.recommendations is DataState.Error,
                ))
            }
        }
        return Cancellable { job.cancel() }
    }
    fun reloadHome() = home.loadData()
    fun saveHomeRows(ids: List<String>, hidden: List<String>) =
        home.saveHomeRows(ids.distinct().map { SettingsRepository.HomeRowPref(it, it !in hidden) })

    fun observeLibrary(section: String, changed: (PhoneLibraryListing) -> Unit): Cancellable {
        val model = list(section)
        val mode = settings.viewMode(MediaType.valueOf(section))
        val job = helper.mainScope.launch {
            combine(model.state, mode, model.providerOptions, model.genreOptions, model.audiobookArtistTypes) {
                state, view, providers, genres, types ->
                PhoneLibraryListing(
                    items = state.dataState.dataOrNull,
                    failed = state.dataState is DataState.Error,
                    loadingMore = state.isLoadingMore,
                    canLoadMore = state.hasMore,
                    grid = view == ViewMode.GRID,
                    sorts = state.sortMenu?.offers.orEmpty(),
                    sort = state.sortOption,
                    filters = state.filters,
                    groupsSeries = state.seriesGrouping.name == "GROUPED",
                    providers = providers.dataOrNull.orEmpty().map { PhoneChoice(it.value, it.label) },
                    genres = genres.dataOrNull.orEmpty().map { PhoneChoice(it.value.toString(), it.label) },
                    authorTypes = types,
                )
            }.collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }

    fun libraryQuery(section: String, query: String) {
        list(section).onSearchQueryChanged(query)
        list(section).onSearch()
    }
    fun libraryMore(section: String) = list(section).loadMore()
    fun libraryOptions(section: String) = list(section).loadFilterOptions()
    fun librarySort(section: String, field: SortField, descending: Boolean) =
        list(section).onSortChanged(SortOption(field, descending))
    fun libraryGrid(section: String, grid: Boolean) =
        settings.setViewMode(MediaType.valueOf(section), if (grid) ViewMode.GRID else ViewMode.LIST)
    fun librarySeries(section: String) = list(section).onSeriesGroupingToggled()
    fun setLibraryFilters(
        section: String, favorite: Boolean, providers: List<String>, genres: List<String>,
        albumArtistsOnly: Boolean, albumTypes: List<AlbumType>, authorType: ArtistType?,
    ) {
        val model = list(section)
        model.setFilters(model.state.value.filters.copy(
            favorite = favorite,
            providers = providers,
            genres = genres.mapNotNull(String::toIntOrNull),
            albumArtistsOnly = albumArtistsOnly,
            albumTypes = albumTypes,
            audiobookArtistType = authorType,
        ))
    }
    fun resetLibraryFilters(section: String) = list(section).setFilters(LibraryFilters.DEFAULT)

    fun observeSearch(changed: (PhoneSearchListing) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(search.state, preferences.recentSearches, providers.providers, preferences.searchSources,
                data.searchSourcesSupported) { state, recents, providers, saved, supported ->
                val result = state.resultsState.dataOrNull
                val sources = SearchSources.of(providers.dataOrNull, saved)
                val sections = if (result == null) emptyList() else listOf(
                    PhoneSearchSection("ARTIST", result.artists),
                    PhoneSearchSection("ALBUM", result.albums),
                    PhoneSearchSection("TRACK", result.tracks),
                    PhoneSearchSection("PLAYLIST", result.playlists),
                    PhoneSearchSection("AUDIOBOOK", result.audiobooks),
                    PhoneSearchSection("PODCAST", result.podcasts),
                    PhoneSearchSection("RADIO", result.radios),
                    PhoneSearchSection("GENRE", result.genres),
                ).filter { it.items.isNotEmpty() }
                PhoneSearchListing(
                    sections, state.resultsState is DataState.Loading, state.resultsState is DataState.Error,
                    recents, sources.providers.orEmpty().map { PhoneChoice(it.value, it.label) },
                    supported, sources.selected,
                )
            }.collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }

    fun search(query: String, types: List<String>, libraryOnly: Boolean, sourceIds: List<String>) {
        search.onQueryChanged(query)
        search.onFiltersChanged(
            types.mapNotNull { raw -> MediaType.entries.firstOrNull { it.name == raw } },
            libraryOnly,
            sourceIds.takeIf { data.searchSourcesSupported.value },
        )
    }
    fun searchOpened() = search.onResultOpened()

    fun observeAiRadio(changed: (Boolean) -> Unit): Cancellable {
        val job = helper.mainScope.launch { data.aiRadioAvailable.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }
    fun startStation(id: String): Boolean {
        val queue = data.selectedPlayer?.queueOrPlayerId ?: return false
        dispatcher.play(PlayRequest(queue, listOf(aiRadioStationUri(id)), QueueOption.REPLACE))
        return true
    }

    fun observeLibraryEditing(changed: (Boolean) -> Unit): Cancellable {
        val job = helper.mainScope.launch { data.grantedScopes.collect { changed(it.canEditLibrary) } }
        return Cancellable { job.cancel() }
    }

    fun observeActionMessages(changed: (String) -> Unit): Cancellable {
        val job = helper.mainScope.launch { actions.toasts.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }

    fun canFavorite(item: AppMediaItem): Boolean = item.canBeFavorited
    fun canMark(item: AppMediaItem): Boolean = item is MarkableItem
    fun toggleLibrary(item: AppMediaItem) {
        if (data.grantedScopes.value.canEditLibrary) actions.onLibraryClick(item)
    }
    fun favorite(item: AppMediaItem, value: Int) {
        if (data.grantedScopes.value.canEditLibrary && item.canBeFavorited) {
            actions.onFavoriteChange(item, when (value) { 1 -> true; -1 -> false; else -> null })
        }
    }
    fun mark(item: AppMediaItem, played: Boolean) {
        if (!data.grantedScopes.value.canEditLibrary) return
        if (played) actions.onMarkPlayed(item) else actions.onMarkUnplayed(item)
    }
    fun loadPlaylists(changed: (List<Playlist>) -> Unit): Cancellable {
        val job = helper.mainScope.launch { changed(actions.getEditablePlaylists()) }
        return Cancellable { job.cancel() }
    }
    fun createPlaylist(name: String, changed: (Playlist?) -> Unit) {
        helper.mainScope.launch {
            changed(name.trim().takeIf { it.isNotEmpty() && data.grantedScopes.value.canEditLibrary }
                ?.let { actions.createPlaylist(it) })
        }
    }
    fun addToPlaylist(item: AppMediaItem, playlist: Playlist) {
        if (data.grantedScopes.value.canEditLibrary) actions.addToPlaylist(item.mediaUri, playlist)
    }
    fun removeFromPlaylist(item: AppMediaItem, playlist: Playlist, removed: () -> Unit) {
        val position = (item as? PlayableItem)?.position ?: return
        if (data.grantedScopes.value.canEditLibrary && playlist.isEditable && !playlist.isDynamic) {
            actions.removeFromPlaylist(playlist.itemId, position, removed)
        }
    }

    fun hasPlaylistPosition(item: AppMediaItem): Boolean = (item as? PlayableItem)?.position != null
}
