import SwiftUI

struct ContentView: View {
    @StateObject private var monitor = PowerMonitor()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showProfiles = false
    @State private var showSensors = false
    @State private var showPowerd = false
    @State private var showAdapterRaw = false
    @State private var showIOKit = false
    @State private var showSmartRaw = false

    var body: some View {
        NavigationStack {
            List {
                if let error = monitor.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
                if let snap = monitor.snapshot {
                    heroSection(snap)
                    smartChargeSection()
                    chargingSection(snap)
                    adapterSection(snap)
                    thermalSection(snap)
                    telemetrySection(snap)
                    chargerSection(snap)
                    rawSection(snap)
                }
            }
            .listSectionSpacing(.compact)
            .environment(\.defaultMinListRowHeight, 34)
            .navigationTitle("ChargeSpeed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = monitor.rawDump()
                    } label: {
                        Label("复制原始数据", systemImage: "doc.on.doc")
                    }
                }
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            monitor.start()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            monitor.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { monitor.start() } else { monitor.stop() }
        }
    }

    // MARK: Hero

    @ViewBuilder
    private func heroSection(_ snap: PowerSnapshot) -> some View {
        Section {
            VStack(spacing: 6) {
                Text(snap.statusText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(statusColor(snap))
                if monitor.isThermalStateHigh {
                    Label(monitor.thermalState == .critical
                          ? "温度状态严重 · 性能已下降"
                          : "温度状态偏高 · 性能可能下降",
                          systemImage: "thermometer.high")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                } else if let t = snap.batteryTemperatureC, t >= Self.batteryHotC {
                    Label(String(format: "电池过热 · %.1f °C", t), systemImage: "thermometer.high")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                }
                if snap.mayReadHalf {
                    Label("约 30 W 以上，18 Pro Max 机型读数约为 USB-C 表的一半，详见 README。",
                          systemImage: "exclamationmark.triangle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }

                if let primary = snap.primaryWatts {
                    bigNumber(watts(primary.value, signed: true))
                    Text(primary.label)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if let est = monitor.estimate {
                    bigNumber(watts(est.watts, signed: true))
                    Text("按电量百分比估算 · \(est.steps) 次变化 · 历时 \(Int(est.window / 60))分 \(Int(est.window) % 60)秒")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    bigNumber("—")
                    Text(!snap.externalConnected ? "电池供电 · 无放电传感器可读"
                         : snap.isCharging ? "测量中… 需两次电量变化" : "无可用电源传感器")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 20) {
                    if snap.externalConnected, snap.chargerInputWatts != nil, let b = snap.batteryWatts {
                        stat("进入电池", watts(b, signed: true))
                    }
                    if let v = snap.usbInputVoltage, let i = snap.usbInputCurrent, v > 0.5 {
                        stat("输入", String(format: "%.2f V · %.2f A", v, i))
                    } else if snap.isWirelessInput, let v = snap.wirelessInputVoltage {
                        stat("线圈电压", String(format: "%.2f V", v))
                    }
                    if let load = snap.systemLoad_mW {
                        stat("系统负载", watts(Double(load) / 1000))
                    }
                    if let loss = snap.adapterEfficiencyLoss_mW {
                        stat("损耗", watts(Double(loss) / 1000))
                    }
                    if snap.primaryWatts != nil, let est = monitor.estimate {
                        stat("百分比速率", watts(est.watts, signed: true))
                    } else if snap.primaryWatts == nil,
                              let implied = snap.impliedWattsFromETA(batteryWattHours: monitor.batteryWattHours) {
                        stat("按充满时间推算", watts(implied))
                    }
                }

                if monitor.history.count > 1 {
                    Sparkline(values: monitor.history)
                        .frame(height: 32)
                        .padding(.top, 2)
                }

                HStack {
                    if let p = snap.percent {
                        Label("\(p)%", systemImage: batteryIcon(p, charging: snap.isCharging))
                    }
                    if let m = snap.timeRemainingMinutes {
                        Text("· \(m / 60)时 \(m % 60)分 \(snap.isCharging ? "至充满" : "剩余")")
                    }
                    if snap.lowPowerMode {
                        Text("· 低电量模式")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)

                if snap.externalConnected, let adapter = snap.adapterSummary {
                    Text(adapter)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                if let peak = monitor.peak {
                    HStack(spacing: 8) {
                        Text("峰值 \(watts(peak.watts))")
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                        Button("重置") { monitor.resetPeak() }
                            .font(.caption2)
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                    .padding(.top, 4)
                    Text([peak.label, peak.adapter, peak.date.formatted(date: .abbreviated, time: .shortened)]
                            .compactMap { $0 }.joined(separator: " · ") + " · 每次充电自动重置")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
        }
    }

    private func bigNumber(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 54, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    // MARK: Charging intelligence (only when there is something to say)

    @ViewBuilder
    private func smartChargeSection() -> some View {
        let sc = monitor.smartCharge
        let snap = monitor.snapshot
        let hasDirectData = (sc?.available ?? false) || snap?.chargeStatus != nil
        let hasHold = (snap?.holdIsInferred ?? false) || monitor.lastHold != nil
        if hasDirectData || hasHold {
            Section("充电智能") {
                if let snap, let cs = snap.chargeStatus {
                    row("充电状态 (powerd)", snap.chargeStatusText ?? "?")
                    ForEach(cs.keys.sorted().filter { $0 != "chargeStatus" }, id: \.self) { key in
                        row(key, String(describing: cs[key]!))
                    }
                }
                if let snap, snap.holdIsInferred, let p = snap.percent {
                    row("检测到保持充电", "在 \(p)%（推断）")
                }
                if let hold = monitor.lastHold {
                    row("上次保持", "\(hold.percent)% · \(hold.start.formatted(date: .abbreviated, time: .shortened))" + (hold.end == nil ? " · 持续中" : ""))
                    Text(holdInterpretation(hold.percent))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let sc, sc.available {
                    row("优化电池充电", onOff(sc.obcEnabled) + (sc.obcEngaged == 1 ? " · 当前保持中" : ""))
                    row("充电上限", sc.mclEnabled == 1
                        ? "开启 · \(sc.mclLimit)%"
                        : onOff(sc.mclEnabled) + (sc.mclLimit > 0 ? "（上次 \(sc.mclLimit)%）" : ""))
                    if sc.deocSupported || sc.deocEnabled > 0 {
                        row("清洁能源充电 (DEoC)", onOff(sc.deocEnabled))
                    }
                    row("当前上限", sc.currentChargeLimit >= 0 ? "\(sc.currentChargeLimit)%" : nil)
                    row("已生效上限", sc.engagedChargeLimit >= 0 && sc.engagedChargeLimit != sc.currentChargeLimit ? "\(sc.engagedChargeLimit)%" : nil)
                    row("建议上限", sc.recommendedChargeLimit > 0 ? "\(sc.recommendedChargeLimit)%" : nil)
                    row("允许手动覆盖", sc.chargingOverrideAllowed >= 0 ? (sc.chargingOverrideAllowed == 1 ? "是" : "否") : nil)
                    row("预计充满时间", sc.fullChargeDeadline.map { $0.formatted(date: .abbreviated, time: .shortened) })
                    row("界面状态", sc.uiState >= 0 ? "\(sc.uiState)" : nil)
                    row("支持情况", "OBC \(sc.obcSupported ? "✓" : "✗") · 上限 \(sc.mclSupported ? "✓" : "✗") · DEoC \(sc.deocSupported ? "✓" : "✗")")
                    if let raw = sc.rawStatus as? [String: Any], !raw.isEmpty {
                        DisclosureGroup("智能充电状态 (\(raw.count))", isExpanded: $showSmartRaw) {
                            ForEach(raw.keys.sorted(), id: \.self) { key in
                                rawRow(key, raw[key]!)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Charging

    @ViewBuilder
    private func chargingSection(_ snap: PowerSnapshot) -> some View {
        if snap.batteryWatts != nil || snap.batteryVoltage != nil || snap.cycleCount != nil {
            Section("充电") {
                row("进入电池", snap.batteryWatts.map { watts($0, signed: true) })
                row("电池", snap.batteryVoltage.map { v in
                    snap.batteryCurrent.map { String(format: "%.3f V · %.3f A", v, $0) } ?? String(format: "%.3f V", v)
                })
                row("功率（平均）", snap.averageBatteryWatts.map { watts($0, signed: true) })
                row("电量", zip(snap.rawCurrentCapacity_mAh, snap.rawMaxCapacity_mAh).map { "\($0) / \($1) mAh" })
                row("设计容量", snap.designCapacity_mAh.map { "\($0) mAh" })
                row("健康度", snap.healthPercent.map { String(format: "%.1f%%", $0) })
                row("循环次数", snap.cycleCount.map { "\($0)" })
            }
        }
    }

    // MARK: Thermals

    /// The app's own thresholds. Apple publishes no battery temperature limits; it says only that
    /// iPhone may slow or pause charging when it gets too warm.
    private static let batteryWarmC = 38.0
    private static let batteryHotC = 42.0

    @ViewBuilder
    private func thermalSection(_ snap: PowerSnapshot) -> some View {
        let high = monitor.isThermalStateHigh
        if snap.batteryTemperatureC != nil || snap.chargerTemperatureC != nil || snap.pmuDieMaxTemperatureC != nil {
            Section("温度") {
                row("温度状态", thermalName(monitor.thermalState).capitalized,
                    color: high ? .red : (monitor.thermalState == .fair ? .orange : nil))
                row("电池（中位）", snap.batteryTemperatureC.map { Formatting.temperature($0) },
                    color: snap.batteryTemperatureC.map { $0 >= Self.batteryHotC ? .red : ($0 >= Self.batteryWarmC ? .orange : nil) } ?? nil)
                if let hot = snap.batteryHotspot {
                    row("电池传感器 \(hot.key)", Formatting.temperature(hot.celsius))
                }
                row("充电器 (TQ0j)", snap.chargerTemperatureC.map { Formatting.temperature($0) },
                    color: high ? .red : nil)
                row("PMU 芯片（最高温）", snap.pmuDieMaxTemperatureC.map { Formatting.temperature($0) },
                    color: high ? .red : nil)
            }
        }
    }

    private func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "正常"
        case .fair: return "偏高"
        case .serious: return "严重"
        case .critical: return "危急"
        @unknown default: return "未知"
        }
    }

    // MARK: Adapter

    @ViewBuilder
    private func adapterSection(_ snap: PowerSnapshot) -> some View {
        if snap.adapter != nil {
            Section("充电器") {
                row("名称", snap.adapterName ?? snap.adapterDescription)
                row(snap.adapterIsWireless ? "上报档位" : "协商档位", snap.adapterNegotiated.map {
                    String(format: "%.1f V × %.2f A = %.0f W",
                           Double($0.voltage_mV) / 1000,
                           Double($0.current_mA) / 1000,
                           Double($0.voltage_mV) * Double($0.current_mA) / 1_000_000)
                } ?? snap.adapterWatts.map { "\($0) W" })
                row("无线充电", snap.adapterIsWireless ? "是" : nil)
                let profiles = snap.adapterProfiles
                if profiles.count > 1 {
                    DisclosureGroup("全部档位 (\(profiles.count))", isExpanded: $showProfiles) {
                        ForEach(profiles, id: \.index) { p in
                            row((p.index == snap.adapterActiveProfile ? "▶ " : "") + "档位 \(p.index)",
                                p.isReported
                                ? String(format: "%.1f V × %.2f A = %.0f W",
                                         Double(p.voltage_mV) / 1000,
                                         Double(p.current_mA) / 1000,
                                         Double(p.voltage_mV) * Double(p.current_mA) / 1_000_000)
                                : "iOS 未上报数值")
                        }
                    }
                }
            }
        }
    }

    // MARK: macOS-only registry sections

    @ViewBuilder
    private func chargerSection(_ snap: PowerSnapshot) -> some View {
        if snap.chargerData != nil {
            Section("充电器数据") {
                row("充电电流", snap.chargingCurrent_mA.map { "\($0) mA" })
                row("充电电压", snap.chargingVoltage_mV.map { String(format: "%.3f V", Double($0) / 1000) })
                row("未充电原因", snap.notChargingReason.map { "\($0)" })
            }
        }
    }

    @ViewBuilder
    private func telemetrySection(_ snap: PowerSnapshot) -> some View {
        let rows = snap.telemetryRows
        if !rows.isEmpty {
            Section("电源遥测") {
                ForEach(rows, id: \.key) { r in
                    row(r.key, formatTelemetry(key: r.key, value: r.value))
                }
            }
        }
    }

    // MARK: Raw

    @ViewBuilder
    private func rawSection(_ snap: PowerSnapshot) -> some View {
        Section("原始数据") {
            if !snap.sensors.isEmpty {
                DisclosureGroup("全部传感器 (\(snap.sensors.count))", isExpanded: $showSensors) {
                    ForEach(snap.sensors.sorted { $0.name < $1.name }) { r in
                        row(r.name, r.formatted)
                    }
                }
            }
            if let ps = snap.powerSource {
                DisclosureGroup("powerd (\(ps.count))", isExpanded: $showPowerd) {
                    ForEach(ps.keys.sorted(), id: \.self) { key in
                        row(key, String(describing: ps[key]!))
                    }
                }
            }
            if let ad = snap.adapter {
                DisclosureGroup("充电器详情 (\(ad.count))", isExpanded: $showAdapterRaw) {
                    ForEach(ad.keys.sorted(), id: \.self) { key in
                        rawRow(key, ad[key]!)
                    }
                }
            }
            DisclosureGroup("IOKit 属性 (\(snap.raw.count))", isExpanded: $showIOKit) {
                ForEach(snap.raw.keys.sorted(), id: \.self) { key in
                    rawRow(key, snap.raw[key]!)
                }
            }
        }
    }

    // MARK: Small views

    private func row(_ label: String, _ value: String?, color: Color? = nil) -> some View {
        Group {
            if let value {
                HStack {
                    Text(label)
                    Spacer()
                    Text(value)
                        .foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
                        .fontWeight(color == nil ? .regular : .semibold)
                        .monospacedDigit()
                }
                .font(.callout)
                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
            }
        }
    }

    private func rawRow(_ key: String, _ value: Any) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(key).font(.caption.bold())
            Text(String(describing: value).prefix(400))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(6)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.headline).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Formatting

    private func watts(_ w: Double, signed: Bool = false) -> String {
        let s = String(format: "%.2f W", abs(w))
        if signed && w < -0.005 { return "−" + s }
        return s
    }

    private func formatTelemetry(key: String, value: Int) -> String {
        let k = key.lowercased()
        if k.contains("energy") { return String(format: "%.2f Wh", Double(value) / 1000) }
        if k.contains("power") || k.contains("load") || k.contains("loss") { return String(format: "%.2f W", Double(value) / 1000) }
        if k.contains("current") { return "\(value) mA" }
        if k.contains("voltage") { return String(format: "%.3f V", Double(value) / 1000) }
        return "\(value)"
    }

    private func holdInterpretation(_ percent: Int) -> String {
        switch percent {
        case 78...82: return "80%：可能是 80% 充电上限，或优化电池充电在夜间保持。"
        case 83...97: return "\(percent)%：对应手动充电上限约 \((percent + 2) / 5 * 5)%。"
        default: return "保持电量较特殊，可能是温度限制或临时暂停。"
        }
    }

    private func onOff(_ value: Int) -> String {
        switch value {
        case 0: return "关"
        case 1: return "开"
        case -1: return "未知"
        default: return "状态 \(value)"
        }
    }

    private func statusColor(_ snap: PowerSnapshot) -> Color {
        if snap.isCharging { return .green }
        if snap.externalConnected { return .orange }
        return .secondary
    }

    private func batteryIcon(_ percent: Int, charging: Bool) -> String {
        if charging { return "battery.100percent.bolt" }
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

private func zip<A, B>(_ a: A?, _ b: B?) -> (A, B)? {
    guard let a, let b else { return nil }
    return (a, b)
}

/// Minimal line chart of recent samples.
struct Sparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let minV = min(values.min() ?? 0, 0)
            let maxV = max(values.max() ?? 1, 0.1)
            let range = max(maxV - minV, 0.1)
            let stepX = geo.size.width / CGFloat(max(values.count - 1, 1))
            let zeroY = geo.size.height * (1 - CGFloat((0 - minV) / range))

            Path { p in
                p.move(to: CGPoint(x: 0, y: zeroY))
                p.addLine(to: CGPoint(x: geo.size.width, y: zeroY))
            }
            .stroke(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

            Path { p in
                for (i, v) in values.enumerated() {
                    let pt = CGPoint(x: CGFloat(i) * stepX,
                                     y: geo.size.height * (1 - CGFloat((v - minV) / range)))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
            }
            .stroke(Color.accentColor, lineWidth: 2)
        }
    }
}

#Preview {
    ContentView()
}
