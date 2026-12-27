import AuthenticationServices
import GoogleSignInSwift
import SwiftData
import SwiftUI

/// Email and password, with Google and Apple as the other sign-in choices.
struct SignInView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Bindable var account: AccountSession

    @State private var mode: Mode = .create
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""

    private enum Mode: String, CaseIterable, Identifiable {
        case signIn = "Sign In"
        case create = "Create Account"
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.largeTitle)
                    .foregroundStyle(GymTheme.accent)
                    .accessibilityHidden(true)
                Text(mode == .signIn ? "Sign in" : "Create account")
                    .font(.largeTitle.bold())
                Text("Workouts stay on this phone and sync to your account.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Picker("Account", selection: $mode) {
                    ForEach(Mode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Sign in or create account")

                field("Email", text: $email, content: .emailAddress, secure: false)
                field("Password", text: $password, content: mode == .create ? .newPassword : .password, secure: true)
                if mode == .create {
                    field("Confirm password", text: $confirmation, content: .newPassword, secure: true)
                }

                Button {
                    Task {
                        if mode == .create {
                            await account.createAccount(
                                email: email,
                                password: password,
                                confirmation: confirmation,
                                context: modelContext
                            )
                        } else {
                            await account.signIn(email: email, password: password, context: modelContext)
                        }
                    }
                } label: {
                    Text(mode == .signIn ? "Sign In" : "Create Account")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(BounceButtonStyle())
                .buttonStyle(.borderedProminent)
                .tint(GymTheme.accent)
                .disabled(account.isBusy)

                if mode == .signIn {
                    Button("Forgot password?") {
                        Task { await account.sendPasswordReset(email: email) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .disabled(account.isBusy)
                }

                HStack {
                    line
                    Text("or")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    line
                }
                .accessibilityHidden(true)

                SignInWithAppleButton(.signIn) { request in
                    account.prepareAppleRequest(request)
                } onCompletion: { result in
                    Task { await account.finishAppleSignIn(result, context: modelContext) }
                }
                .signInWithAppleButtonStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .disabled(account.isBusy)
                .accessibilityLabel("Sign in with Apple")

                GoogleSignInButton(scheme: .dark, style: .wide, state: account.isBusy ? .disabled : .normal) {
                    Task { await account.signInWithGoogle(context: modelContext) }
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .accessibilityLabel("Sign in with Google")

                if let status = account.statusMessage {
                    Text(status)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, GymLayout.margin(horizontalSizeClass: horizontalSizeClass))
            .padding(.vertical, 32)
            .frame(maxWidth: GymLayout.readableMaxWidth)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .gymVerticalScroll()
        .background(GymTheme.background.ignoresSafeArea())
    }

    private var line: some View {
        Rectangle()
            .fill(Color.border)
            .frame(height: 1)
    }

    private func field(
        _ title: String,
        text: Binding<String>,
        content: UITextContentType,
        secure: Bool
    ) -> some View {
        Group {
            if secure {
                SecureField(title, text: text)
            } else {
                TextField(title, text: text)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
        .textContentType(content)
        .padding(12)
        .frame(minHeight: 44)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityLabel(title)
    }
}
