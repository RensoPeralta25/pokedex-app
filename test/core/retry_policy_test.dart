import 'package:dart_final_project/core/domain/retry_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('duplica la espera en cada reintento hasta el máximo de intentos', () {
    const policy = RetryPolicy();

    expect(policy.delayBefore(1), isNull);
    expect(policy.delayBefore(2), const Duration(seconds: 2));
    expect(policy.delayBefore(3), const Duration(seconds: 4));
    expect(policy.delayBefore(4), const Duration(seconds: 8));
    expect(policy.delayBefore(5), isNull);
  });

  test('la espera nunca supera el tope configurado', () {
    const policy = RetryPolicy(
      maxAttempts: 10,
      initialDelay: Duration(seconds: 10),
      maxDelay: Duration(seconds: 30),
    );

    expect(policy.delayBefore(3), const Duration(seconds: 20));
    expect(policy.delayBefore(4), const Duration(seconds: 30));
    expect(policy.delayBefore(10), const Duration(seconds: 30));
  });

  test('respeta una espera mayor pedida por el servicio', () {
    const policy = RetryPolicy();

    expect(
      policy.delayBefore(2, retryAfter: const Duration(seconds: 45)),
      const Duration(seconds: 45),
    );
    // Una espera menor que la calculada no la acorta.
    expect(
      policy.delayBefore(3, retryAfter: const Duration(seconds: 1)),
      const Duration(seconds: 4),
    );
  });
}
