import 'package:flutter/foundation.dart';

/// Registro de la sincronización en consola, con prefijo para filtrarlo.
void syncLog(String message) => debugPrint('[sync] $message');
