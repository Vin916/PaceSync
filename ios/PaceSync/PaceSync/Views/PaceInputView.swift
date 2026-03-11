import SwiftUI

struct PaceInputView: View {
    let runType: RunType
    
    @State private var paceMinutes: Int = 9
    @State private var paceSeconds: Int = 0
    @State private var showingPlaylistBuilder = false
    
    private var pace: Pace {
        Pace(minutes: paceMinutes, seconds: paceSeconds)
    }
    
    private var bpmRange: BPMCalculator.BPMRange {
        BPMCalculator.calculateBPMRange(for: pace)
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 32) {
                    runTypeHeader
                    paceInputSection
                    bpmRecommendationSection
                    generatePlaylistButton
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            }
        }
        .navigationTitle("Set Your Pace")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showingPlaylistBuilder) {
            PlaylistBuilderView(
                runType: runType,
                pace: pace,
                bpmRange: bpmRange
            )
        }
    }
    
    private var runTypeHeader: some View {
        HStack(spacing: 16) {
            Text(runType.emoji)
                .font(.system(size: 44))
            
            VStack(alignment: .leading, spacing: 4) {
                Text("\(runType.rawValue) Run")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                
                Text(runType.description)
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
            
            Spacer()
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(runType.color.opacity(0.15))
        )
    }
    
    private var paceInputSection: some View {
        VStack(spacing: 16) {
            Text("Enter Your Target Pace")
                .font(.headline)
                .foregroundColor(.white)
            
            HStack(spacing: 4) {
                VStack(spacing: 4) {
                    Text("min")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    Picker("Minutes", selection: $paceMinutes) {
                        ForEach(5...15, id: \.self) { minute in
                            Text("\(minute)")
                                .foregroundColor(.white)
                                .tag(minute)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 70, height: 120)
                    .clipped()
                    .compositingGroup()
                }
                
                Text(":")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.top, 16)
                
                VStack(spacing: 4) {
                    Text("sec")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    Picker("Seconds", selection: $paceSeconds) {
                        ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { second in
                            Text(String(format: "%02d", second))
                                .foregroundColor(.white)
                                .tag(second)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 70, height: 120)
                    .clipped()
                    .compositingGroup()
                }
                
                Text("/mi")
                    .font(.title3)
                    .foregroundColor(.gray)
                    .padding(.top, 16)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(white: 0.12))
            )
            
            Text("Current: \(pace.formatted) per mile")
                .font(.subheadline)
                .foregroundColor(.green)
        }
    }
    
    private var bpmRecommendationSection: some View {
        VStack(spacing: 16) {
            Text("Recommended BPM")
                .font(.headline)
                .foregroundColor(.white)
            
            VStack(spacing: 12) {
                Text(bpmRange.formatted)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [runType.color, runType.color.opacity(0.7)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .animation(.easeInOut(duration: 0.2), value: bpmRange)
                
                Text("for \(pace.formattedWithUnit) pace")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                
                Text(BPMCalculator.getRecommendationDescription(for: pace))
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(white: 0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(runType.color.opacity(0.3), lineWidth: 1)
                    )
            )
        }
    }
    
    private var generatePlaylistButton: some View {
        Button(action: {
            showingPlaylistBuilder = true
        }) {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars")
                    .font(.title3.bold())
                Text("Generate Playlist")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(runType.color)
            .foregroundColor(.black)
            .cornerRadius(28)
        }
        .padding(.top, 16)
    }
}

#Preview {
    NavigationStack {
        PaceInputView(runType: .easy)
    }
}
