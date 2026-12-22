import SwiftUI

public struct UpdateControls {
    let version: String
    let problem: String?
    let installsAutomatically: Binding<Bool>
    let check: () -> Void

    public init(
        version: String, problem: String?, installsAutomatically: Binding<Bool>,
        check: @escaping () -> Void
    ) {
        self.version = version
        self.problem = problem
        self.installsAutomatically = installsAutomatically
        self.check = check
    }
}
