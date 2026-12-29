import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ski_core/ski_core.dart';

import 'texts.dart';

final escapeHtml = const HtmlEscape(
  HtmlEscapeMode(escapeLtGt: true, escapeQuot: true, escapeApos: true),
).convert;

/// Copies the invite when the button is tapped. Whoever has to install the app first
/// gets asked to join when opening it, because the app looks there once. Whoever chose
/// to follow in the browser before goes on there.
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
var follow = document.querySelector('[data-follow]');
try {
  if (follow && localStorage.getItem('ski.' + follow.dataset.follow)) location.replace(follow.href);
} catch (e) {}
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

/// What is between asterisks in a text is bold.
String _rich(String text) =>
    escapeHtml(text).replaceAllMapped(RegExp(r'\*([^*]+)\*'), (bold) => '<b>${bold[1]}</b>');

String _page(Texts t, String title, String body) =>
    '''
<!DOCTYPE html>
<html lang="${t.language}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${escapeHtml(title)}</title>
<style>
:root { color-scheme: light dark; --bg: #f4f7f9; --fg: #0e1b26; --soft: #526371; --accent: #005bbb; --on: #fff; }
@media (prefers-color-scheme: dark) { :root { --bg: #0d151c; --fg: #f1f5f8; --soft: #a3b3c0; --accent: #7cc0ff; --on: #06131f; } }
body { margin: 0; background: var(--bg); color: var(--fg); font: 18px/1.5 system-ui, sans-serif; }
main { max-width: 26rem; margin: 0 auto; padding: 3rem 1.5rem; }
h1 { font-size: 1.9rem; line-height: 1.2; margin: 0 0 .5rem; }
p { margin: 0 0 1.5rem; color: var(--soft); }
ol { list-style: none; margin: 0; padding: 0; counter-reset: step; }
li { position: relative; padding: 0 0 1.6rem 3rem; counter-increment: step; }
li::before { content: counter(step); position: absolute; left: 0; top: -.1rem; width: 2rem; line-height: 2rem;
  border-radius: 1rem; text-align: center; font-weight: 700; background: var(--fg); color: var(--bg); }
h2 { font-size: 1.15rem; margin: 0 0 .2rem; }
li p { margin: 0; }
li p.note { margin-top: .6rem; }
li a.button { margin-top: .7rem; }
details { margin: 0; }
details p { margin: 0 0 1rem; }
details + p.small { margin-top: 1.5rem; }
summary { padding: .6rem 0; font-weight: 600; cursor: pointer; }
p.small { font-size: .95rem; }
a.button { display: block; padding: 1.1rem; font-size: 1.25rem; border-radius: .75rem; text-align: center;
  font-weight: 600; text-decoration: none; background: var(--accent); color: var(--on); }
a.second { margin: .8rem 0 1.5rem; background: none; color: var(--fg); box-shadow: inset 0 0 0 2px var(--soft); }
a.plain { color: var(--accent); }
</style>
</head>
<body><main>
$body
</main></body>
</html>
''';

const androidPackage = 'io.github.johannwzk.skitogether';

/// The same on the iPhone.
const iosBundle = androidPackage;

/// Opens the app, or the page that explains how to get it. Understood by Chrome, Samsung
/// Internet, Firefox and the other usual browsers on Android.
String _joinLink(Invite invite) {
  final link = invite.appLink;
  return 'intent://${link.host}?${link.query}#Intent;scheme=${link.scheme};'
      'package=$androidPackage;'
      'S.browser_fallback_url=${Uri.encodeComponent('${invite.link}?get')};end';
}

/// Both buttons copy the invite, see [_script].
String _copy(Invite invite) => 'data-copy="${escapeHtml(invite.link.toString())}"';

/// The way into the app. With [follow] there is a link for following in the browser
/// instead, and those who did that before go there at once.
String invitePage(
  Texts t, {
  required GroupState group,
  required Invite invite,
  bool follow = false,
}) => _page(t, t.join(group.name), '''
<h1>${escapeHtml(t.join(group.name))}</h1>
<p>${escapeHtml(t.joinWhy)}</p>
<a class="button" ${_copy(invite)} href="${escapeHtml(_joinLink(invite))}">${escapeHtml(t.joinButton)}</a>
<a class="button second" href="?get">${escapeHtml(t.noAppYet)}</a>
${follow ? '''
<p class="small">${escapeHtml(t.onlyWatch)}
<a class="plain" href="/f/${invite.code}" data-follow="${invite.code}">${escapeHtml(t.followInBrowser)}</a></p>
''' : ''}<script>$_script</script>
''');

/// For those without the app: what will happen, step by step.
String getAppPage(
  Texts t, {
  required GroupState group,
  required Invite invite,
  required String appUrl,
}) => _page(t, t.getApp, '''
<h1>${escapeHtml(t.getApp)}</h1>
<p>${escapeHtml(t.threeSteps(group.name))}</p>
<ol>
<li><h2>${escapeHtml(t.downloadTitle)}</h2>
<a class="button" ${_copy(invite)} href="${escapeHtml(appUrl)}">${escapeHtml(t.download)}</a>
<p class="note">${_rich(t.downloadWarning)}</p></li>
<li><h2>${escapeHtml(t.openDownloadTitle)}</h2>
<p>${_rich(t.openDownload)}</p></li>
<li><h2>${escapeHtml(t.openAppTitle)}</h2>
<p>${escapeHtml(t.openApp(group.name))}</p></li>
</ol>
<details><summary>${escapeHtml(t.noDownload)}</summary>
<p>${_rich(t.noDownloadLook)}</p>
<p>${escapeHtml(t.noDownloadAgain)}</p></details>
<details><summary>${escapeHtml(t.blocked)}</summary>
<p>${_rich(t.blockedHelp)}</p></details>
<p class="small">${escapeHtml(t.installed)}
<a class="plain" ${_copy(invite)} href="${escapeHtml(invite.appLink.toString())}">${escapeHtml(t.joinButton)}</a></p>
<script>$_script</script>
''');

String invalidInvitePage(Texts t) => _page(t, t.inviteOver, '''
<h1>${escapeHtml(t.inviteOver)}</h1>
<p>${escapeHtml(t.inviteOverWhy)}</p>
''');

String homePage(Texts t, String serverName) => _page(t, serverName, '''
<h1>${escapeHtml(serverName)}</h1>
<p>${escapeHtml(t.aboutServer)}</p>
<p><a class="plain" href="https://github.com/johannwzk/ski-together">${escapeHtml(t.aboutProject)}</a></p>
''');
