package com.example.flutter_gps_ar_fusion_app

import android.app.Activity
import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class ArCoreViewFactory(
    private val messenger: BinaryMessenger,
    private val activity: Activity
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    private var activeView: ArCoreView? = null

    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView {
        val creationParams = args as Map<String?, Any?>?
        val view = ArCoreView(
            context = context!!,
            activity = activity,
            viewId = viewId,
            messenger = messenger,
            creationParams = creationParams,
            onDisposed = { disposedView ->
                if (activeView === disposedView) {
                    activeView = null
                }
            }
        )
        activeView = view
        return view
    }

    fun onResume() {
        activeView?.onResume()
    }

    fun onPause() {
        activeView?.onPause()
    }
}