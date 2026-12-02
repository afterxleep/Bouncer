//
//  RuleListComponents.swift
//  Bouncer
//
//  The pieces of the rule list: a rule as a row, what it has caught, and the
//  lane's activity summary.
//

import SwiftUI

// MARK: - Rule row

/// A rule as a list row. The category icon only appears where it tells you
/// something: inside the Junk and Safe lanes every rule shares one destination,
/// so the row spends the width on the rule itself.
struct RuleRow: View {
    let filter: Filter
    /// True where destination differs row to row.
    var showsCategory: Bool = false
    /// What this rule has caught. Absent in previews and the import sheet.
    var activity: RuleActivity? = nil
    /// Import rows aren't navigable, so they don't get a disclosure mark.
    var showsChevron: Bool = true
    /// Shared chart scale for the lane this row is in.
    var peak: Int = 1
    /// The plan doesn't cover this rule, so the filter skips it for now.
    var isPaused: Bool = false

    private var category: Category { filter.category }

    private var detail: [LocalizedStringKey] {
        var parts: [LocalizedStringKey] = [filter.type.shortTitle]
        if filter.useRegex { parts.append("MODIFIER_REGEX") }
        if filter.caseSensitive { parts.append("MODIFIER_CASE_SENSITIVE") }
        return parts
    }

    var body: some View {
        HStack(spacing: Metrics.m) {
            if showsCategory {
                CategoryIcon(category: category)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(filter.displayPhrase)
                    .font(filter.useRegex ? .body.monospaced() : .body)
                    .foregroundStyle(isPaused ? Stage.secondary : Stage.label)
                    .lineLimit(1)
                    .truncationMode(.tail)

                // Paused goes on its own line so it can't squeeze the rule's
                // name, whatever the text size.
                if isPaused {
                    HStack(spacing: 4) {
                        Image(systemName: "pause.circle.fill")
                        Text("RULE_PAUSED")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Stage.secondary)
                }
                // Long pairs ("Other Transactions • Message text") drop the
                // match details rather than truncating.
                ViewThatFits(in: .horizontal) {
                    detailLine(includesDetails: true)
                    detailLine(includesDetails: false)
                }
            }

            Spacer(minLength: Metrics.s)

            if !isPaused, let activity {
                CatchReadout(activity: activity, tint: category.tint, peak: peak)
            }

            if showsChevron {
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Stage.quaternary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func detailLine(includesDetails: Bool) -> some View {
        HStack(spacing: 5) {
            if showsCategory {
                Text(category.title)
                    .foregroundStyle(category.tint)
                if includesDetails {
                    Circle().frame(width: 2.5, height: 2.5)
                }
            }
            if includesDetails || !showsCategory {
                ForEach(Array(detail.enumerated()), id: \.offset) { index, part in
                    if index > 0 {
                        Circle().frame(width: 2.5, height: 2.5)
                    }
                    Text(part)
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(Stage.secondary)
        .lineLimit(1)
    }
}

/// A category's symbol on a soft fill of its own colour.
struct CategoryIcon: View {
    let category: Category

    @ScaledMetric(relativeTo: .body) private var size = Metrics.rowIconSize

    var body: some View {
        Image(systemName: category.symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(category.tint)
            .frame(width: size, height: size)
            .background(Stage.fill(category.tint), in: .circle)
            .accessibilityHidden(true)
    }
}

// MARK: - Activity

/// What a rule has caught in the reporting window, with the same window drawn
/// underneath as a sparkline. One time frame everywhere — the summary, the row
/// number and the chart all describe the last 30 days, so the figures on screen
/// can be added up and still agree.
struct CatchReadout: View {
    let activity: RuleActivity
    let tint: Color
    /// The busiest bucket anywhere in this lane. Every row is drawn to the same
    /// scale, so a taller bar always means more messages — normalising each row
    /// to its own peak made a rule with 96 matches out draw one with 179.
    let peak: Int

    private var today: Int { RuleActivityStore.dayIndex() }
    private var count: Int { activity.recentTotal(endingOn: today) }
    private var history: [Int] { activity.history(endingOn: today) }

    var body: some View {
        Group {
            if count == 0 {
                Text("CATCH_NONE")
                    .font(.footnote)
                    .foregroundStyle(Stage.tertiary)
            } else {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(count, format: .number)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                        .contentTransition(.numericText())
                    Sparkline(values: history, tint: tint, bucketSize: 3, peak: peak)
                        .frame(width: 64, height: 16)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement()
        .accessibilityLabel(count == 0 ? Text("CATCH_NONE") : Text("CATCH_TOTAL \(count)"))
    }
}

/// A bar chart small enough to live in a row. Thirty daily values in 74pt gave
/// 2.5pt slivers that read as noise, so days are paired into 15 buckets with
/// bars wide enough to see. Empty buckets keep a minimum tick in the same hue,
/// so the baseline is a continuous rhythm rather than a grey dotted line.
struct Sparkline: View {
    let values: [Int]
    let tint: Color
    var bucketSize: Int = 2
    /// Scale to a shared maximum when several charts are meant to be compared.
    var peak: Int? = nil
    /// How strongly empty buckets are drawn. The bigger the chart, the more the
    /// baseline needs to be visible for the gaps to read as data.
    var emptyOpacity: Double = 0.18
    var minimumBarHeight: CGFloat = 2.5

    private var buckets: [Int] {
        stride(from: 0, to: values.count, by: bucketSize).map { start in
            values[start..<min(start + bucketSize, values.count)].reduce(0, +)
        }
    }

    var body: some View {
        let data = buckets
        let scale = max(peak ?? data.max() ?? 1, 1)
        GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(data.enumerated()), id: \.offset) { _, value in
                    // Gamma the ratio so small but non zero days clear the
                    // minimum bar height instead of flattening into it.
                    let ratio = pow(CGFloat(value) / CGFloat(scale), 0.6)
                    // A small fixed radius rather than a capsule: at chart
                    // height a fully rounded bar turns into a lozenge and stops
                    // reading as a measurement.
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(value == 0 ? tint.opacity(emptyOpacity) : tint)
                        .frame(maxWidth: 12)
                        .frame(height: max(minimumBarHeight, proxy.size.height * ratio))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// The lane's last 30 days: a headline figure, a wide chart, and — the one
/// thing here the user couldn't work out for themselves — which rules have
/// caught nothing.
struct LaneSummary: View {
    let scope: RuleScope
    let history: [Int]
    /// Rules in this lane that haven't matched anything in the window.
    let idleRules: [Filter]

    private var total: Int { history.reduce(0, +) }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text(total, format: .number)
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                    .foregroundStyle(scope.tint)
                    .contentTransition(.numericText())
                Text("LANE_WINDOW_CAPTION")
                    .font(.footnote)
                    .foregroundStyle(Stage.secondary)
            }
            .accessibilityElement(children: .combine)

            Sparkline(values: history, tint: scope.tint, bucketSize: 1,
                      emptyOpacity: 0.28, minimumBarHeight: 3)
                .frame(height: 44)

            if !idleRules.isEmpty {
                Label {
                    Text(idleRules.count == 1
                         ? "LANE_IDLE_ONE \(idleRules[0].displayPhrase)"
                         : "LANE_IDLE_MANY \(idleRules.count)")
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                }
                .font(.footnote)
                .foregroundStyle(Stage.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Metrics.xs)
        .animation(.smooth(duration: 0.3), value: total)
    }
}

// MARK: - Plan

/// How much of the free plan is used, and the way out of it.
struct FreePlanMeter: View {
    let used: Int
    let limit: Int
    let onUpgrade: () -> Void

    var body: some View {
        Button(action: onUpgrade) {
            HStack(spacing: Metrics.m) {
                VStack(alignment: .leading, spacing: Metrics.s) {
                    Text(used > limit ? "PLAN_USAGE_OVER \(used) \(limit)" : "PLAN_USAGE \(used) \(limit)")
                        .font(.subheadline)
                        .foregroundStyle(Stage.label)
                    // A lapsed subscriber can hold more rules than the plan
                    // allows; the bar is simply full.
                    ProgressView(value: Double(min(used, limit)), total: Double(limit))
                        .tint(used >= limit ? Brand.junk : Brand.tint)
                    Text("PLAN_UPGRADE")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.tint)
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Stage.quaternary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Metrics.xs)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rules.plan")
    }
}

#Preview {
    List {
        Section {
            LaneSummary(scope: .junk, history: (0..<30).map { $0 % 7 }, idleRules: [])
        }
        Section {
            RuleRow(filter: Filter(id: UUID(), phrase: "free bitcoin",
                                   type: .sender, action: .junk))
            RuleRow(filter: Filter(id: UUID(), phrase: "^WIN.*$", type: .message,
                                   action: .promotion, subAction: .promotionOffers,
                                   useRegex: true, caseSensitive: true),
                    showsCategory: true)
        }
    }
}
