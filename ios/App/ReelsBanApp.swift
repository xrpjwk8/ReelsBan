import SwiftUI

@MainActor final class JobRouter: ObservableObject {
    struct Site: Identifiable {
        let url: URL
        var id: URL { url }
    }
    @Published var site: Site?
    func consumeRequest() {
        if SharedState.consumeJobRequest(), let url = SharedState.jobURL { site = Site(url: url) }
    }
}

@main struct ReelsBanApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}
