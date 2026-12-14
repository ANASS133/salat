package com.example.salat

import android.Manifest
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val WIDGET_CHANNEL = "com.example.salat/home_widget"
        private const val STORAGE_CHANNEL = "com.example.salat/storage"
        private const val NOTIFICATIONS_CHANNEL = "com.example.salat/notifications"
        private const val COMPASS_CHANNEL = "com.example.salat/compass"
        private const val APP_STORE_PREFS = "salat_app_store"
        private const val REQUEST_POST_NOTIFICATIONS = 4011
    }

    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, WIDGET_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidgets" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args != null) {
                        SalatWidgetStore.saveFromMap(applicationContext, args)
                        SalatWidgetUpdater.updateAllWidgets(applicationContext)
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "setRamadanMode" -> {
                    val enabled = call.argument<Boolean>("ramadanMode") ?: false
                    SalatWidgetStore.setRamadanMode(applicationContext, enabled)
                    SalatWidgetUpdater.updateAllWidgets(applicationContext)
                    result.success(true)
                }
                "getRamadanMode" -> {
                    result.success(SalatWidgetStore.getRamadanMode(applicationContext))
                }
                "setCustomization" -> {
                    val theme = call.argument<String>("theme") ?: "emerald"
                    val opacity = call.argument<Double>("opacity") ?: 1.0
                    val language = call.argument<String>("language") ?: "en"
                    SalatWidgetStore.setCustomization(applicationContext, theme, opacity, language)
                    SalatWidgetUpdater.updateAllWidgets(applicationContext)
                    result.success(true)
                }
                "requestPinWidget" -> {
                    val size = call.argument<String>("size") ?: "small"
                    result.success(requestPin(size))
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, STORAGE_CHANNEL).setMethodCallHandler { call, result ->
            val prefs = applicationContext.getSharedPreferences(APP_STORE_PREFS, Context.MODE_PRIVATE)
            when (call.method) {
                "readString" -> {
                    val key = call.argument<String>("key")
                    result.success(if (key != null) prefs.getString(key, null) else null)
                }
                "writeString" -> {
                    val key = call.argument<String>("key")
                    val value = call.argument<String>("value")
                    if (key != null && value != null) {
                        prefs.edit().putString(key, value).apply()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "remove" -> {
                    val key = call.argument<String>("key")
                    if (key != null) {
                        prefs.edit().remove(key).apply()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, NOTIFICATIONS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> requestNotificationPermission(result)
                "scheduleAlarms" -> {
                    val rawList = call.argument<List<*>>("alarms")
                    val maps = rawList?.filterIsInstance<Map<*, *>>() ?: emptyList()
                    val count = SalatAlarmScheduler.scheduleAlarms(applicationContext, maps)
                    result.success(count)
                }
                "cancelAll" -> {
                    SalatAlarmScheduler.cancelAll(applicationContext)
                    result.success(true)
                }
                "testNotification" -> {
                    val adhanAudio = call.argument<Boolean>("adhanAudio") ?: true
                    SalatAlarmScheduler.showNotification(
                        context = applicationContext,
                        id = 9999,
                        title = "Salat · Settat",
                        body = if (adhanAudio) {
                            "Test Adhan chime notification for Settat, Morocco."
                        } else {
                            "Test prayer reminder notification for Settat, Morocco."
                        },
                        useAdhanAudio = adhanAudio,
                    )
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, COMPASS_CHANNEL).setStreamHandler(CompassStreamHandler(applicationContext))
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        val granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(true)
            return
        }
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_POST_NOTIFICATIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_POST_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
        }
    }

    private fun requestPin(size: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return false
        }
        val manager = AppWidgetManager.getInstance(applicationContext)
        if (!manager.isRequestPinAppWidgetSupported) {
            return false
        }
        val providerClass = when (size) {
            "medium" -> SalatMediumWidgetProvider::class.java
            "large" -> SalatLargeWidgetProvider::class.java
            else -> SalatSmallWidgetProvider::class.java
        }
        val provider = ComponentName(applicationContext, providerClass)
        return manager.requestPinAppWidget(provider, null, null)
    }
}

private class CompassStreamHandler(private val context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private var sensorManager: SensorManager? = null
    private var eventSink: EventChannel.EventSink? = null
    private val gravity = FloatArray(3)
    private val geomagnetic = FloatArray(3)
    private var hasGravity = false
    private var hasGeomagnetic = false

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        val manager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
        sensorManager = manager
        val rotationVector = manager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        if (rotationVector != null) {
            manager.registerListener(this, rotationVector, SensorManager.SENSOR_DELAY_UI)
        } else {
            val accel = manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
            val mag = manager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
            if (accel != null && mag != null) {
                manager.registerListener(this, accel, SensorManager.SENSOR_DELAY_UI)
                manager.registerListener(this, mag, SensorManager.SENSOR_DELAY_UI)
            }
        }
    }

    override fun onCancel(arguments: Any?) {
        sensorManager?.unregisterListener(this)
        eventSink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        val sink = eventSink ?: return
        when (event.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR -> {
                val rotationMatrix = FloatArray(9)
                val orientation = FloatArray(3)
                SensorManager.getRotationMatrixFromVector(rotationMatrix, event.values)
                SensorManager.getOrientation(rotationMatrix, orientation)
                val azimuth = (Math.toDegrees(orientation[0].toDouble()) + 360.0) % 360.0
                sink.success(azimuth)
            }
            Sensor.TYPE_ACCELEROMETER -> {
                System.arraycopy(event.values, 0, gravity, 0, 3)
                hasGravity = true
                emitFallback(sink)
            }
            Sensor.TYPE_MAGNETIC_FIELD -> {
                System.arraycopy(event.values, 0, geomagnetic, 0, 3)
                hasGeomagnetic = true
                emitFallback(sink)
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun emitFallback(sink: EventChannel.EventSink) {
        if (!hasGravity || !hasGeomagnetic) return
        val r = FloatArray(9)
        val i = FloatArray(9)
        if (SensorManager.getRotationMatrix(r, i, gravity, geomagnetic)) {
            val orientation = FloatArray(3)
            SensorManager.getOrientation(r, orientation)
            val azimuth = (Math.toDegrees(orientation[0].toDouble()) + 360.0) % 360.0
            sink.success(azimuth)
        }
    }
}
