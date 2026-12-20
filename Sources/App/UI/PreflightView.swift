import SwiftUI

struct PreflightView: View {
    @Environment(AppModel.self) var model
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("Pre-show check", "Kiểm tra trước giờ diễn")).font(Theme.display(20))
                Spacer()
                Button(L("Check again", "Kiểm tra lại")) { model.runPreflight() }.buttonStyle(PillButton())
                Button(L("Close", "Đóng")) { dismiss() }.buttonStyle(PillButton(color: Theme.blue, active: true))
            }
            if model.preflightRunning { ProgressView().controlSize(.small) }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(model.preflight.enumerated()), id: \.offset) { _, i in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: i.severity == .error ? "xmark.octagon.fill" : (i.severity == .warning ? "exclamationmark.triangle.fill" : "info.circle"))
                                .foregroundStyle(i.severity == .error ? Theme.coral : (i.severity == .warning ? Theme.yellow : Theme.muted))
                            Text(i.message).font(Theme.body(13))
                        }
                    }
                }
            }
        }
        .padding(20).frame(width: 560, height: 420)
        .background(Theme.bgBottom)
    }
}
