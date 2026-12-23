import Foundation

/// How each tool was last set up, so its Float tab tile can show and float
/// exactly that, and its editor opens the same way.
@MainActor
enum ToolSetup {
  static func current(
    _ kind: FloatingToolKind, recents: RecentFloats? = nil, defaults: UserDefaults = .standard, now: Date = Date()
  ) -> FloatingToolConfiguration {
    let last = (recents ?? .shared).items.first { $0.configuration.kind == kind }?.configuration
    var setup = last ?? FloatingToolConfiguration(kind: kind)
    if kind == .event, let date = setup.storedEventDate, date <= now {
      // The last event is over.
      setup.storedEventDate = nil
      setup.storedEventTitle = nil
    }
    setup.fixEventDate(now: now)
    if !FloatingTimerAlarms.isAvailable { setup.alarmWhenFinished = false }

    // The editor keeps these as they are changed, floated or not.
    func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: "cod.tools.\(key)") as? Bool ?? fallback }
    func double(_ key: String, _ fallback: Double) -> Double { defaults.object(forKey: "cod.tools.\(key)") as? Double ?? fallback }
    switch kind {
    case .countdown:
      let saved = defaults.object(forKey: "cod.tools.timerDuration") as? Int ?? 300
      setup.duration = Double(TimerDuration(saved).totalSeconds)
      setup.keepTimerRunningOnClose = bool("keepTimerRunningOnClose", true)
    case .stopwatch:
      setup.showsHundredths = bool("stopwatchHundredths", false)
    case .clock:
      setup.showsClockLocation = bool("clockLocation", true)
      setup.showsClockTimeZone = bool("clockZoneLabel", true)
      setup.showsClockDate = bool("clockDate", true)
      setup.clockLocationSize = double("clockLocationSize", FloatingToolConfiguration.defaultClockLocationSize)
      setup.clockTimeSize = double("clockTimeSize", FloatingToolConfiguration.defaultClockTimeSize)
      setup.clockDateSize = double("clockDateSize", FloatingToolConfiguration.defaultClockDateSize)
    default: break
    }
    return setup
  }

  /// False when the tool needs an answer first: which event, a time that isn't
  /// zero, or location access.
  static func isReadyToFloat(
    _ setup: FloatingToolConfiguration, recents: RecentFloats? = nil, canReadSpeed: Bool, now: Date = Date()
  ) -> Bool {
    guard (try? setup.validate()) != nil else { return false }
    switch setup.kind {
    case .countdown: return setup.duration > 0
    case .event:
      return setup.eventDate > now
        && (recents ?? .shared).items.contains { $0.configuration.kind == .event && $0.configuration.eventDate == setup.eventDate }
    case .speedometer: return canReadSpeed
    default: return true
    }
  }

  /// What the Text editor opens with: the unfinished draft, still or scrolling.
  static func textDraft(defaults: UserDefaults = .standard) -> TextReferenceDraft {
    var draft = TextReferenceDraft(
      text: defaults.string(forKey: "cod.tools.referenceDraft") ?? "",
      teleprompter: defaults.bool(forKey: "cod.tools.referencePrompter"))
    draft.configuration.prompterCountdownEnabled = defaults.object(forKey: "cod.tools.prompterCountdown") as? Bool ?? true
    draft.configuration.prompterCountdownSeconds = defaults.object(forKey: "cod.tools.prompterDelay") as? Int ?? 3
    return draft
  }
}
