/// The texts shown by the profiler panel, in English by default.
///
/// Pass individual texts to change them, or use [ProfilerLabels.german].
final class ProfilerLabels {
  /// Creates English labels; every text can be replaced.
  const ProfilerLabels({
    this.title = 'Profiler',
    this.expand = 'Expand profiler',
    this.collapse = 'Collapse profiler',
    this.recordingDisabled = 'Recording is disabled.',
    this.empty = 'No completed measurements yet.',
    this.failures = 'Errors',
    this.total = 'Total',
    this.slow = 'Slow',
    this.note = 'Task durations, not FPS. '
        'Statistics cover the retained history.',
    this.sort = 'Sort',
    this.sortRecorded = 'Recorded',
    this.sortP95 = 'p95',
    this.sortTotal = 'Total time',
    this.exportJson = 'Export JSON',
    this.exportCsv = 'Export CSV',
    this.exporting = 'Exporting …',
    this.copied = 'Copied to clipboard.',
    this.exported = 'Export finished.',
    this.exportFailed = 'Export failed. Try again.',
    this.reset = 'Reset',
    this.resetDone = 'Measurements reset.',
  });

  /// Creates German labels.
  const ProfilerLabels.german()
      : this(
          expand: 'Profiler ausklappen',
          collapse: 'Profiler einklappen',
          recordingDisabled: 'Messungen sind deaktiviert.',
          empty: 'Noch keine abgeschlossenen Messungen.',
          failures: 'Fehler',
          total: 'Gesamt',
          slow: 'Langsam',
          note: 'Aufgabendauer, keine FPS-Messung. '
              'Statistiken gelten für die gespeicherte Historie.',
          sort: 'Sortierung',
          sortRecorded: 'Erfassung',
          sortTotal: 'Gesamtzeit',
          exportJson: 'JSON exportieren',
          exportCsv: 'CSV exportieren',
          exporting: 'Export läuft …',
          copied: 'In die Zwischenablage kopiert.',
          exported: 'Export abgeschlossen.',
          exportFailed: 'Export fehlgeschlagen. Erneut versuchen.',
          reset: 'Zurücksetzen',
          resetDone: 'Messungen zurückgesetzt.',
        );

  /// The panel heading.
  final String title;

  /// Describes the heading button to assistive technology while collapsed.
  final String expand;

  /// Describes the heading button to assistive technology while expanded.
  final String collapse;

  /// Shown while recording is disabled.
  final String recordingDisabled;

  /// Shown while the history is empty.
  final String empty;

  /// Precedes the number of failed measurements of a task.
  final String failures;

  /// Precedes the total duration of a task.
  final String total;

  /// Marks tasks above their threshold.
  final String slow;

  /// Explains what the values describe.
  final String note;

  /// Precedes the current order on the sort button.
  final String sort;

  /// Names the order in which tasks were first recorded.
  final String sortRecorded;

  /// Names the order by 95th percentile.
  final String sortP95;

  /// Names the order by total duration.
  final String sortTotal;

  /// The JSON export button.
  final String exportJson;

  /// The CSV export button.
  final String exportCsv;

  /// Shown while an export is running.
  final String exporting;

  /// Confirms a copy to the clipboard.
  final String copied;

  /// Confirms an export through a callback.
  final String exported;

  /// Reports a failed export.
  final String exportFailed;

  /// The reset button.
  final String reset;

  /// Confirms a reset.
  final String resetDone;
}
