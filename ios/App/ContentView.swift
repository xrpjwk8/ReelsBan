import SwiftUI
import FamilyControls
import SafariServices
import DeviceActivity

struct ContentView: View {
    @AppStorage("onboardingDone") private var onboardingDone = false
    @AppStorage("appTheme") private var theme = AppTheme.system
    @State private var showingOnboarding = false
    @StateObject private var model = AppModel()
    @StateObject private var router = JobRouter()
    @Environment(\.scenePhase) private var scenePhase
    @State private var usageRefresh = Date()
    @State private var language = AppLanguage.current
    var body: some View {
        TabView {
            HomeView(model: model, language: language, theme: theme, usageRefresh: $usageRefresh)
                .tabItem { Label(L("홈", "Home"), systemImage: "house") }
            SettingsView(model: model, language: $language, theme: $theme)
                .tabItem { Label(L("설정", "Settings"), systemImage: "gearshape") }
        }
        .environment(\.locale, language.locale)
        .tint(.primary)
        .onChange(of: language) { _, value in
            guard AppLanguage.save(value) else {
                language = AppLanguage.current
                model.notice = L("언어를 저장하지 못했어요. 앱을 다시 실행한 뒤 시도해주세요.", "Couldn't save the language. Restart the app and try again.")
                return
            }
            model.notice = nil
            model.nameNotice = nil
            model.saveConfirmation = nil
            usageRefresh = Date()
        }
        .onChange(of: theme) { _, value in value.apply(animated: true) }
        .alert(L("저장 완료", "Saved"), isPresented: Binding(
            get: { model.saveConfirmation != nil },
            set: { if !$0 { model.saveConfirmation = nil } }
        )) {
            Button(L("확인", "OK"), role: .cancel) { model.saveConfirmation = nil }
        } message: {
            Text(model.saveConfirmation ?? "")
        }
        .sheet(isPresented: $model.showingAppPicker) {
            AppSelectionView(selection: model.selection) { model.choose($0) }
        }
        .sheet(item: $router.site) { SitePage(url: $0.url) }
        .fullScreenCover(isPresented: $showingOnboarding, onDismiss: { onboardingDone = true; router.consumeRequest() }) {
            OnboardingView(model: model, language: $language)
        }
        .onAppear {
            theme.apply()
            // Existing installs with saved limits never see the first-run guide.
            if model.savedAppCount > 0 { onboardingDone = true }
            showingOnboarding = !onboardingDone
            router.consumeRequest()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            usageRefresh = Date()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { theme.apply(); model.refresh(); router.consumeRequest(); usageRefresh = Date() }
        }
    }
}

private struct HomeView: View {
    @ObservedObject var model: AppModel
    let language: AppLanguage
    let theme: AppTheme
    @Binding var usageRefresh: Date

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("reelsban").font(.system(size: 34, weight: .black, design: .rounded))
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.blocked ? L("오늘의 한도에 도달했어요", "You've reached today's limit") : L("내 하루의 사용 시간", "My daily screen time")).font(.title2.bold())
                    Text(model.monitoringActive ? L("앱 \(model.savedAppCount)개에 시간 제한이 적용 중이에요.", "Limits are active for \(model.savedAppCount) apps.") : L("앱을 선택하고 저장하면 제한이 시작돼요.", "Select apps and save to start limiting usage."))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if !model.authorized {
                    Button { Task { await model.authorize() } } label: {
                        HStack {
                            if model.busy { ProgressView().tint(.gray) }
                            Text(model.busy ? L("권한 승인 확인 중…", "Checking authorization…") : L("Screen Time 접근 허용", "Allow Screen Time access"))
                        }
                    }.buttonStyle(PrimaryStyle()).disabled(model.busy)
                }
                VStack(alignment: .leading, spacing: 20) {
                    Toggle(L("하루 사용 시간 제한", "Daily time limits"), isOn: $model.enabled).tint(.green)
                    Button { model.showingAppPicker = true } label: {
                        HStack { Text(L("제한할 앱 선택", "Choose apps to limit")); Spacer(); Text(L("\(model.selection.applicationTokens.count)개", "\(model.selection.applicationTokens.count) apps")); Image(systemName: "chevron.right") }
                    }.disabled(!model.authorized)
                    ForEach($model.limits) { $limit in
                        Divider()
                        VStack(alignment: .leading, spacing: 8) {
                            Label(limit.token).labelStyle(.titleAndIcon)
                            if model.authorized {
                                DeviceActivityReport(.init("reelsban.today.app." + language.rawValue + "." + theme.rawValue), filter: DeviceActivityFilter(
                                    segment: .daily(during: Calendar.current.dateInterval(of: .day, for: usageRefresh)!),
                                    devices: .init([.iPhone]), applications: [limit.token]
                                ))
                                .id(limit.id + language.rawValue + theme.rawValue + usageRefresh.description)
                                .frame(height: 66)
                            }
                            MinuteLimitPicker(minutes: $limit.minutes).id(language)
                        }
                    }
                    if model.authorized && !model.limits.isEmpty {
                        Divider()
                        Button { usageRefresh = Date() } label: {
                            Label(L("오늘 사용 시간 새로고침", "Refresh today's usage"), systemImage: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                        }.buttonStyle(.plain)
                        Text(L("Screen Time 집계는 반영이 늦을 수 있어요.", "Screen Time updates may be delayed."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(20).background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
                Button(L("오늘의 약속 저장", "Save daily limits")) { model.save() }.buttonStyle(PrimaryStyle())
                if let notice = model.notice {
                    Text(notice).font(.footnote).accessibilityAddTraits(.updatesFrequently)
                }
            }.padding(24)
        }.background(Color(.systemBackground))
    }
}

struct AppSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    @State var selection: FamilyActivitySelection
    let onConfirm: (FamilyActivitySelection) -> Void
    private var valid: Bool {
        !selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty && selection.webDomainTokens.isEmpty
    }
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("제한할 앱을 여러 개 선택할 수 있어요. 카테고리를 펼쳐 개별 앱을 선택해주세요. 각 앱의 한도는 다음 화면에서 정해요.", "You can select multiple apps. Expand a category to choose individual apps. Set each app's limit on the next screen."))
                    .font(.subheadline).padding(.horizontal)
                FamilyActivityPicker(selection: $selection)
                Text(valid ? L("앱 \(selection.applicationTokens.count)개를 선택했어요. 완료 후 앱별 한도를 저장해주세요.", "\(selection.applicationTokens.count) apps selected. Tap Done, then save your limits.") : L("카테고리·웹사이트를 제외하고 앱을 하나 이상 선택해주세요.", "Select at least one app, without categories or websites."))
                    .font(.footnote).foregroundStyle(.secondary).padding()
            }
            .navigationTitle(L("제한할 앱 선택", "Choose apps to limit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("취소", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("완료", "Done")) { onConfirm(selection); dismiss() }.disabled(!valid)
                }
            }
        }
    }
}

struct PrimaryStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).frame(maxWidth: .infinity).padding(.vertical, 17)
            .foregroundStyle(scheme == .dark ? Color.black : .white)
            .background(scheme == .dark ? Color.white : .black, in: RoundedRectangle(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
private struct SitePage: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            SafariPage(url: url)
                .navigationTitle(L("설정한 사이트", "Saved website"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("닫기", "Close")) { dismiss() } } }
        }
    }
}
private struct SafariPage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
