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
    this.showDetails = 'Show recent runs',
    this.hideDetails = 'Hide recent runs',
    this.recentRuns = 'Recent runs',
    this.failed = 'Failed',
    this.partOf = 'Part of',
    this.more = 'more',
    this.running = 'Running',
    this.show = 'Show',
    this.showAll = 'All',
    this.showProblems = 'Slow or failed',
    this.search = 'Filter by name',
    this.clearSearch = 'Clear filter',
    this.noMatches = 'No matching tasks.',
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
          showDetails: 'Letzte Messungen anzeigen',
          hideDetails: 'Letzte Messungen ausblenden',
          recentRuns: 'Letzte Messungen',
          failed: 'Fehlgeschlagen',
          partOf: 'Teil von',
          more: 'weitere',
          running: 'Läuft',
          show: 'Anzeige',
          showAll: 'Alle',
          showProblems: 'Langsam oder fehlerhaft',
          search: 'Nach Name filtern',
          clearSearch: 'Filter löschen',
          noMatches: 'Keine passenden Aufgaben.',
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

  /// Precedes the number of runs above the threshold of a task.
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

  /// Describes a closed task to assistive technology.
  final String showDetails;

  /// Describes an open task to assistive technology.
  final String hideDetails;

  /// The heading above the latest runs of an open task.
  final String recentRuns;

  /// Marks a failed run.
  final String failed;

  /// Precedes the name of the task that a run is part of.
  final String partOf;

  /// Follows the number of parts or running tasks that are not shown.
  final String more;

  /// The heading above tasks that have not finished yet.
  final String running;

  /// Precedes the current choice on the button that limits the tasks.
  final String show;

  /// Names the choice of all tasks.
  final String showAll;

  /// Names the choice of tasks with slow or failed runs.
  final String showProblems;

  /// Describes the field that filters tasks by name.
  final String search;

  /// Describes the button that empties the filter to assistive technology.
  final String clearSearch;

  /// Shown when the filters hide all tasks.
  final String noMatches;
}
