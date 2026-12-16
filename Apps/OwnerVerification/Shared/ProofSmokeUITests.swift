// Proof-only owner smoke. Results navigation is evidence in its own right.
import XCTest

final class ProofSmokeUITests: XCTestCase {
    private func keep(_ name: String, _ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testProofLaunchesWithBannerAreasAndRunContext() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launch()
        let banner = app.staticTexts["PROOF ONLY — synthetic identities, never a production app"]
        let launched = banner.waitForExistence(timeout: 15)
        XCTAssertTrue(launched, "the proof-only banner is missing")
        #if os(macOS)
            let tabs = app.toolbars.tabGroups.tabs
        #else
            let tabs = app.tabBars.buttons
        #endif
        func describedTabs() -> String {
            tabs.allElementsBoundByIndex.map {
                "\($0.identifier) \($0.label) value=\(String(describing: $0.value)) selected=\($0.isSelected) hittable=\($0.isHittable)"
            }.joined(separator: "\n")
        }
        let before = describedTabs()
        var completed = false
        defer {
            if !completed {
                keep("lisa-proof-tabs", "Before\n\(before)\nAfter\n\(describedTabs())")
                keep("lisa-proof-hierarchy", app.debugDescription)
                keep(
                    "lisa-proof-results",
                    app.descendants(matching: .any).matching(identifier: "Results").allElementsBoundByIndex.map(
                        \.debugDescription
                    ).joined(separator: "\n"))
                let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                shot.name = "lisa-proof-screen"
                shot.lifetime = .keepAlways
                add(shot)
            }
        }
        var areasPresent = true
        for area in ["Roster", "Nearby", "Fetch", "Results"] {
            let present = tabs[area].firstMatch.waitForExistence(timeout: 5)
            XCTAssertTrue(present, "the \(area) area is missing")
            areasPresent = areasPresent && present
        }
        let candidates = tabs.allElementsBoundByIndex.filter { $0.label == "Results" || $0.identifier == "Results" }
        XCTAssertEqual(candidates.count, 1, "expected one platform Results tab")
        guard candidates.count == 1, let control = candidates.first else { return }
        XCTAssertTrue(control.isHittable, "the Results tab is not operable")
        guard control.isHittable else { return }
        #if os(macOS)
            control.click()
        #else
            control.tap()
        #endif
        let header = app.staticTexts[ProofAccessibilityID.runContextHeader].waitForExistence(timeout: 10)
        #if os(macOS)
            let selected = String(describing: control.value ?? "") == "1"
        #else
            let selected = control.isSelected
        #endif
        XCTAssertTrue(selected, "Results was not selected")
        XCTAssertTrue(header, "the Results header is missing")
        let run = app.textFields[ProofAccessibilityID.runIDField].waitForExistence(timeout: 5)
        let nonce = app.textFields[ProofAccessibilityID.harnessNonceField].waitForExistence(timeout: 5)
        XCTAssertTrue(run && nonce, "the run context fields are missing")
        let identifier = ProofAccessibilityID.buildIdentityText
        let query = app.staticTexts.matching(identifier: identifier)
        guard query.firstMatch.waitForExistence(timeout: 5) else {
            return XCTFail("the build identity element is missing")
        }
        let matches = query.allElementsBoundByIndex.filter { $0.identifier == identifier }
        guard let identity = matches.first else { return XCTFail("the build identity element is missing") }
        guard matches.count == 1 else { return XCTFail("the build identity element is ambiguous") }
        do {
            let payload = try ProofRuntimeIdentity.resolve(label: identity.label, value: identity.value as? String)
            keep("lisa-proof-app-build", payload)
        } catch {
            return XCTFail(error.rawValue)
        }
        completed = launched && areasPresent && selected && header && run && nonce
    }

    func testPlanExpandsLisaProofSettings() {
        let environment = ProcessInfo.processInfo.environment
        let commit = environment["LISA_PROOF_COMMIT"] ?? ""
        let target = environment["LISA_PROOF_EXPANSION_TARGET"] ?? ""
        keep("lisa-proof-commit", commit)
        keep("lisa-proof-expansion-target", target)
        XCTAssertEqual(target, "LisaProof")
        XCTAssertTrue(commit.count == 40 && commit.allSatisfy(\.isHexDigit))
    }
}
