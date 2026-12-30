import AuthenticationServices
import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Text("🌙").font(.system(size: 56)).frame(width: 128, height: 128).background(K.surface, in: .circle)
                .shadow(color: Color(hex: 0x7DF8AD).opacity(0.5), radius: 40).padding(.bottom, 24).accessibilityHidden(true)
            Text("Assalamu'alaikum!").font(.largeTitle.bold()).foregroundStyle(K.text)
            Text("Kala hadir menemani ibadah harianmu dengan mudah dan tenang")
                .font(.title3).foregroundStyle(K.secondary).multilineTextAlignment(.center)
            Spacer()
            AppleButton()
            Button("Lanjut tanpa akun") { model.onboarded = true }.font(.subheadline.weight(.medium)).foregroundStyle(K.secondary).padding(12)
            Text("Akun dipakai untuk mencadangkan data ibadahmu dan menyamakannya di perangkat lain.")
                .font(.caption).foregroundStyle(K.secondary).multilineTextAlignment(.center)
        }
        .padding(24)
        .background { K.hero.opacity(0.35).ignoresSafeArea() }
        .background(K.surface)
    }
}

struct AppleButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var nonce = ""
    @State private var busy = false
    var body: some View {
        SignInWithAppleButton(.continue) { request in
            nonce = AppModel.newNonce()
            request.requestedScopes = [.fullName, .email]
            request.nonce = AppModel.hashed(nonce)
        } onCompletion: { result in
            busy = true
            Task { await model.signIn(result, nonce: nonce); busy = false }
        }
        .signInWithAppleButtonStyle(scheme == .dark ? .white : .black).id(scheme)
        .frame(height: 54).clipShape(.capsule)
        .opacity(busy ? 0.4 : 1).disabled(busy).overlay { if busy { ProgressView() } }
    }
}
