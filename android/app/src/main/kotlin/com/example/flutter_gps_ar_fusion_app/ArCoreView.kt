package com.example.flutter_gps_ar_fusion_app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.opengl.GLSurfaceView
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import androidx.core.content.ContextCompat
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.VpsAvailability
import com.google.ar.core.exceptions.CameraNotAvailableException
import com.google.ar.core.exceptions.SessionPausedException
import com.google.ar.core.exceptions.UnavailableApkTooOldException
import com.google.ar.core.exceptions.UnavailableArcoreNotInstalledException
import com.google.ar.core.exceptions.UnavailableDeviceNotCompatibleException
import com.google.ar.core.exceptions.UnavailableSdkTooOldException
import com.google.ar.core.exceptions.UnavailableUserDeclinedInstallationException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import java.util.concurrent.atomic.AtomicBoolean
import java.util.function.Consumer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

class ArCoreView(
    val context: Context,
    val activity: Activity,
    val viewId: Int,
    messenger: BinaryMessenger,
    creationParams: Map<String?, Any?>?,
    private val onDisposed: ((ArCoreView) -> Unit)? = null
) : PlatformView {

    private val glSurfaceView = MyArGlSurfaceView(context, activity)
    private val methodChannel =
        MethodChannel(messenger, "com.example.flutter_high_accuracy_gps_app/ar")
    private val arInitialized = AtomicBoolean(false)

    init {
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "refinePosition" -> {
                    val lat = call.argument<Double>("latitude")
                    val lng = call.argument<Double>("longitude")
                    if (lat != null && lng != null) {
                        glSurfaceView.renderer.checkAndRefineLocation(lat, lng, result)
                    } else {
                        result.error("INVALID_ARGS", "Missing lat/lng", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        if (checkArCoreAndPermissions()) {
            glSurfaceView.renderer.setMethodChannel(methodChannel)
            arInitialized.set(true)
            glSurfaceView.onResume()
        } else {
            Log.e("ArCoreView", "ARCore setup failed.")
        }
    }

    fun onResume() {
        if (arInitialized.get()) {
            glSurfaceView.onResume()
        }
    }

    fun onPause() {
        if (arInitialized.get()) {
            glSurfaceView.onPause()
        }
    }

    private fun checkArCoreAndPermissions(): Boolean {
        val hasCameraPermission = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED

        if (!hasCameraPermission) {
            Log.e("ArCoreView", "Camera permission is not granted.")
            return false
        }

        val availability = ArCoreApk.getInstance().checkAvailability(context)
        if (availability.isTransient) {
            Log.w("ArCoreView", "ARCore is in a transient state. Retrying...")
            return false
        }

        if (!availability.isSupported) {
            Log.e("ArCoreView", "ARCore is not supported on this device.")
            return false
        }

        Log.i("ArCoreView", "Camera permission and ARCore support are OK.")
        return true
    }

    override fun getView(): View = glSurfaceView

    override fun dispose() {
        onDisposed?.invoke(this)
        methodChannel.setMethodCallHandler(null)
        glSurfaceView.onDestroy()
        Log.d("ArCoreView", "View $viewId disposed")
    }
}

class MyArGlSurfaceView(context: Context, activity: Activity) : GLSurfaceView(context) {

    val renderer: MyArRenderer
    private var isResumed = false

    init {
        setEGLContextClientVersion(2)

        renderer = MyArRenderer(context, activity)
        setRenderer(renderer)
        renderMode = RENDERMODE_CONTINUOUSLY
    }

    override fun onResume() {
        if (isResumed) return
        // Resume ARCore Session FIRST, then start the GL render thread
        renderer.onResume()
        super.onResume()
        isResumed = true
    }

    override fun onPause() {
        if (!isResumed) return
        isResumed = false
        // Pause the GL render thread FIRST, then pause the ARCore Session
        super.onPause()
        renderer.onPause()
    }

    fun onDestroy() {
        onPause()
        renderer.closeSession()
    }
}

class MyArRenderer(
    private val context: Context,
    private val activity: Activity
) : GLSurfaceView.Renderer {

    private var methodChannel: MethodChannel? = null
    private val mainThreadHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var session: Session? = null
    private val backgroundRenderer = BackgroundRenderer()

    private var installRequested = false
    private var lastTrackingState: TrackingState? = null

    @Volatile
    private var viewportChanged = false
    private var viewportWidth = 0
    private var viewportHeight = 0

    @Volatile
    private var cameraTextureSet = false

    fun setMethodChannel(channel: MethodChannel) {
        this.methodChannel = channel
    }

    fun onResume() {
        if (session == null) {
            try {
                when (ArCoreApk.getInstance().requestInstall(activity, !installRequested)) {
                    ArCoreApk.InstallStatus.INSTALLED -> {
                        val newSession = Session(context)
                        val config = Config(newSession).apply {
                            updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
                            if (newSession.isGeospatialModeSupported(Config.GeospatialMode.ENABLED)) {
                                geospatialMode = Config.GeospatialMode.ENABLED
                            }
                        }
                        newSession.configure(config)
                        session = newSession
                        Log.i("MyArRenderer", "ARCore session created and configured.")
                    }
                    ArCoreApk.InstallStatus.INSTALL_REQUESTED -> {
                        installRequested = true
                        return
                    }
                }
            } catch (e: Exception) {
                Log.e("MyArRenderer", "Failed to create ARCore session", e)
                when (e) {
                    is UnavailableArcoreNotInstalledException,
                    is UnavailableUserDeclinedInstallationException ->
                        Log.e("MyArRenderer", "ARCore not installed or user declined.")
                    is UnavailableApkTooOldException -> Log.e("MyArRenderer", "ARCore APK is too old.")
                    is UnavailableSdkTooOldException -> Log.e("MyArRenderer", "ARCore SDK is too old.")
                    is UnavailableDeviceNotCompatibleException ->
                        Log.e("MyArRenderer", "ARCore not supported on this device.")
                    else -> Log.e("MyArRenderer", "Unknown ARCore error", e)
                }
                return
            }
        }

        try {
            session?.let {
                it.resume()
                cameraTextureSet = false
                viewportChanged = true
                Log.i("MyArRenderer", "ARCore session resumed.")
            }
        } catch (e: CameraNotAvailableException) {
            Log.e("MyArRenderer", "Camera not available on resume. Resetting session.", e)
            session = null
        }
    }

    fun onPause() {
        session?.let {
            it.pause()
            Log.i("MyArRenderer", "ARCore session paused.")
        }
    }

    fun closeSession() {
        session?.let {
            it.close()
            session = null
            Log.i("MyArRenderer", "ARCore session closed.")
        }
    }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        backgroundRenderer.createOnGlThread()
        cameraTextureSet = false
        viewportChanged = true
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        viewportWidth = width
        viewportHeight = height
        viewportChanged = true
    }

    override fun onDrawFrame(gl: GL10?) {
        val localSession = session ?: return

        try {
            if (!cameraTextureSet && backgroundRenderer.textureId != -1) {
                localSession.setCameraTextureName(backgroundRenderer.textureId)
                cameraTextureSet = true
            }

            if (viewportChanged && viewportWidth > 0 && viewportHeight > 0) {
                localSession.setDisplayGeometry(0, viewportWidth, viewportHeight)
                viewportChanged = false
            }

            val frame = localSession.update()
            backgroundRenderer.draw(frame)

            val camera = frame.camera
            val currentState = camera.trackingState
            if (currentState != lastTrackingState) {
                Log.i("MyArRenderer", "Tracking state changed to: $currentState")
                mainThreadHandler.post {
                    methodChannel?.invokeMethod("onTrackingStateUpdate", currentState.toString())
                }
                lastTrackingState = currentState
            }

            if (currentState == TrackingState.TRACKING) {
                val translation = camera.pose.translation
                val poseList = listOf(
                    translation[0].toDouble(),
                    translation[1].toDouble(),
                    translation[2].toDouble()
                )
                mainThreadHandler.post {
                    methodChannel?.invokeMethod("onArPoseUpdate", poseList)
                }
            }
        } catch (e: SessionPausedException) {
            // Expected transiently during lifecycle transitions; ignore
        } catch (e: CameraNotAvailableException) {
            Log.e("MyArRenderer", "Camera not available", e)
        } catch (e: Exception) {
            Log.e("MyArRenderer", "Exception during onDrawFrame", e)
        }
    }

    fun checkAndRefineLocation(lat: Double, lng: Double, result: MethodChannel.Result) {
        val localSession = session ?: return result.error("NO_SESSION", "AR Session is null", null)

        localSession.checkVpsAvailabilityAsync(
            lat,
            lng,
            Consumer { availability ->
                if (availability != VpsAvailability.AVAILABLE) {
                    result.error(
                        "VPS_UNAVAILABLE",
                        "VPS is not available at this location ($availability)",
                        null
                    )
                    return@Consumer
                }

                val earth = localSession.earth
                if (earth?.trackingState == TrackingState.TRACKING) {
                    val pose = earth.cameraGeospatialPose
                    val response = mapOf(
                        "latitude" to pose.latitude,
                        "longitude" to pose.longitude,
                        "heading" to pose.heading,
                        "accuracy" to pose.horizontalAccuracy
                    )
                    result.success(response)
                } else {
                    result.error(
                        "NOT_TRACKING",
                        "VPS available, but camera not yet localized. Look around buildings.",
                        null
                    )
                }
            }
        )
    }
}