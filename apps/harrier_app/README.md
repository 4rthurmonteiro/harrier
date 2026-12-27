# harrier_app

Desktop app for [Harrier](../../README.md), for macOS, Linux and Windows. It opens the history the CLI writes, shows the opportunities with their score and reason, records what you did with each one and shows how the sources are doing.

It collects nothing itself: `harrier run` does that. All logic lives in the packages, and the CLI and the app are thin layers over them.

```sh
flutter run -d macos                                        # reads ~/.harrier/harrier.db
flutter run -d macos --dart-entrypoint-args="--db=/path/to/harrier.db"
flutter build macos --release
```
