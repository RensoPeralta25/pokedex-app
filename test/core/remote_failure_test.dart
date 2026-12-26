import 'dart:async';
import 'dart:io';

import 'package:dart_final_project/core/data/remote_failure.dart';
import 'package:dart_final_project/core/domain/sync_failure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SyncFailureKind kindOf(Object error) => toSyncFailure(error).kind;

  test('distingue desconexión, servicio caído y tiempo agotado', () {
    expect(
      kindOf(const SocketException('Failed host lookup: graphql.pokeapi.co')),
      SyncFailureKind.noConnection,
    );
    expect(
      kindOf(const SocketException('Connection refused')),
      SyncFailureKind.serviceUnavailable,
    );
    expect(kindOf(TimeoutException('lento')), SyncFailureKind.timeout);
    expect(kindOf(const RemoteHttpException(408)), SyncFailureKind.timeout);
    expect(
      kindOf(const HttpException('Connection closed')),
      SyncFailureKind.serviceUnavailable,
    );
  });

  test('clasifica las respuestas HTTP por su código', () {
    final rateLimited = toSyncFailure(
      const RemoteHttpException(429, retryAfter: Duration(seconds: 30)),
    );
    expect(rateLimited.kind, SyncFailureKind.rateLimited);
    expect(rateLimited.retryAfter, const Duration(seconds: 30));

    expect(
      kindOf(const RemoteHttpException(503)),
      SyncFailureKind.serviceUnavailable,
    );
    expect(
      kindOf(const RemoteHttpException(400)),
      SyncFailureKind.invalidResponse,
    );
  });

  test('separa errores GraphQL, respuestas parciales y datos inválidos', () {
    expect(
      kindOf(const GraphqlResponseException('x', partial: false)),
      SyncFailureKind.graphql,
    );
    expect(
      kindOf(const GraphqlResponseException('x', partial: true)),
      SyncFailureKind.partialResponse,
    );
    expect(
      kindOf(const FormatException('JSON inválido')),
      SyncFailureKind.invalidResponse,
    );
    expect(kindOf(StateError('base local')), SyncFailureKind.unexpected);
  });

  test('solo los fallos transitorios admiten reintento', () {
    final retryable = {
      for (final kind in SyncFailureKind.values)
        if (kind.isRetryable) kind,
    };
    expect(retryable, {
      SyncFailureKind.timeout,
      SyncFailureKind.serviceUnavailable,
      SyncFailureKind.rateLimited,
      SyncFailureKind.partialResponse,
    });
  });

  test('un fallo ya traducido se conserva', () {
    const failure = SyncFailure(SyncFailureKind.rateLimited);
    expect(toSyncFailure(failure), same(failure));
  });
}
