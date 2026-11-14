import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/background_sync.dart';
import 'providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  // Opens the local database and cached content. No network is needed to start.
  final services = await AppServices.create();
  runApp(ProviderScope(
    overrides: [servicesProvider.overrideWithValue(services)],
    child: const EcoGuardApp(),
  ));
  // Start syncing after the first frame so start-up is never held up by the network.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    services.sync.start();
    // Both are optional extras and must never delay or break start-up.
    BackgroundSync.init();
    services.push.start(onMessage: () => services.sync.run());
  });
}
