import SwiftData
import SwiftUI

/// The app's structure: Home (your journeys), Ideas (the ones you've locked in),
/// Settings, and Search at the trailing end, on the iOS 26 tab bar.
struct MainTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(CoachSession.self) private var session
    @Environment(\.theme) private var theme
    @Environment(\.posture) private var posture

    enum TabID: Hashable {
        case home
        case ideas
        case settings
        case search
    }

    @State private var tab: TabID = .home
    @State private var homeSelection: AppRoute?
    @State private var homeColumns: NavigationSplitViewVisibility = .all
    @State private var homePath: [AppRoute] = []
    @State private var ideasPath: [AppRoute] = []
    @State private var searchPath: [AppRoute] = []
    @State private var tabBar = TabBarState()

    /// Home's columns: just the open journey when an iPhone Duo is half open like
    /// a laptop, and the list beside it otherwise.
    private var homeColumnsForPosture: NavigationSplitViewVisibility {
        posture.laptopCreaseY != nil && homeSelection != nil ? .detailOnly : .all
    }

    var body: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house", value: TabID.home) {
                // On a wide screen (an iPhone Duo opened up, an iPad) your journeys
                // stay on the left and the open one is on the right. On a phone-sized
                // screen the split view folds into one stack, as before.
                NavigationSplitView(columnVisibility: $homeColumns) {
                    HomeView(selection: $homeSelection)
                        // A sidebar's usual width, so the conversation gets most of
                        // the screen. Half open like a book, the fold is a real
                        // bend, so the list fills the left page and the conversation
                        // the right one.
                        .navigationSplitViewColumnWidth(posture.bookCreaseX ?? 320)
                } detail: {
                    NavigationStack(path: $homePath) {
                        HomeDetail(selection: $homeSelection, path: $homePath)
                            .navigationDestination(for: AppRoute.self) { IdeaDestination(route: $0, path: $homePath) }
                    }
                    // A conversation reads fine at phone width, so let the two columns
                    // sit side by side on screens narrower than a big iPad.
                    .navigationSplitViewColumnWidth(min: 320, ideal: 480)
                }
                .navigationSplitViewStyle(.balanced)
                .controlTint(theme)
                .onChange(of: homeSelection) { homePath = [] }
                // Half open like a laptop, whatever's open takes the whole width for
                // duck mode, and the list comes back when the phone opens flat. When
                // the phone is turned, the split view sets its own columns as the turn
                // finishes, so this waits for that.
                .onChange(of: homeColumnsForPosture) { _, columns in
                    Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        homeColumns = columns
                    }
                }
            }
            Tab("Ideas", systemImage: "lightbulb", value: TabID.ideas) {
                NavigationStack(path: $ideasPath) {
                    IdeasLibraryView()
                        .navigationDestination(for: AppRoute.self) { IdeaDestination(route: $0, path: $ideasPath) }
                }
                .controlTint(theme)
            }
            Tab("Settings", systemImage: "gearshape", value: TabID.settings) {
                SettingsView()
                    .controlTint(theme)
            }
            Tab(value: TabID.search, role: .search) {
                NavigationStack(path: $searchPath) {
                    SearchView()
                        .navigationDestination(for: AppRoute.self) { IdeaDestination(route: $0, path: $searchPath) }
                }
                .controlTint(theme)
            }
        }
        // The selected tab takes the accent and the others stay the label color,
        // like Health or Music. While the bar is minimized, or runs down the side
        // of an iPhone Duo, it's the label color too. Each tab's content goes back
        // to the control tint.
        .tint(tabBar.isMinimized || posture.hasVerticalBar ? theme.primaryText : theme.accent)
        .environment(tabBar)
        .onChange(of: tab) { tabBar.set(minimized: false) }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        // "Open Settings" from an error in a conversation switches to the Settings tab.
        .onChange(of: session.showSettings) {
            if session.showSettings {
                tab = .settings
                session.showSettings = false
            }
        }
        .task { await runDebugScenario() }
    }

    private func runDebugScenario() async {
        #if DEBUG
        SampleData.applyLaunchRequest(to: context)
        await DebugScenario.runIfRequested(
            session: session,
            context: context,
            select: { idea in
                tab = .home
                homeSelection = idea.map { .idea($0.id) }
            },
            startDraft: {
                tab = .home
                homeSelection = .newIdea
            }
        )
        #endif
    }
}

/// The right-hand side of Home's split view: the selected journey or idea, or a
/// prompt to pick one. On a phone-sized screen it's the screen a row opens.
private struct HomeDetail: View {
    @Environment(\.theme) private var theme
    @Binding var selection: AppRoute?
    @Binding var path: [AppRoute]

    var body: some View {
        if let route = selection {
            IdeaDestination(route: route, path: $path, root: $selection)
        } else {
            ContentUnavailableView {
                Label("No Idea Selected", systemImage: theme.symbols.idea)
            } description: {
                Text("Pick one from the list, or start a new one.")
            } actions: {
                Button(theme.words.newIdea) { selection = .newIdea }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.accent)
            }
            .background(ThemeBackground())
        }
    }
}
