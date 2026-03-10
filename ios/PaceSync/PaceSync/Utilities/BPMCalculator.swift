import Foundation

/// Calculates recommended BPM based on running pace
/// Uses the correlation chart:
/// - 05:00 min/mile = 200 bpm
/// - 05:30 min/mile = 195 bpm
/// - 06:00 min/mile = 190 bpm
/// - 06:30 min/mile = 185 bpm
/// - 07:00 min/mile = 180 bpm
/// - 07:30 min/mile = 175 bpm
/// - 08:00 min/mile = 170 bpm
/// - 08:30 min/mile = 165 bpm
/// - 09:00 min/mile = 160 bpm
/// - 09:30 min/mile = 155 bpm
/// - 10:00 min/mile = 150 bpm
/// - 10:30 min/mile = 145 bpm
/// - 11:00 min/mile = 140 bpm
/// - 11:30 min/mile = 135 bpm
/// - 12:00 min/mile = 130 bpm
enum BPMCalculator {
    
    struct BPMRange: Equatable {
        let min: Int
        let max: Int
        
        var formatted: String {
            if min == max {
                return "\(min) BPM"
            }
            return "\(min)-\(max) BPM"
        }
        
        var midpoint: Int {
            (min + max) / 2
        }
    }
    
    // Data points from the correlation chart
    // (pace in seconds, BPM)
    private static let dataPoints: [(paceSeconds: Int, bpm: Int)] = [
        (5 * 60, 200),           // 5:00 min/mile
        (5 * 60 + 30, 195),      // 5:30 min/mile
        (6 * 60, 190),           // 6:00 min/mile
        (6 * 60 + 30, 185),      // 6:30 min/mile
        (7 * 60, 180),           // 7:00 min/mile
        (7 * 60 + 30, 175),      // 7:30 min/mile
        (8 * 60, 170),           // 8:00 min/mile
        (8 * 60 + 30, 165),      // 8:30 min/mile
        (9 * 60, 160),           // 9:00 min/mile
        (9 * 60 + 30, 155),      // 9:30 min/mile
        (10 * 60, 150),          // 10:00 min/mile
        (10 * 60 + 30, 145),     // 10:30 min/mile
        (11 * 60, 140),          // 11:00 min/mile
        (11 * 60 + 30, 135),     // 11:30 min/mile
        (12 * 60, 130)           // 12:00 min/mile
    ]
    
    /// Calculate BPM range for a given pace
    /// - Parameter pace: The running pace
    /// - Returns: Recommended BPM range (±2 from calculated value)
    static func calculateBPMRange(for pace: Pace) -> BPMRange {
        let paceSeconds = pace.totalSeconds
        let bpm = calculateExactBPM(forPaceSeconds: paceSeconds)
        
        // Return a small range around the calculated BPM
        return BPMRange(min: bpm - 2, max: bpm + 2)
    }
    
    /// Calculate exact BPM for a given pace in seconds
    private static func calculateExactBPM(forPaceSeconds paceSeconds: Int) -> Int {
        // Handle edge cases - extrapolate beyond chart
        if paceSeconds <= dataPoints.first!.paceSeconds {
            // Faster than 5:00 - extrapolate up
            let extraSeconds = dataPoints.first!.paceSeconds - paceSeconds
            let extraBPM = extraSeconds / 6  // ~10 BPM per minute faster
            return min(220, dataPoints.first!.bpm + extraBPM)
        }
        
        if paceSeconds >= dataPoints.last!.paceSeconds {
            // Slower than 12:00 - extrapolate down
            let extraSeconds = paceSeconds - dataPoints.last!.paceSeconds
            let extraBPM = extraSeconds / 6  // ~10 BPM per minute slower
            return max(100, dataPoints.last!.bpm - extraBPM)
        }
        
        // Find the two data points to interpolate between
        for i in 0..<(dataPoints.count - 1) {
            let lower = dataPoints[i]
            let upper = dataPoints[i + 1]
            
            if paceSeconds >= lower.paceSeconds && paceSeconds <= upper.paceSeconds {
                // Linear interpolation
                let ratio = Double(paceSeconds - lower.paceSeconds) / Double(upper.paceSeconds - lower.paceSeconds)
                let bpm = Double(lower.bpm) + ratio * Double(upper.bpm - lower.bpm)
                return Int(round(bpm))
            }
        }
        
        // Fallback (shouldn't reach here)
        return 160
    }
    
    /// Get a description of the BPM recommendation
    static func getRecommendationDescription(for pace: Pace) -> String {
        let paceSeconds = pace.totalSeconds
        
        if paceSeconds < 6 * 60 {
            return "Sprint pace - maximum energy tracks!"
        } else if paceSeconds < 7 * 60 {
            return "Very fast pace - high-energy beats."
        } else if paceSeconds < 8 * 60 {
            return "Race pace - energetic, driving beats."
        } else if paceSeconds < 9 * 60 {
            return "Tempo run - strong, motivating rhythm."
        } else if paceSeconds < 10 * 60 {
            return "Comfortable pace - moderate tempo works well."
        } else if paceSeconds < 11 * 60 {
            return "Easy pace - steady, relaxed beats."
        } else if paceSeconds < 12 * 60 {
            return "Recovery pace - chill, consistent rhythm."
        } else {
            return "Walking/jogging pace - relaxed music."
        }
    }
    
    /// Suggest search terms based on BPM range
    static func suggestSearchTerms(for bpmRange: BPMRange) -> [String] {
        let midBPM = bpmRange.midpoint
        
        if midBPM >= 190 {
            return ["high energy EDM", "fast workout", "sprint music", "drum and bass"]
        } else if midBPM >= 175 {
            return ["high energy workout", "fast running music", "EDM workout", "power running"]
        } else if midBPM >= 160 {
            return ["running playlist", "workout beats", "pop workout", "upbeat running"]
        } else if midBPM >= 150 {
            return ["jogging music", "steady run", "moderate workout", "running motivation"]
        } else if midBPM >= 140 {
            return ["easy run music", "chill workout", "light jog", "relaxed running"]
        } else {
            return ["recovery run", "cool down", "walking pace", "easy listening"]
        }
    }
}
