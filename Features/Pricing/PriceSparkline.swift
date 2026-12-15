import Charts
import SwiftUI

/// A small line of a price's history under its row on card detail (PRD v1.1:
/// price-history sparkline). No axes, no interaction: the summary says how
/// much it moved and since when, and the note says how often it was sampled.
struct PriceSparkline: View {
    let trend: PriceTrend
    /// "TCGplayer · Holofoil", for VoiceOver.
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            Chart(Array(trend.points.enumerated()), id: \.offset) { entry in
                LineMark(
                    x: .value("Day", entry.element.day),
                    y: .value("Price", NSDecimalNumber(decimal: entry.element.marketPrice).doubleValue)
                )
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .foregroundStyle(BindleColor.ink)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: yDomain)
            .chartLegend(.hidden)
            .frame(height: 36)
            // The line is one element; the summary and note below read as themselves.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Price history, \(title)")
            .accessibilityValue(trend.spokenSummary)
            .accessibilityIdentifier("price.sparkline")
            Text(trend.summary)
                .font(BindleFont.meta(.semibold).monospacedDigit())
                .foregroundStyle(BindleColor.ink)
                .accessibilityIdentifier("price.trend")
            Text(PriceTrend.samplingNote)
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
        }
        .padding(.bottom, BindleSpacing.xxs)
    }

    /// The line's own range with a little room, so small moves still show.
    private var yDomain: ClosedRange<Double> {
        let values = trend.values
        let low = values.min() ?? 0, high = values.max() ?? 1
        let pad = max((high - low) * 0.1, high * 0.01, 0.01)
        return (low - pad)...(high + pad)
    }
}
