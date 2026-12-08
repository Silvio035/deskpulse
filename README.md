# DeskPulse

Turns an old Android phone into a second screen for the PC: hardware telemetry
(CPU, GPU, RAM, storage, network) and Claude token usage, with a dark neon
purple dashboard.

- **DEMO mode** (default on first launch): everything is simulated, including
  idle, moderate and heavy load phases and a 30-day history. No PC or broker needed.
- **REAL mode**: subscribes to an MQTT broker where a desktop agent publishes
  the data. Stale or missing data is flagged; nothing simulated is shown as real.

## Screens

| Dashboard | Charts | Claude AI | Settings |
|---|---|---|---|
| Live hardware cards with gauges and sparklines, Claude plan limits with reset times | 1h to 30d history from local SQLite, touch tooltips | Input/output, cost in USD and BRL, per model, sessions, period comparison | Mode, currency, theme, MQTT broker, topics, local data |

## Run

Requires Flutter 3.50+ and the Android SDK.

```bash
cp secrets.example.json secrets.json   # fill in broker host and credentials
flutter run --dart-define-from-file=secrets.json
```

Build an APK:

```bash
flutter build apk --release --dart-define-from-file=secrets.json
```

`secrets.json` is git-ignored. Its values only pre-fill the Settings form on
first launch; after that, what you save in the app is kept (username and
password in the Android keystore through `flutter_secure_storage`). Without the
file the app still builds and you type the broker details once.

## Architecture

```
lib/
  core/          theme, config (app constants, broker defaults, model pricing), formatters
  domain/        entities and repository interfaces (no Flutter, no MQTT)
  data/
    mock/        demo generator and repository, demo history seeder
    mqtt/        MQTT service, telemetry repository, connection tester
    models/      JSON codecs for every topic
    repositories/ SQLite history
    services/    settings store, history recorder
  presentation/  Riverpod providers, shell, dashboard, charts, claude, settings, widgets
```

Screens only depend on `TelemetryRepository`. `telemetryRepositoryProvider`
picks `MockTelemetryRepository` or `MqttTelemetryRepository` from the mode in
Settings, so switching mode swaps the data source without touching the UI.

History is stored at two resolutions: raw samples every 5 s for 24 h and
per-minute aggregates for 31 days.

## Data contract

See [docs/mqtt-contract.md](docs/mqtt-contract.md) and the payload examples in
[agent/examples](agent/examples). The desktop agent itself is not written yet;
[agent/README.md](agent/README.md) describes what it needs to do.

## Tests

```bash
flutter analyze
flutter test
```
