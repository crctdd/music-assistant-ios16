package io.music_assistant.client.di

import androidx.compose.ui.graphics.toArgb
import io.music_assistant.client.data.model.server.DspConfigPreset
import io.music_assistant.client.data.model.client.ItemKind
import io.music_assistant.client.settings.CarPlatform
import io.music_assistant.client.settings.carBrowsableKinds
import io.music_assistant.client.settings.carPlayableKinds
import io.music_assistant.client.settings.carBulkActions
import io.music_assistant.client.settings.carTapAction
import io.music_assistant.client.settings.isCarSupported
import io.music_assistant.client.settings.CarDspAction
import io.music_assistant.client.settings.ConnectionHistoryEntry
import io.music_assistant.client.settings.DefaultClickOption
import io.music_assistant.client.settings.SettingsRepository
import io.music_assistant.client.ui.compose.library.LibraryCategory
import io.music_assistant.client.ui.compose.settings.CarActionsViewModel
import io.music_assistant.client.ui.compose.settings.SendspinSettingsViewModel
import io.music_assistant.client.ui.compose.settings.SettingsViewModel
import io.music_assistant.client.ui.theme.AccentColor
import io.music_assistant.client.ui.theme.accentPrimary
import io.music_assistant.client.utils.KeychainClientIdentity
import io.music_assistant.sendspin.api.AudioCodec
import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.koin.core.component.KoinComponent
import org.koin.core.component.inject
import platform.Foundation.NSData

data class PhoneAccent(val name: String, val light: Int, val dark: Int)
data class PhoneCarTab(val id: String, val enabled: Boolean)
data class PhoneSendspin(
    val name: String, val buffer: Int, val codec: String, val bitDepth: Int,
    val custom: Boolean, val tls: Boolean, val host: String, val port: Int, val path: String,
    val needsConfirmation: Boolean, val visualBuffer: Boolean, val delay: Int,
)
data class PhoneCarRule(val kind: String, val options: List<String>, val selected: List<String>, val bulk: Boolean)

object PhoneSettingsBridge : KoinComponent {
    private val helper = KmpHelper
    private val settings: SettingsRepository by inject()
    private val screen: SettingsViewModel by inject()
    private val sendspin: SendspinSettingsViewModel by inject()
    private val car: CarActionsViewModel by inject()
    private val certificate: KeychainClientIdentity by inject()

    fun observeConnections(changed: (List<ConnectionHistoryEntry>, String?) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(settings.connectionHistory, settings.clientCertificateAlias) { history, alias -> history to alias }
                .collect { (history, alias) -> changed(history, alias) }
        }
        return Cancellable { job.cancel() }
    }
    fun removeConnection(entry: ConnectionHistoryEntry) = screen.removeFromHistory(entry)

    fun verifyCertificate() {
        helper.mainScope.launch {
            if (settings.clientCertificateAlias.value != null &&
                withContext(Dispatchers.Default) { certificate.credential() } == null
            ) settings.setClientCertificateAlias(null)
        }
    }

    @OptIn(ExperimentalForeignApi::class)
    fun importCertificate(bytes: NSData, password: String, name: String, changed: (Int) -> Unit) {
        helper.mainScope.launch {
            when (val result = withContext(Dispatchers.Default) { certificate.import(bytes, password, name) }) {
                is KeychainClientIdentity.ImportResult.Imported -> {
                    settings.setClientCertificateAlias(result.name)
                    changed(0)
                }
                KeychainClientIdentity.ImportResult.WrongPassword -> changed(1)
                KeychainClientIdentity.ImportResult.Failed -> changed(2)
            }
        }
    }
    fun clearCertificate() {
        helper.mainScope.launch {
            withContext(Dispatchers.Default) { certificate.clear() }
            settings.setClientCertificateAlias(null)
        }
    }

    fun accents(): List<PhoneAccent> = AccentColor.entries.map(::makeAccent)
    private fun makeAccent(accent: AccentColor) = PhoneAccent(
        accent.name, accentPrimary(accent, false).toArgb(), accentPrimary(accent, true).toArgb(),
    )
    fun observeAccent(changed: (PhoneAccent) -> Unit): Cancellable {
        val job = helper.mainScope.launch { settings.accentColor.collect { changed(makeAccent(it)) } }
        return Cancellable { job.cancel() }
    }
    fun useCoverColors(): Boolean = settings.dynamicColors.value
    fun setCoverColors(enabled: Boolean) = settings.setDynamicColors(enabled)

    fun setAccent(name: String) {
        AccentColor.entries.firstOrNull { it.name == name }?.let(settings::setAccentColor)
    }

    fun observeSendspin(changed: (PhoneSendspin) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            combine(sendspin.draft, sendspin.isConfirmationPending, settings.showBufferVisualization,
                settings.sendspinStaticDelayMs) { draft, pending, buffer, delay ->
                val endpoint = draft.connectionOverride
                PhoneSendspin(draft.name, draft.bufferSeconds, draft.codecPreference.name, draft.bitDepth,
                    endpoint.enabled, endpoint.tls, endpoint.host, endpoint.port, endpoint.path, pending, buffer, delay)
            }.collect { changed(it) }
        }
        return Cancellable { job.cancel() }
    }
    fun sendspinCodecs(): List<String> = AudioCodec.entries.map { it.name }
    fun editSendspin(
        name: String, buffer: Int, codec: String, depth: Int,
        custom: Boolean, tls: Boolean, host: String, port: Int, path: String,
    ): Boolean {
        val selected = AudioCodec.entries.firstOrNull { it.name == codec } ?: return false
        if (name.isBlank() || buffer !in 5..30 || depth !in listOf(16, 24) ||
            (custom && (host.isBlank() || port !in 1..65535))
        ) return false
        sendspin.update {
            it.copy(name = name.trim(), bufferSeconds = buffer, codecPreference = selected, bitDepth = depth,
                connectionOverride = it.connectionOverride.copy(enabled = custom, tls = tls,
                    host = host.trim(), port = port, path = path.trim()))
        }
        sendspin.save()
        return true
    }
    fun resetSendspin() = sendspin.reset()
    fun confirmSendspin() = sendspin.confirm()
    fun cancelSendspin() = sendspin.dismiss()
    fun setVisualBuffer(enabled: Boolean) = settings.setShowBufferVisualization(enabled)
    fun setDelay(milliseconds: Int) = settings.setSendspinStaticDelayMs(milliseconds)

    fun observeCarTabs(changed: (List<PhoneCarTab>) -> Unit): Cancellable {
        val job = helper.mainScope.launch {
            car.tabsConfig.collect { tabs -> changed(tabs.map { PhoneCarTab(it.first.name, it.second) }) }
        }
        return Cancellable { job.cancel() }
    }
    fun saveCarTabs(tabs: List<PhoneCarTab>) {
        car.saveTabs(tabs.mapNotNull { tab ->
            LibraryCategory.entries.firstOrNull { it.name == tab.id }?.let { it to tab.enabled }
        })
    }

    fun carRules(): List<PhoneCarRule> {
        val platform = CarPlatform.CARPLAY
        return (carPlayableKinds + carBrowsableKinds).map { kind ->
            val bulk = kind in carBrowsableKinds
            val supported = DefaultClickOption.entries.filter { it.isCarSupported(platform, kind) }
            val selected = if (bulk) car.browsableBulkActions.value.carBulkActions(kind, platform)
                else listOf(car.playableClickActions.value.carTapAction(kind))
            PhoneCarRule(kind.name, supported.map { it.name }, selected.map { it.name }, bulk)
        }
    }

    fun saveCarRule(kind: String, options: List<String>) {
        val item = ItemKind.entries.firstOrNull { it.name == kind } ?: return
        val actions = options.distinct().mapNotNull { name ->
            DefaultClickOption.entries.firstOrNull { it.name == name && it.isCarSupported(CarPlatform.CARPLAY, item) }
        }
        if (item in carBrowsableKinds) car.saveBrowsableBulkActions(item, actions)
        else if (item in carPlayableKinds) actions.firstOrNull()?.let { car.savePlayableClickAction(item, it) }
    }

    fun carDspSummary(connect: Boolean): String = when (
        val action = if (connect) settings.carDspConnectAction.value else settings.carDspDisconnectAction.value
    ) {
        CarDspAction.Nothing -> "Nothing"
        CarDspAction.Disable -> "Disable DSP"
        is CarDspAction.Preset -> action.name
    }
    fun loadDspPresets(changed: (List<DspConfigPreset>) -> Unit): Cancellable {
        val job = helper.mainScope.launch { changed(helper.mainDataSource.getDspPresets()) }
        return Cancellable { job.cancel() }
    }
    fun setCarDsp(connect: Boolean, disable: Boolean, preset: DspConfigPreset?) {
        val action = when {
            preset != null -> CarDspAction.Preset(preset.presetId, preset.name)
            disable -> CarDspAction.Disable
            else -> CarDspAction.Nothing
        }
        if (connect) settings.setCarDspConnectAction(action) else settings.setCarDspDisconnectAction(action)
    }

    fun shareLogs(crash: Boolean, title: String) {
        if (crash) screen.shareCrashLog(title) else screen.shareLogs(title)
    }
    fun hasCrashLog(): Boolean = screen.hasCrashLog.value
    fun deleteCrashLog() = screen.deleteCrashLog()
}
