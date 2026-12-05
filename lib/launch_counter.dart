import 'dart:async';
import 'dart:io';

/// Anonymous launch counter for FLauncher RU.
///
/// Sends ONE fire-and-forget GET request per launch to a public counter
/// service. No device identifiers, no personal data, no user interaction —
/// just a hit. The URL is a single constant so the endpoint can be swapped
/// (self-hosted, AppMetrica, etc.) without touching the rest of the app.
/// The collection is disclosed in README; this file is visible to everyone
/// (GPL-3.0), so there is nothing hidden.
const String kLaunchCounterUrl =
    'https://abacus.jasoncameron.dev/hit/flauncher-ru/launches.txt';

Future<void> countLaunch() async {
  HttpClient? client;
  try {
    client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 10);
    final request = await client.getUrl(Uri.parse(kLaunchCounterUrl));
    final response = await request.close().timeout(const Duration(seconds: 10));
    await response.drain();
    // ignore: avoid_print
    print('launchCounter: ${response.statusCode}');
  } catch (e) {
    // Stats must never break or slow down the launcher.
    // ignore: avoid_print
    print('launchCounter: failed: $e');
  } finally {
    client?.close();
  }
}
