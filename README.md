# Flutter GPS AR Fusion App

![Work in Progress](https://img.shields.io/badge/status-work%20in%20progress-yellow)

A Flutter application designed to achieve centimeter-level relative precision and trajectory smoothness by fusing **GNSS (Global Navigation Satellite System)** data with **Visual Inertial Odometry (VIO)** from Google ARCore, **Magnetic Heading**, and **Hardware Step Detection**.

This project uses a custom Kalman Filter to bridge the gap between slow, noisy satellite updates with high-frequency visual tracking data. This results in a **jitter-free** and **continuous path**.

The application visualizes this "jitter-free" path on an interactive map and supports recording and exporting timestamped coordinate logs to JSON.

This project now includes **Google ARCore Geospatial API** integration, allowing for global localization (VPS) to correct drift using Google Street View data.


## 📷 Screenshots
<img src="docs/images/demo1.jpg" alt="drawing" height="300"/>

## 🚀 Features

* **Sensor Fusion:** Combines three distinct data sources:
    * **GPS:** Absolute Position (Lat/Lon).
    * **ARCore:** Precise relative distance (Visual Odometry).
    * **Magnetometer:** Real-time True North heading.
    * **VPS:** High-precision global localization.
    * **Pedometer:** Hardware step detection fallback for when AR tracking is unavailable (e.g., in low light or featureless areas).

* **Geospatial Alignment (VPS):**
    * **Refine Location:** One-click check to localize against Google Earth data.
    * **Drift Correction:** Instantly snaps the user's location to the correct spot with <1m accuracy if visual features are available.

* **Real-time Tuning:** Includes a **"Fusion Balance" slider** to dynamically adjust the Kalman Filter's trust:
    * **Trust GPS:** Rely more on satellite data (fixes drift, but adds jitter).
    * **Trust AR:** Rely more on visual odometry (smooth path, but susceptible to drift).

* **Coordinate Logging & JSON Export:**
    * **One-Tap Toggle:** Start and stop trajectory recording from the AppBar with a live point counter.
    * **Rate & Distance Throttling:** Logs fused coordinates at a configurable interval (default 1 Hz) and minimum displacement threshold (default 0.5 m) to keep files compact while still forcing immediate capture of discrete VPS fixes.
    * **Scoped Storage Export:** Saves structured `.json` logs (timestamp, latitude, longitude, heading, trust level, and update source: `gps`, `ar`, `pedometer`, or `vps`) to a user-selected directory via `file_picker`.

* **Interactive Map Visualization:** Uses `google_maps_flutter` (Google Maps SDK for Android) to draw the user's path in real-time with throttled UI updates for smooth AR camera performance.
    * **Blue Line:** Represents the smooth, fused trajectory.
    * **Red Marker:** Represents the current estimated position.

* **Custom Kalman Filter:** Implements a 4-state Kalman filter (Latitude, Longitude, Velocity North, Velocity East) to merge data sources intelligently.

* **Native ARCore Integration:** Uses a custom Android Platform View (`ArCoreView`) rendered via Hybrid Composition with full Activity lifecycle (`onPause`/`onResume`) forwarding and `GeospatialMode` enabled.

* **Real-time Dashboard:** Displays raw GPS data, AR relative displacement, and the final fused coordinates side-by-side.

* **Permissions Handling:** Manages run-time requests for Camera (AR), Location (Fine/Coarse), and Activity Recognition permissions.

## 🛠 Architecture

The app operates using a Predict-Update cycle:

1. **Prediction (High Frequency):**
    * **Distance:** The native Android layer captures camera motion (`TrackingState` and `Pose`) and sends the relative delta to Flutter. If AR tracking is lost, the system gracefully falls back to Android's hardware `TYPE_STEP_DETECTOR` to estimate distance using stride length.
    * **Direction:** `flutter_compass` provides the device's absolute bearing (True North).
    * **Logic:** The Kalman Filter projects the distance (from AR or Steps) along the Compass heading to predict the new coordinate.

2. **Update (Lower Frequency):**
    * **GPS:** The `geolocator` plugin provides absolute GPS coordinates to correct the predicted state.
    * **VPS (On Demand):** The user triggers a "Refine" action. The app queries the ARCore Geospatial API. If the camera recognizes the surroundings (via Street View), the Kalman Filter is hard-reset to this high-accuracy position.

## 📦 Tech Stack
* **Frontend:** Flutter (Dart), `flutter_bloc` (Cubit state management)
* **Native Module:** Kotlin (Android)
* **AR Engine:** Google ARCore SDK (via `GLSurfaceView`, custom Renderer, and Geospatial API)
* **Mapping:** `google_maps_flutter`
* **Data Export:** `file_picker` (JSON via Android Storage Access Framework)
* **Sensors:** `flutter_compass` (Magnetometer), `geolocator` (GNSS), Android `TYPE_STEP_DETECTOR`
* **Math:** `vector_math_64`

## 📋 Prerequisites
* **Hardware:** An Android device that supports **Google ARCore** (Google Play Services for AR).
* **OS:** Android 10.0 (API level 29) or later (required for Activity Recognition permissions).
* **Environment:** Flutter SDK installed (Dart SDK >= 3.14.3).

Note: This project currently supports **Android only**.

## ⚙️ Installation

1. **Clone the repository:**
   ```bash
    git clone https://github.com/IoT-gamer/flutter_gps_ar_fusion_app.git
    cd flutter_gps_ar_fusion_app
   ```

2. **Configure API Key:**

    * Enable both **Maps SDK for Android** (required for map rendering) and **ARCore API** (required for VPS functionality) in the [Google Cloud Console](https://console.cloud.google.com/).

    * Add the `<meta-data>` entries inside the `<application>` tag in `android/app/src/main/AndroidManifest.xml` using Gradle manifest placeholders:
        ```XML
        <meta-data
            android:name="com.google.android.ar.API_KEY"
            android:value="${AR_CORE_API_KEY}" />

        <meta-data
            android:name="com.google.android.geo.API_KEY"
            android:value="${MAPS_API_KEY}" />
        ```
    * Add your keys to android/local.properties (this file should be in .gitignore):
3. **Install dependencies:**
    ```bash
    flutter pub get
    ```
4. **Run on a physical device:**
    * Connect your ARCore-supported Android device via USB.
    * Ensure "Developer Options" and "USB Debugging" are enabled.
    ```bash
    flutter run
    ```

## 📱 Usage

1. **Grant Permissions:** Accept Camera (AR), Location, and Physical Activity permissions.

2. **Initialization:** Wait for a GPS fix to initialize the map center.
    
3. **Tracking:** Walk normally. The path will be smooth (AR) but geographically approximate (GPS). If the camera is covered, it will fall back to pedometer tracking.

4. **Log Coordinates:** Tap **Log** in the AppBar to begin recording fused coordinates. Tap **Stop** to finish the session and choose where to save the `.json` file.

5. **Refine (VPS):** If you notice the map path is offset from reality, press the **Refine/Explore** button.

6.  **Tuning:** Use the slider at the bottom of the screen:
    * **Slide Left (Trust GPS):** Use this if the blue line is drifting through buildings. The path will snap to the raw GPS points.
    * **Slide Right (Trust AR):** Use this if the GPS is jittering wildly. The path will become very smooth but may drift over long distances.

## 📂 Project Structure

```text
lib/
├── main.dart                          # Application entry point and theme configuration
├── algorithms/
│   └── kalman_filter.dart             # Math-heavy state matrix and prediction logic
├── cubit/
│   ├── gps_fusion_cubit.dart          # Handles GPS streams, MethodChannels, and business logic
│   └── gps_fusion_state.dart          # Immutable state data class for the UI
├── models/
│   └── kalman_position.dart           # Simple data class for fused coordinates
├── screens/
    ├── coordinate_log_entry.dart      # Serializable coordinate log record for JSON export
│   └── gps_fusion_screen.dart         # The declarative UI, map rendering, and BlocBuilders
android/
├── app/src/main/kotlin/com/example/flutter_gps_ar_fusion_app/
    ├── MainActivity.kt                # Registers Native View Factory, Step Sensor, and lifecycle forwarding
    ├── ArCoreView.kt                  # PlatformView wrapper, GLSurfaceView, and MyArRenderer
    ├── ArCoreViewFactory.kt           # Factory for creating and tracking the active ArCoreView
    └── BackgroundRenderer.kt          # Renders the camera feed to the GLSurface
```

## ⚠️ Known Limitations

* **VPS Availability:** VPS only works in areas covered by Google Street View. Indoor support is limited.
* **Data Usage:** Loading Google Maps tiles and checking VPS availability consumes mobile data.
* **Quota & Cost:** Both the Maps SDK for Android and ARCore Geospatial API have free tier limits. Exceeding these may incur costs or limit usage. Monitor your usage in the Google Cloud Console.
* **Magnetic Interference:** The compass can be affected by large metal objects (cars, steel beams), causing the path to temporarily skew.
* **Stride Variability:** Pedometer fallback uses a fixed stride length, which may cause drift for users with significantly longer or shorter strides.
* **Behavior:** VPS works best when the user points the camera at buildings or distinct skylines, whereas VIO tracking works best looking at the ground.

## 🙋 Feedback & Issues
Found a bug or have a feature request? Please open an issue to let us know!

## 📜 License
This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details