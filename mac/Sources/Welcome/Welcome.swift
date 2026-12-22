import Bridge
import Design
import Desktop
import Library
import Preferences
import SwiftUI

@MainActor
@Observable
public final class Access {
    public private(set) var microphone = Permissions.microphoneGranted
    public private(set) var accessibility = Permissions.accessibilityGranted

    public init() {}

    public func refresh() {
        microphone = Permissions.microphoneGranted
        accessibility = Permissions.accessibilityGranted
    }
}

public struct Welcome: View {
    private let library: Library
    private let preferences: Preferences
    private let access: Access
    private let finish: () -> Void
    @State private var practice = ""
    @FocusState private var isPractising: Bool

    public init(
        library: Library, preferences: Preferences, access: Access, finish: @escaping () -> Void
    ) {
        self.library = library
        self.preferences = preferences
        self.access = access
        self.finish = finish
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Logo().fill(.primary).frame(width: 44, height: 44)
                    Text("Welcome to Undertone").font(.system(size: 24, weight: .bold))
                    Text("Talk, and your words appear wherever the cursor is.")
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 26)
                Card("Permissions") {
                    Row("Microphone", detail: "Listens only while you record.") {
                        permission(access.microphone) {
                            Task {
                                _ = await Permissions.requestMicrophone()
                                access.refresh()
                            }
                        }
                    }
                    Row("Accessibility", detail: "Lets the shortcut work and text land in any app.")
                    {
                        permission(access.accessibility, request: Permissions.requestAccessibility)
                    }
                }
                Card("Model") {
                    ForEach(ProviderKind.all, id: \.self, content: provider)
                    Text("\(library.settings.routing) You can change this in Settings.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if access.accessibility, access.microphone { tryIt }
                Button("Start Using Undertone", action: finish)
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!isReady)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: 540)
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity)
        }
        .task { await library.refreshProviders() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            Task { await library.recheckUnavailableProviders() }
        }
    }

    private var tryIt: some View {
        Card("Try it") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    if let hold = preferences.choices.hold {
                        Text("Hold")
                        Keycaps(hold)
                        Text("say something, then let go.")
                    }
                }
                .font(.system(size: 13, weight: .medium))
                TextField("Your words land here", text: $practice, axis: .vertical)
                    .textFieldStyle(.plain).font(.system(size: 14)).lineLimit(3...6)
                    .focused($isPractising)
            }
            .onAppear { isPractising = true }
        }
    }

    private var isReady: Bool {
        access.microphone && access.accessibility
            && library.statuses.values.contains { !$0.models.isEmpty }
    }

    @ViewBuilder
    private func permission(_ isGranted: Bool, request: @escaping () -> Void) -> some View {
        if isGranted {
            StatusBadge(.good("Allowed"))
        } else {
            Button("Allow…", action: request)
        }
    }

    private func provider(_ provider: ProviderKind) -> some View {
        Row(provider.name, detail: detail(of: provider)) {
            switch library.statuses[provider] {
            case nil: StatusBadge(.checking)
            case .ready: StatusBadge(.good("Ready"))
            case .unavailable(.providerMissing):
                if let page = URL(string: provider.installPage) {
                    Link("Install…", destination: page)
                }
            case .unavailable:
                Button("Check Again") {
                    Task { await library.recheckUnavailableProviders() }
                }
            }
        }
    }

    private func detail(of provider: ProviderKind) -> String {
        switch library.statuses[provider] {
        case .unavailable(.signedOut): "Run “\(provider.signInCommand)” in Terminal to sign in."
        case .unavailable(let failure): failure.message
        case .ready(let models): models.map(\.name).joined(separator: ", ")
        case nil: "Checking…"
        }
    }
}
