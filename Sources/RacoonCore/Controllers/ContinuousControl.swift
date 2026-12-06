import Foundation

public protocol ContinuousControl: Sendable {
    var currentLevel: Float? { get }
    func setLevel(_ level: Float)
}
