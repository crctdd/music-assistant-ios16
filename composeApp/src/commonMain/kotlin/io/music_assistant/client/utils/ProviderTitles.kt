package io.music_assistant.client.utils

/** Never translate songs, artists or user-authored names just because the text matches. */
internal fun localizedProviderTitle(
    name: String,
    mediaType: String,
    translationKey: String?,
    locale: String,
    provider: String = "",
    itemId: String = "",
): String {
    if (!locale.startsWith("zh", ignoreCase = true)) return name
    // Older servers strip translation_key. Match only provider-owned reserved IDs and types;
    // never infer a translation from a song title or an ordinary user playlist name.
    val domain = provider.substringBefore("--")
    val folderTitle = if (mediaType == "folder") providerFolderTitles[Triple(domain, itemId, name)] else null
    if (folderTitle != null) return folderTitle
    val systemTitle = when {
        domain == "neteasecloudmusic" && mediaType == "folder" && itemId == "recommended_radios" && name == "Personal Radio" -> "私人电台"
        domain == "neteasecloudmusic" && mediaType == "playlist" && itemId == "personal_fm_dynamic" && name == "Personal FM" -> "私人 FM"
        domain == "neteasecloudmusic" && mediaType == "playlist" &&
            (itemId == "heart_mode_dynamic" || Regex("heart_mode_dynamic:[0-9]+:[0-9]+").matches(itemId)) && name == "Heart Mode" -> "心动模式"
        domain == "lxmusic" && name == "LX Radio" &&
            ((mediaType == "folder" && itemId == "recommended_radios") ||
                (mediaType == "playlist" && itemId == "list:fm:radio")) -> "LX 电台"
        mediaType == "folder" && name == "Recommended new tracks" &&
            ((domain == "qqmusic" && itemId == "new_songs") ||
                (domain == "neteasecloudmusic" && itemId == "recommended_new_songs")) -> "推荐新歌"
        else -> null
    }
    if (systemTitle != null) return systemTitle
    if (translationKey.isNullOrBlank()) return name
    if (mediaType !in setOf("folder", "playlist", "radio")) return name
    return when (translationKey to name) {
        "personal_radio" to "Personal Radio" -> "私人电台"
        "personal_fm" to "Personal FM" -> "私人 FM"
        "heart_mode" to "Heart Mode" -> "心动模式"
        "recommended_new_tracks" to "Recommended new tracks" -> "推荐新歌"
        "radio" to "LX Radio" -> "LX 电台"
        else -> name
    }
}

internal fun defaultPhoneName(locale: String): String =
    if (locale.startsWith("zh", ignoreCase = true)) "我的手机" else "My Phone"

/** Exact reserved folder identities observed in read-only recommendations responses. */
private val providerFolderTitles = mapOf(
    Triple("qqmusic", "guess_recommend", "Recommended tracks") to "推荐歌曲",
    Triple("neteasecloudmusic", "daily_songs", "Recommended tracks") to "推荐歌曲",
    Triple("qqmusic", "recommended_playlists", "Recommended playlists") to "推荐歌单",
    Triple("neteasecloudmusic", "recommended_playlists", "Recommended playlists") to "推荐歌单",
    Triple("lxmusic", "recommended_playlists", "Playlist Picks") to "精选歌单",
    Triple("lxmusic", "daily_songs", "Daily Picks") to "每日推荐",
    Triple("lxmusic", "recommended_new_songs", "New Song Picks") to "新歌精选",
    Triple("bilibili", "rank_music", "Music chart") to "音乐排行榜",
    Triple("bilibili", "new_music", "New releases") to "最新发行",
    Triple("bilibili", "region_music", "Regional chart") to "分区排行榜",
    Triple("opensubsonic", "subsonic_newest_podcasts", "Newest Podcast Episodes") to "最新播客单集",
    Triple("opensubsonic", "subsonic_starred_albums", "Starred Items") to "已收藏项目",
    Triple("opensubsonic", "subsonic_new_albums", "Recently added albums") to "最近添加的专辑",
    Triple("opensubsonic", "subsonic_most_played", "Most Played Albums") to "最常播放的专辑",
    Triple("recommendations", "in_progress", "In progress") to "继续播放",
    Triple("recommendations", "recently_played", "Recently played") to "最近播放",
    Triple("recommendations", "recently_added_tracks", "Recently added tracks") to "最近添加的歌曲",
    Triple("recommendations", "recently_added_albums", "Recently added albums") to "最近添加的专辑",
    Triple("recommendations", "random_artists", "Random artists") to "随机艺人",
    Triple("recommendations", "random_albums", "Random albums") to "随机专辑",
    Triple("recommendations", "recent_favorite_tracks", "Recently favorited tracks") to "最近收藏的歌曲",
    Triple("recommendations", "favorite_playlists", "Favorite playlists") to "收藏的歌单",
    Triple("recommendations", "favorite_radio", "Favorite Radio stations") to "收藏的电台",
    Triple("recommendations", "recent_artists", "Recent artists") to "最近聆听的艺人",
    Triple("recommendations", "recent_tracks", "Recent tracks") to "最近聆听的歌曲",
    Triple("recommendations", "forgotten_tracks", "Forgotten Tracks") to "被遗忘的歌曲",
    Triple("recommendations", "forgotten_albums", "Forgotten Albums") to "被遗忘的专辑",
    Triple("recommendations", "forgotten_artists", "Forgotten Artists") to "被遗忘的艺人",
    Triple("recommendations", "most_played_tracks", "Most Played Tracks") to "最常播放的歌曲",
    Triple("recommendations", "never_played_tracks", "Never / Rarely Played") to "从未或很少播放",
)
