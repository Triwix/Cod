import AppIntents
import UniformTypeIdentifiers

/// Shortcuts actions added in build 37: stop floating, start a timer or a
/// tool, and float a video or open a document from a file.

/// Closes the floating window. Runs without bringing Cod forward, since the
/// floating window belongs to Cod's running process.
struct StopFloatingIntent: AppIntent {
  static var title: LocalizedStringResource = "Stop Floating"
  static var description = IntentDescription("Closes Cod's floating window.", categoryName: "Floating")
  static var openAppWhenRun: Bool = false

  @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
    let pip = PiPPinController.shared
    guard pip.isActive || pip.status == .active || pip.status == .preparing else { return .result(dialog: "Nothing is floating.") }
    pip.stop()
    return .result(dialog: "Stopped floating.")
  }
}

/// The tools a Shortcut can float in one step. Each uses the setup it was
/// last floated with, or the default setup the first time.
enum FloatToolChoice: String, AppEnum {
  case stopwatch, clock, worldClock, pomodoro, systemMonitor, speedometer

  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Tool"
  static var caseDisplayRepresentations: [FloatToolChoice: DisplayRepresentation] = [
    .stopwatch: "Stopwatch",
    .clock: "Current Time",
    .worldClock: "World Clock",
    .pomodoro: "Pomodoro",
    .systemMonitor: "System Monitor",
    .speedometer: "Speedometer",
  ]

  var kind: FloatingToolKind {
    switch self {
    case .stopwatch: return .stopwatch
    case .clock: return .clock
    case .worldClock: return .worldClock
    case .pomodoro: return .pomodoro
    case .systemMonitor: return .system
    case .speedometer: return .speedometer
    }
  }
}

enum ToolIntentSetup {
  /// The newest Recents setup of this kind, so a Shortcut floats the tool
  /// the way the person last used it.
  @MainActor static func configuration(for kind: FloatingToolKind) -> FloatingToolConfiguration {
    RecentFloats.shared.items.first { $0.configuration.kind == kind }?.configuration
      ?? FloatingToolConfiguration(kind: kind)
  }

  @MainActor static func timer(minutes: Int, seconds: Int, alarm: Bool) -> FloatingToolConfiguration {
    var config = configuration(for: .countdown)
    config.duration = TimeInterval(minutes * 60 + seconds)
    config.alarmWhenFinished = alarm && FloatingTimerAlarms.isAvailable
    return config
  }
}

struct FloatToolWithCodIntent: AppIntent {
  static var title: LocalizedStringResource = "Float Tool With Cod"
  static var description = IntentDescription(
    "Floats a stopwatch, clock, world clock, Pomodoro, System Monitor or Speedometer, set up the way you last used it.",
    categoryName: "Floating")
  static var openAppWhenRun: Bool = true
  @available(iOS 26.0, *)
  static var supportedModes: IntentModes { .foreground(.immediate) }

  @Parameter(title: "Tool", default: .stopwatch) var tool: FloatToolChoice
  static var parameterSummary: some ParameterSummary { Summary("Float \(\.$tool) with Cod") }

  @MainActor func perform() async throws -> some IntentResult {
    IntentInbox.shared.deliverReference(.tool(ToolIntentSetup.configuration(for: tool.kind)))
    return .result()
  }
}

struct FloatTimerWithCodIntent: AppIntent {
  static var title: LocalizedStringResource = "Float Timer With Cod"
  static var description = IntentDescription(
    "Starts a floating countdown timer. Turn on Alarm to hear an alarm when it finishes (iOS 26 or later).",
    categoryName: "Floating")
  static var openAppWhenRun: Bool = true
  @available(iOS 26.0, *)
  static var supportedModes: IntentModes { .foreground(.immediate) }

  @Parameter(title: "Minutes", default: 5, inclusiveRange: (0, 1_440)) var minutes: Int
  @Parameter(title: "Seconds", default: 0, inclusiveRange: (0, 59)) var seconds: Int
  @Parameter(title: "Alarm", default: false) var alarm: Bool
  static var parameterSummary: some ParameterSummary {
    Summary("Float a \(\.$minutes) min \(\.$seconds) s timer with Cod") { \.$alarm }
  }

  @MainActor func perform() async throws -> some IntentResult {
    let config = ToolIntentSetup.timer(minutes: minutes, seconds: seconds, alarm: alarm)
    do { try config.validate() } catch { throw $minutes.needsValueError("Choose a timer from 1 second to 24 hours.") }
    IntentInbox.shared.deliverReference(.tool(config))
    return .result()
  }
}

/// Copies a Shortcut's file into Cod's temporary folder, since the file
/// Shortcuts passes may be gone once the action returns.
enum IntentFileCopy {
  static var folder: URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("Cod Shortcut Files", isDirectory: true)
  }

  static func store(_ file: IntentFile) throws -> URL {
    let directory = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let name = file.filename.isEmpty ? "File" : (file.filename as NSString).lastPathComponent
    let destination = directory.appendingPathComponent(name)
    if let source = file.fileURL {
      let accessing = source.startAccessingSecurityScopedResource()
      defer { if accessing { source.stopAccessingSecurityScopedResource() } }
      do { try FileManager.default.copyItem(at: source, to: destination); return destination }
      catch { /* Fall back to the file's data below. */ }
    }
    try file.data.write(to: destination, options: .atomic)
    return destination
  }

  static func remove(_ url: URL) {
    guard url.path.hasPrefix(folder.path) else { return }
    try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
  }
}

struct FloatVideoWithCodIntent: AppIntent {
  static var title: LocalizedStringResource = "Float Video With Cod"
  static var description = IntentDescription(
    "Floats a video file over other apps. Speed, sections and cropping are in Cod's video screen.",
    categoryName: "Floating")
  static var openAppWhenRun: Bool = true
  @available(iOS 26.0, *)
  static var supportedModes: IntentModes { .foreground(.immediate) }

  @Parameter(title: "Video", supportedTypeIdentifiers: ["public.movie"],
             inputConnectionBehavior: .connectToPreviousIntentResult)
  var video: IntentFile
  static var parameterSummary: some ParameterSummary { Summary("Float \(\.$video) with Cod") }

  @MainActor func perform() async throws -> some IntentResult {
    let url = try IntentFileCopy.store(video)
    IntentInbox.shared.deliverReference(.file(url, autoFloat: true))
    return .result()
  }
}

struct OpenDocumentWithCodIntent: AppIntent {
  static var title: LocalizedStringResource = "Open Document With Cod"
  static var description = IntentDescription(
    "Opens a PDF, Word, PowerPoint, Excel, iWork, text or Markdown file in Cod, ready to float a page, flip pages, auto-scroll or read as a script.",
    categoryName: "Floating")
  static var openAppWhenRun: Bool = true
  @available(iOS 26.0, *)
  static var supportedModes: IntentModes { .foreground(.immediate) }

  @Parameter(title: "Document",
             supportedTypeIdentifiers: ["com.adobe.pdf", "public.plain-text", "public.rtf",
                                        "net.daringfireball.markdown", "org.openxmlformats.wordprocessingml.document",
                                        "com.microsoft.word.doc", "org.openxmlformats.presentationml.presentation",
                                        "com.microsoft.powerpoint.ppt", "org.openxmlformats.spreadsheetml.sheet",
                                        "com.microsoft.excel.xls", "com.apple.iwork.pages.sffpages",
                                        "com.apple.iwork.keynote.sffkey", "com.apple.iwork.numbers.sffnumbers"],
             inputConnectionBehavior: .connectToPreviousIntentResult)
  var document: IntentFile
  static var parameterSummary: some ParameterSummary { Summary("Open \(\.$document) with Cod") }

  @MainActor func perform() async throws -> some IntentResult {
    let url = try IntentFileCopy.store(document)
    IntentInbox.shared.deliverReference(.file(url, autoFloat: false))
    return .result()
  }
}
