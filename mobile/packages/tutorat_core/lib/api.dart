// lib/core/api.dart
import 'dart:io';
import 'package:flutter/foundation.dart';

const int _port = 8000;

/// Résout l'hôte selon la plateforme (simulateur iOS, émulateur Android, etc.)
String _resolveBaseHost() {
  if (kIsWeb) return 'localhost:$_port';              // Flutter Web
  if (Platform.isIOS) return '127.0.0.1:$_port';      // iOS Simulator
  if (Platform.isAndroid) return '10.0.2.2:$_port';   // Android Emulator
  // Appareil physique / autre
  return '192.168.5.10:$_port'; // <-- Ton IP locale du Mac
}

/// Construit l'URI à partir d'un chemin `/path` et (optionnel) de query params.
Uri api(String path, [Map<String, dynamic>? query]) {
  final host = _resolveBaseHost();
  // Uri.http prend un Map<String, String> pour les query params
  final q = query?.map((k, v) => MapEntry(k, v.toString()));
  return Uri.http(host, path, q);
}
