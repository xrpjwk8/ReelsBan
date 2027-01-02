import SwiftUI
import UIKit
import PhotosUI

enum AppTheme: String {
    case system, light, dark
    @MainActor private static var pending: Task<Void, Never>?

    /// Overrides the window so sheets and full-screen covers follow too.
    @MainActor func apply(animated: Bool = false) {
        let style: UIUserInterfaceStyle = self == .light ? .light : self == .dark ? .dark : .unspecified
        let animated = animated && !UIAccessibility.isReduceMotionEnabled
        let change: @MainActor () -> Void = {
            for scene in UIApplication.shared.connectedScenes {
                (scene as? UIWindowScene)?.windows.forEach { window in
                    guard window.overrideUserInterfaceStyle != style else { return }
                    guard animated else { window.overrideUserInterfaceStyle = style; return }
                    UIView.transition(with: window, duration: 0.3, options: [.transitionCrossDissolve, .allowAnimatedContent, .allowUserInteraction]) {
                        window.overrideUserInterfaceStyle = style
                    }
                }
            }
        }
        Self.pending?.cancel()
        guard animated else { return change() }
        // The cross dissolve ghosts anything that is moving, so wait until the toggle's knob
        // rests mid-eclipse.
        Self.pending = Task {
            try? await Task.sleep(for: .seconds(ThemeToggle.duration * 0.4))
            if !Task.isCancelled { change() }
        }
    }
}

private let privacyPolicyURL = URL(string: "https://github.com/xrpjwk8/ReelsBan/blob/codex/initial-release/PRIVACY.md")!

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @Binding var language: AppLanguage
    @Binding var theme: AppTheme
    @Environment(\.colorScheme) private var colorScheme
    @State private var name = SharedState.displayName
    @State private var site = SharedState.jobURL
    @State private var image = SharedState.shieldImage

    var body: some View {
        NavigationStack {
            Form {
                Section(L("차단 화면", "Limit screen")) {
                    NavigationLink { NameSettingView(model: model) } label: {
                        LabeledContent(L("나를 부를 이름", "Your name"), value: name.isEmpty ? L("없음", "None") : name)
                    }
                    NavigationLink { ImageSettingView() } label: {
                        LabeledContent(L("이미지", "Image")) {
                            if let image {
                                Image(uiImage: image).resizable().scaledToFit().frame(width: 30, height: 30)
                            } else {
                                Text(L("기본", "Default"))
                            }
                        }
                    }
                    NavigationLink { SiteSettingView() } label: {
                        LabeledContent(L("한도 후 사이트", "Website"), value: site?.host ?? L("없음", "None"))
                    }
                }
                Section(L("화면", "Display")) {
                    Toggle(L("시스템 설정 따르기", "Use system appearance"), isOn: followsSystem).tint(.green)
                    ThemeToggle(isDark: isDark, lightLabel: L("라이트", "Light"), darkLabel: L("다크", "Dark"))
                        .disabled(theme == .system)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                    Picker("언어 / Language", selection: $language) {
                        ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section(L("권한", "Permission")) {
                    LabeledContent("Screen Time", value: model.authorized ? L("허용됨", "Allowed") : L("허용 필요", "Required"))
                    if !model.authorized {
                        Button(L("Screen Time 접근 허용", "Allow Screen Time access")) { Task { await model.authorize(openPicker: false) } }
                            .disabled(model.busy)
                    }
                    Button(L("권한 상태 다시 확인", "Check access again")) { model.refresh() }
                    if let notice = model.notice { Text(notice).font(.footnote) }
                }
                Section {
                    Link(L("개인정보처리방침", "Privacy Policy"), destination: privacyPolicyURL)
                }
            }
            .navigationTitle(L("설정", "Settings"))
            // Values may have changed in a sub-screen or in the first-run guide.
            .onAppear {
                name = SharedState.displayName
                site = SharedState.jobURL
                image = SharedState.shieldImage
            }
        }
    }

    private var followsSystem: Binding<Bool> {
        // Turning it off keeps the look that is on screen.
        Binding(get: { theme == .system }, set: { theme = $0 ? .system : colorScheme == .dark ? .dark : .light })
    }

    private var isDark: Binding<Bool> {
        Binding(
            get: { theme == .system ? colorScheme == .dark : theme == .dark },
            // A disabled toggle still settles after following the system; that must not pin the theme.
            set: { dark in if theme != .system { theme = dark ? .dark : .light } }
        )
    }
}

/// Shared frame of a setting sub-screen: edits stay local until Save.
private struct SettingForm<Content: View>: View {
    let title: String
    let changed: Bool
    let save: () -> Bool
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form { content }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("저장", "Save")) { if save() { dismiss() } }.disabled(!changed)
                }
            }
    }
}

private struct NameSettingView: View {
    @ObservedObject var model: AppModel
    @State private var draft = SharedState.displayName
    @State private var error: String?

    var body: some View {
        SettingForm(title: L("나를 부를 이름", "Your name"), changed: SharedState.normalizedName(draft) != SharedState.displayName, save: save) {
            Section {
                TextField(L("이름 또는 별명 (선택)", "Name or nickname (optional)"), text: $draft)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onChange(of: draft) { _, value in
                        if value.count > 20 { draft = String(value.prefix(20)) }
                    }
            } footer: {
                Text(error ?? L("최대 20자. 차단 화면에 표시돼요. 비워서 저장하면 기본 문구를 써요.", "Up to 20 characters. Shown on the limit screen. Save it blank to use the default message."))
            }
        }
    }

    private func save() -> Bool {
        guard SharedState.saveDisplayName(draft) else {
            error = L("이름을 저장하지 못했어요. 앱을 다시 실행한 뒤 시도해주세요.", "Couldn't save your name. Restart the app and try again.")
            return false
        }
        // The home screen's save also writes this value, so keep it current.
        model.displayName = SharedState.displayName
        return true
    }
}

private struct ImageSettingView: View {
    @State private var draft = SharedState.shieldImageData
    @State private var photo: PhotosPickerItem?
    @State private var error: String?

    var body: some View {
        SettingForm(title: L("차단 화면 이미지", "Limit screen image"), changed: draft != SharedState.shieldImageData, save: save) {
            Section {
                preview
                PhotosPicker(selection: $photo, matching: .images) {
                    Text(draft == nil ? L("사진 고르기", "Choose a photo") : L("다른 사진 고르기", "Choose another photo"))
                }
                if draft != nil {
                    Button(L("기본 이미지 사용", "Use default image"), role: .destructive) { draft = nil }
                }
            } footer: {
                Text(error ?? L("가운데를 정사각형으로 잘라 써요. 사진은 이 iPhone에만 저장돼요.", "The centre is cropped to a square. The photo stays on this iPhone."))
            }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await use(item) }
        }
    }

    /// An approximation: iOS draws the real limit screen.
    private var preview: some View {
        VStack(spacing: 10) {
            Group {
                if let draft, let image = UIImage(data: draft) {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Image(systemName: "hourglass").resizable().scaledToFit().padding(14)
                }
            }
            .frame(width: 88, height: 88)
            Text(SharedState.limitTitle(for: SharedState.displayName)).font(.headline).multilineTextAlignment(.center)
            Text(L("미리보기 · 실제 화면과 조금 다를 수 있어요", "Preview · the real screen may differ"))
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func use(_ item: PhotosPickerItem) async {
        defer { photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let png = SharedState.makeShieldImage(data) else {
            error = L("사진을 불러오지 못했어요. 다른 사진으로 다시 시도해주세요.", "Couldn't load the photo. Try another one.")
            return
        }
        draft = png
        error = nil
    }

    private func save() -> Bool {
        let saved = draft.map(SharedState.saveShieldImage) ?? SharedState.removeShieldImage()
        if !saved { error = L("이미지를 저장하지 못했어요. 앱을 다시 실행한 뒤 시도해주세요.", "Couldn't save the image. Restart the app and try again.") }
        return saved
    }
}

private struct SiteSettingView: View {
    @State private var draft = SharedState.jobURL?.absoluteString ?? ""
    @State private var error: String?

    private var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        SettingForm(title: L("한도 후 사이트", "Website"), changed: trimmed != (SharedState.jobURL?.absoluteString ?? ""), save: save) {
            Section {
                TextField("https://example.com", text: $draft)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(.URL)
                    .accessibilityLabel(L("한도 도달 후 열 사이트 주소", "Website address to open after reaching a limit"))
                if !draft.isEmpty {
                    Button(L("주소 지우기", "Clear address"), role: .destructive) { draft = "" }
                }
            } footer: {
                Text(error ?? L("저장하면 차단 화면에 사이트 열기 버튼이 생겨요. 비워서 저장하면 버튼이 없어져요.", "Save an address to add an open button to the limit screen. Save it blank to remove the button."))
            }
        }
    }

    private func save() -> Bool {
        guard trimmed.isEmpty || DailyPolicy.destinationURL(trimmed) != nil else {
            error = L("올바른 웹사이트 주소를 입력해주세요. 예: https://example.com", "Enter a valid website address, such as https://example.com.")
            return false
        }
        guard SharedState.saveDestination(trimmed) else {
            error = L("주소를 저장하지 못했어요. 앱을 다시 실행한 뒤 시도해주세요.", "Couldn't save the address. Restart the app and try again.")
            return false
        }
        return true
    }
}
