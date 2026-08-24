package com.example.flutter_gps_ar_fusion_app

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    
    private lateinit var sensorManager: SensorManager
    private var stepDetector: android.hardware.Sensor? = null
    private var sensorChannel: MethodChannel? = null

    // Create a dedicated listener object with fully qualified names
    private val stepListener = object : android.hardware.SensorEventListener {
        override fun onSensorChanged(event: android.hardware.SensorEvent?) {
            if (event?.sensor?.type == android.hardware.Sensor.TYPE_STEP_DETECTOR) {
                runOnUiThread {
                    sensorChannel?.invokeMethod("onStepDetected", null)
                }
            }
        }

        override fun onAccuracyChanged(sensor: android.hardware.Sensor?, accuracy: Int) {
            // Not needed for the step detector
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // This is the string that MUST match the Flutter code 
        val viewType = "arcore_view"
        
        // Get the BinaryMessenger
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Register the factory
        flutterEngine.platformViewsController.registry.registerViewFactory(
            viewType,
            ArCoreViewFactory(messenger, this)
        )

        sensorChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.flutter_high_accuracy_gps_app/sensors")
        sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        stepDetector = sensorManager.getDefaultSensor(android.hardware.Sensor.TYPE_STEP_DETECTOR)

        // Register the listener if the hardware sensor is available
        stepDetector?.let {
            sensorManager.registerListener(stepListener, it, SensorManager.SENSOR_DELAY_FASTEST)
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        // Unregister the specific listener cleanly
        sensorManager.unregisterListener(stepListener)
    }
}