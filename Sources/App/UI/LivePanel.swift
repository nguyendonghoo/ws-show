import SwiftUI

struct LivePanel: View {
    @Environment(AppModel.self) var model
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ĐANG CHIẾU").font(Theme.body(12, weight: .heavy)).foregroundStyle(Theme.muted)
            RoundedRectangle(cornerRadius: 12).fill(Color.black).aspectRatio(16/9, contentMode: .fit)
            if model.mode == .edit, let ref = model.selectedBlock { InspectorView(ref: ref) }
            Spacer()
        }
    }
}
