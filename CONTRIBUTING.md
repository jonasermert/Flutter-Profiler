# Contributing

Thank you for helping to improve Flutter Profiler.

## Report a problem

Open an [issue](https://github.com/jonasermert/Flutter-Profiler/issues/new/choose) and include:

- the versions of `flutter_profiler` and Flutter
- the platform and build mode
- a short example that shows the problem

Exports contain task names and tags. Remove private data before you attach one.

## Propose a change

For larger changes, open an issue first so that we can agree on the approach. Two rules apply to the package:

- It has no dependencies besides Flutter.
- It supports Flutter 3.16 and later. Newer Flutter APIs cannot be used.

## Set up the project

```sh
git clone https://github.com/jonasermert/Flutter-Profiler.git
cd Flutter-Profiler
flutter pub get
```

The example app needs Flutter 3.22 or later, and `flutter pub get` includes it. To test the package with an older version, remove the `example` folder from a copy of the repository.

## Change the DevTools extension

Its source is in [`devtools_extension`](devtools_extension/), a separate app with its own dependencies. It needs Flutter 3.41 or later.

```sh
cd devtools_extension
flutter analyze
flutter test
cd ..
tool/build_devtools_extension.sh
```

The last command creates `extension/devtools/build`, which is part of the published package. Commit it together with your change. For a release, set the same version in `extension/devtools/config.yaml` as in `pubspec.yaml`.

## Before you open a pull request

```sh
dart format lib test example/flutter_profiler_example.dart
flutter analyze
flutter test
```

- Add a test for every fix and every new feature.
- Describe visible changes in `CHANGELOG.md` and the [guide](docs/README.md). Update `README.md` if the quick start changes.
- If you change the classes or the measuring process, update the [diagrams](docs/diagrams/README.md).
- Start commit messages with a type such as `fix:`, `feat:` or `docs:`.

Your contribution is published under the [MIT license](LICENSE).
