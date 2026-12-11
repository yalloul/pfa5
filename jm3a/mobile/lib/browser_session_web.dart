import 'package:web/web.dart' as web;

const _browserRequestStorageName = 'jm3a.oidc.pending';

void saveBrowserRequest(String value) =>
    web.window.sessionStorage.setItem(_browserRequestStorageName, value);

String? takeBrowserRequest() {
  final storage = web.window.sessionStorage;
  final value = storage.getItem(_browserRequestStorageName);
  storage.removeItem(_browserRequestStorageName);
  return value;
}

void navigateBrowser(Uri url) => web.window.location.assign(url.toString());
void replaceBrowserLocation(String path) =>
    web.window.history.replaceState(null, '', path);
