import SwiftData
import SwiftUI

@main
struct RoundLogApp: App {
    let container: ModelContainer
    @State private var auth = AuthStore()
    @State private var router = Router()

    init() {
        Typeface.registerBundledFonts()
        Typeface.styleNavigationBars()
        GlassSegmented<Int>.styleAppearance()
        Haptics.prepare()
        do {
            container = try ModelContainer(for: Course.self, Round.self)
        } catch {
            fatalError("Could not open the data store: \(error)")
        }
        Sync.shared.attach(container.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(auth)
                .environment(router)
                .preferredColorScheme(.light)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .modelContainer(container)
    }
}

enum Route: Hashable {
    case setup(Course)
    case newCourse
    case editCourse(Course)
    case detail(Round)
    case manageCourses
    case trend(TrendWidget)
}

enum AppTab: Hashable, CaseIterable {
    case home, history, trends, settings
}

enum MainSheet: Identifiable {
    case historyFilter, trendsFilter
    var id: Self { self }
}

@Observable
final class Router {
    var home: [Route] = []
    var history: [Route] = []
    var trends: [Route] = []
    var settings: [Route] = []
    var tab: AppTab = .home
    var lastRecordsTab: AppTab = .history
    var sheet: MainSheet?
    var historyFilter = HistoryFilter()
    var trendsFilter = TrendsFilter()
    var trendsZoom: Namespace.ID?
    var historyZoom: Namespace.ID?
    var homeZoom: Namespace.ID?

    var path: [Route] {
        get {
            switch tab {
            case .home: home
            case .history: history
            case .trends: trends
            case .settings: settings
            }
        }
        set {
            switch tab {
            case .home: home = newValue
            case .history: history = newValue
            case .trends: trends = newValue
            case .settings: settings = newValue
            }
        }
    }

    func push(_ r: Route) { path.append(r) }
}

struct HistoryFilter: Equatable {
    var course: PersistentIdentifier?
    var mode: Mode?
    var isActive: Bool { course != nil || mode != nil }
}

struct TrendsFilter: Equatable {
    var count = 20
    var course: PersistentIdentifier?
    var isActive: Bool { course != nil || count != 20 }
}

struct RootView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.scenePhase) private var phase
    @State private var loading = true
    @State private var newPassword: NewPasswordRequest?
    @State private var linkMessage: String?

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            if loading {
                LoadingView { withAnimation(.easeOut(duration: 0.3)) { loading = false } }
                    .transition(.opacity)
            } else if auth.user == nil {
                AuthView().transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                MainView().transition(.opacity.combined(with: .scale(scale: 1.02)))
            }
        }
        .animation(.easeOut(duration: 0.32), value: auth.user)
        .onOpenURL { url in Task { await open(url) } }
        .task(id: auth.user?.id) { if let id = auth.user?.id { Sync.shared.start(userID: id) } }
        .onChange(of: phase) { _, p in if p == .active { Sync.shared.request() } }
        .bottomSheet(item: $newPassword) { _ in NewPasswordSheet() }
        .alert(linkMessage ?? "", isPresented: Binding(get: { linkMessage != nil }, set: { if !$0 { linkMessage = nil } })) {}
    }

    private func open(_ url: URL) async {
        guard url.scheme == AuthLink.confirm.scheme else { return }
        let recovery = url.host == AuthLink.recovery.host
        if let error = AuthLink.error(in: url) {
            linkMessage = error
            return
        }
        do {
            auth.set(try await auth.service.session(from: url))
            if recovery { newPassword = NewPasswordRequest() }
        } catch {
            linkMessage = recovery ? "Open the reset link on the phone you asked for it on, or ask for a new one."
                                   : "Your email is confirmed. Sign in to continue."
        }
    }
}
