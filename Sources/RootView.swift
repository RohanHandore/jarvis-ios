import SwiftUI

struct RootView: View {
    private let appURL = URL(string: "https://jarvis.rohanhandore.com/app/")!

    var body: some View {
        ZStack {
            Color(red: 0.043, green: 0.043, blue: 0.051)
                .ignoresSafeArea()
            WebView(url: appURL)
                .ignoresSafeArea()
        }
        .statusBarHidden(false)
    }
}
