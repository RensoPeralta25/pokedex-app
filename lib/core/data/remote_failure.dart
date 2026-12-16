import 'dart:async';
import 'dart:io';

import '../domain/sync_failure.dart';
import 'graphql_health_check.dart';

/// PokéAPI respondió con un código HTTP distinto de 200.
final class RemoteHttpException implements Exception {
  const RemoteHttpException(this.statusCode, {this.retryAfter, this.uri});

  final int statusCode;

  /// Espera indicada por la cabecera `Retry-After`, si vino en segundos.
  final Duration? retryAfter;
  final Uri? uri;

  @override
  String toString() => 'RemoteHttpException: HTTP $statusCode ($uri)';
}

/// La respuesta GraphQL trajo `errors`. Si además trajo `data`, es parcial.
final class GraphqlResponseException implements Exception {
  const GraphqlResponseException(this.message, {required this.partial});

  final String message;
  final bool partial;

  @override
  String toString() =>
      'GraphqlResponseException(${partial ? 'parcial' : 'sin datos'}): '
      '$message';
}

/// Traduce una excepción de infraestructura al fallo de dominio que la
/// representa. Es el único lugar que conoce `dart:io` y los códigos HTTP.
SyncFailure toSyncFailure(Object error) => switch (error) {
  final SyncFailure failure => failure,
  TimeoutException() => SyncFailure(
    SyncFailureKind.timeout,
    message: 'Tiempo de espera agotado',
    cause: error,
  ),
  final SocketException socket when isNetworkMissing(socket) => SyncFailure(
    SyncFailureKind.noConnection,
    message: socket.message,
    cause: error,
  ),
  final SocketException socket => SyncFailure(
    SyncFailureKind.serviceUnavailable,
    message: socket.message,
    cause: error,
  ),
  RemoteHttpException(statusCode: 429, :final retryAfter) => SyncFailure(
    SyncFailureKind.rateLimited,
    message: 'HTTP 429',
    retryAfter: retryAfter,
    cause: error,
  ),
  RemoteHttpException(statusCode: 408) => SyncFailure(
    SyncFailureKind.timeout,
    message: 'HTTP 408',
    cause: error,
  ),
  RemoteHttpException(:final statusCode) when statusCode >= 500 => SyncFailure(
    SyncFailureKind.serviceUnavailable,
    message: 'HTTP $statusCode',
    cause: error,
  ),
  RemoteHttpException(:final statusCode) => SyncFailure(
    SyncFailureKind.invalidResponse,
    message: 'HTTP $statusCode',
    cause: error,
  ),
  // Conexión cortada a mitad de la respuesta o fallo del canal seguro.
  HttpException() || TlsException() => SyncFailure(
    SyncFailureKind.serviceUnavailable,
    message: '$error',
    cause: error,
  ),
  GraphqlResponseException(partial: true, :final message) => SyncFailure(
    SyncFailureKind.partialResponse,
    message: message,
    cause: error,
  ),
  GraphqlResponseException(:final message) => SyncFailure(
    SyncFailureKind.graphql,
    message: message,
    cause: error,
  ),
  FormatException(:final message) => SyncFailure(
    SyncFailureKind.invalidResponse,
    message: message,
    cause: error,
  ),
  _ => SyncFailure(
    SyncFailureKind.unexpected,
    message: '$error',
    cause: error,
  ),
};
