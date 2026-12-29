/// The group server offered first. Whoever builds the app for an own server can
/// change it with `--dart-define=DEFAULT_SERVER=https://ski.example.org`.
const defaultServer = String.fromEnvironment(
  'DEFAULT_SERVER',
  defaultValue: 'https://ski.wieczorek.ai',
);

const projectUrl = 'https://github.com/johannwzk/ski-together';
