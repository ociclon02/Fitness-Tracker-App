import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/entries.dart';
import '../util/time.dart';
import '../models/meal.dart';

/// Talks to the hub on the home network. The only thing this app talks to.
///
/// Every call is short-timeout and throws [HubUnreachable] rather than hanging, because
/// the normal case away from home is "not reachable" and the UI must stay responsive.
class HubClient {
  final String baseUrl;
  final String token;
  final Duration timeout;

  HubClient({
    required this.baseUrl,
    required this.token,
    this.timeout = const Duration(seconds: 10),
  });

  Map<String, String> get _headers => {'X-Fitness-Token': token};

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on SocketException catch (e) {
      throw HubUnreachable(e.message);
    } on HttpException catch (e) {
      throw HubUnreachable(e.message);
    } on HandshakeException catch (e) {
      throw HubUnreachable(e.message);
    }
  }

  /// Is the hub there? Unauthenticated, cheap, and given a short timeout so the app can
  /// probe on every resume without making the UI wait.
  Future<bool> ping() async {
    try {
      final r = await http
          .get(_uri('/health'))
          .timeout(const Duration(seconds: 3));
      return r.statusCode == 200 && jsonDecode(r.body)['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> health() => _guard(() async {
        final r = await http.get(_uri('/health')).timeout(timeout);
        _check(r);
        return jsonDecode(r.body) as Map<String, dynamic>;
      });

  /// Upload one meal with its photos.
  ///
  /// The hub treats a repeat delivery of the same meal_id as already-queued rather than
  /// an error, so retrying after a dropped connection is safe.
  Future<String> uploadMeal(Meal meal) => _guard(() async {
        final request = http.MultipartRequest('POST', _uri('/meals'))
          ..headers.addAll(_headers)
          ..fields['meal'] = jsonEncode({
            'meal_id': meal.mealId,
            'captured_at': meal.capturedAt.toIso8601WithOffset(),
            'meal_slot': meal.slot.name,
            'description': meal.description,
          });

        for (final path in meal.photoPaths) {
          final file = File(path);
          if (await file.exists()) {
            request.files.add(await http.MultipartFile.fromPath('photos', path));
          }
        }

        final streamed = await request.send().timeout(const Duration(seconds: 90));
        final r = await http.Response.fromStream(streamed);
        _check(r);
        return jsonDecode(r.body)['meal_id'] as String;
      });

  /// Estimates ready for review.
  Future<List<Map<String, dynamic>>> fetchEstimates() => _guard(() async {
        final r = await http.get(_uri('/estimates'), headers: _headers).timeout(timeout);
        _check(r);
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        return (body['estimates'] as List).cast<Map<String, dynamic>>();
      });

  Future<void> confirmMeal(Meal meal) => _guard(() async {
        final r = await http
            .post(
              _uri('/meals/${meal.mealId}/confirm'),
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: jsonEncode(meal.toConfirmPayload()),
            )
            .timeout(timeout);
        _check(r);
      });

  Future<void> rejectMeal(String mealId) => _guard(() async {
        final r = await http
            .post(_uri('/meals/$mealId/reject'), headers: _headers)
            .timeout(timeout);
        _check(r);
      });

  Future<void> postBody(BodyEntry entry) => _guard(() async {
        final r = await http
            .post(
              _uri('/body'),
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: jsonEncode(entry.toJson()),
            )
            .timeout(timeout);
        _check(r);
      });

  Future<void> postTraining(TrainingSession session) => _guard(() async {
        final r = await http
            .post(
              _uri('/activities'),
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: jsonEncode(session.toJson()),
            )
            .timeout(timeout);
        _check(r);
      });

  /// Send a Garmin export to be parsed on the laptop, where the FIT libraries live.
  Future<Map<String, dynamic>> importActivityFile(String path) => _guard(() async {
        final request = http.MultipartRequest('POST', _uri('/import/activity'))
          ..headers.addAll(_headers)
          ..files.add(await http.MultipartFile.fromPath('file', path));
        final streamed = await request.send().timeout(const Duration(seconds: 60));
        final r = await http.Response.fromStream(streamed);
        _check(r);
        return jsonDecode(r.body) as Map<String, dynamic>;
      });

  /// The food library, cached locally so autocomplete works away from home.
  Future<Map<String, dynamic>> fetchLibrary() => _guard(() async {
        final r = await http
            .get(_uri('/library'), headers: _headers)
            .timeout(const Duration(seconds: 30));
        _check(r);
        return jsonDecode(r.body) as Map<String, dynamic>;
      });

  /// A month of history, for rebuilding the phone from the hub after a reinstall.
  Future<List<Map<String, dynamic>>> fetchLog(String domain, {String? month}) =>
      _guard(() async {
        final r = await http
            .get(_uri('/log/$domain', month == null ? null : {'month': month}),
                headers: _headers)
            .timeout(const Duration(seconds: 30));
        _check(r);
        return ((jsonDecode(r.body) as Map)['records'] as List)
            .cast<Map<String, dynamic>>();
      });

  void _check(http.Response r) {
    if (r.statusCode == 401) {
      throw HubAuthError('The hub rejected the token. Re-enter it in Settings.');
    }
    if (r.statusCode >= 400) {
      throw HubError('${r.statusCode}: ${r.body}');
    }
  }
}

class HubError implements Exception {
  final String message;
  HubError(this.message);
  @override
  String toString() => message;
}

/// Not an error worth showing as a failure — it just means he is not home.
class HubUnreachable extends HubError {
  HubUnreachable(super.message);
  @override
  String toString() => 'Hub not reachable';
}

class HubAuthError extends HubError {
  HubAuthError(super.message);
  @override
  String toString() => message;
}
