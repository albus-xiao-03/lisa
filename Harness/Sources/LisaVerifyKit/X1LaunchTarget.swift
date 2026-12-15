// X1 physical destinations, shared by the CLI and evidence evaluators.
import Foundation

public enum X1LaunchTarget: String, Codable, Sendable, CaseIterable {
    case mac
    case iphone
    case ipad

    public init(caseID: String) throws {
        guard let destination = Self.allCases.first(where: { $0.caseID == caseID }) else {
            throw VerifyError.invalidInput("expected an X1 Apple build case (01, 02 or 03)")
        }
        self = destination
    }

    public var caseID: String {
        "OV-APPLE-X1-" + (self == .mac ? "01" : self == .iphone ? "02" : "03")
    }
    public var platform: String { self == .mac ? "macosx" : "iphoneos" }
    public var family: String { self == .mac ? "Mac" : self == .iphone ? "iPhone" : "iPad" }
    public var os: String { self == .mac ? "macOS" : self == .iphone ? "iOS" : "iPadOS" }
    public var plan: String { self == .mac ? "X1-macOS" : "X1-iOS" }
    public var runner: String { self == .mac ? "LisaOwnerUITests-macOS" : "LisaOwnerUITests-iOS" }
    public var configuration: String { self == .mac ? "Debug" : "Debug-iphoneos" }
    public var mapping: String {
        "\(rawValue) · \(caseID) · LisaProof · \(plan) · \(runner) · \(platform) · \(family) · \(os)"
    }

    public func validate(_ device: String?) throws {
        if self == .mac {
            guard device == nil else { throw VerifyError.invalidInput("omit the device identifier for My Mac") }
        } else {
            guard let device, device.range(of: #"^[0-9A-Fa-f-]{20,40}$"#, options: .regularExpression) != nil else {
                throw VerifyError.invalidInput("supply the physical destination identifier from -showdestinations")
            }
        }
    }
}
