import SwiftUI
import WhittleCore

struct DecisionGuideView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.m) {
            Text("How decisions are made").font(.title2.bold())
            Text(DecisionExplainer.summary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.m) {
                    ForEach(DecisionExplainer.sections) { section in
                        VStack(alignment: .leading, spacing: Layout.xs) {
                            Text(section.title).font(.headline)
                            Text(section.body)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.trailing, Layout.s)
            }
            HStack {
                Link("Google API terms", destination: URL(string: "https://ai.google.dev/gemini-api/terms")!)
                Spacer()
                Button("Done") { model.showDecisionsGuide = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Layout.l)
        .frame(width: 560, height: 580)
        .textSelection(.enabled)
    }
}
