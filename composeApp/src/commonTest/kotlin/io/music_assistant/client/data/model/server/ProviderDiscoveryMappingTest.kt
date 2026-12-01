package io.music_assistant.client.data.model.server

import io.music_assistant.client.data.factory.MediaItemFactory
import io.music_assistant.client.utils.myJson
import kotlin.test.Test
import kotlin.test.assertEquals

/** Sanitized real API shapes: translation_key is null on the installed server. */
class ProviderDiscoveryMappingTest {
    private val factory = MediaItemFactory(StubServiceClient()) { "zh-Hans-CN" }
    private fun mapped(provider: String, id: String, type: String, name: String): String? {
        val json = """{"item_id":"$id","provider":"$provider","name":"$name","media_type":"$type","translation_key":null,"uri":"$provider://$type/$id"}"""
        return factory.create(myJson.decodeFromString<ServerMediaItem>(json))?.name
    }

    @Test fun realNullKeyDiscoveryResponsesReachDisplayModels() {
        assertEquals("私人电台", mapped("neteasecloudmusic--fixture", "recommended_radios", "folder", "Personal Radio"))
        assertEquals("私人 FM", mapped("neteasecloudmusic--fixture", "personal_fm_dynamic", "playlist", "Personal FM"))
        assertEquals("心动模式", mapped("neteasecloudmusic--fixture", "heart_mode_dynamic:123:456", "playlist", "Heart Mode"))
        assertEquals("LX 电台", mapped("lxmusic--fixture", "recommended_radios", "folder", "LX Radio"))
        assertEquals("LX 电台", mapped("lxmusic--fixture", "list:fm:radio", "playlist", "LX Radio"))
        assertEquals("推荐新歌", mapped("qqmusic--fixture", "new_songs", "folder", "Recommended new tracks"))
        assertEquals("推荐新歌", mapped("neteasecloudmusic--fixture", "recommended_new_songs", "folder", "Recommended new tracks"))
    }

    @Test fun allObservedSystemFoldersReachDisplayModels() {
        assertEquals("推荐歌曲", mapped("qqmusic--fixture", "guess_recommend", "folder", "Recommended tracks"))
        assertEquals("推荐歌曲", mapped("neteasecloudmusic--fixture", "daily_songs", "folder", "Recommended tracks"))
        assertEquals("推荐歌单", mapped("qqmusic--fixture", "recommended_playlists", "folder", "Recommended playlists"))
        assertEquals("推荐歌单", mapped("neteasecloudmusic--fixture", "recommended_playlists", "folder", "Recommended playlists"))
        assertEquals("精选歌单", mapped("lxmusic--fixture", "recommended_playlists", "folder", "Playlist Picks"))
        assertEquals("每日推荐", mapped("lxmusic--fixture", "daily_songs", "folder", "Daily Picks"))
        assertEquals("新歌精选", mapped("lxmusic--fixture", "recommended_new_songs", "folder", "New Song Picks"))
        assertEquals("音乐排行榜", mapped("bilibili--fixture", "rank_music", "folder", "Music chart"))
        assertEquals("最新发行", mapped("bilibili--fixture", "new_music", "folder", "New releases"))
        assertEquals("分区排行榜", mapped("bilibili--fixture", "region_music", "folder", "Regional chart"))
        assertEquals("最新播客单集", mapped("opensubsonic--fixture", "subsonic_newest_podcasts", "folder", "Newest Podcast Episodes"))
        assertEquals("已收藏项目", mapped("opensubsonic--fixture", "subsonic_starred_albums", "folder", "Starred Items"))
        assertEquals("最近添加的专辑", mapped("opensubsonic--fixture", "subsonic_new_albums", "folder", "Recently added albums"))
        assertEquals("最常播放的专辑", mapped("opensubsonic--fixture", "subsonic_most_played", "folder", "Most Played Albums"))
        assertEquals("继续播放", mapped("recommendations", "in_progress", "folder", "In progress"))
        assertEquals("最近播放", mapped("recommendations", "recently_played", "folder", "Recently played"))
        assertEquals("最近添加的歌曲", mapped("recommendations", "recently_added_tracks", "folder", "Recently added tracks"))
        assertEquals("最近添加的专辑", mapped("recommendations", "recently_added_albums", "folder", "Recently added albums"))
        assertEquals("随机艺人", mapped("recommendations", "random_artists", "folder", "Random artists"))
        assertEquals("随机专辑", mapped("recommendations", "random_albums", "folder", "Random albums"))
        assertEquals("最近收藏的歌曲", mapped("recommendations", "recent_favorite_tracks", "folder", "Recently favorited tracks"))
        assertEquals("收藏的歌单", mapped("recommendations", "favorite_playlists", "folder", "Favorite playlists"))
        assertEquals("收藏的电台", mapped("recommendations", "favorite_radio", "folder", "Favorite Radio stations"))
        assertEquals("最近聆听的艺人", mapped("recommendations", "recent_artists", "folder", "Recent artists"))
        assertEquals("最近聆听的歌曲", mapped("recommendations", "recent_tracks", "folder", "Recent tracks"))
        assertEquals("被遗忘的歌曲", mapped("recommendations", "forgotten_tracks", "folder", "Forgotten Tracks"))
        assertEquals("被遗忘的专辑", mapped("recommendations", "forgotten_albums", "folder", "Forgotten Albums"))
        assertEquals("被遗忘的艺人", mapped("recommendations", "forgotten_artists", "folder", "Forgotten Artists"))
        assertEquals("最常播放的歌曲", mapped("recommendations", "most_played_tracks", "folder", "Most Played Tracks"))
        assertEquals("从未或很少播放", mapped("recommendations", "never_played_tracks", "folder", "Never / Rarely Played"))
    }

    @Test fun exactIdentityProtectsUserContent() {
        assertEquals("Recommended tracks", mapped("qqmusic", "user-guess_recommend", "folder", "Recommended tracks"))
        assertEquals("Recommended tracks", mapped("neteasecloudmusic", "user-daily_songs", "folder", "Recommended tracks"))
        assertEquals("Recommended playlists", mapped("qqmusic", "user-recommended_playlists", "folder", "Recommended playlists"))
        assertEquals("Recommended playlists", mapped("neteasecloudmusic", "user-recommended_playlists", "folder", "Recommended playlists"))
        assertEquals("Playlist Picks", mapped("lxmusic", "user-recommended_playlists", "folder", "Playlist Picks"))
        assertEquals("Daily Picks", mapped("lxmusic", "user-daily_songs", "folder", "Daily Picks"))
        assertEquals("New Song Picks", mapped("lxmusic", "user-recommended_new_songs", "folder", "New Song Picks"))
        assertEquals("Music chart", mapped("bilibili", "user-rank_music", "folder", "Music chart"))
        assertEquals("New releases", mapped("bilibili", "user-new_music", "folder", "New releases"))
        assertEquals("Regional chart", mapped("bilibili", "user-region_music", "folder", "Regional chart"))
        assertEquals("Newest Podcast Episodes", mapped("opensubsonic", "user-subsonic_newest_podcasts", "folder", "Newest Podcast Episodes"))
        assertEquals("Starred Items", mapped("opensubsonic", "user-subsonic_starred_albums", "folder", "Starred Items"))
        assertEquals("Recently added albums", mapped("opensubsonic", "user-subsonic_new_albums", "folder", "Recently added albums"))
        assertEquals("Most Played Albums", mapped("opensubsonic", "user-subsonic_most_played", "folder", "Most Played Albums"))
        assertEquals("In progress", mapped("recommendations", "user-in_progress", "folder", "In progress"))
        assertEquals("Recently played", mapped("recommendations", "user-recently_played", "folder", "Recently played"))
        assertEquals("Recently added tracks", mapped("recommendations", "user-recently_added_tracks", "folder", "Recently added tracks"))
        assertEquals("Recently added albums", mapped("recommendations", "user-recently_added_albums", "folder", "Recently added albums"))
        assertEquals("Random artists", mapped("recommendations", "user-random_artists", "folder", "Random artists"))
        assertEquals("Random albums", mapped("recommendations", "user-random_albums", "folder", "Random albums"))
        assertEquals("Recently favorited tracks", mapped("recommendations", "user-recent_favorite_tracks", "folder", "Recently favorited tracks"))
        assertEquals("Favorite playlists", mapped("recommendations", "user-favorite_playlists", "folder", "Favorite playlists"))
        assertEquals("Favorite Radio stations", mapped("recommendations", "user-favorite_radio", "folder", "Favorite Radio stations"))
        assertEquals("Recent artists", mapped("recommendations", "user-recent_artists", "folder", "Recent artists"))
        assertEquals("Recent tracks", mapped("recommendations", "user-recent_tracks", "folder", "Recent tracks"))
        assertEquals("Forgotten Tracks", mapped("recommendations", "user-forgotten_tracks", "folder", "Forgotten Tracks"))
        assertEquals("Forgotten Albums", mapped("recommendations", "user-forgotten_albums", "folder", "Forgotten Albums"))
        assertEquals("Forgotten Artists", mapped("recommendations", "user-forgotten_artists", "folder", "Forgotten Artists"))
        assertEquals("Most Played Tracks", mapped("recommendations", "user-most_played_tracks", "folder", "Most Played Tracks"))
        assertEquals("Never / Rarely Played", mapped("recommendations", "user-never_played_tracks", "folder", "Never / Rarely Played"))
        assertEquals("Heart Mode", mapped("library", "128", "playlist", "Heart Mode"))
    }

    @Test fun userNamesAndOtherProvidersAreUnchanged() {
        assertEquals("Heart Mode", mapped("neteasecloudmusic--fixture", "12345", "playlist", "Heart Mode"))
        assertEquals("Personal Radio", mapped("other--fixture", "recommended_radios", "folder", "Personal Radio"))
        assertEquals("Personal FM", mapped("neteasecloudmusic--fixture", "personal_fm_dynamic", "track", "Personal FM"))
        assertEquals("Custom radio", mapped("lxmusic--fixture", "list:fm:radio", "playlist", "Custom radio"))
        assertEquals("Heart Mode", mapped("neteasecloudmusic--fixture", "heart_mode_dynamic:custom", "playlist", "Heart Mode"))
    }
}
