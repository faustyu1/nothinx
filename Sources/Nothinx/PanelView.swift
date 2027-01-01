import AppKit
import NothinxKit
import SwiftUI

struct PanelView: View {
    @Bindable var controller: BudsController

    private enum Extra { case gestures, features, settings }

    /// Only one extra section is open at a time so the panel stays short.
    @State private var openExtra: Extra?
    @State private var contentHeight: CGFloat = 0

    private func isOpen(_ extra: Extra) -> Binding<Bool> {
        Binding(
            get: { openExtra == extra },
            set: { openExtra = $0 ? extra : nil }
        )
    }

    /// Leaves room for the menu bar and Dock; the rest scrolls.
    private var maxHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) - 40
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if controller.isConnected {
                        NoiseSection(controller: controller)
                        SoundSection(controller: controller)
                        VStack(alignment: .leading, spacing: 2) {
                            Divider().padding(.bottom, 6)
                            GesturesSection(controller: controller, expanded: isOpen(.gestures))
                            FeaturesSection(controller: controller, expanded: isOpen(.features))
                            SettingsSection(controller: controller, expanded: isOpen(.settings))
                        }
                    } else {
                        disconnectedContent
                        VStack(alignment: .leading, spacing: 2) {
                            Divider().padding(.bottom, 6)
                            SettingsSection(controller: controller, expanded: isOpen(.settings))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 14)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: contentHeight > 0 ? min(contentHeight, maxHeight - 120) : nil)
            .frame(maxHeight: maxHeight - 120)

            Divider()
            footer
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .frame(width: 340)
        .animation(.smooth(duration: 0.22), value: openExtra)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(controller.deviceName)
                    .font(.headline)
                    .lineLimit(1)
                if !controller.isConnected, controller.status != .noDevice {
                    Spacer(minLength: 4)
                    Text(controller.status == .connecting ? String(localized: "Connecting…") : String(localized: "Not connected"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if controller.isConnected {
                BatteryStrip(
                    left: controller.state.left,
                    right: controller.state.right,
                    caseBattery: controller.state.caseBattery,
                    dimmed: false
                )
            } else if controller.status != .noDevice, controller.lastSeenBattery.contains(where: { $0 != nil }) {
                BatteryStrip(
                    left: controller.lastSeenBattery[0],
                    right: controller.lastSeenBattery[1],
                    caseBattery: nil,
                    dimmed: true
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var disconnectedContent: some View {
        if controller.status == .noDevice {
            VStack(alignment: .leading, spacing: 12) {
                Text("Pair your Nothing or CMF earbuds in Bluetooth settings to control noise mode, sound, and gestures.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Text("Open Bluetooth Settings")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        } else {
            Button {
                controller.connect()
            } label: {
                Text("Connect")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(controller.status == .connecting)
        }
    }

    private var footer: some View {
        HStack {
            if controller.isConnected {
                FooterButton(title: String(localized: "Reconnect")) {
                    controller.reconnect()
                }
            }
            Spacer()
            FooterButton(title: String(localized: "Quit")) {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

// MARK: - Battery

private struct BatteryStrip: View {
    let left: Battery?
    let right: Battery?
    let caseBattery: Battery?
    let dimmed: Bool

    var body: some View {
        HStack(spacing: 14) {
            BatteryItem(title: String(localized: "Left"), battery: left, dimmed: dimmed)
            BatteryItem(title: String(localized: "Right"), battery: right, dimmed: dimmed)
            // The case only reports while a bud sits in it; hide it otherwise.
            if let caseBattery {
                BatteryItem(title: String(localized: "Case"), battery: caseBattery, dimmed: dimmed)
            }
        }
        .opacity(dimmed ? 0.65 : 1)
    }
}

private struct BatteryItem: View {
    let title: String
    let battery: Battery?
    let dimmed: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .foregroundStyle(.secondary)
            Text(battery.map { "\($0.level)%" } ?? "—")
                .fontWeight(.medium)
                .monospacedDigit()
                .foregroundStyle(levelColor)
            if !dimmed, battery?.charging == true {
                Image(systemName: "bolt.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .lineLimit(1)
    }

    private var levelColor: Color {
        guard !dimmed, let level = battery?.level else { return .secondary }
        return level <= 15 ? .red : level <= 25 ? .orange : .primary
    }
}

// MARK: - Noise control

private struct NoiseSection: View {
    let controller: BudsController

    var body: some View {
        let mode = controller.state.noiseMode
        VStack(alignment: .leading, spacing: 8) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ModeButton(choice: .anc, selected: mode?.isANC == true) {
                        controller.enableANC()
                    }
                    ModeButton(choice: .transparency, selected: mode == .transparency) {
                        controller.setNoiseMode(.transparency)
                    }
                    ModeButton(choice: .off, selected: mode == .off) {
                        controller.setNoiseMode(.off)
                    }
                }
            }

            if let mode, mode.isANC {
                SegmentedControl(
                    options: NoiseMode.ancLevels,
                    selection: mode,
                    label: \.title,
                    onSelect: controller.setNoiseMode
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.smooth(duration: 0.22), value: mode)
    }
}

private struct ModeButton: View {
    let choice: NoiseChoice
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: choice.symbol)
                    .font(.system(size: 17, weight: .medium))
                Text(choice.title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(selected ? .white : .primary)
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .glassEffect(
            selected ? .regular.tint(.accentColor).interactive() : .regular.interactive(),
            in: .rect(cornerRadius: 14)
        )
    }
}

// MARK: - Sound

private struct SoundSection: View {
    let controller: BudsController

    var body: some View {
        let state = controller.state
        VStack(alignment: .leading, spacing: 10) {
            SettingRow(title: String(localized: "Equalizer")) {
                InlinePicker(
                    options: EQPreset.allCases,
                    selection: state.equalizer ?? .balanced,
                    label: \.title,
                    onSelect: controller.setEqualizer
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                SettingRow(title: String(localized: "Ultra Bass")) {
                    Toggle(String(localized: "Ultra Bass"), isOn: Binding(
                        get: { state.ultraBassEnabled ?? false },
                        set: { controller.setUltraBass(enabled: $0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }

                if state.ultraBassEnabled == true {
                    /// One button per level: a write per click, no drag events to drop.
                    SegmentedControl(
                        options: Array(1...5),
                        selection: state.ultraBassLevel ?? 3,
                        label: { "\($0)" },
                        monospacedDigits: true,
                        onSelect: { controller.setUltraBass(level: $0) }
                    )
                }
            }
        }
        .animation(.smooth(duration: 0.2), value: state.ultraBassEnabled)
    }
}

// MARK: - Gestures

private struct GesturesSection: View {
    let controller: BudsController
    @Binding var expanded: Bool
    @State private var bud: Earbud = .left

    var body: some View {
        ExpandableSection(title: String(localized: "Gestures"), expanded: $expanded) {
            VStack(alignment: .leading, spacing: 10) {
                SegmentedControl(
                    options: Earbud.allCases,
                    selection: bud,
                    label: \.title,
                    onSelect: { bud = $0 }
                )

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Gesture.allCases, id: \.self) { gesture in
                        let key = GestureKey(bud: bud, gesture: gesture)
                        SettingRow(title: gesture.title) {
                            InlinePicker(
                                options: GestureAction.allCases,
                                selection: controller.state.gestures[key] ?? .none,
                                label: \.title,
                                onSelect: { controller.setGesture(key, $0) }
                            )
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Features

private struct FeaturesSection: View {
    let controller: BudsController
    @Binding var expanded: Bool

    var body: some View {
        let state = controller.state
        ExpandableSection(title: String(localized: "Features"), expanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                SettingRow(title: String(localized: "In-ear detection")) {
                    Toggle(String(localized: "In-ear detection"), isOn: Binding(
                        get: { state.inEarDetection ?? false },
                        set: { controller.setInEarDetection($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }

                SettingRow(title: String(localized: "Low latency")) {
                    Toggle(String(localized: "Low latency"), isOn: Binding(
                        get: { state.lowLatency ?? false },
                        set: { controller.setLowLatency($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }

                SettingRow(title: String(localized: "Spatial audio")) {
                    Toggle(String(localized: "Spatial audio"), isOn: Binding(
                        get: { state.spatialAudio ?? false },
                        set: { controller.setSpatialAudio($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 6) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(Earbud.allCases, id: \.self) { bud in
                                RingButton(
                                    bud: bud,
                                    ringing: controller.ringing.contains(bud)
                                ) {
                                    controller.toggleRinging(bud)
                                }
                            }
                        }
                    }

                    if state.inEar.values.contains(true) {
                        Text("Remove the earbud from your ear before ringing.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.top, 6)
            }
        }
    }
}

private struct RingButton: View {
    let bud: Earbud
    let ringing: Bool
    let action: () -> Void

    private var title: String {
        if ringing { return String(localized: "Stop") }
        return bud == .left ? String(localized: "Ring left") : String(localized: "Ring right")
    }

    var body: some View {
        if ringing {
            button
                .buttonStyle(.glassProminent)
                .tint(.red)
        } else {
            button
                .buttonStyle(.glass)
        }
    }

    private var button: some View {
        Button(action: action) {
            Label(title, systemImage: ringing ? "stop.fill" : "speaker.wave.2")
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .help(String(localized: "Plays a loud tone. Remove the earbud from your ear first."))
    }
}

// MARK: - Settings

private struct SettingsSection: View {
    @Bindable var controller: BudsController
    @Binding var expanded: Bool

    var body: some View {
        ExpandableSection(title: String(localized: "Settings"), expanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                SettingRow(title: String(localized: "Menu bar")) {
                    InlinePicker(
                        options: MenuBarDisplay.allCases,
                        selection: controller.menuBarDisplay,
                        label: \.title,
                        onSelect: { controller.menuBarDisplay = $0 }
                    )
                }

                SettingRow(title: String(localized: "Launch at login")) {
                    Toggle(String(localized: "Launch at login"), isOn: $controller.launchAtLogin)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                if controller.isConnected, let firmware = controller.state.firmware {
                    SettingRow(title: String(localized: "Firmware")) {
                        Text(firmware)
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

// MARK: - Shared controls

/// Full-width segmented track with a single sliding capsule thumb and fixed font weight (no layout shift).
private struct SegmentedControl<Option: Hashable>: View {
    let options: [Option]
    let selection: Option
    let label: (Option) -> String
    var monospacedDigits = false
    let onSelect: (Option) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    onSelect(option)
                } label: {
                    Text(label(option))
                        .font(.caption.weight(.medium))
                        .monospacedDigitIf(monospacedDigits)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(selected ? .primary : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(thumbFill)
                                    .shadow(
                                        color: colorScheme == .light ? .black.opacity(0.08) : .clear,
                                        radius: 1.5,
                                        y: 0.5
                                    )
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06), in: .capsule)
        .animation(.smooth(duration: 0.18), value: selection)
    }

    private var thumbFill: Color {
        colorScheme == .dark ? .white.opacity(0.16) : .white
    }
}

private extension View {
    @ViewBuilder
    func monospacedDigitIf(_ enabled: Bool) -> some View {
        if enabled { monospacedDigit() } else { self }
    }
}

/// Borderless menu picker that renders as value text with a trailing caret, highlighting on hover.
private struct InlinePicker<Option: Hashable>: View {
    let options: [Option]
    let selection: Option
    let label: (Option) -> String
    let onSelect: (Option) -> Void
    @State private var hovering = false

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    onSelect(option)
                } label: {
                    if option == selection {
                        Label(label(option), systemImage: "checkmark")
                    } else {
                        Text(label(option))
                    }
                }
            }
        } label: {
            Text(label(selection))
                .font(.callout)
                .foregroundStyle(hovering ? .primary : .secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            Color.primary.opacity(hovering ? 0.07 : 0),
            in: .rect(cornerRadius: 6)
        )
        .padding(.trailing, -6)
        .onHover { hovering = $0 }
    }
}

private struct SettingRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.callout)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 8)
            control
        }
        .frame(minHeight: 24)
    }
}

/// Disclosure row whose whole width is clickable, aligned to the same column edges as the rows above.
private struct ExpandableSection<Content: View>: View {
    let title: String
    @Binding var expanded: Bool
    @ViewBuilder let content: Content
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.callout.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(
                    Color.primary.opacity(hovering ? 0.06 : 0),
                    in: .rect(cornerRadius: 8)
                )
                .padding(.horizontal, -8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }

            if expanded {
                content
                    .padding(.top, 6)
                    .padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

private struct FooterButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout)
                .foregroundStyle(hovering ? .primary : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Color.primary.opacity(hovering ? 0.06 : 0),
                    in: .rect(cornerRadius: 6)
                )
                .padding(.horizontal, -8)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
