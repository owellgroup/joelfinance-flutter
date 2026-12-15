import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/api.dart';
import 'core/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  final api = Api(session);
  await api.prepare();
  session.restoreLocal(api);
  runApp(ProviderScope(
    overrides: [
      sessionProvider.overrideWith((ref) => session),
      apiProvider.overrideWithValue(api),
    ],
    child: JoelFinanceApp(session: session),
  ));
  unawaited(session.connect());
}
