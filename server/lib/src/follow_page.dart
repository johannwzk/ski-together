import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ski_core/ski_core.dart';

import 'invite_page.dart';
import 'texts.dart';
import 'web_files.dart';

/// Hides the form at once for those who joined before, and answers a tap that `web/main.dart`
/// cannot, because it is not there yet or does not run in this browser. Those who joined
/// before then get the form back with the reason, not an empty page.
const _script = '''
try {
  var page = document.documentElement;
  if (localStorage.getItem('ski.' + page.dataset.code)) page.classList.add('joined');
} catch (e) {}
function failed() {
  var error = document.getElementById('error');
  if (!error) return;
  error.textContent = error.dataset.failed;
  error.hidden = false;
}
document.addEventListener('submit', function (e) {
  if (document.documentElement.dataset.ready) return;
  e.preventDefault();
  failed();
});
addEventListener('error', function () {
  var page = document.documentElement;
  if (!page.classList.contains('joined') || document.querySelector('.follow')) return;
  page.classList.remove('joined');
  failed();
}, true);
''';

final _scriptHash = base64.encode(sha256.convert(utf8.encode(_script)).bytes);

/// Own scripts and styles only. The map asks these three places for its pictures and
/// data, and none of them learns the invite address.
final followHeaders = {
  'content-security-policy':
      "default-src 'none'; script-src 'self' 'sha256-$_scriptHash'; worker-src 'self'; "
      "style-src 'self'; font-src 'self'; img-src 'self' data: blob:; manifest-src 'self'; "
      "connect-src 'self' https://tiles.openfreemap.org "
      'https://s3.amazonaws.com/elevation-tiles-prod/ https://johannwzk.github.io/ski-together/; '
      "base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  'permissions-policy': 'geolocation=(self), camera=(), microphone=()',
  'referrer-policy': 'no-referrer',
  'x-content-type-options': 'nosniff',
};

/// The page for following a group in the browser. Without a [group] the invite is not
/// valid any more, but whoever joined with it before still gets in.
String followPage(Texts t, {required String code, required WebFiles files, GroupState? group}) {
  final base = files.base;
  final safeCode = escapeHtml(code);
  final title = group == null ? 'Ski Together' : t.join(group.name);
  final join = group == null
      ? '''
<h1>${escapeHtml(t.inviteOver)}</h1>
<p>${escapeHtml(t.inviteOverWhy)}</p>
'''
      : '''
<h1>${escapeHtml(title)}</h1>
<p>${escapeHtml(t.followWhy)}</p>
<form id="form">
<label for="name">${escapeHtml(t.yourName)}</label>
<input id="name" name="name" maxlength="40" autocomplete="given-name" autocapitalize="words"
  enterkeyhint="go" required>
<p id="error" class="error" role="alert" data-failed="${escapeHtml(t.didNotWork)}" hidden></p>
<button class="main">${escapeHtml(t.followInBrowser)}</button>
</form>
<p class="small">${escapeHtml(t.whatFriendsSee)}</p>
<p class="small">${escapeHtml(t.withAndroid)}
<a href="/j/$safeCode?get">${escapeHtml(t.getApp)}</a></p>
<noscript><p class="error">${escapeHtml(t.noScript)}</p></noscript>
''';
  return '''
<!DOCTYPE html>
<html lang="${t.language}" data-code="$safeCode" data-base="$base">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex">
<meta name="theme-color" content="#f1f4f7" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#0b1217" media="(prefers-color-scheme: dark)">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="Ski Together">
<title>${escapeHtml(title)}</title>
<script>$_script</script>
<link rel="manifest" href="${base}manifest.webmanifest">
<link rel="apple-touch-icon" href="${base}icon-180.png">
<link rel="icon" type="image/png" href="${base}icon-192.png">
<link rel="stylesheet" href="${base}maplibre-gl.css">
<link rel="stylesheet" href="${base}style.css">
<script defer src="${base}main.js"></script>
</head>
<body>
<main id="join">
$join</main>
</body>
</html>
''';
}
