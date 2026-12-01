@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)
package io.music_assistant.client.ui.compose.home.players

import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import kotlinx.cinterop.useContents
import platform.AVKit.AVRoutePickerView
import platform.CoreGraphics.CGRectMake
import platform.UIKit.*

/** No UIKitView cutout inside a Compose Dialog: the entire presentation is UIKit.
 * The user taps the real AVRoutePickerView, with no synthetic/private-button actions.
 * Opening this panel does not activate audio, start playback or change MA control targets.
 */
private class AudioRouteController : UIViewController(nibName = null, bundle = null) {
    private val picker = AVRoutePickerView().apply {
        setPrioritizesVideoDevices(false)
        backgroundColor = UIColor.systemBackgroundColor
        accessibilityLabel = "选择系统 AirPlay 音频设备"
    }
    private val heading = UILabel().apply {
        text = "系统 AirPlay · 手机音频"
        textAlignment = NSTextAlignmentCenter
        textColor = UIColor.labelColor
    }
    private val detail = UILabel().apply {
        text = "轻点下方原生 AirPlay 按钮选择设备。\n只转发手机音频，不迁移 MA 队列。\n向下轻扫可关闭此面板。"
        numberOfLines = 0
        textAlignment = NSTextAlignmentCenter
        textColor = UIColor.secondaryLabelColor
    }
    override fun viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.systemBackgroundColor
        view.addSubview(heading)
        view.addSubview(detail)
        view.addSubview(picker)
    }
    override fun viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        val width = view.bounds.useContents { size.width }
        heading.setFrame(CGRectMake(20.0, 52.0, width - 40.0, 36.0))
        detail.setFrame(CGRectMake(20.0, 96.0, width - 40.0, 100.0))
        picker.setFrame(CGRectMake((width - 80.0) / 2.0, 212.0, 80.0, 80.0))
    }
}

@Composable
actual fun SystemAudioRoutePicker() {
    TextButton(onClick = {
        var presenter = UIApplication.sharedApplication.keyWindow?.rootViewController
        while (presenter?.presentedViewController != null) presenter = presenter?.presentedViewController
        presenter?.presentViewController(AudioRouteController().apply {
            modalPresentationStyle = UIModalPresentationPageSheet
        }, animated = true, completion = null)
    }) { Text("系统 AirPlay") }
}
