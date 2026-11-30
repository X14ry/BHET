import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      // No automatic retries: every error screen has its own "Try again"
      // button, and silent retries would hide connection problems.
      retry: (retryCount, error) => null,
      child: const BhetApp(),
    ),
  );
}
