import SwiftUI

enum RunType: String, CaseIterable, Identifiable {
    case easy = "Easy"
    case steady = "Steady"
    case workout = "Workout"
    case custom = "Custom Pace"
    
    var id: String { rawValue }
    
    var emoji: String {
        switch self {
        case .easy: return "🟢"
        case .steady: return "🟡"
        case .workout: return "🔴"
        case .custom: return "🎯"
        }
    }
    
    var color: Color {
        switch self {
        case .easy: return .green
        case .steady: return .yellow
        case .workout: return .red
        case .custom: return .gray
        }
    }
    
    var description: String {
        switch self {
        case .easy: return "Relaxed, conversational pace"
        case .steady: return "Comfortable, moderate effort"
        case .workout: return "High intensity, push your limits"
        case .custom: return "Coming Soon"
        }
    }
    
    var isAvailable: Bool {
        self != .custom
    }
    
    var suggestedPaceRange: String {
        switch self {
        case .easy: return "10:00 - 12:00 min/mi"
        case .steady: return "8:30 - 10:00 min/mi"
        case .workout: return "7:00 - 8:30 min/mi"
        case .custom: return "—"
        }
    }
}

struct Pace: Equatable {
    var minutes: Int
    var seconds: Int
    
    var totalSeconds: Int {
        minutes * 60 + seconds
    }
    
    var formatted: String {
        String(format: "%d:%02d", minutes, seconds)
    }
    
    var formattedWithUnit: String {
        "\(formatted)/mi"
    }
    
    init(minutes: Int, seconds: Int) {
        self.minutes = max(0, minutes)
        self.seconds = max(0, min(59, seconds))
    }
    
    init(fromString string: String) {
        let components = string.split(separator: ":").compactMap { Int($0) }
        if components.count >= 2 {
            self.minutes = components[0]
            self.seconds = components[1]
        } else if components.count == 1 {
            self.minutes = components[0]
            self.seconds = 0
        } else {
            self.minutes = 9
            self.seconds = 0
        }
    }
}
