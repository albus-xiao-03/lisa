// Proof-only owner smoke. Results navigation is evidence in its own right.
import XCTest

#if !os(macOS)
    import UIKit
#endif

final class ProofSmokeUITests: XCTestCase {
    private func keep(_ name: String, _ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // Private observations of this smoke test. Keep the actual predicates in the watched test source.
    @MainActor
    private struct Navigation {
        static let areas = ["Roster", "Nearby", "Fetch", "Results"]
        var strategy = ""
        var usesBranches = false
        var waitingForPresentation = false
        var inventory = [String]()
        var problem: String?
        var owners = [String: String]()
        var results = [XCUIElement]()
        var selected = false

        var description: String {
            ([strategy] + inventory + [
                "logical=\(owners.count) Results representations=\(results.count)",
                problem ?? "resolved",
            ]).joined(separator: "\n")
        }

        mutating func record(_ button: XCUIElement, role: String) {
            inventory.append(
                "\(role) \(button.label) id=\(button.identifier) selected=\(button.isSelected) enabled=\(button.isEnabled) hittable=\(button.isHittable)"
            )
        }

        init(_ app: XCUIApplication, probing: Bool) {
            #if os(macOS)
                strategy = "toolbar tabs"
                let tabs = app.toolbars.tabGroups.tabs
            #else
                let bars = app.tabBars.count
                let pad = UIDevice.current.userInterfaceIdiom == .pad
                strategy = "tab bars=\(bars) pad=\(pad)"
                if bars == 0 && pad {
                    usesBranches = true
                    alternate(app)
                    return
                }
                guard bars == 1 else {
                    waitingForPresentation = bars == 0
                    problem =
                        bars == 0 ? "missing navigation presentation" : "multiple competing navigation presentations"
                    return
                }
                let tabs = app.tabBars.buttons
            #endif
            if probing {
                for area in Self.areas {
                    let present = tabs[area].firstMatch.waitForExistence(timeout: 5)
                    if !present { problem = "the \(area) area is missing" }
                }
            }
            let controls = tabs.allElementsBoundByIndex
            inventory.append("raw=\(controls.count)")
            for button in controls {
                record(button, role: "tab")
                #if os(macOS)
                    inventory.append("value=\(String(describing: button.value))")
                #endif
            }
            for area in Self.areas {
                let candidates = controls.filter { $0.label == area || $0.identifier == area }
                guard candidates.count == 1, let control = candidates.first else {
                    problem = candidates.isEmpty ? "the \(area) area is missing" : "ambiguous logical \(area) controls"
                    return
                }
                guard
                    !Self.areas.contains(where: {
                        $0 != area && ($0 == control.label || $0 == control.identifier)
                    })
                else {
                    problem = "conflicting navigation destination"
                    return
                }
                owners[area] = control.identifier
                if area == "Results" {
                    results = [control]
                    #if os(macOS)
                        selected = String(describing: control.value ?? "") == "1"
                    #else
                        selected = control.isSelected
                    #endif
                }
            }
            #if !os(macOS)
                guard app.tabBars.count == 1 else {
                    problem = "navigation presentation changed during discovery"
                    return
                }
                if pad {
                    // A generic wrapper within the bar is not a second independent presentation.
                    let all = groups(app.otherElements)
                    if !all.isEmpty && all.count != groups(app.tabBars.otherElements).count {
                        problem = "multiple competing navigation presentations"
                    }
                }
            #endif
        }

        #if !os(macOS)
            private func groups(_ containers: XCUIElementQuery) -> [[XCUIElement]] {
                // Direct siblings only. An isolated Results button in content is not a navigation group.
                containers.containing(.button, identifier: nil).allElementsBoundByIndex.compactMap { parent in
                    let siblings = parent.children(matching: .button).allElementsBoundByIndex
                    // Identify a possible group first, then account for *every* direct button.
                    let named = siblings.filter { Self.areas.contains($0.label) }
                    return named.count >= 2 ? siblings : nil
                }
            }

            private mutating func alternate(_ app: XCUIApplication) {
                let groups = groups(app.otherElements)
                strategy += " alternate groups=\(groups.count)"
                for (index, buttons) in groups.enumerated() {
                    for button in buttons { record(button, role: "group \(index) direct") }
                }
                guard groups.count == 1, let buttons = groups.first else {
                    waitingForPresentation = groups.isEmpty
                    problem =
                        groups.isEmpty
                        ? "missing navigation presentation" : "multiple competing navigation presentations"
                    return
                }
                var selectedAreas = [String]()
                var nested = 0
                for area in Self.areas {
                    let branches = buttons.filter { $0.label == area }
                    guard branches.count == 1, let outer = branches.first else {
                        problem =
                            branches.isEmpty ? "the \(area) area is missing" : "ambiguous logical \(area) controls"
                        return
                    }
                    let isSelected = outer.isSelected
                    let children = outer.children(matching: .button).allElementsBoundByIndex
                    for child in children { record(child, role: "\(area) nested") }
                    guard children.count <= 1, outer.descendants(matching: .button).count == children.count,
                        !Self.areas.contains(where: { $0 != area && $0 == outer.identifier })
                    else {
                        problem = "unresolved nested \(area) representation"
                        return
                    }
                    if let inner = children.first {
                        guard inner.label == area, inner.identifier == outer.identifier,
                            inner.frame.intersects(outer.frame), inner.isSelected == isSelected
                        else {
                            problem = "conflicting nested \(area) representation or selection"
                            return
                        }
                    }
                    nested += children.count
                    owners[area] = outer.identifier
                    if isSelected { selectedAreas.append(area) }
                    if area == "Results" { results = [outer] + children }
                }
                inventory.append("raw=\(buttons.count + nested) nested=\(nested)")
                // A group of ordinary push buttons does not provide a single selected destination.
                guard buttons.count == Self.areas.count else {
                    problem = "unresolved navigation branch ownership"
                    return
                }
                guard selectedAreas.count == 1 else {
                    problem = "unresolved navigation selection"
                    return
                }
                selected = selectedAreas == ["Results"]
                if app.tabBars.count != 0 { problem = "navigation presentation changed during discovery" }
            }
        #endif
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
            let before = Navigation(app, probing: true)
        #else
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(5))
            var before = Navigation(app, probing: true)
            // Poll only for absence. A defective bar must never authorize the alternate path.
            while before.waitingForPresentation && clock.now < deadline {
                _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
                before = Navigation(app, probing: true)
            }
        #endif
        var after = "no activation"
        var completed = false
        defer {
            if !completed {
                keep("lisa-proof-tabs", "Before\n\(before.description)\nAfter\n\(after)")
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
        if let problem = before.problem { return XCTFail(problem) }
        // Uniqueness and ownership were checked before choosing outer, then inner, for one action.
        guard let control = before.results.first(where: { $0.isEnabled && $0.isHittable }) else {
            after = "no hittable Results representation"
            return XCTFail(after)
        }
        #if os(macOS)
            control.click()
        #else
            control.tap()
        #endif
        let header = app.staticTexts[ProofAccessibilityID.runContextHeader].waitForExistence(timeout: 10)
        #if os(macOS)
            let selected = String(describing: control.value ?? "") == "1"
            after = Navigation(app, probing: false).description
        #else
            // SwiftUI may rebuild the elements. Recheck the entire presentation, never tap again.
            let limit = clock.now.advanced(by: .seconds(5))
            var selected = false
            repeat {
                let current = Navigation(app, probing: false)
                after = current.description
                if current.usesBranches != before.usesBranches || current.owners != before.owners {
                    after += "\nNavigation ownership changed"
                }
                if current.problem == nil && current.usesBranches == before.usesBranches
                    && current.owners == before.owners
                    && current.selected
                {
                    selected = true
                    break
                }
                _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
            } while clock.now < limit
        #endif
        XCTAssertTrue(selected, "Results activation without confirmed selection")
        XCTAssertTrue(header, "the Results header is missing")
        let run = app.textFields[ProofAccessibilityID.runIDField].waitForExistence(timeout: 5)
        let nonce = app.textFields[ProofAccessibilityID.harnessNonceField].waitForExistence(timeout: 5)
        XCTAssertTrue(run, "the Run ID field is missing")
        XCTAssertTrue(nonce, "the session nonce field is missing")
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
        completed = launched && selected && header && run && nonce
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
