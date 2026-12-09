// AppleSignIn.swift The Sign in with Apple button. The account asks Apple
// for no name and no email: it exists so one person counts once in the
// shared ranking.

import SwiftUI
import AuthenticationServices
import CryptoKit

struct AppleSignInButton: View {
    @Environment(AppState.self) private var app
    @Environment(\.colorScheme) private var scheme
    /// Drawn for each attempt: Apple signs its hash into the token, the
    /// server checks it against this value, so a token cannot be replayed.
    @State private var nonce = ""
    @State private var isWorking = false

    var body: some View {
        #if NUMMLY_SIDELOAD
        /* A sideloaded build carries no Sign in with Apple entitlement. */
        Text(verbatim: "Sign in with Apple works in the App Store version.")
            .scaledFont(Type.caption)
            .foregroundStyle(Tone.text3)
            .fixedSize(horizontal: false, vertical: true)
        #else
        SignInWithAppleButton(.signIn) { request in
            nonce = Self.newNonce()
            request.requestedScopes = []
            request.nonce = Self.sha256(nonce)
        } onCompletion: { result in
            switch result {
            case .success(let authorization):
                guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                      let data = credential.identityToken,
                      let token = String(data: data, encoding: .utf8) else { return }
                let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
                let drawn = nonce
                let user = credential.user
                Task {
                    isWorking = true
                    await app.signIn(identityToken: token, nonce: drawn, authorizationCode: code, appleUser: user)
                    isWorking = false
                }
            case .failure(let error):
                if (error as? ASAuthorizationError)?.code != .canceled {
                    app.accountMessage = String(localized: "Sign in with Apple didn’t go through. Try again in a moment.")
                }
            }
        }
        .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
        .frame(height: 48)
        .clipShape(Capsule())
        .disabled(isWorking)
        .opacity(isWorking ? 0.5 : 1)
        #endif
    }

    /// 32 random bytes from the system's cryptographic generator.
    private static func newNonce() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    }

    private static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
