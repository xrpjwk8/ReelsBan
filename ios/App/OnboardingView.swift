import SwiftUI
import FamilyControls
import ManagedSettings

/// First-run guide: allow access, set a name, choose apps, set limits.
struct OnboardingView: View {
    @ObservedObject var model: AppModel
    @Binding var language: AppLanguage
    @Environment(\.dismiss) private var dismiss
    @State private var step = OnboardingView.initialStep
    @State private var showingPicker = false
    #if DEBUG
    @State private var sampleMinutes = [30, 30]
    #endif

    private static var initialStep: Int {
        #if DEBUG
        // Design review only: `-onboardingStep 2` opens a later step.
        let value = UserDefaults.standard.integer(forKey: "onboardingStep")
        if (1...4).contains(value) { return value }
        #endif
        return 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: icon)
                        .font(.system(size: 34, weight: .semibold))
                        .frame(width: 76, height: 76)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(title).font(.system(size: 32, weight: .black, design: .rounded))
                        Text(message).font(.body).foregroundStyle(.secondary)
                    }
                    content
                    if let notice = model.notice { Text(notice).font(.footnote) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 32)
            }
            footer
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .background(Color(.systemBackground))
        .environment(\.locale, language.locale)
        .tint(.primary)
        .onAppear { model.notice = nil }
        .sheet(isPresented: $showingPicker) {
            AppSelectionView(selection: model.selection) { model.choose($0); model.notice = nil }
        }
    }

    private var header: some View {
        VStack(spacing: 16) {
            HStack {
                Text("reelsban").font(.system(size: 20, weight: .black, design: .rounded))
                Spacer()
                Button(L("나중에", "Later")) { model.notice = nil; dismiss() }
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ForEach(1...4, id: \.self) { index in
                    Capsule().fill(index <= step ? Color.primary : Color.primary.opacity(0.12)).frame(height: 5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(L("4단계 중 \(step)단계", "Step \(step) of 4"))
        }
        .padding(.top, 12)
    }

    private var icon: String {
        switch step {
        case 1: return "hourglass"
        case 2: return "person"
        case 3: return "square.grid.2x2"
        default: return "timer"
        }
    }
    private var title: String {
        switch step {
        case 1: return L("그만 넘기고,\n이제 현실로.", "Stop scrolling.\nGet back to life.")
        case 2: return L("뭐라고\n불러드릴까요?", "What should\nwe call you?")
        case 3: return L("어떤 앱이\n시간을 가져가나요?", "Which apps take\nyour time?")
        default: return L("하루에\n얼마나 쓸까요?", "How long\neach day?")
        }
    }
    private var message: String {
        switch step {
        case 1: return L("앱마다 하루 한도를 정하면, 한도에 닿은 앱만 막아 드려요. 먼저 Screen Time 접근을 허용해주세요.", "Set a daily limit for each app. Only apps that reach their limit are blocked. First, allow Screen Time access.")
        case 2: return L("한도에 도달한 화면에서 이 이름으로 불러요. 비워둬도 괜찮아요.", "We'll use this name on the limit screen. You can leave it blank.")
        case 3: return L("제한할 앱을 직접 골라주세요. 고른 앱 정보는 이 iPhone에만 저장돼요.", "Choose the apps you want to limit. Your choice stays on this iPhone.")
        default: return L("앱마다 따로 계산해요. 매일 자정에 다시 시작해요.", "Each app is counted separately and resets at midnight.")
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case 1:
            Picker("언어 / Language", selection: $language) {
                ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        case 2:
            TextField(L("이름 또는 별명 (선택)", "Name or nickname (optional)"), text: $model.displayName)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.done)
                .padding(16)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                .onChange(of: model.displayName) { _, value in
                    if value.count > 20 { model.displayName = String(value.prefix(20)) }
                }
        case 3:
            if !model.limits.isEmpty {
                card {
                    ForEach(model.limits) { limit in
                        Label(limit.token).labelStyle(.titleAndIcon)
                    }
                    Button(L("다시 고르기", "Change selection")) { showingPicker = true }.font(.footnote)
                }
            }
        default:
            card {
                #if DEBUG
                // Design review only: the simulator cannot provide real app tokens.
                if model.limits.isEmpty {
                    ForEach([1, 2], id: \.self) { index in
                        VStack(alignment: .leading, spacing: 8) {
                            Label(L("예시 앱 \(index)", "Sample app \(index)"), systemImage: "app.fill")
                            MinuteLimitPicker(minutes: $sampleMinutes[index - 1])
                        }
                    }
                }
                #endif
                ForEach($model.limits) { $limit in
                    VStack(alignment: .leading, spacing: 8) {
                        Label(limit.token).labelStyle(.titleAndIcon)
                        MinuteLimitPicker(minutes: $limit.minutes)
                    }
                }
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var footer: some View {
        VStack(spacing: 12) {
            Button(action: advance) {
                HStack {
                    if model.busy { ProgressView().tint(.gray) }
                    Text(actionTitle)
                }
            }
            .buttonStyle(PrimaryStyle())
            .disabled(model.busy)
            Button(L("이전", "Back")) { model.notice = nil; step -= 1 }
                .font(.subheadline).foregroundStyle(.secondary)
                .opacity(step > 1 ? 1 : 0).disabled(step == 1)
        }
    }

    private var actionTitle: String {
        switch step {
        case 1: return model.authorized ? L("다음", "Next") : L("Screen Time 접근 허용", "Allow Screen Time access")
        case 2: return L("다음", "Next")
        case 3: return model.limits.isEmpty ? L("앱 고르기", "Choose apps") : L("다음", "Next")
        default: return L("저장하고 시작", "Save and start")
        }
    }

    private func advance() {
        switch step {
        case 1:
            if model.authorized { model.notice = nil; step = 2; return }
            Task {
                await model.authorize(openPicker: false)
                if model.authorized { model.notice = nil; step = 2 }
            }
        case 2:
            model.saveName()
            model.nameNotice = nil
            model.notice = nil
            step = 3
        case 3:
            if model.limits.isEmpty { showingPicker = true } else { model.notice = nil; step = 4 }
        default:
            model.enabled = true
            model.save()
            if model.saveConfirmation != nil {
                model.saveConfirmation = nil
                dismiss()
            }
        }
    }
}
