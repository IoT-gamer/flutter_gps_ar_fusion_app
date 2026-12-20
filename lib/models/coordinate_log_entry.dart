class CoordinateLogEntry {
  final DateTime timestamp;
  final double latitude;
  final double longitude;
  final double heading;
  final double arTrustLevel;
  final String source;

  const CoordinateLogEntry({
    required this.timestamp,
    required this.latitude,
    required this.longitude,
    required this.heading,
    required this.arTrustLevel,
    required this.source,
  });

  Map<String, dynamic> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'latitude': latitude,
    'longitude': longitude,
    'heading': heading,
    'ar_trust_level': arTrustLevel,
    'source': source,
  };
}
