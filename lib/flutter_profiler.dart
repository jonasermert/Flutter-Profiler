/// Lightweight task profiling with a development overlay for Flutter.
library flutter_profiler;

export 'src/core/profile_extensions.dart';
export 'src/core/profiler.dart';
export 'src/core/profiler_logic.dart';
export 'src/integrations/profile_log_sink.dart';
export 'src/integrations/profiler_navigator_observer.dart';
export 'src/models/profile_budget.dart';
export 'src/models/profile_change.dart';
export 'src/models/profile_entry.dart' hide formatMilliseconds;
export 'src/models/profile_statistics.dart';
export 'src/models/running_task.dart';
export 'src/overlay/profiler_labels.dart';
export 'src/overlay/profiler_overlay.dart';
