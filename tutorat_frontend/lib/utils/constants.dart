import 'dart:io' show Platform;

//const String baseUrl = 'http://192.168.5.10:8000'; // Remplace par l’IP de ta machine sur le réseau local
const String googleMapsApiKey = 'TON_API_KEY_PLACES';

String get baseUrl {
  if (Platform.isAndroid) {
    // Android Emulator
    return 'http://10.0.2.2:8000';
  }
  if (Platform.isIOS) {
    // iOS Simulator (ou device si tu as fait l’ATS ci-dessous)
    return 'http://127.0.0.1:8000';
  }
  return 'http://127.0.0.1:8000';
}

