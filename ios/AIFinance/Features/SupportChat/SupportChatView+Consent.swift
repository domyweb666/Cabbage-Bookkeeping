import SwiftUI

/// 同意框：用系統 alert，VoiceOver、字級放大都照系統的
struct SupportChatConsentAlert: ViewModifier {
    @Binding var asking: Bool
    let onAgree: () -> Void

    func body(content: Content) -> some View {
        content.alert(SupportChatConsent.title, isPresented: $asking) {
            Button(SupportChatConsent.decline, role: .cancel) {}
            Button(SupportChatConsent.agree, action: onAgree)
        } message: {
            Text(SupportChatConsent.message)
        }
    }
}
