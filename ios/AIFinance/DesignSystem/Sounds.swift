import AudioToolbox

/// 聲音只走這裡。用系統音播（AudioServicesPlaySystemSound）：跟著手機側邊的靜音鍵，靜音時不出聲，
/// 也不會打斷正在播的音樂。表上沒有的事件不出聲。
///
/// | 事件 | 聲音 |
/// |---|---|
/// | 對帳差額歸零（保險箱對上） | 短短的「咔」一聲 |
enum Sounds {
    /// 「咔」用的系統音編號。1104 是系統鍵盤按鍵的那一聲，短、不吵。
    /// 要在真機確認是哪一聲、合不合「轉盤對上」的感覺；不合就換這個編號，或改成放自己的音檔。
    private static let vaultClickID: SystemSoundID = 1104

    /// 對帳差額歸零的那一聲。畫面測試（資料放記憶體）時不播。
    static func vaultClick() {
        guard !AppConfig.current.inMemory else { return }
        AudioServicesPlaySystemSound(vaultClickID)
    }
}
