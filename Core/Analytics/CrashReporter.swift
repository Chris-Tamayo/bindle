import Foundation
import MetricKit

/// Apple's MetricKit hands the app crash and hang diagnostics, usually on
/// the next launch. We forward them to our own backend; no third-party SDK.
final class CrashReporter: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    private let analytics: Analytics

    init(analytics: Analytics) {
        self.analytics = analytics
        super.init()
        MXMetricManager.shared.add(self)
    }

    deinit {
        MXMetricManager.shared.remove(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let reports = payloads
            .filter { !($0.crashDiagnostics ?? []).isEmpty || !($0.hangDiagnostics ?? []).isEmpty }
            .map { $0.jsonRepresentation() }
        guard !reports.isEmpty else { return }
        Task { [analytics] in
            for report in reports { await analytics.reportCrash(report) }
        }
    }
}
