import IOKit.ps
import SwiftUI

struct Battery: Equatable {
    let percent: Int
    let charging: Bool
    let plugged: Bool
    static func current() -> Self? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard let row = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                row["Type"] as? String == "InternalBattery", let n = row["Current Capacity"] as? Int,
                let total = row["Max Capacity"] as? Int, total > 0
            else { continue }
            return Battery(
                percent: max(0, min(100, n * 100 / total)), charging: row["Is Charging"] as? Bool == true,
                plugged: row["Power Source State"] as? String == "AC Power")
        }
        return nil
    }
}

struct BatteryLine: View {
    let state: Battery
    let tint: Color
    let pulse: Bool
    private var description: String {
        state.charging ? tr("Заряжается") : state.plugged ? tr("От сети") : tr("От батареи")
    }
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: state.plugged ? "bolt.fill" : "battery.50percent").foregroundStyle(tint)
                .symbolEffect(.pulse, options: .repeating, isActive: pulse && state.charging)
            Text(description).foregroundStyle(.secondary)
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.14))
                Capsule().fill(tint).frame(width: g.size.width * Double(state.percent) / 100)
            }.frame(height: 4)
            Text("\(state.percent)%").monospacedDigit().foregroundStyle(tint)
        }.font(.system(size: 11, weight: .medium))
    }
}

struct GaugeRing: View {
    let fraction: Double?
    let color: Color
    let icon: String
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.13), lineWidth: 4)
            Circle().trim(from: 0, to: min(1, max(0, fraction ?? 0))).stroke(
                color, style: StrokeStyle(lineWidth: 4, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
            Image(systemName: icon).foregroundStyle(color)
        }.frame(width: 36, height: 36).padding(3)
    }
}
