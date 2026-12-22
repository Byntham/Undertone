public func pause(for duration: Duration) async {
    try? await Task.sleep(for: duration)
}
