import Foundation

DistributedNotificationCenter.default().postNotificationName(
    Notification.Name("com.byntham.undertone.test.keys"),
    object: CommandLine.arguments.dropFirst().joined(separator: " "),
    userInfo: nil, deliverImmediately: true)
