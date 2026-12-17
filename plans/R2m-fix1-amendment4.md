# R2m-fix1-amendment4

## X1 iPadOS navigation accessibility discovery and logical control verification

| Property | Value |
|---|---|
| Project | Lisa |
| Parent plan | R2m-fix1, Revision 17 |
| Preceding amendments | R2m-fix1-amendment1, amendment2 and amendment3 |
| Amendment number | 4 |
| Date | 2026-12-17 |
| Authorization | Owner-authorized |
| Scope | R2 M1, X1 owner verification harness |
| Origin | Attempt 3, Try 6, physical iPad owner verification |
| Affected assumption | A-11 |
| Related assumptions | A-9, A-10 and A-16 |
| Classification | Harness implementation defect and execution of an existing platform contingency |
| General development | Paused |
| Owner verification | Pending successful execution after correction |

## 1. Purpose

Correct the X1 proof application smoke-test harness so that it can discover, identify, operate and independently verify the proof application's navigation controls on supported iPadOS accessibility presentations.

The correction shall accommodate the physical iPad accessibility hierarchy observed during Attempt 3, Try 6.

The harness shall distinguish multiple accessibility representations of one logical navigation control from genuinely distinct or ambiguous navigation controls.

The correction shall preserve functional UI verification, unique navigation control requirements, independent selected-state verification, runtime build identity verification and all existing evidence integrity requirements.

This amendment neither grants owner verification credit nor authorizes subsequent Lisa development.

## 2. Relationship to the approved plan

The approved `R2m-fix1` Revision 17 remains authoritative except where explicitly modified by this amendment.

All three preceding amendments remain effective in full.

- Amendment 1 governs repeated, byte-identical build identity records in eligible Xcode window build logs.
- Amendment 2 governs complete runtime build identity extraction and independent verification.
- Amendment 3 governs independently attributable historical result copies across destination-specific DerivedData directories.
- Amendment 4 governs platform-specific discovery and verification of the proof application's navigation controls.

The affected portions of the parent plan include:

- D-78, particularly the smoke-test evidence and test inventory requirements.
- Section 5, preservation of existing proof smoke assertions.
- Step 24, proof application smoke tests.
- Steps 43–44, where necessary to verify preservation of downstream evidence behavior.
- Section 9.2, owner verification execution.
- Section 12.2, smoke-result adjudication.
- Section 13, assumptions A-9, A-10, A-11 and A-16.
- Section 15, platform-specific navigation contingency.

Revision 17 explicitly identifies the following assumption under A-11.

> The iPadOS tab bar is exposed as a tab bar

Section 15 explicitly provides the corresponding contingency.

> The tab wasn't found, or wasn't unique: the platform query follows the hierarchy (A-11).

Attempt 3, Try 6 establishes that A-11 does not hold for the observed physical iPad presentation.

This amendment implements that existing contingency and specifies the evidence requirements for resolving the observed nested accessibility controls.

The existing Section 5 assertion-preservation requirement remains effective.

A narrow exception is authorized to replace or restructure the platform-specific navigation queries, candidate calculation and corresponding assertion predicates where necessary to establish equivalent or stronger verification of the same functional requirements.

The exception does not authorize removal of any functional verification obligation.

## 3. Observed owner execution failure

### 3.1 Execution context

The failure occurred during Attempt 3, Try 6, using the Xcode-window workflow.

| Property | Observed value |
|---|---|
| Source revision | `ddb70f1e554bce468c6ec3da56812bcd1c2a71d1` |
| Destination | Physical iPad |
| Device model | iPad Air 13-inch (M4) |
| Operating system | iPadOS 27.3, reported by Xcode as iOS 27.3 |
| Case | `OV-APPLE-X1-03` |
| Application | `LisaProof` |
| Scheme | `LisaProof` |
| Test plan | `X1-iOS` |
| UI test target | `LisaOwnerUITests-iOS` |
| Failed test | `testProofLaunchesWithBannerAreasAndRunContext()` |
| Passed test | `testPlanExpandsLisaProofSettings()` |

The execution had already established:

- Successful destination preparation.
- Successful classification of the historical iPhone result copy under Amendment 3.
- Successful iPad build checkpoint issuance.
- Successful iPad Build For Testing.
- Accepted repeated identical build identity under Amendment 1.
- Successful strict preflight.
- Successful proof application launch.
- Successful proof-only banner verification.
- Successful test-plan expansion verification.

The runtime build identity verification introduced by Amendment 2 was not reached because navigation discovery failed first.

### 3.2 Reported XCTest failures

The owner observed the following five assertion failures within the same smoke-test method.

```text
ProofSmokeUITests.swift:50:
XCTAssertTrue failed - the Roster area is missing

ProofSmokeUITests.swift:50:
XCTAssertTrue failed - the Nearby area is missing

ProofSmokeUITests.swift:50:
XCTAssertTrue failed - the Fetch area is missing

ProofSmokeUITests.swift:50:
XCTAssertTrue failed - the Results area is missing

ProofSmokeUITests.swift:54:
XCTAssertEqual failed: ("0") is not equal to ("1")
- expected one platform Results tab
```

The preserved execution contained three separate failed physical iPad result bundles.

All three exhibited the same navigation discovery failure pattern.

The preserved evidence also contained the previously attributable iPhone result copy admitted under Amendment 3.

The iPhone result remains independent of the three genuine iPad executions.

### 3.3 Defective implementation

The observed implementation in:

```text
Apps/OwnerVerification/Shared/ProofSmokeUITests.swift
```

uses the following platform selection.

```swift
#if os(macOS)
    let tabs = app.toolbars.tabGroups.tabs
#else
    let tabs = app.tabBars.buttons
#endif
```

It subsequently performs area discovery through:

```swift
for area in ["Roster", "Nearby", "Fetch", "Results"] {
    let present = tabs[area].firstMatch.waitForExistence(timeout: 5)
    XCTAssertTrue(present, "the \(area) area is missing")
    areasPresent = areasPresent && present
}
```

It independently checks the Results candidate count.

```swift
let candidates = tabs.allElementsBoundByIndex.filter {
    $0.label == "Results" || $0.identifier == "Results"
}

XCTAssertEqual(
    candidates.count,
    1,
    "expected one platform Results tab"
)
```

The implementation assumes that the iPhone and iPad navigation controls are exposed through the same accessibility container type.

The observed physical iPad hierarchy contradicts this assumption.

### 3.4 Independently established accessibility evidence

Read-only inspection of the preserved `.xcresult` evidence established that all four navigation areas were present.

The relevant accessibility hierarchy contained no `TabBar` element.

Instead, a common generic accessibility container exposed four sibling button branches.

Each branch contained an outer button and a nested button representing the same visible navigation item.

The observed accessibility attributes were:

| Area | Element type | Observed identifier | Nested representation |
|---|---|---|---|
| Roster | Button | `person.3` | Button |
| Nearby | Button | `antenna.radiowaves.left.and.right` | Button |
| Fetch | Button | `globe` | Button |
| Results | Button | `list.bullet.clipboard` | Button |

Within each observed branch:

- The outer and inner elements had the same label.
- The outer and inner elements had the same observed identifier.
- The outer and inner elements occupied the same visible frame.
- The outer and inner elements had distinct accessibility element identities.
- Roster was initially selected on both observed representations.

The observed hierarchy can be represented by the following synthetic structural fixture.

```text
Other
    Other
        Button(label: "Roster", selected: true)
            Button(label: "Roster", selected: true)

        Button(label: "Nearby", selected: false)
            Button(label: "Nearby", selected: false)

        Button(label: "Fetch", selected: false)
            Button(label: "Fetch", selected: false)

        Button(label: "Results", selected: false)
            Button(label: "Results", selected: false)
```

This representation omits unrelated controls and private runtime information.

The observed frames and symbol identifiers are diagnostic facts. They shall not become mandatory platform-independent identity constants.

The evidence establishes that the navigation controls existed and that the original query did not discover them.

The evidence does not establish:

- Which accessibility representation is independently hittable.
- Whether both representations respond identically to activation.
- Whether the Results selected state propagates to both representations.
- Whether the Results header and context fields are reachable on this iPad.
- Whether Amendment 2's runtime identity extraction succeeds on this iPad.

Those properties require independent verification.

### 3.5 Defect classification

All five observed assertion failures follow from the same incorrect accessibility query assumption.

The presence of navigation controls in the actual hierarchy establishes an implementation-level discovery failure.

The parent plan anticipated this platform uncertainty explicitly under A-11 and prescribed hierarchy-based correction in Section 15.

This amendment activates that contingency.

The present evidence does not establish a functional defect in the underlying Roster, Nearby, Fetch or Results application features.

## 4. Normative navigation verification contract

### 4.1 Required navigation areas

The smoke test shall independently establish the presence of all four proof application navigation areas:

- Roster.
- Nearby.
- Fetch.
- Results.

The navigation verification shall identify the application's actual navigation controls.

The presence of unrelated text, labels, headings, buttons, accessibility descriptions or historical result records containing the same words shall not independently satisfy these requirements.

All four controls shall belong to a coherent navigation presentation.

### 4.2 Required Results control

The smoke test shall establish the existence of exactly one logical Results navigation control.

The logical control may have more than one accessibility representation when the structural relationship between those representations is independently established.

The selected control shall:

1. Belong to the verified proof application navigation presentation.
2. Represent the Results navigation destination.
3. Be uniquely identified.
4. Have an operable, hittable accessibility representation.
5. Receive the actual platform-appropriate activation action.
6. Expose independent evidence of successful selection following activation.

Multiple accessibility elements shall never automatically imply multiple logical controls.

Conversely, matching labels, frames or identifiers shall never automatically imply a single logical control.

### 4.3 Independent functional verification

Successful navigation discovery alone is insufficient.

The existing smoke test shall continue independently verifying:

- The proof-only banner.
- All four navigation areas.
- Exactly one logical Results navigation control.
- Results operability.
- Actual activation of Results.
- The selected state of Results.
- The Results run-context header.
- The Run ID field.
- The session nonce field.
- The complete runtime build identity.
- The required runtime evidence attachment.
- Independent test-plan expansion evidence.

The presence of the Results content shall not substitute for the selected-state assertion.

The selected-state assertion shall not substitute for the Results content checks.

The successful retrieval of the build identity shall not substitute for either navigation assertion.

These observations establish separate verification properties.

## 5. Platform-specific discovery requirements

### 5.1 macOS

Preserve the existing macOS navigation behavior, including:

```swift
app.toolbars.tabGroups.tabs
```

Preserve the actual macOS click operation.

Preserve the existing selected-state verification through the platform-specific value representation, subject only to separately established and authorized platform corrections.

Do not introduce the previous macOS touch-style activation defect again.

The iPad correction shall not require a redesign of the successfully operating macOS navigation path.

### 5.2 iPhone

Preserve the existing supported iPhone tab-bar behavior.

The ordinary mobile accessibility presentation using:

```swift
app.tabBars.buttons
```

shall continue to operate.

Preserve:

- Existing area verification.
- Results uniqueness.
- Hittability.
- Actual tap behavior.
- Independent selected-state verification.
- Results content verification.

The iPad-specific correction shall not silently weaken the successfully operating iPhone path.

### 5.3 iPad with a conventional tab bar

Support iPad accessibility presentations that expose a conventional tab bar.

When a valid conventional presentation exists, preserve the corresponding platform navigation semantics.

The harness shall distinguish a genuinely absent conventional tab-bar presentation from a present but invalid, partial, ambiguous or inoperable one.

An alternate navigation query shall not conceal an actual defect in a discovered conventional navigation presentation.

### 5.4 iPad with an alternate button presentation

Support the observed iPad accessibility presentation in which navigation controls are exposed as sibling button branches under a common generic container without a `TabBar` element.

The implementation shall establish all of the following:

- The alternate presentation is applicable to the current destination and observed hierarchy.
- The candidate navigation structure belongs to the launched proof application.
- A coherent common navigation container or equivalently reliable structural relationship exists.
- Roster, Nearby, Fetch and Results are independently identifiable within that structure.
- The Results control is logically unique.
- Nested representations have been safely resolved.
- An actual hittable representation can be selected.
- Results activation, selection and subsequent content checks remain independently verifiable.

Use supported structured XCTest queries or accessibility snapshots, as appropriate.

The exact implementation technique remains subject to independent engineering judgment.

Possible approaches include direct-child queries, structured snapshot traversal, explicit proof-only accessibility identifiers or a combination of these techniques.

The solution shall not depend on parsing the textual formatting of `debugDescription`.

### 5.5 Platform detection

Account for the fact that iPhone and iPad share the existing iOS UI test target.

A compile-time `os(iOS)` condition alone cannot distinguish their runtime accessibility presentations.

Determine the appropriate combination of supported platform information, runtime device characteristics and observed accessibility structure.

Do not rely on hardcoded model names, a single iPad generation, a particular screen resolution, a fixed orientation or a specific OS version string.

Do not make the correction dependent on an owner-supplied manual navigation-mode selection.

Preserve supported deployment targets.

## 6. Logical control resolution

### 6.1 Structural identity

The harness shall establish logical control identity through the actual accessibility structure and independently consistent semantic evidence.

For the observed iPad presentation, a direct navigation button branch and its matching nested representation may be treated as one logical navigation control.

The implementation shall establish the relevant ancestor-descendant relationship or an equivalently strong structural ownership relationship.

A safe resolution may consider:

- Common navigation container membership.
- Direct sibling relationships.
- Ancestor-descendant relationships.
- Accessibility element types.
- Exact navigation labels.
- Stable proof-only accessibility identifiers where available.
- Compatible accessibility traits.
- Consistent selection information.
- Compatible visible frames as supporting evidence.

No single incidental property shall independently authorize merging separate controls.

### 6.2 Permitted nested representations

Support at least the observed case of an outer navigation button containing one nested matching button that represents the same navigation destination.

The resolution shall count the branch once.

The implementation shall also support a single valid navigation button without an unnecessary nested representation.

The following distinctions are mandatory.

| Accessibility representation | Required behavior |
|---|---|
| One valid Results button | Resolve one logical control |
| One Results button containing a matching nested representation | Resolve one logical control |
| One verified logical branch with a hittable outer representation | Permit valid outer activation |
| One verified logical branch with a hittable inner representation | Permit valid inner activation |
| Two independent sibling Results buttons | Reject as ambiguous |
| Two competing navigation groups | Reject as ambiguous |
| Unrelated Results button outside navigation | Exclude from navigation ownership |
| Nested branch containing contradictory destination identities | Reject |
| Unrelated elements sharing a frame | Do not merge |
| Unresolved branch ownership | Reject |

A physical accessibility snapshot may expose representations differently.

Support additional platform variations only when their structural identity can be demonstrated and covered by regression verification.

### 6.3 Prohibited ambiguity resolution

Do not resolve ambiguous navigation through:

- Selecting the first matching button globally.
- Selecting the last matching button globally.
- Selecting an arbitrary element index.
- Discarding duplicate labels through a string set.
- Grouping solely by accessibility identifier.
- Grouping solely by screen coordinates or frame equality.
- Selecting the first hittable candidate without proving logical uniqueness.
- Assuming duplicate labels always represent the same navigation destination.
- Ignoring a second independent control because another candidate succeeded.
- Retrying unrelated navigation controls until the desired content appears.

Using `firstMatch` as a bounded availability probe remains permissible where subsequent independent logic establishes the required uniqueness.

It shall never serve as the final uniqueness proof.

### 6.4 Ambiguous or conflicting representations

Fail closed when observed accessibility representations provide conflicting evidence that cannot be reliably reconciled.

Examples include:

- Independent Results controls in the same navigation presentation.
- Distinct competing navigation presentations.
- A parent representing one destination and a nested button representing another.
- Multiple independently operable destinations incorrectly sharing the same label.
- Inconsistent selected-state evidence that prevents a reliable determination.
- A missing or invalid navigation container.
- A control whose ownership cannot be established.

The harness shall preserve diagnostics describing the ambiguity.

## 7. Activation and selected-state verification

### 7.1 Actual user-interface interaction

After identifying exactly one logical Results navigation control, perform the actual platform-appropriate interaction.

For mobile destinations, activate an operable representation of the verified logical control using the supported XCTest tap operation.

For macOS, retain the existing click behavior.

Ensure the chosen representation is hittable.

Where multiple accessibility representations belong to the same verified branch, use a deterministic selection rule supported by the observed structure and platform behavior.

Do not activate both parent and child merely because both exist.

Do not issue a second activation to compensate for an unverified first activation.

Do not use synthetic application state changes to navigate to Results.

### 7.2 Post-activation resolution

Account for legitimate accessibility hierarchy updates after navigation.

SwiftUI may replace or reconstruct accessibility elements following a state change.

The implementation may reacquire the selected control through the previously established logical navigation identity when the original element reference becomes stale.

The reacquired control must remain attributable to the same verified navigation destination.

Preserve bounded waiting behavior.

Do not assume that a stale reference proves failed navigation.

Do not introduce arbitrary sleeps, unbounded retries or excessive timeout increases.

### 7.3 Selected-state verification

Preserve independent positive verification of Results selection.

On the mobile path, use the existing `isSelected` semantics where supported by the relevant accessibility representation.

When the logical branch contains multiple verified representations, independently establish which representation carries authoritative selection evidence.

A positive selected-state observation must belong to the identified Results navigation control.

The following observations are insufficient by themselves:

- Results content is visible.
- The Results control is hittable.
- The tap operation returned.
- The initial Roster selected state disappeared.
- The Results header appeared.
- The build identity became available.
- Another unrelated control reports a selected state.

The current Try 6 evidence does not establish the post-navigation selected-state behavior on iPad.

If the available platform requires a different independently observable selection representation, establish that requirement through evidence and preserve the functional verification invariant.

Do not silently replace selected-state verification with content detection.

### 7.4 Subsequent content verification

After activation, retain all applicable existing checks for:

```swift
ProofAccessibilityID.runContextHeader
ProofAccessibilityID.runIDField
ProofAccessibilityID.harnessNonceField
ProofAccessibilityID.buildIdentityText
```

Preserve the existing bounded waits or demonstrably equivalent bounded behavior.

The smoke test must establish both successful navigation and the presence of the intended Results interface.

## 8. Proof application accessibility changes

Inspect the relevant existing implementation in:

```text
Apps/Proof/App/ProofRootView.swift
Apps/Proof/App/ProofAccessibilityID.swift
Apps/Proof/Results/ResultsView.swift
Apps/OwnerVerification/Shared/ProofSmokeUITests.swift
Apps/project.yml
```

The existing proof application uses a SwiftUI `TabView` containing the four proof areas.

Prefer correcting the UI test's platform-specific discovery logic when this is sufficient to establish reliable navigation verification.

If the existing proof application accessibility representation cannot reliably demonstrate the required logical control identities, a narrowly scoped proof-only accessibility correction is authorized.

Possible corrections include explicit stable accessibility identifiers for the four navigation destinations or their supported navigation container.

Any producer-side correction shall preserve:

- The existing four visible navigation areas.
- Their visible labels.
- Their underlying functional destinations.
- Normal platform navigation behavior.
- The proof-only banner.
- The existing Results interface.
- Existing locks and owner verification controls.
- Existing runtime build identity behavior.
- Existing separation between proof-only functionality and production functionality.

Verify that any newly introduced identifier reaches the intended runtime accessibility element.

An identifier added to a SwiftUI source declaration does not independently establish that XCTest can discover it.

Do not:

- Introduce test-only navigation commands.
- Inject a selected Results state at launch.
- Read an environment variable instructing the app to open Results.
- Add hidden navigation buttons.
- Introduce artificial duplicate accessibility elements solely to satisfy the test.
- Expose a fabricated selected-state value.
- Change the owner application into a different navigation design solely for test convenience.
- Alter unrelated production application behavior.

Any necessary shared source or target-membership adjustment shall remain confined to the proof application and owner verification targets.

## 9. Existing assertions and evidence preservation

### 9.1 Smoke-test inventory

Preserve both existing smoke-test methods and their names.

```swift
testProofLaunchesWithBannerAreasAndRunContext()
testPlanExpandsLisaProofSettings()
```

Preserve their independent verification roles.

Do not add additional counted smoke-test methods that change the expected test inventory.

Preserve the existing test-plan expansion verification and its required runtime environment checks.

### 9.2 Runtime identity

Preserve Amendment 2 in full.

In particular, retain:

- Unique build identity element discovery.
- The complete runtime identity resolver.
- Label and string-value handling.
- Rejection of incomplete or conflicting identities.
- Independent downstream build attribution.
- The exact runtime identity attachment contents.

The navigation correction shall not introduce an alternate source for the runtime identity.

### 9.3 Required attachments

Retain the existing mandatory evidence attachments.

```text
lisa-proof-app-build
lisa-proof-commit
lisa-proof-expansion-target
```

Preserve `.keepAlways` before each attachment is added.

The navigation correction shall not:

- Manufacture a successful runtime attachment after failed discovery.
- Substitute expected build evidence.
- Modify accepted identity comparison requirements.
- Suppress missing attachment failures.
- Convert a genuine XCTest failure into a passing run.

### 9.4 Existing failure diagnostics

Preserve the existing diagnostic attachments.

```text
lisa-proof-tabs
lisa-proof-hierarchy
lisa-proof-results
lisa-proof-screen
```

Keep their `.keepAlways` behavior.

Ensure the diagnostic collection remains active for every applicable failure path, including early returns introduced by the corrected discovery logic.

Preserve the existing ability to collect multiple useful observations following an assertion failure where doing so is safe.

Do not perform an ambiguous or unsafe navigation interaction merely to collect additional diagnostics.

## 10. Improved diagnostic requirements

The current diagnostic implementation derives its tab inventory from the same platform query that failed.

Consequently, an absent `TabBar` can leave the tab-specific diagnostic uninformative even when the actual navigation buttons exist.

Improve the private failure diagnostics to capture relevant information from all supported navigation presentations.

Where applicable, record:

- The navigation discovery strategy evaluated.
- Conventional tab-bar availability.
- Alternate navigation container availability.
- Candidate navigation groups.
- Raw accessibility candidate counts.
- Resolved logical navigation control counts.
- Observed area labels.
- Relevant identifiers.
- Structured ownership relationships.
- Nested representation counts.
- Hittability.
- Selection state.
- Pre-activation and post-activation observations.
- The specific reason for an ambiguous or failed resolution.

Preserve the existing diagnostic attachment names and compatibility.

Provide meaningful assertion messages that distinguish at least:

- Missing navigation presentation.
- Missing required navigation area.
- Multiple competing navigation presentations.
- Missing logical Results control.
- Ambiguous logical Results controls.
- Unresolved nested representation.
- No hittable Results representation.
- Results activation without confirmed selection.
- Missing Results content.
- Runtime identity failure.

Do not use diagnostic text parsing as the functional discovery mechanism.

Private hierarchy and screenshot evidence shall remain subject to the existing evidence privacy rules.

Do not unnecessarily expose raw accessibility dumps, screenshots, runtime identifiers or private owner information in CLI output, development reports or redacted exports.

## 11. Mandatory regression coverage

Implement executable regression verification for the following scenarios.

### 11.1 Platform discovery

| ID | Scenario | Expected outcome |
|---|---|---|
| AM4-01 | Existing macOS toolbar tab presentation | Preserve successful discovery |
| AM4-02 | Existing iPhone conventional tab-bar presentation | Preserve successful discovery |
| AM4-03 | iPad with a conventional tab bar | Successful discovery |
| AM4-04 | Observed Try 6 iPad hierarchy without a `TabBar` | Successful discovery |
| AM4-05 | Four sibling navigation buttons without nested representations | Successful discovery |
| AM4-06 | Four sibling navigation branches with matching nested buttons | Four logical controls |
| AM4-07 | Alternate presentation with different screen dimensions | Preserve discovery |
| AM4-08 | Alternate presentation with changed button frames | Preserve structural discovery |
| AM4-09 | Valid navigation structure alongside unrelated application controls | Select the verified navigation group |
| AM4-10 | No supported navigation presentation | Fail |

### 11.2 Required areas and uniqueness

| ID | Scenario | Expected outcome |
|---|---|---|
| AM4-11 | Missing Roster | Fail |
| AM4-12 | Missing Nearby | Fail |
| AM4-13 | Missing Fetch | Fail |
| AM4-14 | Missing Results | Fail |
| AM4-15 | Two independent sibling Results buttons | Reject as ambiguous |
| AM4-16 | Two competing complete navigation groups | Reject as ambiguous |
| AM4-17 | Unrelated Results button outside the navigation group | Exclude unrelated control |
| AM4-18 | Only unrelated content contains all four labels | Fail |
| AM4-19 | Matching nested Results representations | Resolve exactly one logical control |
| AM4-20 | Conflicting parent and nested destination labels | Reject |
| AM4-21 | Independent controls with identical frames | Do not merge |
| AM4-22 | Independent controls with identical identifiers | Do not merge solely by identifier |
| AM4-23 | Incomplete conventional tab bar alongside unrelated matching buttons | Fail |
| AM4-24 | Conventional Results ambiguity alongside alternate candidates | Preserve ambiguity failure |

### 11.3 Operability and activation

| ID | Scenario | Expected outcome |
|---|---|---|
| AM4-25 | Single valid hittable Results control | Activate once |
| AM4-26 | Verified nested branch with only outer representation hittable | Activate valid outer representation |
| AM4-27 | Verified nested branch with only inner representation hittable | Activate valid inner representation |
| AM4-28 | Both verified representations hittable | Exactly one activation |
| AM4-29 | No hittable representation | Fail without arbitrary activation |
| AM4-30 | Two independently valid Results controls, only one hittable | Preserve ambiguity failure |
| AM4-31 | macOS navigation interaction | Preserve click behavior |
| AM4-32 | Mobile navigation interaction | Preserve tap behavior |
| AM4-33 | Accessibility hierarchy reconstructed after activation | Reacquire and verify the same logical control |
| AM4-34 | Navigation remains on Roster following activation | Fail |
| AM4-35 | Delayed valid selected-state transition within the supported wait | Pass selection check |
| AM4-36 | No selected-state transition before timeout | Fail |

### 11.4 Independent functional verification

| ID | Scenario | Expected outcome |
|---|---|---|
| AM4-37 | Results content visible without confirmed Results selection | Fail |
| AM4-38 | Results selected but header missing | Fail |
| AM4-39 | Results selected but Run ID field missing | Fail |
| AM4-40 | Results selected but nonce field missing | Fail |
| AM4-41 | Valid navigation with missing proof-only banner | Fail |
| AM4-42 | Valid navigation with missing runtime identity element | Fail |
| AM4-43 | Valid navigation with conflicting identity representations | Preserve Amendment 2 rejection |
| AM4-44 | Valid navigation with complete value-only runtime identity | Preserve Amendment 2 acceptance |
| AM4-45 | Unrelated control reports selected state | Reject as selection evidence |
| AM4-46 | Contradictory selection evidence within the resolved logical branch | Fail when unresolved |
| AM4-47 | Full valid iPad navigation and Results content | Complete the entire smoke-test method |
| AM4-48 | Correct navigation with incorrect test-plan expansion | Preserve independent expansion failure |

### 11.5 Evidence and previous amendments

| ID | Scenario | Expected outcome |
|---|---|---|
| AM4-49 | Successful corrected smoke action | Retain all three mandatory evidence attachments |
| AM4-50 | Failure before navigation discovery completes | Preserve applicable diagnostic attachments |
| AM4-51 | Failure following activation | Preserve pre-activation and post-activation diagnostics |
| AM4-52 | No `TabBar` exists but alternate button presentation exists | Diagnostic inventory describes actual alternate presentation |
| AM4-53 | Existing two-method smoke inventory | Preserve exact expected method set |
| AM4-54 | Genuine failed navigation action with otherwise valid evidence | Preserve XCTest failure precedence |
| AM4-55 | Successful navigation followed by an attachment identity mismatch | Preserve downstream rejection |
| AM4-56 | Existing Amendment 1 regression coverage | Preserve existing outcomes |
| AM4-57 | Existing Amendment 2 regression coverage | Preserve existing outcomes |
| AM4-58 | Existing Amendment 3 regression coverage | Preserve existing outcomes |
| AM4-59 | Synthetic Try 6 evidence containing a historical iPhone copy and multiple genuine iPad failures | Preserve the independent failures and checkpoint ambiguity |
| AM4-60 | Complete synthetic three-platform verification workflow | Correct independent navigation and evidence attribution |

### 11.6 Regression implementation requirements

Reproduce the original Try 6 discovery failure using a controlled synthetic accessibility hierarchy representing the observed physical iPad.

The reproduction shall include:

1. A successful proof-only banner.
2. No conventional `TabBar`.
3. A common navigation container.
4. Four sibling button branches.
5. Matching nested representations.
6. Initial Roster selection.
7. An independently valid test-plan expansion environment.
8. The original four missing-area assertions.
9. The original zero-candidate Results assertion.
10. Successful navigation discovery through the corrected implementation.
11. Exactly one logical Results control.
12. Exactly one actual activation request in the test fixture.
13. Independent selected-state and Results content verification.
14. Successful completion of the subsequent runtime identity verification.

Elements representing successful post-activation behavior shall be explicitly identified as synthetic assumptions until confirmed on physical hardware.

Exercise the real production navigation resolution logic and smoke-test implementation wherever technically possible.

Use the established temporary XCTest spy or equivalent controlled testing infrastructure where appropriate.

A standalone duplicate implementation of the proposed resolver tested in isolation is insufficient.

Include negative controls demonstrating that the verification would detect:

- An unconditional global button lookup.
- First-match ambiguity suppression.
- Label-only deduplication.
- Frame-only deduplication.
- Duplicate activation.
- Removal of the selected-state assertion.
- Replacement of the selected-state assertion with a content check.
- Loss of mandatory attachments.
- Loss of failure diagnostics.

Exercise the relevant existing parent-plan regression scenarios, including smoke failure precedence, expected method inventory, build attribution, attachment verification, result discovery, checkpoint handling and redaction.

Follow the approved temporary verification infrastructure requirements.

Use an isolated fresh temporary verification directory under the applicable `.tmp/r2/` structure.

Do not introduce an unauthorized permanent testing framework or additional counted owner-facing smoke-test methods.

Clearly distinguish:

- Executed portable logic tests.
- Synthetic accessibility hierarchy tests.
- Synthetic XCTest execution.
- Actual Apple SDK compilation.
- Simulator verification.
- Physical-device execution.

A synthetic test or Linux compilation shall never be represented as verification of actual iPadOS accessibility behavior.

## 12. Historical execution and evidence preservation

Attempt 3, Try 6 is historical owner execution evidence.

At the time of diagnosis:

- The iPad build checkpoint had been issued.
- The iPad build had been accepted.
- The strict preflight had completed successfully.
- One iPad test checkpoint had been recorded.
- Three genuine failed iPad `.xcresult` bundles were present.
- One independently attributable historical iPhone result copy was present.
- Successful ingestion of the newly failed iPad results had not been established.

The historical iPhone copy had already been recognized under Amendment 3.

The three failed iPad executions are independent adverse evidence.

Preserve their existing contents and chronological relationship.

Do not assume that a single test checkpoint can be safely associated with multiple genuinely new result bundles.

Do not:

- Delete, move or modify historical bundles.
- Manufacture additional historical checkpoints.
- Associate multiple actions arbitrarily with the same checkpoint.
- Reclassify the iPhone duplicate.
- Convert unassociated results into passing evidence.
- Clear genuine XCTest failures.
- Represent the navigation failure as an application compilation failure.
- Reuse Try 6 evidence to qualify a corrected revision.
- Retroactively award X1 verification credit.

The owner may record existing failures through the original execution environment and established recovery procedure.

Where the original activation remains valid and ingestion is outstanding, the applicable owner command is:

```sh
swift run lisa-verify read-xcresult "$RUN" OV-APPLE-X1-03
```

Follow it separately with:

```sh
swift run lisa-verify report "$RUN"
```

A nonzero ingestion exit does not establish absence of recorded failures.

Multiple genuine outputs may leave the original test checkpoint outstanding.

Preserve that ambiguity and use the appropriate diagnostic export procedure.

Do not use `--no-bundle`, reconciliation of a single truncated output, explicit selection of a preferred bundle or another test execution to conceal the multiple observed failures.

If the original trusted execution environment is unavailable, preserve the remaining evidence and follow the existing trusted diagnostic recovery procedure.

## 13. Future owner verification

Following the correction, the owner shall use a fresh verification try associated with the corrected source revision.

Remain within Attempt 3 unless the governing owner verification procedure independently requires otherwise.

Use the next unused try number, expected to be Try 7 if it remains unused.

All three destinations shall be qualified within the same corrected run.

The physical iPad verification shall establish:

1. Successful preparation and build attribution.
2. Successful handling of any eligible historical result copies.
3. Successful strict preflight.
4. Successful proof application launch.
5. Successful discovery of all four navigation areas.
6. Exactly one logical Results navigation control.
7. Actual successful Results activation.
8. Independently confirmed Results selection.
9. Successful Results header and context-field verification.
10. Successful complete runtime build identity extraction.
11. Successful independent test-plan expansion.
12. Successful smoke-result ingestion.
13. Successful installation verification and E-2 qualification.

If any functional assertion fails, preserve the evidence and stop the affected qualification path.

A genuine smoke-test failure shall not be resolved by switching between Xcode-window and CLI execution.

Both workflows use the same owner verification UI test implementation.

Do not require the owner to change the device model, screen resolution, preferred orientation, accessibility settings or application navigation layout merely to accommodate an incorrect query.

## 14. Documentation requirements

Review and update the relevant documentation and governed development records, including:

- `Harness/docs/SETUP-APPLE.md`
- `Harness/docs/RESULTS.md`
- `Harness/README.md`, where applicable.
- `docs/DECISIONS.md`
- `docs/VERIFICATION-SCENARIOS.md`
- `R2-CHECKPOINT.md`

Record the observed failure of assumption A-11 for the physical iPad presentation.

Preserve the distinction between the confirmed navigation discovery defect and the still-unverified post-activation properties associated with A-9, A-10 and A-16.

Document:

- The supported navigation discovery strategies.
- The distinction between accessibility representations and logical navigation controls.
- The uniqueness and operability requirements.
- The independent selected-state requirement.
- The applicable failure diagnostics.
- The appropriate response to a failed UI navigation assertion.
- The requirement to ingest genuine failures before stopping a qualification path where the original environment permits.
- The prohibition against issuing repeated uncheckpointed test actions.
- The distinction between a harness navigation failure and an underlying proof application failure.
- The remaining physical iPad verification requirements.

Record the relevant D-78 clarification and the execution of Section 15's existing contingency.

Preserve the original approved plan and all three preceding amendments as historical governing documents.

Follow existing checkpoint and verification-record conventions.

## 15. Scope exclusions

This amendment does not authorize:

- General Lisa feature development.
- Resumption of paused M3 development.
- Changes to unrelated R1 or R2 behavior.
- Redesign of the proof application's functional navigation.
- Removal of existing required smoke assertions.
- Reduction of smoke-test coverage.
- Relaxation of selected-state verification.
- Relaxation of logical uniqueness.
- Relaxation of runtime identity verification.
- Relaxation of cross-device result attribution.
- Relaxation of checkpoint requirements.
- Modification of historical owner evidence.
- Automatic X1 acceptance.
- Changes to the pending Design A policy decisions.
- Live account or external service access.
- Access to personal credentials.
- Unapproved physical-device execution.
- GitHub writes, pushes, pull requests or remote repository modification.

Any genuinely necessary change outside this scope shall be separately identified for owner review.

## 16. Completion criteria

The amendment implementation may be reported complete only when:

1. The amendment has been stored and separately recorded.
2. The observed defect has been independently evaluated.
3. The original discovery failure has been reproduced with a controlled fixture.
4. The observed nested iPad accessibility presentation is supported.
5. The conventional iPhone navigation path remains operational under applicable regression verification.
6. The existing macOS navigation path remains preserved.
7. All four required navigation areas remain independently verified.
8. Exactly one logical Results navigation control is required.
9. Genuine navigation ambiguity remains rejected.
10. Actual activation and independent selected-state verification remain mandatory.
11. The Results header, context fields and complete runtime identity remain independently verified.
12. The existing test inventory and attachment requirements remain intact.
13. Failure diagnostics support the alternate accessibility presentation.
14. Applicable regression verification has been completed and accurately reported.
15. Amendments 1, 2 and 3 retain their existing requirements and behavior.
16. Relevant documentation and development records have been updated.
17. Historical owner evidence has remained untouched.
18. Outstanding physical-platform verification has been explicitly identified.

Implementation completion and owner verification completion remain separate statuses.

Successful development-side regression verification shall not grant X1 owner verification credit.
