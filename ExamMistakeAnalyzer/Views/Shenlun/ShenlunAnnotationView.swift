import SwiftUI

/// 素材批注：给选用的素材组加备注。
struct ShenlunAnnotationView: View {
    @ObservedObject var vm: ShenlunWorkbenchViewModel
    @State private var groupKey = ""
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("素材批注")
                .font(.subheadline.weight(.semibold))
            HStack {
                TextField("分组键", text: $groupKey)
                    .plainTextInput()
                    .textFieldStyle(.roundedBorder)
                TextField("备注", text: $note)
                    .plainTextInput()
                    .textFieldStyle(.roundedBorder)
                Button("添加") {
                    vm.addAnnotation(ShenlunMaterialAnnotation(
                        materialGroupKey: groupKey,
                        note: note
                    ))
                    groupKey = ""
                    note = ""
                }
                .disabled(groupKey.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ForEach(vm.annotations, id: \.materialGroupKey) { annotation in
                Label("\(annotation.materialGroupKey)：\(annotation.note)", systemImage: "note.text")
                    .font(.caption)
            }
        }
    }
}
