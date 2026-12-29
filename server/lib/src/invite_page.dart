import 'dart:convert';

import 'package:ski_core/ski_core.dart';

const _escape = HtmlEscape(HtmlEscapeMode(escapeLtGt: true, escapeQuot: true, escapeApos: true));

/// Headers for every page: no scripts, nothing loaded from elsewhere, and the
/// invite address is not passed on to the sites it links to.
const pageHeaders = {
  'content-security-policy':
      "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  'referrer-policy': 'no-referrer',
  'x-content-type-options': 'nosniff',
};

String _page(String title, String body) => '''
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
ol { padding-left: 1.4rem; margin: 0 0 2rem; }
li { margin-bottom: 1.5rem; }
a.button { display: block; margin-top: .6rem; padding: 1rem; border-radius: .75rem; text-align: center;
  font-weight: 600; text-decoration: none; background: var(--accent); color: var(--on); }
a.plain { color: var(--accent); }
</style>
</head>
<body><main>
$body
</main></body>
</html>
''';

String invitePage({required GroupState group, required Invite invite, required String appUrl}) {
  final name = _escape.convert(group.name);
  return _page('Join ${group.name}', '''
<h1>Join $name</h1>
<p>Ski Together shows your group where everyone is on the slopes and helps you meet up.
No account needed.</p>
<ol>
<li>Get the app (Android). Skip this if you have it.
<a class="button" href="${_escape.convert(appUrl)}">Download the app</a></li>
<li>Come back to this page and open the invite.
<a class="button" href="${_escape.convert(invite.appLink.toString())}">Open in Ski Together</a></li>
</ol>
<p>If the button does nothing, copy this page's address and paste it in the app under
“Join a group”.</p>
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
