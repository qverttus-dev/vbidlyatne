package dev.qverttus.vbidlyatne

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val externalChannelName = "vbidlyatne/external_links"
    private val deepLinkChannelName = "vbidlyatne/deep_links"

    private var deepLinkChannel: MethodChannel? = null
    private var initialDeepLink: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.action == Intent.ACTION_VIEW) {
            initialDeepLink = intent?.dataString
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        deepLinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            deepLinkChannelName,
        )
        deepLinkChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") {
                result.success(initialDeepLink)
                initialDeepLink = null
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, externalChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "openUrl") {
                    val url = call.argument<String>("url")
                    val fallbackUrl = call.argument<String>("fallbackUrl")
                    val opened = (!url.isNullOrBlank() && tryOpenUrl(url)) ||
                        (!fallbackUrl.isNullOrBlank() && tryOpenUrl(fallbackUrl))
                    result.success(opened)
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == Intent.ACTION_VIEW) {
            val link = intent.dataString
            if (!link.isNullOrBlank()) {
                if (deepLinkChannel != null) {
                    deepLinkChannel?.invokeMethod("onLink", link)
                } else {
                    initialDeepLink = link
                }
            }
        }
    }

    private fun tryOpenUrl(rawUrl: String): Boolean {
        return try {
            val viewIntent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUrl)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(viewIntent)
            true
        } catch (_: Exception) {
            false
        }
    }
}