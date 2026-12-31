# Translating Ski Together

The app speaks English, German, French, Italian and Dutch. It takes the first of
these in the phone's list of languages, or the one chosen in the settings.

**Something reads wrong?** Open the file of the language in
[`app/lib/ui/translations/`](../app/lib/ui/translations/), change the words between
the quotes and send a pull request. Or write an issue with the words you would
use. Corrections by people who ski in the language are the best help there is.

## How it works

| | |
|---|---|
| English | `Texts` in `app/lib/ui/strings.dart`, for the route planner `RouteTexts` in `app/lib/ui/route/route_strings.dart` |
| The others | `app/lib/ui/translations/de.dart`, `fr.dart`, `it.dart`, `nl.dart`: classes that override the English texts |
| Pages in the browser | `server/lib/src/texts.dart`: all languages of a text side by side, in the language of the browser |
| In the code | `S.start`, `RouteS.title`: always in the language in use |

- **A new text** goes into `Texts` in English. Until a language has it, English is
  shown. `flutter test test/ui/language_test.dart` lists what is missing.
- **Whole sentences.** Text with a name or number in it is a function
  (`String joinNamed(String group)`), so that every language can order the words
  as it needs. Never put sentences together from pieces in the code.
- **Plurals** are decided in the text: `runs == 1 ? '1 Abfahrt' : '$runs Abfahrten'`.
- **Dates, weekdays and the decimal comma** are texts, too: `date`, `weekdays`, `decimalPoint`.
- **Notifications** use the same texts. Android gets those it shows by itself from
  `app/lib/recording/recorder_texts.dart`.

**A new language** is a copy of a file in `translations/` and a line in the enum
`Language` in `app/lib/ui/language.dart`. The tests then list what is missing, also
the line in `locales_config.xml`, from which Android's settings offer the languages.

## Look at it

Words that fit in English are often cut off in another language. This draws every
screen in German into a folder:

```
cd app
SHOTS=/tmp/shots SHOTS_LANGUAGE=de flutter test test/ui/shots_test.dart
```

Names of files that end in `-small` are a small phone, `-large` is large text. If
something does not fit, a shorter word is better than a smaller letter.

## Tone

Short and plain, as friends talk: German *du*, French and Italian *tu*, Dutch *je*.
Buttons say what happens. German has no article before a name ("Bergstation
Versingbahn"), because nobody knows if it is der, die or das. In French, a space
that does not break (U+00A0) goes before `: ; ? ! %` and inside « ».

## The same words everywhere

Also on the pages in the browser (`server/`).

| English | Deutsch | Français | Italiano | Nederlands |
|---|---|---|---|---|
| piste | Piste | piste | pista | piste |
| lift | Lift | remontée | impianto | lift |
| run | Abfahrt | descente | discesa | afdaling |
| off piste | abseits der Piste | hors-piste | fuori pista | buiten de piste |
| bottom station | Talstation | départ | stazione a valle | dalstation |
| top station | Bergstation | arrivée | stazione a monte | bergstation |
| vertical metres | Höhenmeter | dénivelé | dislivello | hoogtemeters |
| meeting point | Treffpunkt | point de rendez-vous | punto d’incontro | afspreekpunt |
| group | Gruppe | groupe | gruppo | groep |
| invite | Einladung | invitation | invito | uitnodiging |
| join | beitreten | rejoindre | unirsi | meedoen |
| position | Standort | position | posizione | locatie |
| route | Route | itinéraire | percorso | route |
| recording | Aufzeichnung | enregistrement | registrazione | opname |
| ski map (the app’s own) | Skikarte | carte | mappa | skikaart |
| piste map (the resort’s) | Pistenplan | plan des pistes | cartina delle piste | pistekaart |
| phone | Handy | téléphone | telefono | telefoon |
| Skiing piste 11 | Fährt Piste 11 | Skie sur la piste 11 | Scia sulla pista 11 | Skiet op piste 11 |
| Last seen 25 min ago | Zuletzt gesehen vor 25 min | Dernière position il y a 25 min | Ultima posizione 25 min fa | Laatst gezien 25 min geleden |

## Meeting points

A phone sends the names it makes up in English: "Top of Versingbahn", "Where
piste 31 meets piste 34", "Meeting point". Every phone shows them in its own
language (`app/lib/ui/together/meet_title.dart`). So the English of `meetPoint`,
`liftTop`, `liftBottom`, `pistesMeet` and `placeKinds` must stay as it is: older
versions of the app send it.
