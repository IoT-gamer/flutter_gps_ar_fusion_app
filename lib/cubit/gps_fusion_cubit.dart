import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vector_math/vector_math_64.dart' as vector;

import '../algorithms/kalman_filter.dart';
import '../models/kalman_position.dart';

part 'gps_fusion_state.dart';

class GpsFusionCubit extends Cubit<GpsFusionState> {
  GpsFusionCubit() : super(const GpsFusionState()) {
    _initializeServices();
  }

  // Controllers and Subscriptions
  StreamSubscription<Position>? _positionStreamSubscription;
  StreamSubscription<CompassEvent>? _compassSubscription;
  static const _arChannel = MethodChannel(
    'com.example.flutter_high_accuracy_gps_app/ar',
  );
  static const _sensorChannel = MethodChannel(
    'com.example.flutter_high_accuracy_gps_app/sensors',
  );

  // Internal State logic
  final KalmanFilter _kalmanFilter = KalmanFilter();
  bool _isKalmanInitialized = false;
  vector.Vector3? _lastArPosition;
  final double _fixedStrideLength = 0.75;

  // UI State
  double _currentHeading = 0.0;
  DateTime _lastEmitTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const _uiUpdateInterval = Duration(milliseconds: 250);

  Future<void> _initializeServices() async {
    await _requestPermissions();
    _startGpsUpdates();

    _arChannel.setMethodCallHandler(_onPlatformChannelMessage);
    _sensorChannel.setMethodCallHandler((call) async {
      if (call.method == 'onStepDetected') _handleStepDetected();
    });

    _compassSubscription = FlutterCompass.events?.listen((event) {
      if (event.heading != null) {
        _currentHeading = event.heading!;
      }
    });
  }

  Future<void> _requestPermissions() async {
    LocationPermission locationPermission = await Geolocator.checkPermission();
    if (locationPermission == LocationPermission.denied) {
      locationPermission = await Geolocator.requestPermission();
    }
    var cameraStatus = await Permission.camera.request();
    var activityStatus = await Permission.activityRecognition.request();

    if (locationPermission != LocationPermission.denied &&
        locationPermission != LocationPermission.deniedForever &&
        cameraStatus.isGranted &&
        activityStatus.isGranted) {
      emit(state.copyWith(permissionsGranted: true));
    } else {
      emit(state.copyWith(arStatus: "Permissions required."));
    }
  }

  void _startGpsUpdates() {
    _positionStreamSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 1,
          ),
        ).listen((Position position) {
          if (!_isKalmanInitialized && position.accuracy < 20) {
            _kalmanFilter.initialize(
              lat: position.latitude,
              lon: position.longitude,
              accuracy: position.accuracy,
            );
            _isKalmanInitialized = true;

            String newStatus = state.arStatus;
            if (!newStatus.contains("AR Status") &&
                !newStatus.contains("Tracking")) {
              newStatus = "Kalman Initialized. Waiting for AR updates...";
            }

            emit(
              state.copyWith(
                fusedPosition: KalmanPosition(
                  position.latitude,
                  position.longitude,
                ),
                arStatus: newStatus,
              ),
            );
          } else if (_isKalmanInitialized) {
            _kalmanFilter.update(
              lat: position.latitude,
              lon: position.longitude,
              accuracy: position.accuracy,
            );
            _updatePathAndEmit(fallbackStatus: null);
          }
        });
  }

  void _handleStepDetected() {
    if (!_isKalmanInitialized) return;
    double headingRad = (pi / 180.0) * state.currentHeading;
    final deltaNorth = _fixedStrideLength * cos(headingRad);
    final deltaEast = _fixedStrideLength * sin(headingRad);

    _kalmanFilter.predict(deltaNorth: deltaNorth, deltaEast: deltaEast);
    _updatePathAndEmit(fallbackStatus: "Fallback: Pedometer Tracking");
  }

  Future<void> _onPlatformChannelMessage(MethodCall call) async {
    if (call.method == 'onArPoseUpdate') {
      final List<double>? translation = call.arguments?.cast<double>();
      if (translation == null ||
          translation.length < 3 ||
          !_isKalmanInitialized)
        return;

      final currentArPosition = vector.Vector3(
        translation[0],
        translation[1],
        translation[2],
      );

      if (_lastArPosition != null) {
        final distanceMoved = currentArPosition.distanceTo(_lastArPosition!);
        double headingRad = (pi / 180.0) * state.currentHeading;
        final deltaNorth = distanceMoved * cos(headingRad);
        final deltaEast = distanceMoved * sin(headingRad);

        _kalmanFilter.predict(deltaNorth: deltaNorth, deltaEast: deltaEast);
        _updatePathAndEmit(
          fallbackStatus: "AR Tracking Active",
          isReadyOverride: true,
        );
      } else {
        emit(state.copyWith(arStatus: "AR Tracking Active", isReady: true));
      }
      _lastArPosition = currentArPosition;
    } else if (call.method == 'onTrackingStateUpdate') {
      final String status = call.arguments as String;
      if (status != "TRACKING") _lastArPosition = null;
      emit(
        state.copyWith(
          arStatus: "AR Status: $status",
          isReady: status == "TRACKING",
        ),
      );
    }
  }

  void _updatePathAndEmit({
    String? fallbackStatus,
    bool? isReadyOverride,
    bool force = false,
  }) {
    final now = DateTime.now();
    if (!force && now.difference(_lastEmitTime) < _uiUpdateInterval) {
      return;
    }
    _lastEmitTime = now;

    final stateArray = _kalmanFilter.getState();
    final newPos = KalmanPosition(stateArray[0], stateArray[2]);
    final newLatLng = LatLng(stateArray[0], stateArray[2]);

    final updatedPath = List<LatLng>.from(state.pathHistory);
    // Avoid duplicating identical points while stationary
    if (updatedPath.isEmpty ||
        (updatedPath.last.latitude - newLatLng.latitude).abs() > 1e-6 ||
        (updatedPath.last.longitude - newLatLng.longitude).abs() > 1e-6) {
      updatedPath.add(newLatLng);
      if (updatedPath.length > 1000) updatedPath.removeAt(0);
    }

    emit(
      state.copyWith(
        fusedPosition: newPos,
        pathHistory: updatedPath,
        arStatus: fallbackStatus ?? state.arStatus,
        isReady: isReadyOverride ?? state.isReady,
      ),
    );
  }

  void setTrustLevel(double val) {
    if (_isKalmanInitialized) _kalmanFilter.setTrustLevel(val);
    emit(state.copyWith(arTrustLevel: val));
  }

  Future<void> refineWithVps() async {
    if (state.fusedPosition == null) return;
    emit(state.copyWith(isRefining: true));

    try {
      final result = await _arChannel.invokeMapMethod<String, dynamic>(
        'refinePosition',
        {
          'latitude': state.fusedPosition!.latitude,
          'longitude': state.fusedPosition!.longitude,
        },
      );

      if (result != null) {
        final double newLat = result['latitude'];
        final double newLon = result['longitude'];
        final double accuracy = result['accuracy'];

        _kalmanFilter.initialize(
          lat: newLat,
          lon: newLon,
          accuracy: accuracy < 2.0 ? 0.5 : accuracy,
        );

        final newPos = KalmanPosition(newLat, newLon);

        emit(
          state.copyWith(
            isRefining: false,
            fusedPosition: newPos,
            arStatus: "VPS Locked! Accuracy: ${accuracy.toStringAsFixed(1)}m",
            snackBarMessage:
                "Updated Position via VPS (Acc: ${accuracy.toStringAsFixed(1)}m)",
            isErrorMessage: false,
          ),
        );
      }
    } on PlatformException catch (e) {
      emit(
        state.copyWith(
          isRefining: false,
          arStatus: "VPS Error: ${e.message}",
          snackBarMessage: "VPS Failed: ${e.message}",
          isErrorMessage: true,
        ),
      );
    }
  }

  void clearMessage() => emit(state.copyWith(clearMessage: true));

  @override
  Future<void> close() {
    _positionStreamSubscription?.cancel();
    _compassSubscription?.cancel();
    return super.close();
  }
}
