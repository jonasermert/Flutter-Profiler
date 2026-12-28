# DevTools extension

This Flutter web app is the source of the DevTools extension of `flutter_profiler`. It has its own dependencies, so that the package itself needs none.

Rebuild the published version after every change:

```sh
tool/build_devtools_extension.sh
```

To try it, open DevTools for an app that uses the package from this folder. The tests run with `flutter test` in this directory.
