/// The version shown in the settings. A test build also names its number, so
/// two people can see whether they have the same one.
const String appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);
