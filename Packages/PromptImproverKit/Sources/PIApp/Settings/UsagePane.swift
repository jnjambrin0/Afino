import Foundation
import PICore
import PIDesign
import PIProviders
import SwiftUI

enum UsageText {
    static func money(_ amount: Double) -> String {
        if amount > 0 && amount < 0.000001 { return "< 0.000001 USD" }
        return amount.formatted(.number.precision(.fractionLength(2...6))) + " USD"
    }
}

struct UsagePane: View {
    let context: SettingsContext
    let model: SettingsWindowModel
    private var usage: UsageStore { context.settings.usage }

    var body: some View {
        SettingsPaneContainer(SettingsPane.usage.title) {
            TimelineView(.periodic(from: .now, by: 60)) { clock in
                let today = UsageStore.day(clock.date)
                let month = usage.days.filter { $0.day.hasPrefix(today.prefix(7)) }
                SettingsSection(footer: footer) {
                    summary(SettingsStrings.text("settings.usage.today"), month.filter { $0.day == today })
                    summary(SettingsStrings.text("settings.usage.month"), month)
                }
                if !usage.days.isEmpty {
                    SettingsSection {
                        breakdown(SettingsStrings.text("settings.usage.groups"), rows: month) { $0.provider.displayName + " · " + $0.model }
                        breakdown(SettingsStrings.text("settings.usage.days"), rows: usage.days.filter { $0.day != today }) { $0.day }
                    }
                }
            }
            SettingsSection {
                SettingsToggleRow(title: SettingsStrings.text("settings.usage.record"), subtitle: SettingsStrings.text("settings.usage.record.help"),
                                  isOn: Binding(get: { usage.enabled }, set: { usage.enabled = $0 }))
                SettingsRow(title: SettingsStrings.text("settings.usage.local"), subtitle: SettingsStrings.text("settings.usage.clear.help")) {
                    Button(SettingsStrings.text("settings.usage.clear"), action: confirmClear)
                        .buttonStyle(.ember(.secondary))
                }
            }
        }
    }

    private var footer: String {
        let start = usage.started.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(SettingsStrings.locale))
        return SettingsStrings.text("settings.usage.since", start) + (usage.hasGaps ? " " + SettingsStrings.text("settings.usage.gaps") : "")
    }

    private func breakdown(_ title: String, rows: [UsageDay], by key: (UsageDay) -> String) -> some View {
        let groups = Dictionary(grouping: rows, by: key)
        return DisclosureGroup(title) {
            ForEach(groups.keys.sorted(by: >), id: \.self) { name in
                summary(name, groups[name] ?? [])
            }
        }.settingsRowPadding()
    }

    private func summary(_ title: String, _ rows: [UsageDay]) -> some View {
        let sum = rows.reduce(0.0) { $0 + $1.amount }
        let count = rows.reduce(0) { $0 + $1.calls }
        let missing = rows.reduce(0) { $0 + $1.incomplete }
        let tokens = rows.reduce(0) { $0 + $1.tokens }
        var detail = count == 0 ? SettingsStrings.text("settings.usage.nodata") : SettingsStrings.text("settings.usage.count", count, tokens)
        if missing > 0 { detail += "\n" + SettingsStrings.text("settings.usage.pending", missing) }
        return SettingsRow(title: title, subtitle: detail) {
            Text(verbatim: count == missing && sum == 0 ? "—" : UsageText.money(sum)).monospacedDigit()
        }
    }

    private func confirmClear() {
        model.dialog = SettingsDialog(
            title: SettingsStrings.text("settings.usage.clear"), message: SettingsStrings.text("settings.usage.clear.help"),
            symbol: "chart.bar", actions: [
                .init(title: SettingsStrings.text("settings.key.cancel"), role: .cancel) {},
                .init(title: SettingsStrings.text("settings.usage.clear"), role: .destructive) { usage.clear() },
            ])
    }
}

struct RateSection: View {
    let context: SettingsContext
    @State private var viewedProvider: ProviderID?
    private var provider: ProviderID { viewedProvider ?? context.settings.provider }

    var body: some View {
        SettingsSection {
            DisclosureGroup(SettingsStrings.text("settings.rates.show")) {
                VStack(alignment: .leading, spacing: EmberDesign.Spacing.m) {
                    Text(SettingsStrings.text("settings.rates.date", context.catalog.rateDate))
                        .font(SettingsLayout.subtitleFont).foregroundStyle(.secondary)
                    EChoiceChips(
                        SettingsStrings.text("settings.engine.provider.title"),
                        options: ProviderID.allCases,
                        selection: Binding(get: { provider }, set: { viewedProvider = $0 }),
                        brand: { $0.brandMark },
                        title: \.displayName
                    ).fixedSize()
                    if provider == context.settings.provider && context.catalog.tariffs[context.settings.engineSelection.model] == nil {
                        Text(SettingsStrings.text("settings.rates.none"))
                    }
                    ForEach(context.catalog.entries(for: provider).filter { context.catalog.tariffs[$0.model] != nil }) { entry in
                        if let rate = context.catalog.tariffs[entry.model] {
                            VStack(alignment: .leading, spacing: EmberDesign.Spacing.xxs) {
                                Text(verbatim: entry.displayName).font(SettingsLayout.providerNameFont)
                                prices(rate.standard)
                                if let tier = rate.extended, let threshold = rate.threshold {
                                    Text(SettingsStrings.text("settings.rates.tier", threshold.formatted())).font(SettingsLayout.subtitleFont)
                                    prices(tier)
                                }
                            }.textSelection(.enabled)
                        }
                    }
                    if context.catalog.supportsUpdates {
                        Button(SettingsStrings.text("settings.rates.refresh")) {
                            Task { await context.catalog.refresh(manual: true) }
                        }.buttonStyle(.ember(.secondary)).disabled(context.catalog.checking)
                        if let ok = context.catalog.checkSucceeded {
                            Text(ok ? SettingsStrings.text("settings.rates.current") : SettingsStrings.text("settings.rates.failed"))
                                .font(SettingsLayout.subtitleFont)
                        }
                    }
                    Button(SettingsStrings.text("settings.rates.source", provider.displayName)) { context.openURL(Tariff.source(provider)) }
                        .buttonStyle(.link)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.settingsRowPadding()
        }
    }

    private func prices(_ rate: TokenRate) -> some View {
        VStack(alignment: .leading, spacing: EmberDesign.Spacing.xxs) {
            Text(SettingsStrings.text("settings.rates.tokens", rate.input.formatted(), rate.output.formatted()))
            Text(SettingsStrings.text("settings.rates.cache", rate.read.formatted(), rate.write.formatted(), provider == .openai ? "30 min" : "5 min"))
                .foregroundStyle(.secondary)
        }.font(SettingsLayout.subtitleFont).monospacedDigit()
    }
}
