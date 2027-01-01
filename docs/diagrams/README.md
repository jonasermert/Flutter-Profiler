# Diagrams as text

These Mermaid sources describe the images in the [guide](../README.md#architecture). Update both when the code changes.

## From a task to a result

```mermaid
flowchart LR
  Code["Task in<br/>your app"] --> Measure["trace · traceFuture<br/>begin"]
  Measure --> History["Bounded history<br/>1,000 entries"]
  Measure -.-> DevTools["DevTools<br/>timeline"]
  History --> Panel["Live overlay"]
  History --> Stats["Statistics<br/>p50 · p95 · failures"]
  History --> Export["JSON · CSV"]
  Measure --> Sinks["Your sinks"]
```

## What happens during traceFuture

```mermaid
sequenceDiagram
  participant App
  participant Profiler
  participant Handle as ProfileMeasurement
  participant History as Bounded history
  App->>Profiler: traceFuture(key, action)
  Profiler->>Handle: begin
  Profiler->>App: run and await action
  alt action succeeds
    App-->>Profiler: result
    Profiler->>Handle: stop(failed: false)
    Handle->>History: add ProfileEntry
    Profiler-->>App: result
  else action fails
    App-->>Profiler: error and stack trace
    Profiler->>Handle: stop(failed: true)
    Handle->>History: add failed ProfileEntry
    Profiler-->>App: same error
  end
```

## How the classes fit together

```mermaid
classDiagram
  class FlutterProfiler {
    +instance Profiler
  }
  class Profiler {
    +configure(enabled, maxEntries, maxEntriesPerTask, slowThreshold, slowThresholds)
    +trace(key, action)
    +traceFuture(key, action)
    +begin(key) ProfileMeasurement
    +getStatistics() Map
    +statisticsFor(key) ProfileStatistics
    +exportTimelineJson() String
    +exportCsv() String
    +addSink(sink)
    +checkBudgets(budgets) List
    +clear()
    +dispose()
  }
  class ProfileMeasurement {
    +key String
    +begin(key) ProfileMeasurement
    +trace(key, action)
    +traceFuture(key, action)
    +stop(failed, tags)
  }
  class ProfileEntry {
    +id int
    +parentId int
    +key String
    +elapsed Duration
    +timestamp DateTime
    +failed bool
    +tags Map
  }
  class ProfileStatistics {
    +count int
    +failures int
    +average Duration
    +p50 Duration
    +p95 Duration
  }
  class ProfilerOverlay {
    +profiler Profiler
    +enabled bool
    +alignment AlignmentGeometry
    +labels ProfilerLabels
    +onExport callback
    +onExportCsv callback
  }
  FlutterProfiler --> Profiler : shares one instance
  Profiler "1" o-- "0..*" ProfileMeasurement : active
  Profiler "1" o-- "0..*" ProfileEntry : bounded history
  Profiler ..> ProfileStatistics : calculates
  ProfileMeasurement --> ProfileMeasurement : parts
  ProfilerOverlay ..> Profiler : observes and exports
```
