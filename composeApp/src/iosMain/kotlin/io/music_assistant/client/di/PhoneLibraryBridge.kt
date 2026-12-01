package io.music_assistant.client.di

import io.music_assistant.client.data.UserPreferences
import io.music_assistant.client.data.model.client.AlbumType
import io.music_assistant.client.data.model.client.LibraryFilters
import io.music_assistant.client.data.model.client.GenreContentType
import io.music_assistant.client.data.model.client.GenreEmptyFilter
import io.music_assistant.client.data.model.client.MediaType
import io.music_assistant.client.data.model.client.QueueOption
import io.music_assistant.client.data.model.server.aiRadioStationUri
import io.music_assistant.client.data.play.PlayDispatcher
import io.music_assistant.client.data.play.PlayRequest
import io.music_assistant.client.data.model.client.SortField
import io.music_assistant.client.data.model.client.SortOffer
import io.music_assistant.client.data.model.client.SortOption
import io.music_assistant.client.data.model.client.items.AppMediaItem
import io.music_assistant.client.data.model.client.items.Album
import io.music_assistant.client.data.model.client.items.Track
import io.music_assistant.client.data.model.client.items.PodcastEpisode
import io.music_assistant.client.data.model.client.ArtistType
import io.music_assistant.client.data.model.client.ClickContext
import io.music_assistant.client.data.model.client.appearsIn
import io.music_assistant.client.data.model.client.itemKind
import io.music_assistant.client.data.model.client.toClickContext
import io.music_assistant.client.data.model.client.SubItemContext
import io.music_assistant.client.data.model.client.items.MarkableItem
import io.music_assistant.client.data.model.client.items.PlayableItem
import io.music_assistant.client.data.model.client.items.Playlist
import io.music_assistant.client.data.model.client.items.canBeFavorited
import io.music_assistant.client.data.repository.ProviderRepository
import io.music_assistant.client.settings.SettingsRepository
import io.music_assistant.client.settings.DefaultClickOption
import io.music_assistant.client.settings.ViewMode
import io.music_assistant.client.ui.compose.common.DataState
import io.music_assistant.client.ui.compose.common.items.ItemAction
import io.music_assistant.client.ui.compose.common.items.effectiveFor
import io.music_assistant.client.ui.compose.common.items.resolvePlayButtonActions
import io.music_assistant.client.ui.compose.common.items.toPlayMode
import io.music_assistant.client.ui.compose.common.viewmodel.ActionsViewModel
import io.music_assistant.client.ui.compose.home.HomeScreenViewModel
import io.music_assistant.client.ui.compose.item.opensItemDetails
import io.music_assistant.client.ui.compose.library.LibraryListViewModel
import io.music_assistant.client.ui.compose.library.LibraryCategory
import io.music_assistant.client.ui.compose.library.mergeHiddenCategories
import io.music_assistant.client.ui.compose.library.reconcileLibraryCategories
import io.music_assistant.client.ui.compose.library.visibleCategories
import io.music_assistant.client.ui.compose.search.SearchSources
import io.music_assistant.client.ui.compose.search.SearchViewModel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import org.koin.core.component.KoinComponent
import org.koin.core.component.get
import org.koin.core.component.inject
import org.koin.core.parameter.parametersOf

data class PhoneChoice(val id: String, val name: String)
data class PhoneLibraryCategory(val id: String, val enabled: Boolean)
data class PhoneClickRule(val context: ClickContext, val selected: DefaultClickOption, val options: List<DefaultClickOption>)
data class PhoneRelatedMedia(val type: String, val item: AppMediaItem)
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

    private val LibraryCategory.phoneId: String get() = mediaType?.name ?: name

    fun observeCategories(changed: (List<PhoneLibraryCategory>) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(settings.libraryCategoryConfig, data.aiRadioAvailable) { stored, aiRadio ->
                visibleCategories(reconcileLibraryCategories(stored), aiRadio).distinctBy { it.first }
                    .map { (category, enabled) -> PhoneLibraryCategory(category.phoneId, enabled) }
            }.collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }

    fun saveCategories(categories: List<PhoneLibraryCategory>) {
        val current = reconcileLibraryCategories(settings.libraryCategoryConfig.value).distinctBy { it.first }
        val visible = visibleCategories(current, data.aiRadioAvailable.value).associateBy { it.first.phoneId }
        val edited = categories.distinctBy { it.id }.mapNotNull { edit ->
            visible[edit.id]?.first?.let { it to edit.enabled }
        }
        settings.setLibraryCategoryConfig(mergeHiddenCategories(edited, current).map { (category, enabled) ->
            SettingsRepository.LibraryCategoryPref(category.name, enabled)
        })
    }

    fun clickRules(item: AppMediaItem): List<PhoneClickRule> {
        val kind = item.itemKind() ?: return emptyList()
        val selected = settings.defaultClickActions.value[kind].orEmpty()
        return ClickContext.entries.filter { kind.appearsIn(it) }.map { context ->
            PhoneClickRule(context, selected[context] ?: DefaultClickOption.PLAY_NOW,
                DefaultClickOption.entries.filter { it.isAvailableIn(context, kind) })
        }
    }

    fun saveClickRules(item: AppMediaItem, rules: List<PhoneClickRule>) {
        val kind = item.itemKind() ?: return
        val valid = rules.filter { kind.appearsIn(it.context) && it.selected.isAvailableIn(it.context, kind) }
        settings.setDefaultClickActions(kind, settings.defaultClickActions.value[kind].orEmpty() +
            valid.associate { it.context to it.selected })
    }

    fun clickContext(context: SubItemContext?) = context?.toClickContext()

    fun playDefault(item: AppMediaItem, context: ClickContext?, fromHere: (() -> Unit)?): Boolean {
        val uri = item.mediaUri ?: return false
        val queue = data.selectedPlayer?.queueOrPlayerId ?: return false
        val kind = item.itemKind()
        val option = if (kind != null && context != null) settings.defaultClickActions.value[kind]?.get(context) else null
        val action = (option ?: DefaultClickOption.PLAY_NOW).effectiveFor(item, data.playMediaSupport.value) ?: return false
        if (action == ItemAction.PlayFromHere && fromHere != null) {
            fromHere()
        } else {
            dispatchPlayback(queue, uri, action)
        }
        return true
    }

    fun additionalPlaybackActions(item: AppMediaItem): List<String> = playbackActions(item).map { it.first }

    fun playAdditional(item: AppMediaItem, id: String): Boolean {
        val uri = item.mediaUri ?: return false
        val queue = data.selectedPlayer?.queueOrPlayerId ?: return false
        val action = playbackActions(item).firstOrNull { it.first == id }?.second ?: return false
        dispatchPlayback(queue, uri, action)
        return true
    }

    private fun playbackActions(item: AppMediaItem) =
        resolvePlayButtonActions(item, default = null, playMediaSupport = data.playMediaSupport.value).mapNotNull {
            when (it) {
                ItemAction.PlayShuffled -> "shuffle" to it
                ItemAction.StartEndlessMix -> "endless" to it
                ItemAction.PlayFromBeginning -> "beginning" to it
                else -> null
            }
        }

    private fun dispatchPlayback(queue: String, uri: String, action: ItemAction) {
        val mode = action.toPlayMode() ?: return
        dispatcher.play(PlayRequest(queue, listOf(uri), mode.option, endlessMixMode = mode.endlessMix,
            shuffle = mode.shuffle, startFromBeginning = mode.startFromBeginning))
    }

    fun opensDetails(item: AppMediaItem): Boolean = item.opensItemDetails

    fun relatedMedia(item: AppMediaItem, container: AppMediaItem?): List<PhoneRelatedMedia> = buildList {
        fun addRelated(type: String, candidate: AppMediaItem?) {
            if (candidate != null && (candidate.itemId != container?.itemId || candidate.mediaType != container.mediaType)) {
                add(PhoneRelatedMedia(type, candidate))
            }
        }
        when (item) {
            is Track -> {
                addRelated("album", item.album)
                item.artists.forEach { addRelated("artist", it) }
            }
            is Album -> item.artists.forEach { addRelated("artist", it) }
            is PodcastEpisode -> addRelated("podcast", item.podcast)
            else -> Unit
        }
    }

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
        hideEmpty: GenreEmptyFilter, genreContentType: GenreContentType?, genreMediaType: MediaType?,
    ) {
        val model = list(section)
        model.setFilters(model.state.value.filters.copy(
            favorite = favorite,
            providers = providers,
            genres = genres.mapNotNull(String::toIntOrNull),
            albumArtistsOnly = albumArtistsOnly,
            albumTypes = albumTypes,
            audiobookArtistType = authorType,
            hideEmpty = hideEmpty,
            genreContentType = genreContentType,
            genreMediaType = genreMediaType.takeIf { genreContentType == GenreContentType.MUSIC },
        ))
    }
    fun resetLibraryFilters(section: String) = list(section).setFilters(LibraryFilters.DEFAULT)

    fun observeSearch(changed: (PhoneSearchListing) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(search.state, preferences.recentSearches, providers.providers,
                data.searchSourcesSupported) { state, recents, providers, supported ->
                val result = state.resultsState.dataOrNull
                val sources = SearchSources.of(providers.dataOrNull, emptyList())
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
                    supported,
                )
            }.collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }

    fun search(query: String, types: List<String>, libraryOnly: Boolean) {
        search.onQueryChanged(query)
        search.onFiltersChanged(
            types.mapNotNull { raw -> MediaType.entries.firstOrNull { it.name == raw } },
            libraryOnly,
            sources = null,
        )
    }

    fun selectedSearchSources(): List<String> = preferences.searchSources.value

    fun saveSearchSources(ids: List<String>, completed: (Boolean) -> Unit) {
        helper.mainScope.launch {
            completed(data.searchSourcesSupported.value && preferences.setSearchSources(ids))
        }
    }
    fun searchOpened() = search.onResultOpened()

    fun clearRecentSearches(completed: (Boolean) -> Unit) {
        helper.mainScope.launch { completed(preferences.clearRecentSearches()) }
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

    fun observeDislikeSupport(changed: (Boolean) -> Unit): Cancellable {
        val job = helper.mainScope.launch { data.dislikeSupported.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }

    fun observeActionMessages(changed: (String) -> Unit): Cancellable {
        val job = helper.mainScope.launch { actions.toasts.collect { changed(it) } }
        return Cancellable { job.cancel() }
    }

    fun canFavorite(item: AppMediaItem): Boolean = item.canBeFavorited
    fun favoriteState(item: AppMediaItem): Int = when (data.favoriteFor(item)) {
        true -> 1
        false -> if (data.dislikeSupported.value) -1 else 0
        null -> 0
    }
    fun observeFavoriteChanges(changed: () -> Unit): Cancellable {
        val job = helper.mainScope.launch { data.favoriteOverrides.collect { changed() } }
        return Cancellable { job.cancel() }
    }
    fun canMark(item: AppMediaItem): Boolean = item is MarkableItem
    fun toggleLibrary(item: AppMediaItem) {
        if (data.grantedScopes.value.canEditLibrary) actions.onLibraryClick(item)
    }
    fun favorite(item: AppMediaItem, value: Int) {
        if (data.grantedScopes.value.canEditLibrary && item.canBeFavorited) {
            if (value == -1 && !data.dislikeSupported.value) return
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
