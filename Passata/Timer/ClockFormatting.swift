import Foundation

extension Int {
    var asClockString: String {
        let seconds = Swift.max(0, self)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    var asDurationSettingLabel: String {
        let seconds = Swift.max(0, self)
        guard seconds % 60 == 0 else { return seconds.asClockString }

        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .short
        formatter.maximumUnitCount = 2
        return formatter.string(from: TimeInterval(seconds)) ?? seconds.asClockString
    }

    var asDurationStepperLabel: String {
        let seconds = Swift.max(0, self)
        guard seconds >= 60, seconds % 60 == 0 else { return seconds.asClockString }

        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute]
        formatter.unitsStyle = .short
        formatter.maximumUnitCount = 1
        return formatter.string(from: TimeInterval(seconds)) ?? seconds.asClockString
    }

    var asDurationInputString: String {
        let seconds = Swift.max(0, self)
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        guard remainingSeconds != 0 else { return String(minutes) }
        return "\(minutes):\(String(format: "%02d", remainingSeconds))"
    }

    func asSessionCountLabel() -> String {
        let template = self == 1
            ? String(localized: "{count} session")
            : String(localized: "{count} sessions")
        return template.replacingOccurrences(of: "{count}", with: String(self))
    }
}
