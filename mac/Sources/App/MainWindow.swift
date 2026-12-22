import AppKit
import Design
import Home
import SettingsPane
import SwiftUI
import Updates
import VocabularyPane
import Welcome

enum Section: CaseIterable {
    case home, vocabulary, settings

    var title: String {
        switch self {
        case .home: "Home"
        case .vocabulary: "Vocabulary"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .vocabulary: "character.book.closed.fill"
        case .settings: "gearshape.fill"
        }
    }
}

@MainActor
@Observable
final class Navigation {
    var section = Section.home
}

struct MainView: View {
    let coordinator: Coordinator
    let navigation: Navigation
    let access: Access
    let finishWelcome: () -> Void

    var body: some View {
        Group {
            if coordinator.preferences.choices.finishedWelcome {
                HStack(spacing: 0) {
                    sidebar
                    Divider()
                    page.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                Welcome(
                    library: coordinator.library, preferences: coordinator.preferences,
                    access: access, finish: finishWelcome)
            }
        }
        .ignoresSafeArea()
        .background(.background)
        .environment(\.hotkeys, coordinator.hotkeys)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Section.allCases, id: \.self) { section in
                Button {
                    navigation.section = section
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: section.symbol).frame(width: 18)
                        Text(section.title)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(
                        .primary.opacity(navigation.section == section ? 0.1 : 0),
                        in: .rect(cornerRadius: 9)
                    )
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(navigation.section == section ? .isSelected : [])
            }
            Spacer()
            if let version = coordinator.updates.available {
                Button("Update to \(version)", action: coordinator.updates.check)
                    .buttonStyle(.borderedProminent)
            }
            if !access.accessibility || !access.microphone {
                Button("Fix Permissions…") {
                    coordinator.preferences.choices.finishedWelcome = false
                }
                .foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 52)
        .padding(.bottom, 14)
        .frame(width: 184)
        .background(.primary.opacity(0.03))
    }

    @ViewBuilder private var page: some View {
        switch navigation.section {
        case .home:
            Home(
                library: coordinator.library, preferences: coordinator.preferences,
                copy: coordinator.paster.copy)
        case .vocabulary: VocabularyPane(library: coordinator.library)
        case .settings:
            SettingsPane(
                library: coordinator.library, preferences: coordinator.preferences,
                updates: UpdateControls(
                    version: Updates.currentVersion,
                    problem: coordinator.updates.problem,
                    installsAutomatically: Binding(
                        get: { coordinator.updates.installsAutomatically },
                        set: { coordinator.updates.installsAutomatically = $0 }),
                    check: coordinator.updates.check)
            ) {
                coordinator.sounds.play(.finish)
            }
        }
    }
}
