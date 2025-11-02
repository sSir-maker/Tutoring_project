// tutorat_core/lib/utils/constants.dart
import 'dart:io' show Platform;

// --- Backend base URL (inchangé) ---
String get baseUrl {
  if (Platform.isAndroid) {
    // Android Emulator
    return 'http://10.0.2.2:8000';
  }
  if (Platform.isIOS) {
    // iOS Simulator (ou device si ATS configuré)
    return 'http://127.0.0.1:8000';
  }
  return 'http://127.0.0.1:8000';
}

// --- Google / Maps (si tu gardes) ---
const String googleMapsApiKey = 'TON_API_KEY_PLACES';

// --- Stripe (NOUVEAU) ---
// Astuce: on injecte la vraie clé au build avec --dart-define (voir plus bas).
const stripePublishableKey = String.fromEnvironment(
  'STRIPE_PUBLISHABLE_KEY',
  defaultValue: 'pk_test_51SGE51BTlYNq2hNnt8mqIwcpZuuVBDiRjYhsODX071YX7kvqdJPsn32bLU1YtYGGmDY57kQ9YKvV9uHXlysKtzcI00gFC4vkg7', // fallback pour dev
);

const merchantDisplayName = 'Tutorat (dev)'; // affiché dans la PaymentSheet
