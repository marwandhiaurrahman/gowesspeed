import 'package:flutter_test/flutter_test.dart';
import 'package:gowesspeed/data/services/grade_calculator.dart';

void main() {
  group('GradeCalculator', () {
    test('menghitung tanjakan positif setelah ambang jarak tercapai', () {
      final calc = GradeCalculator(
        minDistanceMeters: 10.0,
        altitudeSmoothingWindow: 1,
        movingAverageWindow: 3,
      );

      final initial = calc.addSample(distanceDeltaM: 0, altitudeM: 100);
      expect(initial.gradePercent, 0);

      // Jarak di bawah ambang tidak mengubah grade
      final shortStep = calc.addSample(distanceDeltaM: 5, altitudeM: 101);
      expect(shortStep.gradePercent, 0);

      // Total jarak menjadi 15m, Δ elevasi = +1.5m -> +10%
      final climb = calc.addSample(distanceDeltaM: 10, altitudeM: 101.5);
      expect(climb.gradePercent, closeTo(10.0, 0.01));
    });

    test('menghitung turunan negatif dengan benar', () {
      final calc = GradeCalculator(
        minDistanceMeters: 10.0,
        altitudeSmoothingWindow: 1,
        movingAverageWindow: 1,
      );

      calc.addSample(distanceDeltaM: 0, altitudeM: 200);
      final descent = calc.addSample(distanceDeltaM: 20, altitudeM: 198.8);
      // -1.2 / 20 * 100 = -6%
      expect(descent.gradePercent, closeTo(-6.0, 0.01));
      expect(descent.elevationGainDeltaM, 0);
    });

    test('menghaluskan fluktuasi dengan moving average dan clamp maksimum', () {
      final calc = GradeCalculator(
        minDistanceMeters: 10.0,
        altitudeSmoothingWindow: 1,
        movingAverageWindow: 2,
        maxAbsGradePercent: 25.0,
      );

      calc.addSample(distanceDeltaM: 0, altitudeM: 100);
      // +1.0 / 10 = +10%
      final s1 = calc.addSample(distanceDeltaM: 10, altitudeM: 101);
      expect(s1.gradePercent, closeTo(10.0, 0.01));

      // Spike ekstrem (+5m / 10m = +50%) di-clamp ke +25%, lalu dirata-rata dengan 10% -> 17.5%
      final s2 = calc.addSample(distanceDeltaM: 10, altitudeM: 106);
      expect(s2.gradePercent, closeTo(17.5, 0.01));
    });

    test('reset mengembalikan state ke nol', () {
      final calc = GradeCalculator(
        minDistanceMeters: 10.0,
        altitudeSmoothingWindow: 1,
        movingAverageWindow: 1,
      );

      calc.addSample(distanceDeltaM: 0, altitudeM: 100);
      calc.addSample(distanceDeltaM: 20, altitudeM: 102);
      expect(calc.currentGradePercent, greaterThan(0));

      calc.reset();
      expect(calc.currentGradePercent, 0);
      final afterReset = calc.addSample(distanceDeltaM: 0, altitudeM: 50);
      expect(afterReset.gradePercent, 0);
      expect(afterReset.elevationGainDeltaM, 0);
    });
  });
}
