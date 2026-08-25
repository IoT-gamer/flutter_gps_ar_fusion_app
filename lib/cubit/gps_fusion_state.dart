part of 'gps_fusion_cubit.dart';

class GpsFusionState {
  final bool permissionsGranted;
  final String arStatus;
  final KalmanPosition? fusedPosition;
  final List<LatLng> pathHistory;
  final double arTrustLevel;
  final bool isRefining;
  final double currentHeading;
  final bool isReady;
  final String? snackBarMessage;
  final bool isErrorMessage;

  const GpsFusionState({
    this.permissionsGranted = false,
    this.arStatus = "Initializing ARCore...",
    this.fusedPosition,
    this.pathHistory = const [],
    this.arTrustLevel = 0.5,
    this.isRefining = false,
    this.currentHeading = 0.0,
    this.isReady = false,
    this.snackBarMessage,
    this.isErrorMessage = false,
  });

  GpsFusionState copyWith({
    bool? permissionsGranted,
    String? arStatus,
    KalmanPosition? fusedPosition,
    List<LatLng>? pathHistory,
    double? arTrustLevel,
    bool? isRefining,
    double? currentHeading,
    bool? isReady,
    String? snackBarMessage,
    bool? isErrorMessage,
    bool clearMessage = false, // Helper to clear one-time UI messages
  }) {
    return GpsFusionState(
      permissionsGranted: permissionsGranted ?? this.permissionsGranted,
      arStatus: arStatus ?? this.arStatus,
      fusedPosition: fusedPosition ?? this.fusedPosition,
      pathHistory: pathHistory ?? this.pathHistory,
      arTrustLevel: arTrustLevel ?? this.arTrustLevel,
      isRefining: isRefining ?? this.isRefining,
      currentHeading: currentHeading ?? this.currentHeading,
      isReady: isReady ?? this.isReady,
      snackBarMessage: clearMessage
          ? null
          : (snackBarMessage ?? this.snackBarMessage),
      isErrorMessage: isErrorMessage ?? this.isErrorMessage,
    );
  }
}
