import SwiftUI

struct ContentView: View {
    @StateObject private var model = ChargeSpeedModel()

    var body: some View {
        NavigationStack {
            List {
                Section("充电信息") {
                    LabeledContent("时间", value: model.timeString)
                    LabeledContent("电池电量", value: model.batteryPercent)
                    LabeledContent("充电功率", value: model.power)
                    LabeledContent("电压", value: model.voltage)
                    LabeledContent("电流", value: model.current)
                    LabeledContent("适配器", value: model.adapter)
                    LabeledContent("充电状态", value: model.chargeState)
                }
                Section("传感器") {
                    ForEach(model.sensors, id: \.name) { item in
                        LabeledContent(item.name, value: item.value)
                    }
                }
                Section("原始数据") {
                    Text(model.rawInfo)
                        .font(.system(size: 10, design: .monospaced))
                }
            }
            .navigationTitle("充电监控")
            .onAppear { model.start() }
            .onDisappear { model.stop() }
        }
    }
}

#Preview {
    ContentView()
}
