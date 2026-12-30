import SwiftUI
import UIKit

enum Theme {
    static let accent = Color(red: 0.949, green: 0.420, blue: 0.114)
    static let protein = Color(red: 0.204, green: 0.533, blue: 0.937)
    static let carbs = Color(red: 0.933, green: 0.659, blue: 0.161)
    static let fat = Color(red: 0.580, green: 0.400, blue: 0.890)
    static let recovery = Color(red: 0.200, green: 0.690, blue: 0.420)
}

struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color = Theme.accent

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(0.6)
            .foregroundStyle(color)
    }
}

struct MacroStat: View {
    let value: String
    let label: String
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TagChip: View {
    let text: String
    var color: Color = Theme.accent

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
    }
}

/// The round button next to anything you can switch.
struct SwitchButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 36, height: 36)
                .background(Theme.accent.opacity(0.14), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

/// A pill that's either on or off, for picking several things from a short row.
struct ToggleChip: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(isOn ? Theme.accent : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .foregroundStyle(isOn ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A number field that edits as text and writes back a Double as you type.
struct NumberField: View {
    let title: String
    @Binding var value: Double
    var fractionDigits: Int = 0
    var unit: String?
    var prompt: String = "0"
    /// Open the keyboard as soon as the field shows up.
    var startsFocused = false

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField(prompt, text: $text)
                .keyboardType(fractionDigits > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
                .focused($focused)
                .onChange(of: text) { newValue in
                    let cleaned = newValue.replacingOccurrences(of: ",", with: ".")
                    if let parsed = Double(cleaned), parsed.isFinite {
                        value = parsed
                    } else if cleaned.isEmpty {
                        value = 0
                    }
                }
            if let unit = unit {
                Text(unit)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            text = format(value)
            if startsFocused {
                // The screen has to finish sliding in before it can take focus.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focused = true }
            }
        }
        .onChange(of: value) { newValue in
            // Something other than typing changed it, like a shortcut button.
            let typed = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
            if !focused || abs(typed - newValue) > 0.0001 { text = format(newValue) }
        }
    }

    private func format(_ number: Double) -> String {
        number == 0 ? "" : Units.formatNumber(number, maxFractionDigits: fractionDigits)
    }
}

extension Binding where Value == Double {
    /// Shows a kilogram value in the user's units.
    static func weight(_ kg: Binding<Double>, units: UnitSystem) -> Binding<Double> {
        Binding<Double>(
            get: { Units.displayWeight(kg.wrappedValue, units) },
            set: { kg.wrappedValue = Units.kilograms(fromDisplay: $0, units) }
        )
    }

    static func integer(_ value: Binding<Int>) -> Binding<Double> {
        Binding<Double>(
            get: { Double(value.wrappedValue) },
            set: { value.wrappedValue = Int($0.rounded()) }
        )
    }
}

extension View {
    /// Adds a Done button above number pads, which have no return key.
    /// Hide it while a field with a return key is focused: rows behind the bar can't be tapped.
    func keyboardDoneButton(isShown: Bool = true) -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if isShown {
                    Spacer()
                    Button("Done") { Keyboard.dismiss() }
                }
            }
        }
    }
}

enum Keyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// "1¼ servings"
enum ServingsText {
    static func text(_ servings: Double) -> String {
        "\(QuantityFormatter.fraction(servings)) serving\(servings > 1.01 ? "s" : "")"
    }
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
