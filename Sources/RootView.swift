import SwiftUI

struct RootView: View {
    private let appURL = URL(string: "https://jarvis.rohanhandore.com/app/")!
    @State private var talking = false
    @AppStorage("autoListen") private var autoListen = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color(red: 0.043, green: 0.043, blue: 0.051)
                .ignoresSafeArea()
            WebView(url: appURL)
                .ignoresSafeArea()

            Button { talking = true } label: {
                Image(systemName: "eyeglasses")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color(red: 0.37, green: 0.92, blue: 0.83))
                    .frame(width: 46, height: 46)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(
                        Color(red: 0.37, green: 0.92, blue: 0.83).opacity(0.35), lineWidth: 1))
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
            }
            .padding(.trailing, 16)
            .padding(.bottom, 22)
        }
        .fullScreenCover(isPresented: $talking) { FridayView() }
        .onAppear {
            if autoListen {
                autoListen = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { talking = true }
            }
        }
    }
}
