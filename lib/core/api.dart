import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'format.dart';
import 'local_store.dart';
import 'local_store_factory.dart';
import 'session.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.needsLogin = false, this.offline = false, this.statusCode});
  final String message;
  final bool needsLogin;
  final bool offline;
  final int? statusCode;
  @override
  String toString() => message;
}

class Api {
  Api(this.session) {
    dio = Dio(BaseOptions(
      baseUrl: const String.fromEnvironment('API_BASE_URL', defaultValue: 'https://joelfinance-backend.onrender.com'),
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 40),
      headers: {'Content-Type': 'application/json'},
    ));
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        options.headers['X-Joel-Client'] = 'joelfinance';
        options.extra['withCredentials'] = true;
        final token = session.token;
        if (token != null && token.isNotEmpty && options.extra['skipAuth'] != true) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final path = error.requestOptions.path;
        final status = error.response?.statusCode;
        final retried = error.requestOptions.extra['retried'] == true;
        final authCall = path.contains('/api/auth/login') || path.contains('/api/auth/refresh');
        if (status == 401 && !retried && !authCall) {
          try {
            final refreshed = await refresh();
            session.token = refreshed['token']?.toString();
            session.user = session.asUser(refreshed['user']);
            final request = error.requestOptions;
            request.extra['retried'] = true;
            request.headers['Authorization'] = 'Bearer ${session.token}';
            final response = await dio.fetch(request);
            return handler.resolve(response);
          } on ApiException catch (error) {
            if (error.needsLogin) await session.drop();
          } catch (_) {}
        }
        handler.next(error);
      },
    ));
  }

  Future<void> prepare() async {
    if (kIsWeb) return;
    final directory = await getApplicationSupportDirectory();
    final jar = PersistCookieJar(storage: FileStorage('${directory.path}/cookies'));
    dio.interceptors.insert(0, CookieManager(jar));
    try {
      await _store.open();
    } catch (_) {}
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => sync());
  }

  final Session session;
  final LocalStore _store = createStore();
  late final Dio dio;
  Timer? _timer; // Holds the upload timer so it is not discarded.
  bool _syncing = false;
  bool _waiting = false;
  String? _syncNote;
  DateTime? _probedAt;
  bool _online = false;

  bool get usesLocalDb => !kIsWeb && _store.ready;

  SavedSession? savedSession() => usesLocalDb ? _store.loadSession() : null;

  Future<void> rememberSession() async {
    final token = session.token;
    if (!usesLocalDb || token == null || token.isEmpty) return;
    _store.saveSession(token, session.user);
    if (session.user.isNotEmpty) _store.write('GET /api/auth/me', session.user);
  }

  Future<void> forgetDevice() async {
    if (usesLocalDb) _store.clear();
    _publish();
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    return asMap(await _send(() => dio.post('/api/auth/login', data: {'email': email, 'password': password}, options: Options(extra: {'skipAuth': true}))));
  }

  Future<Map<String, dynamic>> refresh() async {
    try {
      final response = await dio.post('/api/auth/refresh', options: Options(extra: {'skipAuth': true, 'retried': true}));
      return asMap(_payload(response));
    } on DioException catch (error) {
      throw ApiException(_message(error), needsLogin: error.response?.statusCode == 401);
    }
  }

  Future<void> keepSession() => _void('/api/auth/session', local: false);

  Future<Map<String, dynamic>> me() async {
    if (usesLocalDb && !await online()) {
      final cached = _store.read('GET /api/auth/me');
      if (cached is Map) return Map<String, dynamic>.from(cached);
      if (session.user.isNotEmpty) return Map<String, dynamic>.from(session.user);
    }
    try {
      final data = asMap(await _send(() => dio.get('/api/auth/me')));
      if (usesLocalDb) _store.write('GET /api/auth/me', data);
      return data;
    } catch (error) {
      final cached = usesLocalDb ? _store.read('GET /api/auth/me') : null;
      if (cached is Map) return Map<String, dynamic>.from(cached);
      if (session.user.isNotEmpty) return Map<String, dynamic>.from(session.user);
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await _send(() => dio.post('/api/auth/logout'));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> dashboard({String preset = 'THIS_MONTH', String? from, String? to, String? accountId}) {
    return _map('/api/dashboard/overview', {'preset': preset, 'from': from, 'to': to, 'accountId': accountId});
  }

  Future<Map<String, dynamic>> profile() => _map('/api/finance/profile');
  Future<Map<String, dynamic>> setup(Map<String, dynamic> body) => _map('/api/finance/setup', null, body, true);
  Future<Map<String, dynamic>> financeOverview({String preset = 'THIS_MONTH', String? from, String? to}) {
    return _map('/api/finance/overview', {'preset': preset, 'from': from, 'to': to});
  }

  Future<Map<String, dynamic>> ledger({String preset = 'THIS_MONTH', String? from, String? to, String? q, String? category, String? status, String? kind, int page = 0}) {
    return _map('/api/finance/transactions', {
      'preset': preset, 'from': from, 'to': to, 'q': q, 'category': category, 'status': status, 'kind': kind, 'page': page, 'size': 20,
    });
  }

  Future<Map<String, dynamic>> income({String preset = 'THIS_MONTH', String? from, String? to}) {
    return _map('/api/income', {'preset': preset, 'from': from, 'to': to});
  }

  Future<Map<String, dynamic>> createIncome(Map<String, dynamic> body) => _map('/api/income', null, body, true);
  Future<Map<String, dynamic>> updateIncome(String id, Map<String, dynamic> body) => _map('/api/income/$id', null, body, false, true);
  Future<void> deleteIncome(String id) => _void('/api/income/$id', method: 'DELETE');
  Future<Map<String, dynamic>> updateIncomeTx(String id, Map<String, dynamic> body) => _map('/api/income/transactions/$id', null, body, false, true);
  Future<Map<String, dynamic>> confirmIncome(String id) => _map('/api/income/transactions/$id/confirm', null, {}, true);
  Future<void> skipIncome(String id) => _void('/api/income/transactions/$id', method: 'DELETE');

  Future<Map<String, dynamic>> expenses({String preset = 'THIS_MONTH', String? from, String? to}) {
    return _map('/api/expenses', {'preset': preset, 'from': from, 'to': to});
  }

  Future<Map<String, dynamic>> createExpense(Map<String, dynamic> body) => _map('/api/expenses', null, body, true);
  Future<Map<String, dynamic>> updateExpense(String id, Map<String, dynamic> body) => _map('/api/expenses/$id', null, body, false, true);
  Future<void> deleteExpense(String id) => _void('/api/expenses/$id', method: 'DELETE');
  Future<Map<String, dynamic>> payExpense(String id) => _map('/api/expenses/transactions/$id/pay', null, {}, true);
  Future<Map<String, dynamic>> updateExpenseTx(String id, Map<String, dynamic> body) => _map('/api/expenses/transactions/$id', null, body, false, true);
  Future<void> skipExpense(String id) => _void('/api/expenses/transactions/$id', method: 'DELETE');
  Future<Map<String, dynamic>> createCategory(Map<String, dynamic> body) => _map('/api/expenses/categories', null, body, true);
  Future<void> deleteCategory(String id) => _void('/api/expenses/categories/$id', method: 'DELETE');

  Future<Map<String, dynamic>> pocket({int? year, int? month}) => _map('/api/pocket-money', {'year': year, 'month': month});
  Future<Map<String, dynamic>> allocatePocket(Map<String, dynamic> body) => _map('/api/pocket-money/allocations', null, body, true);
  Future<Map<String, dynamic>> spendPocket(Map<String, dynamic> body) => _map('/api/pocket-money/transactions', null, body, true);
  Future<void> deletePocket(String id) => _void('/api/pocket-money/transactions/$id', method: 'DELETE');

  Future<List<Map<String, dynamic>>> savings() async => asList(await _read('/api/savings'));
  Future<Map<String, dynamic>> createGoal(Map<String, dynamic> body) => _map('/api/savings/goals', null, body, true);
  Future<Map<String, dynamic>> updateGoal(String id, Map<String, dynamic> body) => _map('/api/savings/goals/$id', null, body, false, true);
  Future<void> deleteGoal(String id) => _void('/api/savings/goals/$id', method: 'DELETE');
  Future<Map<String, dynamic>> contribute(Map<String, dynamic> body) => _map('/api/savings/contributions', null, body, true);
  Future<Map<String, dynamic>> confirmContribution(String id) => _map('/api/savings/contributions/$id/confirm', null, {}, true);
  Future<void> deleteContribution(String id) => _void('/api/savings/contributions/$id', method: 'DELETE');
  Future<void> deleteBudget(String id) => _void('/api/budgets/$id', method: 'DELETE');
  Future<void> deleteMilestone(String id) => _void('/api/forex/milestones/$id', method: 'DELETE');
  Future<void> readNotification(String id) => _void('/api/notifications/$id/read');

  Future<List<Map<String, dynamic>>> budgets({int? year, int? month}) async {
    return asList(await _read('/api/budgets', {'year': year, 'month': month}));
  }

  Future<Map<String, dynamic>> saveBudget(Map<String, dynamic> body) => _map('/api/budgets', null, body, true);

  Future<List<Map<String, dynamic>>> forexAccounts() async => asList(await _read('/api/forex/accounts'));
  Future<Map<String, dynamic>> createForex(Map<String, dynamic> body) => _map('/api/forex/accounts', null, body, true);
  Future<Map<String, dynamic>> updateForex(String id, Map<String, dynamic> body) => _map('/api/forex/accounts/$id', null, body, false, true);
  Future<Map<String, dynamic>> forexOverview({String? accountId, String preset = 'THIS_MONTH', String? from, String? to}) {
    return _map('/api/forex/overview', {'accountId': accountId, 'preset': preset, 'from': from, 'to': to});
  }

  Future<List<Map<String, dynamic>>> journal({required String accountId, String preset = 'THIS_MONTH', String? from, String? to}) async {
    return asList(await _read('/api/forex/journal', {'accountId': accountId, 'preset': preset, 'from': from, 'to': to}));
  }

  Future<double> opening({required String accountId, required String date}) async {
    final data = asMap(await _read('/api/forex/journal/opening', {'accountId': accountId, 'date': date}));
    return asDouble(data['openingBalance']);
  }

  Future<Map<String, dynamic>> createJournal(Map<String, dynamic> body) => _map('/api/forex/journal', null, body, true);
  Future<Map<String, dynamic>> updateJournal(String id, Map<String, dynamic> body) => _map('/api/forex/journal/$id', null, body, false, true);
  Future<void> deleteJournal(String id) => _void('/api/forex/journal/$id', method: 'DELETE');
  Future<Map<String, dynamic>> addForexTxn(Map<String, dynamic> body) => _map('/api/forex/transactions', null, body, true);
  Future<void> transfer(Map<String, dynamic> body) => _void('/api/forex/transfers', body: body);
  Future<List<Map<String, dynamic>>> milestones(String accountId) async {
    return asList(await _read('/api/forex/milestones', {'accountId': accountId}));
  }

  Future<Map<String, dynamic>> addMilestone(String accountId, Map<String, dynamic> body) {
    return _map('/api/forex/milestones', {'accountId': accountId}, body, true);
  }

  Future<Map<String, dynamic>> projection(Map<String, dynamic> body) => _map('/api/forex/projections/calculate', null, body, true, false, false);
  Future<List<Map<String, dynamic>>> presets(String accountId) async {
    return asList(await _read('/api/forex/projections/presets', {'accountId': accountId}));
  }

  Future<List<Map<String, dynamic>>> savedProjections(String accountId) async {
    return asList(await _read('/api/forex/projections', {'accountId': accountId}));
  }

  Future<Map<String, dynamic>> allocateProfit(Map<String, dynamic> body) => _map('/api/forex/allocations', null, body, true);
  Future<List<Map<String, dynamic>>> allocations(String accountId) async {
    return asList(await _read('/api/forex/allocations', {'accountId': accountId}));
  }

  Future<Map<String, dynamic>> report(String module, {String? report, String? accountId, String preset = 'THIS_MONTH', String? from, String? to}) {
    final path = module == 'forex' ? '/api/reports/forex' : '/api/reports/personal-finance';
    return _map(path, {'report': report, 'accountId': accountId, 'preset': preset, 'from': from, 'to': to});
  }

  Future<List<int>> export({required String module, required String format, String? report, String? accountId, String preset = 'THIS_MONTH', String? from, String? to}) async {
    try {
      final response = await dio.get<List<int>>('/api/reports/export', queryParameters: _query({
        'module': module, 'format': format, 'report': report, 'accountId': accountId, 'preset': preset, 'from': from, 'to': to,
      }), options: Options(responseType: ResponseType.bytes));
      return response.data ?? [];
    } on DioException catch (error) {
      throw ApiException(_message(error));
    }
  }

  Future<Map<String, dynamic>> settings() => _map('/api/settings');
  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> body) => _map('/api/settings', null, body, false, true);
  Future<void> changePassword(String currentPassword, String newPassword) {
    return _void('/api/settings/password', body: {'currentPassword': currentPassword, 'newPassword': newPassword}, method: 'PUT', local: false);
  }

  Future<List<Map<String, dynamic>>> admins() async => asList(await _read('/api/admins'));
  Future<Map<String, dynamic>> createAdmin(Map<String, dynamic> body) => _map('/api/admins', null, body, true);
  Future<Map<String, dynamic>> updateAdmin(String id, Map<String, dynamic> body) => _map('/api/admins/$id', null, body, false, true);
  Future<void> resetAdminPassword(String id, String password) => _void('/api/admins/$id/password', body: {'password': password}, method: 'PUT');
  Future<void> deleteAdmin(String id) => _void('/api/admins/$id', method: 'DELETE');

  Future<Map<String, dynamic>> notifications() => _map('/api/notifications');
  Future<void> readAllNotifications() => _void('/api/notifications/read-all');

  Future<Map<String, dynamic>> projectDashboard() => _map('/api/projects/dashboard');
  Future<List<Map<String, dynamic>>> projects({String? q, String? status}) async => asList(await _read('/api/projects', {'q': q, 'status': status}));
  Future<Map<String, dynamic>> project(String id) => _map('/api/projects/$id');
  Future<Map<String, dynamic>> saveProject(Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects', null, body, true) : _map('/api/projects/$id', null, body, false, true);
  Future<void> deleteProject(String id) => _void('/api/projects/$id', method: 'DELETE');
  Future<Map<String, dynamic>> projectStatus(String id, String status) => _patch('/api/projects/$id/status', {'status': status});
  Future<Map<String, dynamic>> archiveProject(String id, bool archived) => _patch('/api/projects/$id/archive', {'archived': archived});
  Future<List<Map<String, dynamic>>> projectCategories() async => asList(await _read('/api/projects/categories'));
  Future<Map<String, dynamic>> addProjectCategory(String name) => _map('/api/projects/categories', null, {'name': name}, true);
  Future<Map<String, dynamic>> projectSearch(String q) => _map('/api/projects/search', {'q': q});
  Future<List<Map<String, dynamic>>> projectCalendar(String from, String to) async => asList(await _read('/api/projects/calendar', {'from': from, 'to': to}));
  Future<Map<String, dynamic>> projectAnalytics({String? projectId}) => _map('/api/projects/analytics', {'projectId': projectId});
  Future<List<Map<String, dynamic>>> projectMilestones(String projectId) async => asList(await _read('/api/projects/$projectId/milestones'));
  Future<Map<String, dynamic>> saveProjectMilestone(String projectId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects/$projectId/milestones', null, body, true) : _map('/api/milestones/$id', null, body, false, true);
  Future<void> deleteProjectMilestone(String id) => _void('/api/milestones/$id', method: 'DELETE');
  Future<List<Map<String, dynamic>>> projectExpenses(String projectId) async => asList(await _read('/api/projects/$projectId/expenses'));
  Future<Map<String, dynamic>> saveProjectExpense(String projectId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects/$projectId/expenses', null, body, true) : _map('/api/project-expenses/$id', null, body, false, true);
  Future<void> deleteProjectExpense(String id) => _void('/api/project-expenses/$id', method: 'DELETE');
  Future<List<Map<String, dynamic>>> projectNotes(String projectId) async => asList(await _read('/api/projects/$projectId/notes'));
  Future<Map<String, dynamic>> saveProjectNote(String projectId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects/$projectId/notes', null, body, true) : _map('/api/project-notes/$id', null, body, false, true);
  Future<void> deleteProjectNote(String id) => _void('/api/project-notes/$id', method: 'DELETE');
  Future<List<Map<String, dynamic>>> projectActivities(String projectId) async => asList(await _read('/api/projects/$projectId/activities'));
  Future<List<Map<String, dynamic>>> projectFiles(String projectId) async => asList(await _read('/api/projects/$projectId/attachments'));
  Future<Map<String, dynamic>> uploadProjectFile(String projectId, List<int> bytes, String filename, {String? taskId}) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      if (taskId != null) 'taskId': taskId,
    });
    return asMap(await _send(() => dio.post('/api/projects/$projectId/attachments', data: form, options: Options(contentType: 'multipart/form-data'))));
  }
  Future<List<int>> downloadProjectFile(String id) => _bytes('/api/project-attachments/$id');
  Future<void> deleteProjectFile(String id) => _void('/api/project-attachments/$id', method: 'DELETE');
  Future<List<int>> exportProjects(String format, {String? projectId}) => _bytes('/api/projects/reports/export', {'format': format, 'projectId': projectId});
  Future<List<int>> exportTasks(String format, {String? projectId}) => _bytes('/api/tasks/reports/export', {'format': format, 'projectId': projectId});
  Future<Map<String, dynamic>> tasks({String? projectId, String? status, String? priority, String? q, String? bucket, int page = 0, int size = 100}) {
    return _map('/api/tasks', {'projectId': projectId, 'status': status, 'priority': priority, 'q': q, 'bucket': bucket, 'page': page, 'size': size});
  }

  Future<Map<String, dynamic>> task(String id) => _map('/api/tasks/$id');
  Future<Map<String, dynamic>> saveTask(Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/tasks', null, body, true) : _map('/api/tasks/$id', null, body, false, true);
  Future<void> deleteTask(String id) => _void('/api/tasks/$id', method: 'DELETE');
  Future<Map<String, dynamic>> taskStatus(String id, String status, {bool acknowledge = false}) => _patch('/api/tasks/$id/status', {'status': status, 'acknowledgeDependencies': acknowledge});
  Future<Map<String, dynamic>> taskPriority(String id, String priority) => _patch('/api/tasks/$id/priority', {'priority': priority});
  Future<Map<String, dynamic>> taskProgress(String id, num progress) => _patch('/api/tasks/$id/progress', {'progressPercent': progress});
  Future<void> taskSchedule(String id, String status) => _patch('/api/tasks/schedules/$id', {'status': status}).then((_) {});
  Future<Map<String, dynamic>> saveSubtask(String taskId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/tasks/$taskId/subtasks', null, body, true) : _map('/api/subtasks/$id', null, body, false, true);
  Future<void> deleteSubtask(String id) => _void('/api/subtasks/$id', method: 'DELETE');
  Future<Map<String, dynamic>> saveChecklist(String taskId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/tasks/$taskId/checklists', null, body, true) : _patch('/api/checklists/$id', body);
  Future<void> deleteChecklist(String id) => _void('/api/checklists/$id', method: 'DELETE');
  Future<Map<String, dynamic>> projectNotices() => _map('/api/project-notifications');
  Future<void> readProjectNotice(String id) => _patch('/api/project-notifications/$id/read', {}).then((_) {});
  Future<void> readProjectNotices() => _patch('/api/project-notifications/read-all', {}).then((_) {});

  Future<Map<String, dynamic>> _map(String path, [Map<String, dynamic>? query, Map<String, dynamic>? body, bool post = false, bool put = false, bool local = true]) async {
    if (!post && !put) return asMap(await _read(path, query));
    final method = put ? 'PUT' : 'POST';
    return asMap(await _write(method, path, query: query, body: body, queue: local));
  }

  Future<void> _void(String path, {Map<String, dynamic>? body, String method = 'POST', bool local = true}) async {
    await _write(method, path, body: body, queue: local);
  }

  Future<Map<String, dynamic>> _patch(String path, Map<String, dynamic> body) async {
    return asMap(await _write('PATCH', path, body: body));
  }

  Future<dynamic> _write(String method, String path, {Map<String, dynamic>? query, Map<String, dynamic>? body, bool queue = true}) async {
    if (!usesLocalDb || !queue) return _network(method, path, query: query, body: body);
    final existingId = method == 'POST' ? null : _resourceId(path);
    if (existingId != null && _store.pending().any((item) => item.localId == existingId)) {
      final saved = _saveLocal(method, path, query: query, body: body);
      unawaited(sync());
      return saved ?? <String, dynamic>{};
    }
    try {
      final data = await _network(method, path, query: query, body: body);
      _markOnline();
      if (data is Map) {
        final saved = Map<String, dynamic>.from(data);
        _store.merge(method, path, saved);
        final id = saved['id']?.toString();
        if (id != null) _store.write('GET ${_collection(method, path)}/$id', saved);
      }
      await _refreshMatching(method, path);
      if (_store.pendingCount() > 0) unawaited(sync());
      return data ?? <String, dynamic>{};
    } on ApiException catch (error) {
      if (!error.offline || !queue) rethrow;
      _markOffline();
      final saved = _saveLocal(method, path, query: query, body: body);
      return saved ?? <String, dynamic>{};
    }
  }

  Future<void> prefetch() async {
    if (!usesLocalDb) return;
    final calls = <Future<void> Function()>[
      () async => settings(),
      () async => profile(),
      () async => dashboard(),
      () async => financeOverview(),
      () async => income(),
      () async => expenses(),
      () async => savings(),
      () async => budgets(),
      () async => pocket(),
      () async => forexAccounts(),
      () async => notifications(),
      () async => projects(),
      () async => projectDashboard(),
      () async => projectCategories(),
      () async => admins(),
      () async => tasks(),
    ];
    for (var i = 0; i < calls.length; i += 4) {
      await Future.wait(calls.skip(i).take(4).map((call) async {
        try {
          await call();
        } catch (_) {}
      }));
    }
  }

  Future<void> sync({bool prefetchFirst = false}) async {
    if (!usesLocalDb || session.token == null || _syncing) return;
    _timer ??= Timer.periodic(const Duration(seconds: 45), (_) => sync());
    _syncing = true;
    _publish(uploading: _store.pendingCount() > 0);
    try {
      try {
        final refreshed = await refresh();
        final token = refreshed['token']?.toString();
        if (token != null && token.isNotEmpty) session.token = token;
        final user = session.asUser(refreshed['user']);
        if (user.isNotEmpty) session.user = user;
        await rememberSession();
        _markOnline();
      } on ApiException catch (error) {
        if (error.needsLogin) {
          await forgetDevice();
          await session.drop();
          return;
        }
        if (error.offline) {
          _markOffline();
          return;
        }
      }
      if (prefetchFirst) await prefetch();
      final uploaded = await _flush();
      if (uploaded) await _refreshCached();
    } finally {
      _syncing = false;
      _publish();
    }
  }

  Future<bool> online({bool force = false}) async {
    if (kIsWeb) return true;
    if (!force && _probedAt != null && DateTime.now().difference(_probedAt!) < const Duration(seconds: 10)) return _online;
    try {
      await dio.get('/api/health', options: Options(extra: {'skipAuth': true, 'retried': true}, receiveTimeout: const Duration(seconds: 12), sendTimeout: const Duration(seconds: 12))).timeout(const Duration(seconds: 12));
      _markOnline();
    } catch (_) {
      _markOffline();
    }
    return _online;
  }

  Future<dynamic> _read(String path, [Map<String, dynamic>? query]) async {
    final key = _cacheKey(path, query);
    final cached = usesLocalDb ? _store.read(key) : null;
    if (usesLocalDb && _waiting && cached != null) return cached;
    try {
      final data = await _network('GET', path, query: query).timeout(const Duration(seconds: 12), onTimeout: () {
        throw ApiException('Cannot reach the JoelFinance server. Saved changes stay on this device until the server can be reached.', offline: true);
      });
      _markOnline();
      if (usesLocalDb) {
        _store.write(key, data);
        for (final change in _store.pending()) {
          _overlay(change);
        }
        return _store.read(key) ?? data;
      }
      return data;
    } on ApiException catch (error) {
      if (error.offline && cached != null) {
        _markOffline();
        return cached;
      }
      rethrow;
    }
  }

  Map<String, dynamic>? _saveLocal(String method, String path, {Map<String, dynamic>? query, Map<String, dynamic>? body}) {
    final idInPath = _resourceId(path);
    if (method == 'DELETE' && idInPath != null && _store.cancelCreate(idInPath)) {
      _store.merge(method, path, {'id': idInPath}, remove: true);
      _publish();
      return {'id': idInPath};
    }
    final localId = method == 'POST' ? _localId() : null;
    final item = _optimistic(method, path, body, localId);
    final skip = method == 'DELETE' && (path.contains('/income/transactions/') || path.contains('/expenses/transactions/'));
    _store.enqueue(method: method, path: path, query: query == null ? null : jsonEncode(_query(query)), body: body == null ? null : jsonEncode(body), localId: localId);
    _store.merge(method, path, item, remove: method == 'DELETE' && !skip);
    _publish();
    return item;
  }

  Map<String, dynamic> _optimistic(String method, String path, Map<String, dynamic>? body, String? localId) {
    final id = method == 'POST' ? localId : _resourceId(path);
    final item = <String, dynamic>{...?body, if (id != null) 'id': id, 'pendingSync': true};
    if (path.endsWith('/confirm')) item['status'] = 'RECEIVED';
    if (path.endsWith('/pay')) item['status'] = 'PAID';
    if (method == 'DELETE' && (path.contains('/income/transactions/') || path.contains('/expenses/transactions/'))) item['status'] = 'SKIPPED';
    if (path.endsWith('/archive') && body?['archived'] == true) item['status'] = 'ARCHIVED';
    return item;
  }

  Future<bool> _flush() async {
    for (final change in _store.pending()) {
      try {
        final query = change.query == null ? null : Map<String, dynamic>.from(jsonDecode(change.query!) as Map);
        final body = change.body == null ? null : jsonDecode(change.body!);
        final data = await _network(change.method, change.path, query: query, body: body);
        _store.complete(change.id);
        if (change.localId != null && data is Map && data['id'] != null) {
          _store.rewrite(change.localId!, data['id'].toString(), Map<String, dynamic>.from(data));
        } else if (data is Map) {
          _store.merge(change.method, change.path, Map<String, dynamic>.from(data));
        }
        _syncNote = null;
      } on ApiException catch (error) {
        if (error.needsLogin) rethrow;
        if (error.offline) {
          _markOffline();
          return false;
        }
        final rejected = error.statusCode != null && error.statusCode! >= 400 && error.statusCode! < 500;
        if (rejected) {
          _store.complete(change.id);
          _syncNote = error.message;
          continue;
        }
        _syncNote = error.message;
        return false;
      }
    }
    _markOnline();
    return true;
  }

  Future<void> _refreshMatching(String method, String path) async {
    final collection = _collection(method, path);
    for (final entry in _store.entries()) {
      if (!entry.key.startsWith('GET ')) continue;
      final stored = entry.key.substring(4).split('?').first;
      if (stored != collection) continue;
      final target = entry.key.substring(4);
      final split = target.split('?');
      final query = <String, dynamic>{};
      if (split.length > 1 && split[1].isNotEmpty) {
        for (final part in split[1].split('&')) {
          final pair = part.split('=');
          if (pair.length == 2) query[pair[0]] = Uri.decodeQueryComponent(pair[1]);
        }
      }
      try {
        final data = await _network('GET', split.first, query: query);
        _store.write(entry.key, data);
      } catch (_) {}
    }
    for (final change in _store.pending()) {
      _overlay(change);
    }
  }

  Future<void> _refreshCached() async {
    final recent = DateTime.now().millisecondsSinceEpoch - 15000;
    for (final entry in _store.entries()) {
      if (entry.updatedAt > recent || !entry.key.startsWith('GET ')) continue;
      final target = entry.key.substring(4);
      final split = target.split('?');
      final path = split.first;
      final query = <String, dynamic>{};
      if (split.length > 1 && split[1].isNotEmpty) {
        for (final part in split[1].split('&')) {
          final pair = part.split('=');
          if (pair.length == 2) query[pair[0]] = pair[1];
        }
      }
      try {
        final data = await _network('GET', path, query: query);
        _store.write(entry.key, data);
      } catch (_) {}
    }
  }

  void _overlay(PendingChange change) {
    final body = change.body == null ? null : Map<String, dynamic>.from(jsonDecode(change.body!) as Map);
    final item = _optimistic(change.method, change.path, body, change.localId);
    final skip = change.method == 'DELETE' && (change.path.contains('/income/transactions/') || change.path.contains('/expenses/transactions/'));
    _store.merge(change.method, change.path, item, remove: change.method == 'DELETE' && !skip);
  }

  Future<dynamic> _network(String method, String path, {Map<String, dynamic>? query, Object? body}) {
    final params = _query(query ?? {});
    return _send(() {
      if (method == 'GET') return dio.get(path, queryParameters: params);
      if (method == 'DELETE') return dio.delete(path, queryParameters: params);
      if (method == 'PUT') return dio.put(path, queryParameters: params, data: body);
      if (method == 'PATCH') return dio.patch(path, queryParameters: params, data: body);
      return dio.post(path, queryParameters: params, data: body);
    });
  }

  void _markOnline() {
    _online = true;
    _waiting = false;
    _probedAt = DateTime.now();
  }

  void _markOffline() {
    _online = false;
    _waiting = true;
    _probedAt = DateTime.now();
  }

  void _publish({bool uploading = false}) {
    final pending = usesLocalDb ? _store.pendingCount() : 0;
    session.showSync(pending, uploading: uploading && pending > 0, note: _syncNote, waiting: _waiting && pending > 0);
  }

  String _collection(String method, String path) {
    final parts = path.split('/').where((part) => part.isNotEmpty).toList();
    const actions = {'confirm', 'pay', 'status', 'archive', 'read', 'read-all', 'priority', 'progress'};
    if (parts.isNotEmpty && actions.contains(parts.last)) {
      parts.removeLast();
      if (parts.isNotEmpty) parts.removeLast();
    } else if (method != 'POST' && parts.isNotEmpty) {
      parts.removeLast();
    }
    return '/${parts.join('/')}';
  }

  String _cacheKey(String path, Map<String, dynamic>? query) {
    final cleaned = _query(query ?? {});
    final keys = cleaned.keys.toList()..sort();
    if (keys.isEmpty) return 'GET $path';
    return 'GET $path?${keys.map((key) => '$key=${cleaned[key]}').join('&')}';
  }

  String? _resourceId(String path) {
    final parts = path.split('/').where((part) => part.isNotEmpty).toList();
    const actions = {'confirm', 'pay', 'status', 'archive', 'read', 'read-all', 'priority', 'progress'};
    if (parts.isEmpty) return null;
    if (actions.contains(parts.last)) {
      return parts.length > 1 ? parts[parts.length - 2] : null;
    }
    return parts.last;
  }

  String _localId() {
    final rand = Random.secure();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((part) => part.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<List<int>> _bytes(String path, [Map<String, dynamic>? query]) async {
    try {
      final response = await dio.get<List<int>>(path, queryParameters: _query(query ?? {}), options: Options(responseType: ResponseType.bytes));
      return response.data ?? [];
    } on DioException catch (error) {
      throw ApiException(_message(error));
    }
  }

  dynamic _payload(Response<dynamic> response) {
    final body = response.data;
    if (body is Map && body['success'] == false) {
      throw ApiException(body['message']?.toString() ?? 'Request failed');
    }
    if (body is Map && body.containsKey('data')) return body['data'];
    return body;
  }

  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    try {
      return _payload(await call());
    } on DioException catch (error) {
      final offline = error.type == DioExceptionType.connectionError || error.type == DioExceptionType.connectionTimeout || error.type == DioExceptionType.receiveTimeout || error.type == DioExceptionType.sendTimeout;
      throw ApiException(_message(error), needsLogin: error.response?.statusCode == 401 && !error.requestOptions.path.contains('/api/auth/login'), offline: offline, statusCode: error.response?.statusCode);
    }
  }

  String _message(DioException error) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) return data['message'].toString();
    if (error.type == DioExceptionType.connectionError || error.type == DioExceptionType.connectionTimeout || error.type == DioExceptionType.receiveTimeout || error.type == DioExceptionType.sendTimeout) {
      return 'Cannot reach the JoelFinance server. Saved changes stay on this device until the server can be reached.';
    }
    return 'Something went wrong. Please try again.';
  }

  Map<String, dynamic> _query(Map<String, dynamic> query) {
    final cleaned = <String, dynamic>{};
    query.forEach((key, value) {
      if (value != null && value.toString().isNotEmpty) cleaned[key] = value;
    });
    return cleaned;
  }
}
