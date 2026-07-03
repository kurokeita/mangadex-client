import SwiftUI

struct StepperField: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var unit: String = ""

    @State private var text: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Button {
                adjust(-step)
            } label: {
                Image(systemName: "minus").frame(width: 24, height: 22)
            }
            .buttonStyle(.bordered)
            .disabled(value <= range.lowerBound)

            TextField("", text: $text)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .frame(width: unit.isEmpty ? 44 : 64)
                .padding(.vertical, 6)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                .focused($focused)
                .onSubmit { commit() }
                .onChange(of: focused) { _, isFocused in
                    if isFocused {
                        text = String(value)
                    } else {
                        commit()
                    }
                }

            Button {
                adjust(step)
            } label: {
                Image(systemName: "plus").frame(width: 24, height: 22)
            }
            .buttonStyle(.bordered)
            .disabled(value >= range.upperBound)
        }
        .onAppear { text = display }
        .onChange(of: value) { _, _ in
            if !focused { text = display }
        }
    }

    private var display: String {
        unit.isEmpty ? String(value) : "\(value) \(unit)"
    }

    private func adjust(_ delta: Int) {
        value = min(max(value + delta, range.lowerBound), range.upperBound)
    }

    private func commit() {
        if let parsed = Int(text.filter(\.isNumber)) {
            value = min(max(parsed, range.lowerBound), range.upperBound)
        }
        text = display
    }
}
