import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ski_core/ski_core.dart';

const _escape = HtmlEscape(HtmlEscapeMode(escapeLtGt: true, escapeQuot: true, escapeApos: true));

/// Copies the invite when the button is tapped. Whoever has to install the app first
/// gets asked to join when opening it, because the app looks there once.
const _script = '''
document.addEventListener('click', function (e) {
  var link = e.target.closest('[data-copy]');
  if (!link) return;
  var field = document.createElement('textarea');
  field.value = link.dataset.copy;
  document.body.appendChild(field);
  field.select();
  document.execCommand('copy');
  field.remove();
});
''';

final _scriptHash = base64.encode(sha256.convert(utf8.encode(_script)).bytes);

/// Headers for every page: only the script above, nothing loaded from elsewhere, and
/// the invite address is not passed on to the sites it links to.
final pageHeaders = {
  'content-security-policy':
      "default-src 'none'; style-src 'unsafe-inline'; script-src 'sha256-$_scriptHash'; "
      "base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  'referrer-policy': 'no-referrer',
  'x-content-type-options': 'nosniff',
};

String _page(String title, String body) =>
    '''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${_escape.convert(title)}</title>
<style>
:root { color-scheme: light dark; --bg: #f4f7f9; --fg: #0e1b26; --soft: #526371; --accent: #005bbb; --on: #fff; }
@media (prefers-color-scheme: dark) { :root { --bg: #0d151c; --fg: #f1f5f8; --soft: #a3b3c0; --accent: #7cc0ff; --on: #06131f; } }
body { margin: 0; background: var(--bg); color: var(--fg); font: 18px/1.5 system-ui, sans-serif; }
main { max-width: 26rem; margin: 0 auto; padding: 3rem 1.5rem; }
h1 { font-size: 1.9rem; line-height: 1.2; margin: 0 0 .5rem; }
p { margin: 0 0 1.5rem; color: var(--soft); }
h2 { font-size: 1.1rem; margin: 2.5rem 0 .3rem; }
p.small { font-size: .9rem; }
a.button { display: block; padding: 1.1rem; font-size: 1.25rem; border-radius: .75rem; text-align: center;
  font-weight: 600; text-decoration: none; background: var(--accent); color: var(--on); }
a.plain { color: var(--accent); }
</style>
</head>
<body><main>
$body
</main></body>
</html>
''';

const androidPackage = 'io.github.johannwzk.skitogether';

/// Opens the app, or downloads it when it is not there. Understood by Chrome, Samsung
/// Internet, Firefox and the other usual browsers on Android.
String _joinLink(Invite invite, String appUrl) {
  final link = invite.appLink;
  return 'intent://${link.host}?${link.query}#Intent;scheme=${link.scheme};'
      'package=$androidPackage;'
      'S.browser_fallback_url=${Uri.encodeComponent(appUrl)};end';
}

String invitePage({required GroupState group, required Invite invite, required String appUrl}) {
  final copy = 'data-copy="${_escape.convert(invite.link.toString())}"';
  return _page('Join ${group.name}', '''
<h1>Join ${_escape.convert(group.name)}</h1>
<p>See where your friends are on the slopes, and meet up without phoning around.</p>
<a class="button" $copy href="${_escape.convert(_joinLink(invite, appUrl))}">Join</a>
<h2>New here?</h2>
<p>The button downloads the app, Ski Together. Open the download and allow the
installation. When the app opens, it asks you to join. Free, no account.</p>
<p class="small">Android only for now. Button not working?
<a class="plain" $copy href="${_escape.convert(appUrl)}">Download the app</a> or
<a class="plain" href="${_escape.convert(invite.appLink.toString())}">open it</a>.</p>
<script>$_script</script>
''');
}

String invalidInvitePage() => _page('Invite not valid', '''
<h1>This invite is not valid any more</h1>
<p>The group has ended or the link is incomplete. Ask your friends for a new one.</p>
''');

String homePage(String serverName) => _page(serverName, '''
<h1>${_escape.convert(serverName)}</h1>
<p>This is a group server for Ski Together, an open-source ski tracker. Type this page's
address into the app to create a group here.</p>
<p><a class="plain" href="https://github.com/johannwzk/ski-together">About the project</a></p>
''');
