import AppKit
import ApolloShellCore
import SwiftUI

struct BarTemperatureModule: View {
    let model: SensorModel
    let options: BarTemperatureOptions
    let onOpen: () -> Void
    @Environment(\.shellStyle) private var style

    var body: some View {
        let v = model.thermal.value(options.sensor)
        let text = SensorText.temp(v, unit: TemperatureUnit.live)
        BarTile(help: v == nil ? String(localized: "No Temperature Sensors") : "\(options.sensor.title) \(text)", action: onOpen) {
            BarAxisStack(spacing: 3) {
                if options.showIcon {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SensorPaint.color(v, style: style))
                }
                Text(text)
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .onAppear { model.acquire(bar: true) }
        .onDisappear { model.release(bar: true) }
    }
}

struct BarFanModule: View {
    let model: SensorModel
    let onOpen: () -> Void

    var body: some View {
        let rpm = model.fans.first?.rpm
        BarTile(help: model.fans.isEmpty ? String(localized: "No Fans") : model.fans.map { "\($0.title) \(SensorText.rpm($0.rpm))" }
            .joined(separator: ", "), action: onOpen) {
            BarAxisStack(spacing: 3) {
                Image(systemName: "fan.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(rpm.map { $0 >= 1 } == true ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                Text(SensorText.rpmShort(rpm))
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .onAppear { model.acquire(bar: true) }
        .onDisappear { model.release(bar: true) }
    }
}

struct BarDiskModule: View {
    let model: DiskModel
    let options: BarDiskOptions
    let onOpen: () -> Void
    @Environment(\.shellStyle) private var style

    var body: some View {
        let r = model.root
        let help = r.map { String(localized: "\($0.name): \(ByteFormat.bytes(Double($0.free))) free") } ?? String(localized: "Disk")
        BarTile(help: help, action: onOpen) {
            switch options.style {
            case .ring:
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.15), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: r?.usedFraction ?? 0)
                        .stroke(style.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 9, weight: .bold))
                }
                .frame(width: 24, height: 24)
            case .percent, .free:
                BarAxisStack(spacing: 3) {
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text(r.map { options.style == .percent ? "\($0.percent)%" : DiskText.short($0.free) } ?? "–")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .onAppear { model.acquire() }
        .onDisappear { model.release() }
    }
}

enum SensorPaint {
    @MainActor
    static func color(_ c: Double?, style: ShellStyle) -> Color {
        guard let c else { return .secondary }
        switch ThermalLevel.of(c) {
        case .cool: return .primary
        case .warm: return .orange
        case .hot: return .red
        }
    }
}

struct SensorTile: View {
    let title: String
    let symbol: String
    let value: String
    var level: Double?
    @Environment(\.shellStyle) private var style

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(style.font(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(style.font(size: 15, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(SensorPaint.color(level, style: style))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(style.font(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

struct SensorTiles: View {
    let model: SensorModel
    var limit = 4

    var body: some View {
        let unit = TemperatureUnit.live
        let temps = model.thermal.ordered.filter { $0.0 != .soc || model.thermal.groups[.cpu] == nil }
        let fans = Array(model.fans.prefix(1))
        let shown = temps.prefix(max(limit - fans.count, 0))
        if shown.isEmpty, fans.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "thermometer.medium.slash").foregroundStyle(.secondary)
                Text(model.loaded ? String(localized: "No sensors on this Mac") : String(localized: "Reading sensors…"))
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 12, weight: .medium))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 6) {
                ForEach(Array(shown), id: \.0) { g, v in
                    SensorTile(title: g.title, symbol: g.symbol, value: SensorText.temp(v, unit: unit), level: v)
                }
                ForEach(fans) { f in
                    SensorTile(title: f.title, symbol: "fan.fill", value: SensorText.rpmShort(f.rpm))
                }
            }
        }
    }
}

enum DiskText {
    static func short(_ bytes: Int64) -> String {
        ByteFormat.bytes(Double(bytes)).replacingOccurrences(of: " ", with: "")
    }
}

struct UtilitiesSensorsCard: View {
    let model: SensorModel
    @Environment(\.shellStyle) private var style

    var body: some View {
        UtilitiesCard {
            VStack(alignment: .leading, spacing: CGFloat(UtilitiesMetrics.headerSpacing)) {
                UtilitiesCardHeader(kind: .sensors)
                SensorTiles(model: model)
                    .frame(height: CGFloat(UtilitiesMetrics.sensorTileHeight))
            }
        }
        .onAppear { model.acquire() }
        .onDisappear { model.release() }
    }
}

struct UtilitiesCardHeader: View {
    let kind: UtilitiesCardKind
    var trailing: String?
    var action: (() -> Void)?
    @Environment(\.shellStyle) private var style

    var body: some View {
        HStack(spacing: 6) {
            Text(kind.title)
                .font(style.font(size: 14, weight: .medium))
            Spacer(minLength: 6)
            if let trailing, let action {
                Button(trailing, action: action)
                    .buttonStyle(.plain)
                    .font(style.font(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: CGFloat(UtilitiesMetrics.headerHeight))
    }
}

struct UtilitiesDrivesCard: View {
    let model: DrivesModel
    @Environment(\.shellStyle) private var style

    var body: some View {
        let list = model.drives
        let ext = list.filter(\.ejectable)
        UtilitiesCard {
            VStack(alignment: .leading, spacing: CGFloat(UtilitiesMetrics.headerSpacing)) {
                UtilitiesCardHeader(kind: .drives, trailing: ext.count > 1 ? String(localized: "Eject All") : nil,
                                    action: { model.ejectAll() })
                VStack(spacing: CGFloat(UtilitiesMetrics.listRowSpacing)) {
                    ForEach(list.prefix(UtilitiesMetrics.driveRows)) { d in
                        HStack(spacing: 10) {
                            Image(systemName: d.ejectable ? "externaldrive.fill" : "internaldrive.fill")
                                .font(style.font(size: 14))
                                .foregroundStyle(style.accent)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(d.name).font(style.font(size: 12, weight: .semibold)).lineLimit(1)
                                    Spacer(minLength: 6)
                                    Text(String(localized: "\(ByteFormat.bytes(Double(d.free))) free"))
                                        .font(style.font(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                UsageBar(value: d.usedFraction, height: 5)
                            }
                            if d.ejectable {
                                Button { model.eject(d) } label: {
                                    Image(systemName: "eject.fill").font(style.font(size: 10, weight: .semibold))
                                        .frame(width: 24, height: 24)
                                        .background(Color.primary.opacity(0.08), in: .circle)
                                }
                                .buttonStyle(.plain)
                                .help(String(localized: "Eject \(d.name)"))
                            }
                        }
                        .frame(height: CGFloat(UtilitiesMetrics.listRowHeight))
                        .contentShape(.rect)
                        .onTapGesture { model.reveal(d) }
                    }
                    if list.isEmpty {
                        Text(String(localized: "No drives")).font(style.font(size: 12)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

struct UtilitiesMixerCard: View {
    let model: AudioMixerModel
    @Environment(\.shellStyle) private var style

    var body: some View {
        UtilitiesCard {
            VStack(alignment: .leading, spacing: CGFloat(UtilitiesMetrics.headerSpacing)) {
                UtilitiesCardHeader(kind: .mixer, trailing: model.mutes.muted.isEmpty ? nil : String(localized: "Unmute All"),
                                    action: { model.unmuteAll() })
                VStack(spacing: CGFloat(UtilitiesMetrics.listRowSpacing)) {
                    if model.state == .denied {
                        VStack(spacing: 6) {
                            Text(String(localized: "Muting apps needs the permission to capture audio."))
                                .font(style.font(size: 12)).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            Button(String(localized: "Open Privacy Settings")) { AudioMixerModel.openPrivacy() }
                                .buttonStyle(.plain)
                                .font(style.font(size: 12, weight: .semibold))
                                .foregroundStyle(style.accent)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if model.apps.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "speaker.zzz.fill").font(style.font(size: 20, weight: .light))
                            Text(String(localized: "No app is playing sound")).font(style.font(size: 12))
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ForEach(model.apps.prefix(UtilitiesMetrics.mixerRows)) { a in
                            MixerRow(app: a, muted: model.isMuted(a)) { model.toggleMute(a) }
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .onAppear { model.acquire() }
        .onDisappear { model.release() }
    }
}

private struct MixerRow: View {
    let app: AudioApp
    let muted: Bool
    let toggle: () -> Void
    @Environment(\.shellStyle) private var style

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let i = AudioMixerModel.icon(app.bundleID) {
                    Image(nsImage: i).resizable()
                } else {
                    Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            .opacity(muted ? 0.5 : 1)
            Text(AudioMixerModel.name(app.bundleID))
                .font(style.font(size: 12, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(muted ? .secondary : .primary)
            Spacer(minLength: 6)
            if app.playing, !muted {
                Image(systemName: "waveform")
                    .font(style.font(size: 11, weight: .semibold))
                    .foregroundStyle(style.accent)
                    .symbolEffect(.variableColor.iterative, options: .repeating)
            }
            Button(action: toggle) {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(style.font(size: 11, weight: .semibold))
                    .foregroundStyle(muted ? AnyShapeStyle(style.onAccent) : AnyShapeStyle(.primary))
                    .frame(width: 28, height: 24)
                    .background(muted ? AnyShapeStyle(style.accent) : AnyShapeStyle(Color.primary.opacity(0.08)), in: .capsule)
            }
            .buttonStyle(.plain)
            .help(muted ? String(localized: "Unmute \(AudioMixerModel.name(app.bundleID))")
                        : String(localized: "Mute \(AudioMixerModel.name(app.bundleID))"))
        }
        .frame(height: CGFloat(UtilitiesMetrics.listRowHeight))
    }
}

struct SensorsWidgetCard: View {
    let model: SensorModel
    let size: CGSize
    @Environment(\.shellStyle) private var style

    var body: some View {
        Card(radius: 24) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "thermometer.medium").font(style.font(size: 12, weight: .semibold)).foregroundStyle(style.accent)
                    Text(String(localized: "Sensors")).font(style.font(size: 13, weight: .semibold))
                    Spacer()
                    if let h = model.thermal.hottest {
                        Text(String(localized: "Max \(SensorText.temp(h, unit: TemperatureUnit.live))"))
                            .font(style.font(size: 11)).foregroundStyle(.secondary)
                    }
                }
                if size.height < 200 {
                    SensorTiles(model: model, limit: max(2, min(5, Int(size.width / 70))))
                } else {
                    SensorList(model: model)
                }
            }
            .padding(14)
        }
        .onAppear { model.acquire() }
        .onDisappear { model.release() }
    }
}

private struct SensorList: View {
    let model: SensorModel
    @Environment(\.shellStyle) private var style

    var body: some View {
        let unit = TemperatureUnit.live
        if !model.hasData {
            ExtraEmptyState(symbol: "thermometer.medium.slash",
                            text: model.loaded ? String(localized: "No sensors on this Mac") : String(localized: "Reading sensors…"))
        } else {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(model.thermal.ordered, id: \.0) { g, v in
                    HStack(spacing: 10) {
                        Image(systemName: g.symbol).font(style.font(size: 13)).foregroundStyle(style.accent).frame(width: 20)
                        Text(g.title).font(style.font(size: 13, weight: .medium))
                        UsageBar(value: min(max(v / 110, 0), 1), height: 5)
                        Text(SensorText.temp(v, unit: unit)).font(style.font(size: 13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(SensorPaint.color(v, style: style)).frame(width: 40, alignment: .trailing)
                    }
                }
                ForEach(model.fans) { f in
                    HStack(spacing: 10) {
                        Image(systemName: "fan.fill").font(style.font(size: 13)).foregroundStyle(style.accent).frame(width: 20)
                        Text(f.title).font(style.font(size: 13, weight: .medium))
                        UsageBar(value: f.fraction, height: 5)
                        Text(SensorText.rpm(f.rpm)).font(style.font(size: 12, weight: .semibold)).monospacedDigit()
                            .frame(width: 72, alignment: .trailing)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}
