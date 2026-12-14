import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'format.dart';
import 'session.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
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
          } catch (_) {
            await session.drop();
          }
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
  }

  final Session session;
  late final Dio dio;

  Future<Map<String, dynamic>> login(String email, String password) async {
    return asMap(await _send(() => dio.post('/api/auth/login', data: {'email': email, 'password': password}, options: Options(extra: {'skipAuth': true}))));
  }

  Future<Map<String, dynamic>> refresh() async {
    try {
      final response = await dio.post('/api/auth/refresh', options: Options(extra: {'skipAuth': true, 'retried': true}));
      return asMap(_payload(response));
    } on DioException catch (error) {
      throw ApiException(_message(error));
    }
  }

  Future<void> keepSession() => _void('/api/auth/session');

  Future<Map<String, dynamic>> me() async => asMap(await _send(() => dio.get('/api/auth/me')));

  Future<void> logout() async {
    await _send(() => dio.post('/api/auth/logout'));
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

  Future<List<Map<String, dynamic>>> savings() async => asList(await _send(() => dio.get('/api/savings')));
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
    return asList(await _send(() => dio.get('/api/budgets', queryParameters: _query({'year': year, 'month': month}))));
  }

  Future<Map<String, dynamic>> saveBudget(Map<String, dynamic> body) => _map('/api/budgets', null, body, true);

  Future<List<Map<String, dynamic>>> forexAccounts() async => asList(await _send(() => dio.get('/api/forex/accounts')));
  Future<Map<String, dynamic>> createForex(Map<String, dynamic> body) => _map('/api/forex/accounts', null, body, true);
  Future<Map<String, dynamic>> updateForex(String id, Map<String, dynamic> body) => _map('/api/forex/accounts/$id', null, body, false, true);
  Future<Map<String, dynamic>> forexOverview({String? accountId, String preset = 'THIS_MONTH', String? from, String? to}) {
    return _map('/api/forex/overview', {'accountId': accountId, 'preset': preset, 'from': from, 'to': to});
  }

  Future<List<Map<String, dynamic>>> journal({required String accountId, String preset = 'THIS_MONTH', String? from, String? to}) async {
    return asList(await _send(() => dio.get('/api/forex/journal', queryParameters: _query({'accountId': accountId, 'preset': preset, 'from': from, 'to': to}))));
  }

  Future<double> opening({required String accountId, required String date}) async {
    final data = asMap(await _send(() => dio.get('/api/forex/journal/opening', queryParameters: {'accountId': accountId, 'date': date})));
    return asDouble(data['openingBalance']);
  }

  Future<Map<String, dynamic>> createJournal(Map<String, dynamic> body) => _map('/api/forex/journal', null, body, true);
  Future<Map<String, dynamic>> updateJournal(String id, Map<String, dynamic> body) => _map('/api/forex/journal/$id', null, body, false, true);
  Future<void> deleteJournal(String id) => _void('/api/forex/journal/$id', method: 'DELETE');
  Future<Map<String, dynamic>> addForexTxn(Map<String, dynamic> body) => _map('/api/forex/transactions', null, body, true);
  Future<void> transfer(Map<String, dynamic> body) => _void('/api/forex/transfers', body: body);
  Future<List<Map<String, dynamic>>> milestones(String accountId) async {
    return asList(await _send(() => dio.get('/api/forex/milestones', queryParameters: {'accountId': accountId})));
  }

  Future<Map<String, dynamic>> addMilestone(String accountId, Map<String, dynamic> body) {
    return _map('/api/forex/milestones', {'accountId': accountId}, body, true);
  }

  Future<Map<String, dynamic>> projection(Map<String, dynamic> body) => _map('/api/forex/projections/calculate', null, body, true);
  Future<List<Map<String, dynamic>>> presets(String accountId) async {
    return asList(await _send(() => dio.get('/api/forex/projections/presets', queryParameters: {'accountId': accountId})));
  }

  Future<List<Map<String, dynamic>>> savedProjections(String accountId) async {
    return asList(await _send(() => dio.get('/api/forex/projections', queryParameters: {'accountId': accountId})));
  }

  Future<Map<String, dynamic>> allocateProfit(Map<String, dynamic> body) => _map('/api/forex/allocations', null, body, true);
  Future<List<Map<String, dynamic>>> allocations(String accountId) async {
    return asList(await _send(() => dio.get('/api/forex/allocations', queryParameters: {'accountId': accountId})));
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
    return _void('/api/settings/password', body: {'currentPassword': currentPassword, 'newPassword': newPassword}, method: 'PUT');
  }

  Future<List<Map<String, dynamic>>> admins() async => asList(await _send(() => dio.get('/api/admins')));
  Future<Map<String, dynamic>> createAdmin(Map<String, dynamic> body) => _map('/api/admins', null, body, true);
  Future<Map<String, dynamic>> updateAdmin(String id, Map<String, dynamic> body) => _map('/api/admins/$id', null, body, false, true);
  Future<void> resetAdminPassword(String id, String password) => _void('/api/admins/$id/password', body: {'password': password}, method: 'PUT');
  Future<void> deleteAdmin(String id) => _void('/api/admins/$id', method: 'DELETE');

  Future<Map<String, dynamic>> notifications() => _map('/api/notifications');
  Future<void> readAllNotifications() => _void('/api/notifications/read-all');

  Future<Map<String, dynamic>> projectDashboard() => _map('/api/projects/dashboard');
  Future<List<Map<String, dynamic>>> projects({String? q, String? status}) async => asList(await _send(() => dio.get('/api/projects', queryParameters: _query({'q': q, 'status': status}))));
  Future<Map<String, dynamic>> project(String id) => _map('/api/projects/$id');
  Future<Map<String, dynamic>> saveProject(Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects', null, body, true) : _map('/api/projects/$id', null, body, false, true);
  Future<void> deleteProject(String id) => _void('/api/projects/$id', method: 'DELETE');
  Future<Map<String, dynamic>> projectStatus(String id, String status) => _patch('/api/projects/$id/status', {'status': status});
  Future<Map<String, dynamic>> archiveProject(String id, bool archived) => _patch('/api/projects/$id/archive', {'archived': archived});
  Future<List<Map<String, dynamic>>> projectCategories() async => asList(await _send(() => dio.get('/api/projects/categories')));
  Future<Map<String, dynamic>> addProjectCategory(String name) => _map('/api/projects/categories', null, {'name': name}, true);
  Future<Map<String, dynamic>> projectSearch(String q) => _map('/api/projects/search', {'q': q});
  Future<List<Map<String, dynamic>>> projectCalendar(String from, String to) async => asList(await _send(() => dio.get('/api/projects/calendar', queryParameters: {'from': from, 'to': to})));
  Future<Map<String, dynamic>> projectAnalytics({String? projectId}) => _map('/api/projects/analytics', {'projectId': projectId});
  Future<List<Map<String, dynamic>>> projectMilestones(String projectId) async => asList(await _send(() => dio.get('/api/projects/$projectId/milestones')));
  Future<Map<String, dynamic>> saveProjectMilestone(String projectId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects/$projectId/milestones', null, body, true) : _map('/api/milestones/$id', null, body, false, true);
  Future<void> deleteProjectMilestone(String id) => _void('/api/milestones/$id', method: 'DELETE');
  Future<List<Map<String, dynamic>>> projectExpenses(String projectId) async => asList(await _send(() => dio.get('/api/projects/$projectId/expenses')));
  Future<Map<String, dynamic>> saveProjectExpense(String projectId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects/$projectId/expenses', null, body, true) : _map('/api/project-expenses/$id', null, body, false, true);
  Future<void> deleteProjectExpense(String id) => _void('/api/project-expenses/$id', method: 'DELETE');
  Future<List<Map<String, dynamic>>> projectNotes(String projectId) async => asList(await _send(() => dio.get('/api/projects/$projectId/notes')));
  Future<Map<String, dynamic>> saveProjectNote(String projectId, Map<String, dynamic> body, {String? id}) => id == null ? _map('/api/projects/$projectId/notes', null, body, true) : _map('/api/project-notes/$id', null, body, false, true);
  Future<void> deleteProjectNote(String id) => _void('/api/project-notes/$id', method: 'DELETE');
  Future<List<Map<String, dynamic>>> projectActivities(String projectId) async => asList(await _send(() => dio.get('/api/projects/$projectId/activities')));
  Future<List<Map<String, dynamic>>> projectFiles(String projectId) async => asList(await _send(() => dio.get('/api/projects/$projectId/attachments')));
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

  Future<Map<String, dynamic>> _map(String path, [Map<String, dynamic>? query, Map<String, dynamic>? body, bool post = false, bool put = false]) async {
    return asMap(await _send(() {
      final params = _query(query ?? {});
      if (put) return dio.put(path, queryParameters: params, data: body);
      if (post) return dio.post(path, queryParameters: params, data: body);
      return dio.get(path, queryParameters: params);
    }));
  }

  Future<void> _void(String path, {Map<String, dynamic>? body, String method = 'POST'}) async {
    await _send(() {
      if (method == 'DELETE') return dio.delete(path);
      if (method == 'PUT') return dio.put(path, data: body);
      if (method == 'PATCH') return dio.patch(path, data: body);
      return dio.post(path, data: body);
    });
  }

  Future<Map<String, dynamic>> _patch(String path, Map<String, dynamic> body) async {
    return asMap(await _send(() => dio.patch(path, data: body)));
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
      final path = error.requestOptions.path;
      if (error.response?.statusCode == 401 && session.token != null && !path.contains('/api/auth/login') && !path.contains('/api/auth/refresh')) {
        await session.drop();
      }
      throw ApiException(_message(error));
    }
  }

  String _message(DioException error) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) return data['message'].toString();
    if (error.type == DioExceptionType.connectionError || error.type == DioExceptionType.connectionTimeout) {
      return 'Cannot reach the JoelFinance server. Check that the API is running.';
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
