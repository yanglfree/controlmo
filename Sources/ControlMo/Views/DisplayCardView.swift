import ControlMoCore
import SwiftUI

/// One external display: identity, DDC capabilities and the controls it supports.
struct DisplayCardView: View {
    @ObservedObject var coordinator: DisplayCoordinator
    @ObservedObject var settings: SettingsStore
    let control: DisplayControl

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: control.info.isMain ? "display" : "display.2")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Text(control.info.name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .help(control.info.name)
                Spacer(minLength: 4)
                Circle()
                    .fill(statusColor)
                    .frame(width: 6, height: 6)
            }

            if control.isProbing {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("正在检测 DDC…")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            } else if control.hasDDC {
                if control.supportsBrightness { brightnessRow }
                if control.supportsVolume { volumeRow }
                if control.supportsInput { inputRow }
                if control.supportsPower, settings.experimentalDDCPower { powerRow }
            } else {
                Text(settings.ddcEnabled ? "此显示器未响应 DDC" : "DDC 已关闭")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Color.primary.opacity(0.045))
        )
    }

    private var statusColor: Color {
        if control.isPoweredOff { return .orange }
        return control.hasDDC ? .green : Color.secondary.opacity(0.4)
    }

    private var brightnessRow: some View {
        sliderRow(
            icon: "sun.max.fill",
            value: control.brightness
        ) { coordinator.setBrightness($0, for: control.id) }
    }

    private var volumeRow: some View {
        sliderRow(
            icon: "speaker.wave.2.fill",
            value: control.volume
        ) { coordinator.setVolume($0, for: control.id) }
    }

    private var inputRow: some View {
        HStack(spacing: 7) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(width: 12)

            Text("输入源")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            Spacer()

            Menu(control.inputSourceLabel ?? "选择") {
                ForEach(InputSource.allCases) { source in
                    Button(source.title) {
                        coordinator.setInputSource(source.rawValue, for: control.id)
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(.system(size: 10))
        }
    }

    private var powerRow: some View {
        HStack(spacing: 7) {
            Image(systemName: "power")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(width: 12)

            Text(control.isPoweredOff ? "已关闭（DDC）" : "DDC 电源")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            Spacer()

            Button(control.isPoweredOff ? "唤醒" : "关屏") {
                coordinator.togglePower(for: control.id)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .font(.system(size: 10))
        }
    }

    private func sliderRow(
        icon: String,
        value: Double,
        set: @escaping (Double) -> Void
    ) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(width: 12)

            Slider(
                value: Binding(get: { value }, set: set),
                in: 0 ... 100
            )
            .controlSize(.mini)

            Text("\(Int(value.rounded()))")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 20, alignment: .trailing)
        }
    }
}
