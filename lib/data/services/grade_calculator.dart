import 'dart:collection';

/// Hasil perhitungan kemiringan medan & kenaikan elevasi dari sampel GPS.
class GradeSample {
  const GradeSample({
    required this.gradePercent,
    required this.elevationGainDeltaM,
    required this.smoothedAltitudeM,
  });

  final double gradePercent;
  final double elevationGainDeltaM;
  final double smoothedAltitudeM;
}

/// Kalkulator kemiringan medan (`gradePercent`) menggunakan ambang jarak
/// minimal dan *moving average* untuk meredam noise elevasi GPS.
///
/// Rumus: `grade (%) = (Δ elevasi meter / Δ jarak horizontal meter) × 100`.
class GradeCalculator {
  GradeCalculator({
    this.minDistanceMeters = 12.0,
    this.movingAverageWindow = 5,
    this.altitudeSmoothingWindow = 3,
    this.minElevationGainStepM = 1.0,
    this.maxAbsGradePercent = 25.0,
  }) : assert(minDistanceMeters > 0),
       assert(movingAverageWindow > 0),
       assert(altitudeSmoothingWindow > 0);

  final double minDistanceMeters;
  final int movingAverageWindow;
  final int altitudeSmoothingWindow;
  final double minElevationGainStepM;
  final double maxAbsGradePercent;

  final Queue<double> _altitudeWindow = Queue<double>();
  final Queue<double> _gradeWindow = Queue<double>();

  double? _anchorAltitudeM;
  double _accumulatedDistanceM = 0;
  double _lastGainReferenceAltitudeM = 0;
  bool _hasGainReference = false;
  double _currentGradePercent = 0;

  double get currentGradePercent => _currentGradePercent;

  void reset() {
    _altitudeWindow.clear();
    _gradeWindow.clear();
    _anchorAltitudeM = null;
    _accumulatedDistanceM = 0;
    _lastGainReferenceAltitudeM = 0;
    _hasGainReference = false;
    _currentGradePercent = 0;
  }

  /// Memasukkan segmen pergerakan GPS terbaru dan mengembalikan [GradeSample].
  GradeSample addSample({
    required double distanceDeltaM,
    required double altitudeM,
  }) {
    final smoothedAlt = _pushWindow(_altitudeWindow, altitudeM, altitudeSmoothingWindow);

    if (!_hasGainReference) {
      _hasGainReference = true;
      _lastGainReferenceAltitudeM = smoothedAlt;
      _anchorAltitudeM = smoothedAlt;
      return GradeSample(
        gradePercent: 0,
        elevationGainDeltaM: 0,
        smoothedAltitudeM: smoothedAlt,
      );
    }

    // Akumulasi elevation gain dengan deadband agar jitter GPS diam tidak terhitung.
    double elevationGainDeltaM = 0;
    final gainDiff = smoothedAlt - _lastGainReferenceAltitudeM;
    if (gainDiff >= minElevationGainStepM) {
      elevationGainDeltaM = gainDiff;
      _lastGainReferenceAltitudeM = smoothedAlt;
    } else if (gainDiff <= -minElevationGainStepM) {
      _lastGainReferenceAltitudeM = smoothedAlt;
    }

    if (distanceDeltaM <= 0) {
      return GradeSample(
        gradePercent: _currentGradePercent,
        elevationGainDeltaM: elevationGainDeltaM,
        smoothedAltitudeM: smoothedAlt,
      );
    }

    _accumulatedDistanceM += distanceDeltaM;
    final anchorAlt = _anchorAltitudeM ?? smoothedAlt;

    if (_accumulatedDistanceM >= minDistanceMeters) {
      final deltaElevation = smoothedAlt - anchorAlt;
      final rawGrade = ((deltaElevation / _accumulatedDistanceM) * 100.0)
          .clamp(-maxAbsGradePercent, maxAbsGradePercent);

      _currentGradePercent =
          _pushWindow(_gradeWindow, rawGrade, movingAverageWindow);

      _anchorAltitudeM = smoothedAlt;
      _accumulatedDistanceM = 0;
    }

    return GradeSample(
      gradePercent: _currentGradePercent,
      elevationGainDeltaM: elevationGainDeltaM,
      smoothedAltitudeM: smoothedAlt,
    );
  }

  double _pushWindow(Queue<double> window, double value, int maxLength) {
    window.addLast(value);
    while (window.length > maxLength) {
      window.removeFirst();
    }
    var sum = 0.0;
    for (final v in window) {
      sum += v;
    }
    return sum / window.length;
  }
}
