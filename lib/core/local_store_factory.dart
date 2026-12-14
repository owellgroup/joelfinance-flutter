import 'local_store.dart';
import 'local_store_web.dart' if (dart.library.io) 'local_store_io.dart' as impl;

LocalStore createStore() => impl.createStore();
