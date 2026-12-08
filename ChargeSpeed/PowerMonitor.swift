import Foundation

/// 负责持续采集电源/充电数据，定时生成快照
actor PowerMonitor {
    private var task: Task<Void, Never>?
    private let interval: TimeInterval
    private let onSnapshot: @Sendable (PowerSnapshot) -> Void

    init(interval: TimeInterval = 0.25, onSnapshot: @escaping @Sendable (PowerSnapshot) -> Void) {
        self.interval = interval
        self.onSnapshot = onSnapshot
    }

    func start() {
        guard task == nil else { return }
        task = Task {
            while !Task.isCancelled {
                let snapshot = await capture()
                onSnapshot(snapshot)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func capture() async -> PowerSnapshot {
        let date = Date()
        let raw = IOKitBattery.rawPowerSourceProperties()
        let powerSource = IOKitBattery.powerSourceDescription()
        let adapterDetails = IOKitBattery.adapterDescription()
        let sensors = HIDSensors.readAll()
        let chargeStatus = IOKitBattery.chargeStatusInfo()

        return PowerSnapshot(
            date: date,
            raw: raw,
            powerSource: powerSource,
            adapterDetails: adapterDetails,
            sensors: sensors,
            chargeStatus: chargeStatus
        )
    }
}
