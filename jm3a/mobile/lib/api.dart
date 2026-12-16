import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'browser_session.dart';

typedef Data = Map<String, dynamic>;
const demoMode = bool.fromEnvironment('JM3A_DEMO', defaultValue: true);

const apiOrigin = String.fromEnvironment('JM3A_API');
const shareOrigin = String.fromEnvironment('JM3A_SHARE');
const _oidcBase = '/auth/realms/jm3a/protocol/openid-connect';
const _tokenPath = '/auth/realms/jm3a/protocol/openid-connect/token';

class ApiError implements Exception {
  const ApiError(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

class Api {
  Api({http.Client? client}) : _http = client ?? http.Client();
  final http.Client _http;
  final _storage = const FlutterSecureStorage();
  String? _access;
  String? _refresh;
  Future<void>? _renewal;
  Data profile = {};
  String? loginError;
  String? sharedSlot;
  String get role {
    final realm = profile['realm_access'];
    final roles = realm is Map ? realm['roles'] as List? ?? [] : [];
    return [
      'ADMIN',
      'MERCHANT',
      'COURIER',
      'CUSTOMER',
    ].firstWhere(roles.contains, orElse: () => '');
  }

  String get name =>
      profile['given_name']?.toString() ??
      profile['preferred_username']?.toString() ??
      '';
  Uri get base => Uri.parse(
    apiOrigin.isNotEmpty
        ? apiOrigin
        : kIsWeb
        ? Uri.base.origin
        : defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8092'
        : 'http://localhost:8092',
  );

  Uri invitation(String id) =>
      (shareOrigin.isEmpty ? base : Uri.parse(shareOrigin)).replace(
        path: '/',
        queryParameters: {'slot': id},
      );

  Future<bool> restore() async {
    try {
      if (kIsWeb && Uri.base.path == '/oidc/callback') {
        try {
          await _completeBrowserLogin(Uri.base);
          return role.isNotEmpty;
        } catch (e) {
          loginError = '$e';
          return false;
        }
      }
      _refresh = await _storage.read(key: 'jm3a.refresh');
      if (_refresh == null) return false;
      await _renew();
      return role.isNotEmpty;
    } catch (_) {
      await logout();
      return false;
    }
  }

  Future<void> hostedLogin() async {
    if (kIsWeb) {
      final state = _randomToken(32);
      final verifier = _randomToken(48);
      final challenge = base64Url
          .encode(sha256.convert(utf8.encode(verifier)).bytes)
          .replaceAll('=', '');
      final redirect = Uri.base.resolve('/oidc/callback');
      final origin = Uri.base;
      saveBrowserRequest(
        jsonEncode({
          'state': state,
          'verifier': verifier,
          'start': origin.path == '/admin' ? '/admin' : '/',
          'slot': origin.queryParameters['slot'],
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
      );
      navigateBrowser(
        base
            .resolve('$_oidcBase/auth')
            .replace(
              queryParameters: {
                'client_id': 'jm3a-app',
                'redirect_uri': '$redirect',
                'response_type': 'code',
                'scope': 'openid profile',
                'state': state,
                'code_challenge': challenge,
                'code_challenge_method': 'S256',
                'prompt': 'login',
              },
            ),
      );
      return;
    }
    try {
      final result = await const FlutterAppAuth().authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          'jm3a-app',
          'ma.jm3a.app:/oauthredirect',
          serviceConfiguration: AuthorizationServiceConfiguration(
            authorizationEndpoint: base.resolve('$_oidcBase/auth').toString(),
            tokenEndpoint: base.resolve(_tokenPath).toString(),
          ),
          scopes: const ['openid', 'profile'],
          promptValues: const ['login'],
          allowInsecureConnections: demoMode && base.scheme == 'http',
        ),
      );
      await _accept(result.accessToken, result.refreshToken);
    } on FlutterAppAuthUserCancelledException {
      throw const ApiError('Connexion annulée.');
    } on FlutterAppAuthPlatformException {
      throw const ApiError('Connexion sécurisée indisponible.');
    }
  }

  Future<void> _completeBrowserLogin(Uri callback) async {
    final stored = takeBrowserRequest();
    final saved = stored == null
        ? <String, dynamic>{}
        : jsonDecode(stored) as Data;
    final target = saved['start'] == '/admin' ? '/admin' : '/';
    sharedSlot = saved['slot'] as String?;
    final clean = Uri(
      path: target,
      queryParameters: sharedSlot == null ? null : {'slot': sharedSlot},
    );
    replaceBrowserLocation('$clean');
    final now = DateTime.now().millisecondsSinceEpoch;
    final started = saved['at'];
    final code = callback.queryParameters['code'];
    if (started is! int ||
        now - started > 600000 ||
        now < started ||
        saved['state'] == null ||
        callback.queryParameters['state'] != saved['state'] ||
        code == null ||
        saved['verifier'] is! String) {
      throw const ApiError(
        'La connexion a expiré ou a été annulée. Réessayez.',
      );
    }
    await _token({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': '${callback.origin}/oidc/callback',
      'code_verifier': saved['verifier'] as String,
    });
  }

  String _randomToken(int size) {
    final random = Random.secure();
    return base64Url
        .encode(List.generate(size, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }

  Future<void> login(String user, String password) async {
    await _token({
      'grant_type': 'password',
      'username': user,
      'password': password,
    });
  }

  Future<void> _renew() => _renewal ??= _token({
    'grant_type': 'refresh_token',
    'refresh_token': _refresh ?? '',
  }).whenComplete(() => _renewal = null);

  Future<void> _token(Map<String, String> form) async {
    try {
      final response = await _http
          .post(
            base.resolve(_tokenPath),
            body: {'client_id': 'jm3a-app', ...form},
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw ApiError(
          response.statusCode == 429 || response.statusCode == 503
              ? 'Connexion temporairement indisponible.'
              : 'Identifiant ou mot de passe invalide.',
          response.statusCode,
        );
      }
      final token = jsonDecode(response.body) as Data;
      await _accept(
        token['access_token'] as String?,
        token['refresh_token'] as String?,
      );
    } on TimeoutException {
      throw const ApiError('Le délai de connexion est dépassé.');
    } on http.ClientException {
      throw const ApiError('Le serveur est inaccessible.');
    }
  }

  Future<void> _accept(String? access, String? refresh) async {
    if (access == null || refresh == null) {
      throw const ApiError('Session incomplète.');
    }
    _access = access;
    _refresh = refresh;
    profile = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(access.split('.')[1]))),
    ) as Data;
    if (role.isEmpty) {
      throw const ApiError('Aucun espace n’est associé à ce compte.');
    }
    try {
      await _storage.write(key: 'jm3a.refresh', value: refresh);
    } catch (_) {}
  }

  Future<void> logout() async {
    _access = null;
    _refresh = null;
    profile = {};
    try {
      await _storage.delete(key: 'jm3a.refresh');
    } catch (_) {}
  }

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Data? data,
    bool retry = true,
  }) async {
    try {
      final request = http.Request(method, base.resolve(path));
      request.headers['Accept'] = 'application/json';
      if (_access != null) request.headers['Authorization'] = 'Bearer $_access';
      if (data != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(data);
      }
      final streamed = await _http
          .send(request)
          .timeout(const Duration(seconds: 12));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 401 && retry && _refresh != null) {
        await _renew();
        return await this.request(
          path,
          method: method,
          data: data,
          retry: false,
        );
      }
      dynamic parsed;
      if (response.body.isNotEmpty) {
        try {
          parsed = jsonDecode(utf8.decode(response.bodyBytes));
        } catch (_) {}
      }
      if (response.statusCode >= 400) {
        throw ApiError(
          parsed is Map && parsed['message'] is String
              ? parsed['message'] as String
              : switch (response.statusCode) {
                  401 => 'Reconnectez-vous.',
                  403 => 'Vous n’avez pas accès à cette action.',
                  404 => 'Cette ressource n’est pas disponible.',
                  _ => 'Service temporairement indisponible.',
                },
          response.statusCode,
        );
      }
      return parsed;
    } on TimeoutException {
      throw const ApiError('Le délai réseau est dépassé.');
    } on http.ClientException {
      throw const ApiError('Le serveur est inaccessible.');
    }
  }

  Future<List<Data>> list(String path) async =>
      (await request(path) as List).cast<Data>();
  Future<Data> get(String path) async => await request(path) as Data;
  Future<dynamic> post(String path, [Data? data]) =>
      request(path, method: 'POST', data: data);
  Future<dynamic> put(String path, Data data) =>
      request(path, method: 'PUT', data: data);
}

String requestKey() {
  final random = Random.secure();
  return List.generate(24, (_) => random.nextInt(16).toRadixString(16)).join();
}

int integer(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
String cash(dynamic value) {
  final cents = integer(value);
  return '${cents ~/ 100}${cents % 100 == 0 ? '' : ',${(cents % 100).toString().padLeft(2, '0')}'} DH';
}

String textValue(dynamic value, [String fallback = '—']) =>
    value?.toString() ?? fallback;
DateTime? dateValue(dynamic value) => DateTime.tryParse('$value')?.toLocal();
final tz.Location _casablanca = (() {
  tzdata.initializeTimeZones();
  return tz.getLocation('Africa/Casablanca');
})();

String clockTime(dynamic value) {
  final instant = dateValue(value);
  final time = instant == null
      ? null
      : tz.TZDateTime.from(instant, _casablanca);
  if (time == null) return '—';
  return '${time.hour.toString().padLeft(2, '0')} h ${time.minute.toString().padLeft(2, '0')}';
}

String labelState(dynamic value) => switch (value) {
  'OFFERED' => 'En attente du livreur',
  'OPEN' => 'Ouvert',
  'VALIDATED' => 'Validé',
  'CANCELLED' => 'Annulé',
  'RESERVING' => 'Vérification',
  'CONFIRMED' => 'Confirmé',
  'REJECTED' => 'Refusé',
  'WAITING' => 'À affecter',
  'INCIDENT' => 'Incident ouvert',
  'ASSIGNED' => 'Affecté',
  'EN_ROUTE' => 'En route',
  'ARRIVED' => 'Au point de remise',
  'FINISHED' => 'Terminé',
  'DELIVERED' => 'Remis',
  'ABSENT' => 'Absent',
  'PENDING' => 'À remettre',
  _ => textValue(value),
};

List<(double, double)> gpsTrace(dynamic payload) {
  if (payload is! List) return const [];
  return [
    for (final point in payload)
      if (point is Map &&
          point['point_lat'] is num &&
          point['point_lon'] is num)
        (
          (point['point_lat'] as num).toDouble(),
          (point['point_lon'] as num).toDouble(),
        ),
  ];
}

String schedule(dynamic value) {
  final date = dateValue(value);
  if (date == null) return '—';
  final t = tz.TZDateTime.from(date, _casablanca);
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')} · ${clockTime(value)}';
}

DateTime moroccoNow() => tz.TZDateTime.now(_casablanca);
DateTime moroccoTime(DateTime day, int hour, int minute) =>
    tz.TZDateTime(_casablanca, day.year, day.month, day.day, hour, minute);
