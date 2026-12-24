import SwiftUI

@main
struct YiQianPlayerApp: App {
    @StateObject private var store = PlayerStore()
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(store)
        }
    }
}
