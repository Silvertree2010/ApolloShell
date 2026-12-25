import AppKit
import ApolloShellCore
import Intents

@MainActor
@Observable
final class ProfileController {
    static private(set) var shared: ProfileController?

    private let store: ShellSettingsStore
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var obs: Task<Void, Never>?
    private(set) var focusState = INFocusStatusAuthorizationStatus.notDetermined

    init(store: ShellSettingsStore) {
        self.store = store
        ProfileController.shared = self
        ShellScreens.onChange { [weak self] in self?.check() }
        obs = Task { [weak self, store] in
            for await _ in Observations({ store.settings.profiles.list.map { "\($0.trigger)\($0.display ?? "")" } }).distinct() {
                self?.rearm()
            }
        }
    }

    var displays: [ScreenInfo] { ShellScreens.current().map(\.info) }

    private var focusOn: Bool {
        guard focusState == .authorized else { return false }
        return INFocusStatusCenter.default.focusStatus.isFocused ?? false
    }

    func requestFocus() {
        INFocusStatusCenter.default.requestAuthorization { [weak self] st in
            Task { @MainActor in
                self?.focusState = st
                self?.rearm()
            }
        }
    }

    private func rearm() {
        if store.settings.profiles.usesFocus { focusState = INFocusStatusCenter.default.authorizationStatus }
        let poll = store.settings.profiles.usesFocus && focusState == .authorized
        if poll, timer == nil {
            timer = .repeating(every: 5, tolerance: 2, owner: self) { $0.check() }
        } else if !poll {
            timer?.invalidate()
            timer = nil
        }
        check()
    }

    func check() {
        let p = store.settings.profiles
        guard p.list.contains(where: { $0.trigger != .manual }) || p.restore != nil else { return }
        var s = store.settings
        ProfileRules.step(&s, focus: focusOn, displays: Set(displays.map(\.key)))
        if s != store.settings { store.settings = s }
    }
}
