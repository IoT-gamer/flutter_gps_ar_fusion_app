import 'package:vector_math/vector_math_64.dart' as vector;
import 'dart:math';

class KalmanFilter {
  late vector.Vector4 _x;
  late vector.Matrix4 _p;
  final vector.Matrix4 _q = vector.Matrix4.identity()
    ..storage[0] = 0.1
    ..storage[5] = 0.5
    ..storage[10] = 0.1
    ..storage[15] = 0.5;

  late vector.Matrix2 _r;
  final vector.Matrix4 _h = vector.Matrix4(
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  )..transpose();

  void setTrustLevel(double sliderValue) {
    double baseNoise = (1.0 - sliderValue);
    if (baseNoise < 0.001) baseNoise = 0.001;
    _q.setIdentity();
    _q[0] = baseNoise;
    _q[10] = baseNoise;
    _q[5] = baseNoise * 5.0;
    _q[15] = baseNoise * 5.0;
  }

  void initialize({
    required double lat,
    required double lon,
    required double accuracy,
  }) {
    _x = vector.Vector4(lat, 0, lon, 0);
    _p = vector.Matrix4.identity() * (accuracy * accuracy);
    _r = vector.Matrix2(accuracy, 0, 0, accuracy);
  }

  void predict({required double deltaNorth, required double deltaEast}) {
    const metersPerDegreeLat = 111132.954;
    double lat = _x[0];
    double deltaLat = deltaNorth / metersPerDegreeLat;
    double deltaLon =
        deltaEast / (metersPerDegreeLat * cos(vector.radians(lat)));
    _x[0] += deltaLat;
    _x[2] += deltaLon;
    _p.add(_q);
  }

  void update({
    required double lat,
    required double lon,
    required double accuracy,
  }) {
    final double variance = accuracy * accuracy;
    _r = vector.Matrix2(variance, 0, 0, variance);

    final z = vector.Vector2(lat, lon);
    final hx = vector.Vector2(_x[0], _x[2]);
    final y = z - hx;

    final pht = _p.multiplied(_h);
    final s = _h.transposed().multiplied(pht);
    final s_2x2 = vector.Matrix2(
      s.storage[0],
      s.storage[1],
      s.storage[4],
      s.storage[5],
    );
    s_2x2.add(_r);

    final sInv = s_2x2..invert();
    final k = vector.Matrix4.zero();
    final phtStorage = pht.storage;
    final sInvStorage = sInv.storage;
    final kStorage = k.storage;

    kStorage[0] =
        phtStorage[0] * sInvStorage[0] + phtStorage[4] * sInvStorage[1];
    kStorage[1] =
        phtStorage[1] * sInvStorage[0] + phtStorage[5] * sInvStorage[1];
    kStorage[2] =
        phtStorage[2] * sInvStorage[0] + phtStorage[6] * sInvStorage[1];
    kStorage[3] =
        phtStorage[3] * sInvStorage[0] + phtStorage[7] * sInvStorage[1];
    kStorage[4] =
        phtStorage[0] * sInvStorage[2] + phtStorage[4] * sInvStorage[3];
    kStorage[5] =
        phtStorage[1] * sInvStorage[2] + phtStorage[5] * sInvStorage[3];
    kStorage[6] =
        phtStorage[2] * sInvStorage[2] + phtStorage[6] * sInvStorage[3];
    kStorage[7] =
        phtStorage[3] * sInvStorage[2] + phtStorage[7] * sInvStorage[3];

    final k_mult_y = vector.Vector4.zero();
    k_mult_y[0] = kStorage[0] * y[0] + kStorage[4] * y[1];
    k_mult_y[1] = kStorage[1] * y[0] + kStorage[5] * y[1];
    k_mult_y[2] = kStorage[2] * y[0] + kStorage[6] * y[1];
    k_mult_y[3] = kStorage[3] * y[0] + kStorage[7] * y[1];
    _x.add(k_mult_y);

    final kh = k.multiplied(_h.transposed());
    final imkh = (vector.Matrix4.identity()..sub(kh));
    _p = imkh.multiplied(_p);
  }

  vector.Vector4 getState() => _x;
}
