import Foundation

/// Calculates recommended BPM range based on running pace
/// Uses the following correlation chart:
/// - 7:00 min/mile → ~180–190 BPM
/// - 8:00 min/mile → ~170–175 BPM
/// - 8:30 min/mile → ~164–170 BPM
/// - 9:00 min/mile → ~160 BPM
/// - 10:00 min/mile → ~150 BPM
/// - 11:00 min/mile → ~140–145 BPM
/// - 12:00 min/mile → ~135–140 BPM
enum BPMCalculator {
    
    struct BPMRange: Equatable {
        let min: Int
        let max: Int
        
        var formatted: String {
            if min == max {
                return "\(min) BPM"
            }
            return "\(min)–\(max) BPM"
        }
        
        var midpoint: Int {
            (min + max) / 2
        }
    }
    
    // Data points from the correlation chart
    // (pace in seconds, minBPM, maxBPM)
    private static let dataPoints: [(paceSeconds: Int, minBPM: Int, maxBPM: Int)] = [
        (7 * 60, 180, 190),      // 7:00 min/mile
        (8 * 60, 170, 175),      // 8:00 min/mile
        (8 * 60 + 30, 164, 170), // 8:30 min/mile
        (9 * 60, 158, 162),      // 9:00 min/mile (centered around 160)
        (10 * 60, 148, 152),     // 10:00 min/mile (centered around 150)
        (11 * 60, 140, 145),     // 11:00 min/mile
        (12 * 60, 135, 140)      // 12:00 min/mile
    ]
    
    /// Calculate BPM range for a given pace
    /// - Parameter pace: The running pace
    /// - Returns: Recommended BPM range
    static func calculateBPMRange(for pace: Pace) -> BPMRange {
        let paceSeconds = pace.totalSeconds
        
        // Handle edge cases
        if paceSeconds <= dataPoints.first!.paceSeconds {
            // Faster than 7:00 - extrapolate up
            return BPMRange(min: 185, max: 195)
        }
        
        if paceSeconds >= dataPoints.last!.paceSeconds {
            // Slower than 12:00 - extrapolate down
            return BPMRange(min: 130, max: 138)
        }
        
        // Find the two data points to interpolate between
        for i in 0..<(dataPoints.count - 1) {
            let lower = dataPoints[i]
            let upper = dataPoints[i + 1]
            
            if paceSeconds >= lower.paceSeconds && paceSeconds <= upper.paceSeconds {
                // Linear interpolation
                let ratio = Double(paceSeconds - lower.paceSeconds) / Double(upper.paceSeconds - lower.paceSeconds)
                
                let minBPM = Int(Double(lower.minBPM) + ratio * Double(upper.minBPM - lower.minBPM))
                let maxBPM = Int(Double(lower.maxBPM) + ratio * Double(upper.maxBPM - lower.maxBPM))
                
                return BPMRange(min: minBPM, max: maxBPM)
            }
        }
        
        // Fallback (shouldn't reach here)
        return BPMRange(min: 150, max: 160)
    }
    
    /// Get a description of the BPM recommendation
    static func getRecommendationDescription(for pace: Pace) -> String {
        let range = calculateBPMRange(for: pace)
        let paceSeconds = pace.totalSeconds
        
        if paceSeconds < 7 * 60 {
            return "Very fast pace! Look for high-energy tracks."
        } else if paceSeconds < 8 * 60 {
            return "Race pace - energetic, driving beats recommended."
        } else if paceSeconds < 9 * 60 {
            return "Steady effort - look for motivating rhythm."
        } else if paceSeconds < 10 * 60 {
            return "Comfortable pace - moderate tempo works well."
        } else if paceSeconds < 11 * 60 {
            return "Easy pace - relaxed, steady beats ideal."
        } else {
            return "Recovery pace - chill, consistent rhythm."
        }
    }
    
    /// Suggest search terms based on BPM range
    static func suggestSearchTerms(for bpmRange: BPMRange) -> [String] {
        let midBPM = bpmRange.midpoint
        
        if midBPM >= 175 {
            return ["high energy workout", "fast running music", "EDM workout", "drum and bass"]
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
