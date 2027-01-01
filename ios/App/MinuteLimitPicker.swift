import SwiftUI

/// Daily limit control: one-tap presets, plus an hour/minute wheel for any value from 1 to 480.
struct MinuteLimitPicker: View {
    @Binding var minutes: Int
    @State private var editing = false
    private let presets = [15, 30, 60, 120]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { editing = true } label: {
                HStack {
                    Text(L("하루 ", "") + Self.duration(minutes) + L("", " per day"))
                        .font(.title3.bold())
                    Spacer()
                    Text(L("직접 설정", "Custom")).font(.subheadline)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { preset in
                    Button { minutes = preset } label: {
                        Text(Self.duration(preset))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .foregroundStyle(minutes == preset ? Color(.systemBackground) : Color.primary)
                            .background(minutes == preset ? Color.primary : Color.primary.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(minutes == preset ? .isSelected : [])
                }
            }
        }
        .sheet(isPresented: $editing) { MinuteWheel(minutes: $minutes) }
    }

    static func duration(_ total: Int) -> String {
        let hours = total / 60, rest = total % 60
        if hours == 0 { return L("\(rest)분", "\(rest) min") }
        if rest == 0 { return L("\(hours)시간", "\(hours) hr") }
        return L("\(hours)시간 \(rest)분", "\(hours) hr \(rest) min")
    }
}

private struct MinuteWheel: View {
    @Binding var minutes: Int
    @Environment(\.dismiss) private var dismiss
    @State private var hours = 0
    @State private var rest = 30
    private var total: Int { min(480, max(1, hours * 60 + rest)) }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                Picker(L("시간", "Hours"), selection: $hours) {
                    ForEach(0...8, id: \.self) { Text(L("\($0)시간", "\($0) hr")).tag($0) }
                }
                Picker(L("분", "Minutes"), selection: $rest) {
                    ForEach(0...59, id: \.self) { Text(L("\($0)분", "\($0) min")).tag($0) }
                }
            }
            .pickerStyle(.wheel)
            .padding(.horizontal)
            .navigationTitle(L("하루 한도", "Daily limit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("취소", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("완료", "Done")) { minutes = total; dismiss() }
                }
            }
        }
        .presentationDetents([.height(320)])
        .onAppear { hours = minutes / 60; rest = minutes % 60 }
        // 8 hours is the maximum, and 0 minutes is not a limit.
        .onChange(of: hours) { _, value in if value == 8 { rest = 0 } else if value == 0 && rest == 0 { rest = 1 } }
        .onChange(of: rest) { _, value in if hours == 8 { rest = 0 } else if hours == 0 && value == 0 { rest = 1 } }
    }
}
