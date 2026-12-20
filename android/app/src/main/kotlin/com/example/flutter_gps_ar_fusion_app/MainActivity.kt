package com.example.flutter_gps_ar_fusion_app

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var sensorManager: SensorManager
    private var stepDetector: Sensor? = null
    private var sensorChannel: MethodChannel? = null
    private var arCoreViewFactory: ArCoreViewFactory? = null

    private val stepListener = object : SensorEventListener {
        override fun onSensorChanged(event: SensorEvent?) {
            if (event?.sensor?.type == Sensor.TYPE_STEP_DETECTOR) {
                runOnUiThread {
                    sensorChannel?.invokeMethod("onStepDetected", null)
                }
            }
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
            // Not needed for the step detector
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val viewType = "arcore_view"
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        arCoreViewFactory = ArCoreViewFactory(messenger, this)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            viewType,
            arCoreViewFactory!!
        )

        sensorChannel = MethodChannel(
            messenger,
            "com.example.flutter_high_accuracy_gps_app/sensors"
        )
        sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        stepDetector = sensorManager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR)

        stepDetector?.let {
            sensorManager.registerListener(stepListener, it, SensorManager.SENSOR_DELAY_FASTEST)
        }
    }

    override fun onResume() {
        super.onResume()
        arCoreViewFactory?.onResume()
    }

    override fun onPause() {
        arCoreViewFactory?.onPause()
        super.onPause()
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::sensorManager.isInitialized) {
            sensorManager.unregisterListener(stepListener)
        }
    }
}