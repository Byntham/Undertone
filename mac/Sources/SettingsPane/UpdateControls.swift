import SwiftUI

public struct UpdateControls {
    let version: String
    let installsAutomatically: Binding<Bool>
    let check: () -> Void

    public init(version: String, installsAutomatically: Binding<Bool>, check: @escaping () -> Void)
    {
        self.version = version
        self.installsAutomatically = installsAutomatically
        self.check = check
    }
}
