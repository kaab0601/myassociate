import SwiftUI

struct SignInView: View {
    @Bindable var store: AssociateStore
    @State private var email = ""
    @State private var password = ""

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !store.isSigningIn
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                } footer: {
                    Text("Sign in with the owner account for this business.")
                }

                if let error = store.signInError {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task {
                            await store.signIn(
                                email: email.trimmingCharacters(in: .whitespaces),
                                password: password
                            )
                        }
                    } label: {
                        HStack {
                            Text("Sign In")
                            if store.isSigningIn {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(!canSubmit)
                }
            }
            .navigationTitle("myAssociate")
        }
    }
}
